#!/usr/bin/env python3
"""Pytest + cocotb runner for async_fifo multi-clock verification."""
import os
from pathlib import Path
from cocotb_tools.runner import get_runner


def test_async_fifo_cocotb():
    proj_root = Path(__file__).resolve().parent.parent
    sim = os.getenv("SIM", "icarus")
    runner = get_runner(sim)
    runner.build(
        sources=[
            proj_root / "rtl" / "sync_2ff.sv",
            proj_root / "rtl" / "async_fifo.sv",
        ],
        hdl_toplevel="async_fifo",
        build_dir=proj_root / "results" / "sim_cocotb",
        always=True,
    )
    runner.test(
        hdl_toplevel="async_fifo",
        test_module="test_cdc_cocotb",
        extra_env={"PYTHONPATH": str(proj_root / "verification")},
    )


if __name__ == "__main__":
    test_async_fifo_cocotb()
