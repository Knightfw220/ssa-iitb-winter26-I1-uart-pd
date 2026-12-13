# SPDX-License-Identifier: Apache-2.0
# One clock on port clk; input and output delays are 20% of the period.
# Time unit for sky130hd is ns. CLK_PERIOD comes from run.sh.
set clk_period $::env(CLK_PERIOD)
set io_delay [expr {0.2 * $clk_period}]
create_clock -name clk -period $clk_period [get_ports clk]
set_input_delay  $io_delay -clock clk [all_inputs -no_clocks]
set_output_delay $io_delay -clock clk [all_outputs]
