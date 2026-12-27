# AMD Vivado XDC CDC Timing Constraints Template (Artix-7 Arty A7-35T)
create_clock -name src_clk -period 10.000 [get_ports {src_clk}]
create_clock -name dst_clk -period 15.000 [get_ports {dst_clk}]

# Constrain Gray-code pointer CDC skew to < 1 source/dest clock period
set_max_delay -datapath_only -from [get_cells -hier -filter {NAME =~ *u_async_fifo/wgray_reg*}] \
                             -to   [get_cells -hier -filter {NAME =~ *u_sync_w2r/stage1_ff_reg*}] 8.000
set_max_delay -datapath_only -from [get_cells -hier -filter {NAME =~ *u_async_fifo/rgray_reg*}] \
                             -to   [get_cells -hier -filter {NAME =~ *u_sync_r2w/stage1_ff_reg*}] 8.000

# Single-bit control/toggle CDC paths
set_max_delay -datapath_only -from [get_cells -hier -filter {NAME =~ *u_pulse_sync/src_toggle_reg*}] \
                             -to   [get_cells -hier -filter {NAME =~ *u_pulse_sync/u_sync_req/stage1_ff_reg*}] 8.000
set_max_delay -datapath_only -from [get_cells -hier -filter {NAME =~ *u_pulse_sync/dst_toggle_prev_reg*}] \
                             -to   [get_cells -hier -filter {NAME =~ *u_pulse_sync/u_sync_ack/stage1_ff_reg*}] 8.000

set_false_path -from [get_ports {async_rst_n}]
