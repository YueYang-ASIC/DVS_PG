set NameDesign "top"

set CLK "clk"

# Times in ns. Input delay is 3% and output delay 4% of the clock period.
set clk_period       1.8
set clock_skew       [expr {$clk_period * 0.05}]
set input_setup      [expr {$clk_period * 0.97}]
set output_delay     [expr {$clk_period * 0.04}]
set input_delay      [expr {$clk_period - $input_setup}]

# Suppress known benign messages
# VER-318: port width mismatch on parameterized instances
suppress_message VER-318

# ELAB-311: unreachable DEFAULT branch in a fully encoded FSM
suppress_message ELAB-311

# OPT-*: informational messages from compile
suppress_message OPT-1207

suppress_message OPT-776

suppress_message OPT-319

suppress_message OPT-1206
# LINT-52 is reported on psum_from_glb[15], LINT-32 on row_select[3]
suppress_message LINT-52
suppress_message LINT-32
 
# Analyze RTL
analyze -format verilog MAC.v
analyze -format verilog mux2.v
analyze -format verilog SPad.v
analyze -format verilog PE_RS.v
analyze -format verilog PE_RS_Cluster_multicast.v
analyze -format verilog control_unit.v
analyze -format verilog pe_ctrl.v
analyze -format verilog GLB_simple.v
analyze -format verilog top.v                ;# top last (depends on all others)

# Elaborate and link
elaborate $NameDesign
current_design $NameDesign
link
uniquify
report_units
set_max_area 0.0 
set_wire_load_mode enclosed                 ;# wire load model of the enclosing block

# Design rule constraints (must be set before compile)
set_max_capacitance 100 [current_design]
set_max_fanout      32   [current_design]   ;# broadcast nets to the 49 PEs exceed a fanout of 20
set_max_transition  1  [current_design]

# reset is a synchronous input (it gets the input delay below). Its net has a high
# fanout, so it is treated as ideal here and buffered in Innovus.
set_ideal_network [get_nets reset]
set_ideal_network [get_ports reset]

# Output load
set_load 0.5 [all_outputs]

# Timing constraints
create_clock $CLK -name $CLK -period $clk_period \
  -waveform [list 0.0 [expr {$clk_period / 2.0}]]

# Setup uncertainty is 5% of the clock period.
set_clock_uncertainty -setup $clock_skew [get_clocks $CLK]
set_clock_uncertainty -hold  0.05        [get_clocks $CLK]

# The source latency models the clock insertion delay that CTS adds in Innovus
# (about 0.37 ns). Without it DC assumes an ideal clock, and register-to-output
# paths fail timing after CTS.
set_clock_latency -source 0.4 [get_clocks $CLK]

# Input delay on all inputs except the clock
set_input_delay  $input_delay  -clock $CLK \
  [remove_from_collection [all_inputs] [get_ports $CLK]]

set_output_delay $output_delay -clock $CLK [all_outputs]

set compile_fix_multiple_port_nets true 

set_fix_hold [all_clocks]
 
# Compile
compile_ultra

# Second pass: design-rule fixing only (residual max_capacitance violations),
# starting from the netlist of the first pass.
compile_ultra -only_design_rule -incremental

# Outputs
write -format verilog -hierarchy -output top.vg

# The SDC is used by Innovus
write_sdc top.sdc

# Reports
report_area -hierarchy             > top_sub.area
report_cell                        > top.cell
report_hierarchy                   > top.hier
report_net                         > top.net
report_power  -hierarchy           > top_sub.pow
report_timing -nworst 10           > top.tim 
report_compile_options             > top.opt
report_timing -delay max  -nworst 10    > top.setup
report_timing -delay min  -nworst 10     > top.hold
report_constraint -all_violators -max_capacitance > top.caprpt
report_constraint -all_violators -max_fanout > top.fanoutrpt
report_net -connections  > top.conn

check_timing
check_design

redirect -tee top.rpt              {report_qor}
redirect -append -tee top.rpt      {report_power}

exit

analyze -format verilog control_unit.v
analyze -format verilog mux2.v
analyze -format verilog PE_RS_Cluster_multicast.v
analyze -format verilog GLB_simple.v
analyze -format verilog pe_ctrl.v
analyze -format verilog PE_RS.v
analyze -format verilog MAC.v
analyze -format verilog SPad.v
analyze -format verilog top.v
