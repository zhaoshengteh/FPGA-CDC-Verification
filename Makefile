IVERILOG  ?= iverilog
VVP       ?= vvp
VERILATOR ?= verilator
PYTHON    ?= python3
SBY       ?= sby

RTL_SRCS = rtl/sync_2ff.sv rtl/reset_sync.sv rtl/pulse_sync.sv rtl/async_fifo.sv rtl/cdc_bridge_top.sv

.PHONY: all sim cocotb formal lint clean

all: lint sim cocotb formal

sim:
	mkdir -p results
	$(IVERILOG) -g2012 -Wall -o results/tb_cdc_sv.vvp $(RTL_SRCS) testbench/tb_cdc_sv.sv
	$(VVP) results/tb_cdc_sv.vvp

cocotb:
	$(PYTHON) -m pytest verification/run_cocotb.py -v

formal:
	cd verification/formal && $(SBY) -f sync_fifo.sby && $(SBY) -f async_fifo.sby

lint:
	$(VERILATOR) --lint-only -Wall --top-module cdc_bridge_top $(RTL_SRCS)
	$(VERILATOR) --lint-only -Wall --top-module sync_fifo rtl/sync_fifo.sv

clean:
	rm -rf results/ build_quartus/ verification/formal/sync_fifo_* verification/formal/async_fifo_*
