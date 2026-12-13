# SPDX-License-Identifier: Apache-2.0
# Netlist to routed layout with OpenROAD, using ORFS sky130hd platform files.
set p   $::env(PLATFORM_DIR)
set out $::env(OUT)
set lib $p/lib/sky130_fd_sc_hd__tt_025C_1v80.lib
set util $::env(UTIL)

read_lef $p/lef/sky130_fd_sc_hd.tlef
read_lef $p/lef/sky130_fd_sc_hd_merged.lef
read_liberty $lib
read_verilog $out/synth.v
link_design $::env(DESIGN)
read_sdc constraint.sdc

# Floorplan, pins, tap cells, power grid
initialize_floorplan -utilization $util -aspect_ratio 1.0 -core_space 2 -site unithd
source $p/make_tracks.tcl
source $p/setRC.tcl
source $p/global_connect.tcl
global_connect
place_pins -hor_layers met3 -ver_layers met2
set ::env(TAP_CELL_NAME) sky130_fd_sc_hd__tapvpwrvgnd_1
source $p/tapcell.tcl
global_connect
source $p/pdn.tcl
pdngen

# Placement
global_placement -density [expr {min(0.95, $util / 100.0 + 0.10)}]
estimate_parasitics -placement
repair_design
detailed_placement

# Clock tree, then setup and hold repair
clock_tree_synthesis -root_buf sky130_fd_sc_hd__clkbuf_16 \
  -buf_list {sky130_fd_sc_hd__clkbuf_2 sky130_fd_sc_hd__clkbuf_4 sky130_fd_sc_hd__clkbuf_8}
set_propagated_clock [all_clocks]
detailed_placement
estimate_parasitics -placement
repair_timing -setup
repair_timing -hold
detailed_placement
check_placement
filler_placement {sky130_fd_sc_hd__fill_1 sky130_fd_sc_hd__fill_2 sky130_fd_sc_hd__fill_4 sky130_fd_sc_hd__fill_8}
global_connect

# Routing
set ::env(MIN_ROUTING_LAYER) met1
set ::env(MAX_ROUTING_LAYER) met5
set ::env(MIN_CLK_ROUTING_LAYER) met3
source $p/fastroute.tcl
global_route
detailed_route -output_drc $out/route_drc.rpt

write_db  $out/final.odb
write_def $out/final.def

# Parasitic extraction, then final reports
define_process_corner -ext_model_index 0 X
extract_parasitics -ext_model_file $p/rcx_patterns.rules
write_spef $out/final.spef
read_spef  $out/final.spef

puts "==== FINAL REPORTS ===="
report_design_area
report_wns
report_tns
report_worst_slack -max
report_worst_slack -min
report_power
puts "==== WORST SETUP PATH ===="
report_checks -path_delay max -format full_clock_expanded
puts "==== WORST HOLD PATH ===="
report_checks -path_delay min -format full_clock_expanded
exit
