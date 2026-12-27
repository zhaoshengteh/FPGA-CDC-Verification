# Quartus Prime Lite 18.1 Synthesis & STA — CDC Bridge Top (Dual-Clock)
package require ::quartus::project
package require ::quartus::flow

set proj "cdc_bridge"
file mkdir build_quartus
cd build_quartus

if {[project_exists $proj]} {
    project_open -revision $proj $proj
} else {
    project_new -revision $proj $proj
}

set_global_assignment -name FAMILY "Cyclone IV E"
set_global_assignment -name DEVICE EP4CE115F29C7
set_global_assignment -name TOP_LEVEL_ENTITY cdc_bridge_top
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/sync_2ff.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/reset_sync.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/pulse_sync.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/async_fifo.sv
set_global_assignment -name SYSTEMVERILOG_FILE ../rtl/cdc_bridge_top.sv
set_global_assignment -name SDC_FILE ../constraints/cdc_quartus.sdc
set_global_assignment -name NUM_PARALLEL_PROCESSORS ALL

execute_module -tool map
execute_module -tool fit
execute_module -tool sta

file mkdir ../reports
foreach ext [list "map.summary" "fit.summary" "sta.summary" "sta.rpt"] {
    if {[file exists "${proj}.${ext}"]} {
        file copy -force "${proj}.${ext}" "../reports/${proj}.${ext}"
    }
}
project_close
puts "QUARTUS CDC_BRIDGE SYNTHESIS & STA COMPLETE."
