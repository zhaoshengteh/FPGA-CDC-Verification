# Intel Quartus TimeQuest CDC Timing Constraints Template
# Domain 1: src_clk = 100 MHz (10.0 ns), Domain 2: dst_clk = 66.67 MHz (15.0 ns)
create_clock -name src_clk -period 10.000 [get_ports {src_clk}]
create_clock -name dst_clk -period 15.000 [get_ports {dst_clk}]
derive_clock_uncertainty

# Declare src_clk and dst_clk as asynchronous clock groups
set_clock_groups -asynchronous -group [get_clocks {src_clk}] -group [get_clocks {dst_clk}]

# Bound Gray-code pointer bus skew across CDC to <= 1 fast clock period
# (prevents >1-bit multi-cycle skew from corrupting unit-distance Gray encoding)
set_max_delay -from [get_registers {*u_async_fifo*wgray[*]}] -to [get_registers {*u_sync_w2r*stage1_ff[*]}] 8.000
set_max_delay -from [get_registers {*u_async_fifo*rgray[*]}] -to [get_registers {*u_sync_r2w*stage1_ff[*]}] 8.000

set_false_path -from [get_ports {async_rst_n}]
