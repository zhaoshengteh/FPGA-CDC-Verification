# Technical Interview Guide — FPGA CDC & Formal Verification Subsystem

## 1. Core Engineering Philosophy
Clock Domain Crossing (CDC) bugs are among the hardest failures in digital IC and FPGA engineering because **standard RTL simulation does NOT model physical flip-flop metastability**—a broken multi-bit bus crossing often passes 100% of unit simulations and fails intermittently once a week on real silicon. This project demonstrates complete industrial CDC discipline:
1. **Correct-by-construction CDC primitives**: `sync_2ff`, `reset_sync`, `pulse_sync` (closed-loop toggle+ACK), `sync_fifo`, `async_fifo` (Clifford Cummings Gray-code pointers), and integrated `cdc_bridge_top`.
2. **Multi-methodology verification**: SystemVerilog self-checking testbenches + **cocotb/pytest randomized multi-clock scoreboards** (4 frequency/phase regimes) + **SymbiYosys formal verification** (`bmc` & `prove` with Z3 SMT solver) + **Quartus TimeQuest multi-clock STA & metastability synchronizer detection** + **SDC/XDC CDC constraint templates**.
3. **Honest signoff boundary**: Explicitly documents that RTL simulation + formal verification prove functional/protocol correctness across arbitrary clock alignments, but **cannot simulate physical metastability resolution time (MTBF) or replace static CDC signoff tools** (Siemens Questa CDC / Synopsys SpyGlass CDC / Vivado `report_cdc`).

## 2. How Each Major Module Works
- **`sync_2ff.sv`**: Classic 2-FF synchronizer carrying both `(* ASYNC_REG = "TRUE" *)` (Vivado) and `(* altera_attribute = "... SYNCHRONIZER_IDENTIFICATION FORCED_IF_ASYNCHRONOUS ..." *)` (Quartus) so place-and-route packs the two FFs into adjacent logic cells with minimum routing delay, maximizing available metastability settling time (`t_met`).
- **`reset_sync.sv`**: Asynchronous-assert, synchronous-deassert reset bridge. Asserting `async_rst_n = 0` resets `rst_pipe <= 2'b00` immediately (even if `clk` is stopped); releasing `async_rst_n = 1` shifts `1` through two FFs synchronously to `clk`, preventing reset-release metastability and recovery-time violations.
- **`pulse_sync.sv`**: Solves the classic fast-to-slow pulse-loss problem. A single-cycle `src_pulse` toggles `src_toggle` (holding the new level indefinitely), which crosses via `sync_2ff` to `dst_clk`, where an edge detector (`dst_toggle_sync ^ dst_toggle_prev`) emits a clean 1-cycle `dst_pulse`. The destination's updated toggle crosses back via a second `sync_2ff` to clear `src_busy`, guaranteeing zero lost pulses across ANY clock ratio!
- **`async_fifo.sv`**: Implements the Cummings dual-clock Gray-code architecture:
  - Write and read pointers maintain `(ADDR_WIDTH + 1)` bits (`wbin`/`wgray` and `rbin`/`rgray`).
  - Only **Gray-coded pointers** cross clock domains via `sync_2ff`. Because adjacent Gray values differ by strictly **1 bit**, metastability on the transitioning bit resolves cleanly to either the old pointer or the new pointer—never an arbitrary corrupted jump!
  - Full flag: `wgray_next == {~wq2_rgray[AW:AW-1], wq2_rgray[AW-2:0]}` (MSB and 2nd-MSB inverted, lower bits identical).
  - Empty flag: `rgray_next == rq2_wgray`.
  - Both flags are **pessimistic** (safe): synchronization latency may make `wr_full` deassert 2–3 cycles late or `rd_empty` deassert 2–3 cycles late, slightly reducing burst efficiency, but **can NEVER cause a false not-full (overflow) or false not-empty (underflow)**!

## 3. Why Multi-Bit Gray Coding STILL Requires `set_max_delay` Constraints!
A critical senior-level nuance often missed by juniors:
- Even though Gray code changes only 1 bit per clock edge, if the physical routing skew across bits of `wgray[4:0]` between the source registers and `stage1_ff[4:0]` exceeds **1 source clock period**, two consecutive pointer increments could arrive out of order (bit `a` from cycle `t+1` arriving before bit `b` from cycle `t`) — making **2 bits change simultaneously** at the destination FFs and breaking the Gray-code guarantee!
- Therefore, `constraints/cdc_quartus.sdc` and `constraints/cdc_vivado.xdc` apply **`set_max_delay -datapath_only`** (bounded strictly below 1 fast clock period) on Gray-code CDC buses instead of blindly applying `set_false_path`!

## 4. Technical Interview Questions & Detailed Answers

1. **What is metastability, and how is MTBF calculated?**
   When a flip-flop's data input transitions inside its setup/hold window (`T_w`), its output can linger at an indeterminate voltage between `0` and `1` for an unbounded time before resolving. Mean Time Between Failures is:
   `MTBF = exp(t_met / tau) / (T_w * f_clk * f_data)`,
   where `t_met` is available settling time between Stage-1 and Stage-2 FFs and `tau` is the process metastability time constant. Placing `ASYNC_REG` FFs adjacently maximizes `t_met` and exponentially boosts MTBF from minutes to billions of years.

2. **Why can't you pass a 4-bit binary counter through 4 parallel 2-FF synchronizers?**
   When a binary counter increments from `0111` (7) to `1000` (8), all 4 bits toggle simultaneously. Due to slight routing skew and metastability resolution randomness, the destination domain can capture ANY arbitrary mixture (e.g., `1111` = 15 or `0000` = 0), causing catastrophic pointer corruption!

3. **Why does the Gray-code full comparison invert the TOP TWO MSBs instead of just the MSB like binary pointers?**
   In binary, `0_000` (0) and `1_000` (8) differ only in the MSB. Converting both to Gray code (`g = (b >> 1) ^ b`) yields `0000` and `1100` — **both the MSB and MSB-1 are inverted**, while all lower bits match! (Similarly, 1 = `0001` vs 9 = `1101`.)

4. **Why is an asynchronous FIFO depth constrained to a power of 2 (`2^N`) for standard Gray-code pointers?**
   At wraparound from `2^N - 1` back to `0`, a standard reflected Gray code changes strictly 1 bit (e.g., `1000 -> 0000`). Wrapping at a non-power-of-2 depth breaks the 1-bit adjacency property unless you use a balanced symmetric offset Gray code (only possible for even depths).

5. **Can you pass a single-cycle pulse from a 200 MHz clock domain to a 50 MHz clock domain using just a 2-FF synchronizer?**
   No! A 5 ns pulse is narrower than the 20 ns destination clock period and can easily fall completely between two rising edges of the 50 MHz clock, causing silent pulse loss. You must either stretch the pulse or use a toggle+ACK handshake (`pulse_sync.sv`).

6. **What happens if two `src_pulse` events arrive back-to-back in `pulse_sync.sv`?**
   The first pulse toggles `src_toggle` and raises `src_busy = (src_toggle != src_ack_sync)`. The source must respect `src_busy` (backpressure); any pulse while `src_busy == 1` is ignored so the in-flight toggle is never inverted back before the destination sees it.

7. **Why use asynchronous-assert, synchronous-deassert reset (`reset_sync.sv`) instead of pure async reset?**
   Pure async reset deassertion can occur right at a clock edge, violating flip-flop recovery/removal timing and causing some FFs in an FSM to exit reset one cycle before others (entering an illegal state). Synchronizing the deassertion guarantees all FFs in a domain exit reset on the exact same clean clock edge.

8. **Why is `set_false_path` dangerous on a Gray-code async FIFO bus, and what should you use instead?**
   `set_false_path` tells the router it has infinite delay budget, allowing one Gray bit to route 25 ns longer than another—breaking single-bit transition ordering! Always use `set_max_delay -datapath_only <min(T_wr, T_rd)>` (or `set_bus_skew` in Vivado) to bound cross-bit skew.

9. **What is the difference between Bounded Model Checking (`bmc`) and k-Induction (`prove`) in SymbiYosys?**
   `bmc` exhaustively searches all possible input sequences from reset up to depth `k` cycles to guarantee zero assertion failures within `k` steps. `prove` (k-induction) proves the assertions hold for **all time (`∞` cycles)** by proving an inductive step from any arbitrary reachable state.

10. **What did your SymbiYosys formal verification mathematically prove on `sync_fifo` and `async_fifo`?**
    On `sync_fifo`: proved `count <= DEPTH`, `!(full && empty)`, overflow/underflow pointer immutability, and exact 2-word symbolic FIFO data ordering (`anyconst` data/address contract) across all possible input schedules! On `async_fifo` (`multiclock on`): proved `wbin - rbin <= DEPTH` (zero overflow/underflow) and exact 1-bit Gray-code transitions (`$onehot(gray ^ $past(gray))`) under arbitrary relative clock edge interleavings!

11. **Why can't RTL simulation or SymbiYosys formal verification replace physical CDC signoff?**
    RTL simulators and formal solvers treat every flip-flop output as instantaneously resolved `0` or `1` with zero metastability window. Real CDC signoff tools (Questa CDC / SpyGlass) perform structural netlist checks: detecting missing synchronizers, reconvergence of synchronized signals, combinational logic before a synchronizer (glitch risk!), and clock-domain resets.

12. **Why must you NEVER put combinational logic (like an AND gate or mux) immediately before a `sync_2ff` input?**
    Combinational gates produce static/dynamic hazards (narrow glitches) when multiple inputs switch. In a synchronous domain glitches settle before the next clock edge, but across a CDC boundary the asynchronous destination clock can sample a glitch directly—injecting a spurious `1`! Always **register** a signal in the source clock domain immediately before crossing!

13. **How does `async_fifo` handle simultaneous reset of `wr_clk` and `rd_clk` domains?**
    `cdc_bridge_top` feeds the shared `async_rst_n` into two independent `reset_sync` bridges (`u_rst_src`, `u_rst_dst`), ensuring both domains assert reset asynchronously together and each deasserts synchronously to its own clock.

14. **Why does `cocotb` add value over writing only SystemVerilog testbenches?**
    `cocotb` lets verification engineers use Python's full ecosystem (`pytest`, `collections.deque` reference scoreboards, `numpy`/`scipy` golden models, rich coverage dictionaries, parametrized clock-ratio sweeps) directly against live RTL simulators (`iverilog`, Verilator, Questa/VCS) with zero recompilation when editing tests!

15. **What is CDC reconvergence, and why is it hazardous?**
    If two independent signals (or two bits of a bus) each pass through their own 2-FF synchronizer and then combine downstream in an AND/XOR gate, one synchronizer might take 2 cycles while the other takes 3 cycles due to metastability—producing an invalid transient combination for 1 clock cycle!
