# FPGA CDC & Formal Verification Subsystem

A production-oriented Clock Domain Crossing (CDC) RTL IP library and multi-methodology verification suite featuring **2-FF synchronizers**, **async-assert/sync-deassert reset bridges**, **closed-loop toggle+ACK pulse synchronizers**, **synchronous and Gray-code asynchronous FIFOs**, verified using **SystemVerilog**, **cocotb + pytest**, **SymbiYosys (Z3 SMT formal verification)**, and **Intel Quartus TimeQuest dual-clock STA + metastability analysis**.

## Engineering Problem Solved
Multi-clock SoCs and FPGAs must transfer control pulses, resets, status bits, and streaming data safely across unrelated clock domains without metastability corruption, pulse loss, pointer skew, or silent FIFO overflow/underflow. Standard RTL simulation alone cannot model physical metastability—requiring correct-by-construction CDC topologies, `ASYNC_REG` placement attributes, bounded `set_max_delay` Gray-code skew constraints, randomized multi-clock scoreboards, and formal mathematical proofs.

## Key Features
- **`rtl/sync_2ff.sv`**: Parameterized 2-FF synchronizer with Vivado `(* ASYNC_REG = "TRUE" *)` and Quartus `SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS` attributes.
- **`rtl/reset_sync.sv`**: Asynchronous-assert, synchronous-deassert 2-FF reset bridge per clock domain.
- **`rtl/pulse_sync.sv`**: Closed-loop toggle + acknowledge handshake pulse synchronizer with `src_busy` backpressure, transferring single-cycle pulses reliably across arbitrary clock ratios (fast-to-slow and slow-to-fast).
- **`rtl/sync_fifo.sv`**: Parameterized synchronous FIFO with overflow/underflow guards and embedded formal contract assertions.
- **`rtl/async_fifo.sv`**: Clifford Cummings Gray-code dual-clock asynchronous FIFO (`wbin`/`wgray`, `rbin`/`rgray`, 2-FF Gray synchronizers, pessimistic full/empty flags, overflow/underflow protection) with embedded multi-clock formal assertions.
- **`rtl/cdc_bridge_top.sv`**: Integrated dual-clock subsystem (`src_clk` ↔ `dst_clk`) combining all primitives cleanly.

## System Architecture

```mermaid
flowchart LR
    RST["async_rst_n"] --> RS1["reset_sync<br/>(src_clk)"]
    RST --> RS2["reset_sync<br/>(dst_clk)"]

    subgraph SRC["Source Clock Domain (src_clk)"]
        WR["Write Logic &<br/>wbin -> wgray"]
        PTX["Pulse Toggle FF<br/>(src_busy)"]
        S2["sync_2ff<br/>(rgray -> src_clk)"]
        SACK["sync_2ff<br/>(ack -> src_clk)"]
        SST["sync_2ff<br/>(dst_ready -> src_clk)"]
    end

    subgraph MEM["Dual-Port Memory"]
        RAM["mem[0:DEPTH-1]<br/>(16x16b)"]
    end

    subgraph DST["Destination Clock Domain (dst_clk)"]
        RD["Read Logic &<br/>rbin -> rgray"]
        PRX["Edge Detect<br/>(dst_pulse)"]
        S1["sync_2ff<br/>(wgray -> dst_clk)"]
        SREQ["sync_2ff<br/>(toggle -> dst_clk)"]
    end

    WR -->|wr_data| RAM -->|rd_data| RD
    WR -.->|wgray: set_max_delay| S1 --> RD
    RD -.->|rgray: set_max_delay| S2 --> WR
    PTX -.->|src_toggle| SREQ --> PRX
    PRX -.->|dst_toggle_prev| SACK --> PTX
```

## Multi-Methodology Verification Results

### 1. SystemVerilog Self-Checking Testbench (`testbench/tb_cdc_sv.sv`)
- Dual `cdc_bridge_top` instances (`100 MHz → 43.5 MHz` and `43.5 MHz → 100 MHz`) testing `sync_2ff`, bidirectional `pulse_sync`, overflow/underflow blocking, 220 simultaneous randomized words, and mid-run async reset recovery: **`226 / 226 PASS (0 failures)`**.

### 2. cocotb + pytest Randomized Multi-Clock Verification (`verification/test_cdc_cocotb.py`)
Executed via `pytest verification/run_cocotb.py -v` on `cocotb 2.1.0` + Icarus Verilog:

| Test Case | Clock Regime (`wr` → `rd`) | Words Verified | Functional Coverage Hit | Status |
|---|---|---|---|---|
| `test_phase_shifted_same_freq` | 100 MHz → 100 MHz (90° shift) | 100 | `empty`, `simultaneous_rw`, `underflow_blocked` | **PASS** |
| `test_fast_write_slow_read` | 100 MHz → 43.5 MHz | 120 | `full`, `empty`, `simultaneous_rw`, `overflow_blocked`, `underflow_blocked` | **PASS** |
| `test_slow_write_fast_read` | 43.5 MHz → 100 MHz | 100 | `empty`, `simultaneous_rw`, `underflow_blocked` | **PASS** |
| `test_non_integer_prime_ratio` | 100 MHz → 73.0 MHz (prime ratio) | 120 | `full`, `empty`, `simultaneous_rw`, `overflow_blocked`, `underflow_blocked` | **PASS** |

### 3. Formal Verification (`SymbiYosys + Z3 SMT Solver`)

| Formal Target | Mode & Depth | Properties Mathematically Proved | Result |
|---|---|---|---|
| `sync_fifo.sby` | `bmc` (20) + `prove` (k-induction 12) | `count <= DEPTH`, `!(full && empty)`, overflow/underflow immutability, symbolic 2-word FIFO ordering contract | **PASS (rc=0)** |
| `async_fifo.sby` | `bmc` (20, `multiclock on`) | `wbin - rbin <= DEPTH` across ALL multi-clock interleavings, exact 1-bit Gray-code transitions (`$onehot(gray ^ $past(gray))`) | **PASS (rc=0)** |

## Dual-Clock FPGA Synthesis & TimeQuest Metastability Analysis (Quartus Prime 18.1)
Target: **Intel Cyclone IV E `EP4CE115F29C7`** (`src_clk = 100 MHz`, `dst_clk = 66.67 MHz`, `constraints/cdc_quartus.sdc`)

| Metric | Measured Result |
|---|---|
| Total Logic Elements | **82** / 114,480 (< 1%) |
| Dedicated Logic Registers | **74** / 114,480 (< 1%) |
| Memory Bits | **256** / 3,981,312 (< 1%) |
| `src_clk` Fmax / Restricted Fmax (Slow 85C) | **253.04 MHz / 250.0 MHz** (Setup Slack = `+6.048 ns` @ 100 MHz) |
| `dst_clk` Fmax / Restricted Fmax (Slow 85C) | **267.31 MHz / 250.0 MHz** (Setup Slack = `+11.259 ns` @ 66.7 MHz) |
| Reset Recovery / Removal Slack (Slow 85C) | **+7.499 ns / +0.738 ns** (0 TNS) |
| **TimeQuest Synchronizer Chains Detected** | **15 chains** (shortest = 2 registers, **100% MTBF-analyzable**, worst settling time = **8.694 ns**) |

## Validation Status

| Check | Tool / Target | Status | Details |
|---|---|---|---|
| SystemVerilog CDC Sim | Icarus Verilog (`-g2012 -Wall`) | **PASS** | 226 / 226 checks |
| cocotb + pytest Multi-Clock | cocotb 2.1.0 + pytest 9.2.0 + Icarus | **PASS** | 4 / 4 clock regimes, 440 randomized words, full coverage |
| Formal Verification | SymbiYosys + Z3 (`smtbmc`) | **PASS** | `sync_fifo` (`bmc` + `prove`) & `async_fifo` (`multiclock bmc`) PASS |
| RTL Lint | Verilator (`--lint-only -Wall`) | **PASS** | 0 errors, 0 warnings |
| Dual-Clock FPGA Synth & STA | Intel Quartus Prime Lite 18.1 (`EP4CE115F29C7`) | **PASS** | 82 LEs, 250 MHz restricted Fmax, 15 synchronizer chains verified |
| Physical CDC Signoff / Silicon | Questa CDC / SpyGlass / Board | **NOT APPLICABLE** | See critical limitation note below |

## Critical Engineering Note on CDC Verification Limitations
> **Important:** RTL simulation (SystemVerilog and cocotb) and formal verification prove functional protocol correctness and Gray-code invariants across arbitrary clock phase alignments, **but cannot model physical flip-flop metastability behavior, transistor-level MTBF, or post-layout routing skew**. Production silicon and FPGA tapeout/release MUST additionally run implementation-level static CDC signoff (e.g., Vivado `report_cdc`, Quartus TimeQuest `report_metastability`, Siemens Questa CDC, or Synopsys SpyGlass CDC) with bounded `set_max_delay -datapath_only` constraints (templates provided in `constraints/cdc_quartus.sdc` and `constraints/cdc_vivado.xdc`).

## Reproduction Instructions
```bash
# Run Verilator lint, SystemVerilog CDC sim, cocotb+pytest, and SymbiYosys formal proofs
make all

# Run Quartus Prime 18.1 dual-clock synthesis & TimeQuest metastability analysis
quartus_sh -t scripts/synth_quartus.tcl
```

## Skills Demonstrated
- Clock Domain Crossing (CDC) architecture (2-FF sync, reset bridge, toggle+ACK pulse sync, Cummings Gray-code async FIFO)
- Constrained-random verification with `cocotb`, `pytest`, scoreboards, and functional coverage
- Formal verification (`SymbiYosys` + `Z3` bounded model checking and k-induction)
- Multi-clock SDC/XDC constraint authoring (`set_clock_groups`, `set_max_delay -datapath_only`) and TimeQuest metastability analysis
