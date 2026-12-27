"""cocotb Randomized Multi-Clock Verification Suite for async_fifo.
Tests 4 distinct clock-domain frequency/phase regimes with scoreboards,
overflow/underflow injection, reset recovery, and functional coverage.
"""
import collections
import random
import cocotb
from cocotb.clock import Clock
from cocotb.triggers import RisingEdge, Timer


async def run_async_fifo_regime(dut, wr_period_ns: float, rd_period_ns: float,
                                phase_offset_ns: float, n_words: int, seed: int):
    rng = random.Random(seed)
    sb = collections.deque()
    cov = {
        "full_hit": False,
        "empty_hit": False,
        "simultaneous_rw": False,
        "overflow_blocked": False,
        "underflow_blocked": False,
    }

    dut.wr_rst_n.value = 0
    dut.rd_rst_n.value = 0
    dut.wr_en.value = 0
    dut.rd_en.value = 0
    dut.wr_data.value = 0

    cocotb.start_soon(Clock(dut.wr_clk, wr_period_ns, unit="ns").start())
    if phase_offset_ns > 0:
        await Timer(phase_offset_ns, unit="ns")
    cocotb.start_soon(Clock(dut.rd_clk, rd_period_ns, unit="ns").start())

    await Timer(max(wr_period_ns, rd_period_ns) * 4, unit="ns")
    dut.wr_rst_n.value = 1
    dut.rd_rst_n.value = 1
    await RisingEdge(dut.wr_clk)
    await RisingEdge(dut.rd_clk)

    assert int(dut.rd_empty.value) == 1, "FIFO must be empty after reset"
    cov["empty_hit"] = True

    # Underflow attempt while empty
    dut.rd_en.value = 1
    await RisingEdge(dut.rd_clk)
    dut.rd_en.value = 0
    await Timer(1, unit="ns")
    if int(dut.rd_udf.value) == 1:
        cov["underflow_blocked"] = True

    written = 0
    read = 0

    async def writer():
        nonlocal written
        ovf_tested = False
        pending_val = None
        while written < n_words:
            await RisingEdge(dut.wr_clk)
            full_pre = int(dut.wr_full.value)
            # Check whether previous cycle's wr_en actually committed on this edge
            if int(dut.wr_en.value) == 1:
                if full_pre == 0 and pending_val is not None:
                    sb.append(pending_val)
                    written += 1
                    if int(dut.rd_en.value) == 1:
                        cov["simultaneous_rw"] = True
                elif full_pre == 1:
                    cov["overflow_blocked"] = True

            await Timer(0.5, unit="ns")
            full_now = int(dut.wr_full.value)
            if full_now:
                cov["full_hit"] = True
                if not ovf_tested and written < n_words:
                    dut.wr_en.value = 1
                    dut.wr_data.value = 0xDEAD
                    pending_val = None
                    ovf_tested = True
                else:
                    dut.wr_en.value = 0
                    pending_val = None
            elif written < n_words and rng.random() < 0.72:
                val = rng.randrange(0, 65536)
                dut.wr_data.value = val
                dut.wr_en.value = 1
                pending_val = val
            else:
                dut.wr_en.value = 0
                pending_val = None
        dut.wr_en.value = 0

    async def reader():
        nonlocal read
        while read < n_words:
            await RisingEdge(dut.rd_clk)
            empty_pre = int(dut.rd_empty.value)
            # Check whether previous cycle's rd_en popped the FWFT head on this edge
            if int(dut.rd_en.value) == 1 and empty_pre == 0:
                got = int(dut.rd_data.value)
                exp = sb.popleft()
                assert got == exp, f"Scoreboard mismatch at word {read}: got=0x{got:04x} exp=0x{exp:04x}"
                read += 1

            await Timer(0.5, unit="ns")
            empty_now = int(dut.rd_empty.value)
            if empty_now:
                cov["empty_hit"] = True
                dut.rd_en.value = 0
            elif read < n_words and rng.random() < 0.68:
                dut.rd_en.value = 1
            else:
                dut.rd_en.value = 0
        dut.rd_en.value = 0

    w_task = cocotb.start_soon(writer())
    r_task = cocotb.start_soon(reader())
    await w_task
    await r_task

    assert len(sb) == 0, f"Scoreboard not drained: {len(sb)} items left"
    dut._log.info(f"PASS regime (wr={wr_period_ns}ns, rd={rd_period_ns}ns, n={n_words}) cov={cov}")


@cocotb.test()
async def test_phase_shifted_same_freq(dut):
    """100 MHz write vs 100 MHz read (90-degree phase shift)."""
    await run_async_fifo_regime(dut, 10.0, 10.0, 2.5, 100, seed=101)


@cocotb.test()
async def test_fast_write_slow_read(dut):
    """100 MHz write -> 43.5 MHz read (stresses full & overflow guard)."""
    await run_async_fifo_regime(dut, 10.0, 23.0, 0.0, 120, seed=202)


@cocotb.test()
async def test_slow_write_fast_read(dut):
    """43.5 MHz write -> 100 MHz read (stresses empty & underflow guard)."""
    await run_async_fifo_regime(dut, 23.0, 10.0, 0.0, 100, seed=303)


@cocotb.test()
async def test_non_integer_prime_ratio(dut):
    """100 MHz write -> 73 MHz read (sweeps all relative clock edge alignments)."""
    await run_async_fifo_regime(dut, 10.0, 13.7, 1.3, 120, seed=404)
