 

set NameDesign "top"
set CLK        "clk"

# Times in ns. Input delay is 3% and output delay 4% of the clock period.
set clk_period   1.49
set clock_skew   [expr {$clk_period * 0.05}]
set input_setup  [expr {$clk_period * 0.97}]
set output_delay [expr {$clk_period * 0.04}]
set input_delay  [expr {$clk_period - $input_setup}]

# Suppress known benign messages
suppress_message VER-318   ;# port width mismatch on parameterized instances
suppress_message ELAB-311  ;# unreachable DEFAULT in a fully encoded FSM
suppress_message OPT-1207
suppress_message OPT-776
suppress_message OPT-319
suppress_message OPT-1206
suppress_message LINT-52   ;# lint warning, benign
suppress_message LINT-32   ;# lint warning, benign
suppress_message PWR-428   ;# unannotated supply on power ports; benign for a hard macro

# Analyze RTL (bottom-up dependency order)
analyze -format verilog MAC.v
analyze -format verilog mux2.v
analyze -format verilog SPad.v
analyze -format verilog pe_ctrl.v
analyze -format verilog top.v

# Elaborate, load power intent, link
elaborate $NameDesign
current_design $NameDesign
load_upf ./PE_RS.upf 
link
uniquify
report_units
 
set_max_area 0.0
set_wire_load_mode enclosed

# Design rule constraints
set_max_capacitance 100 [current_design]
set_max_fanout       20  [current_design]
set_max_transition    1  [current_design]

# Keep the inout power ports (DONT_TOUCH in top.v) as power pins in PE.vg.
set_port_is_pad VDD_INT
set_port_is_pad VDD_HI
set_port_is_pad VDD_ME
set_port_is_pad VDD_LO
set_port_is_pad VSS

# Reset and the supply-select inputs are ideal networks: DC does not buffer them,
# Innovus does. The SLEEP and isolation-enable outputs feed the
# power switches and isolation cells that Innovus inserts, so DC must not change them.
set_ideal_network -no_propagate [get_nets rst_n]
set_ideal_network -no_propagate [get_ports rst_n]

set_ideal_network -no_propagate [get_ports pe_hi_en]
set_ideal_network -no_propagate [get_ports pe_med_en]

set_dont_touch_network [get_ports sleep_hi]
set_dont_touch_network [get_ports sleep_med]
set_dont_touch_network [get_ports sleep_lo]
set_dont_touch_network [get_ports iso_en]

set_load 0.5 [all_outputs]

# Rail voltages (V)
set_voltage 1.25 -object_list VDD_HI
set_voltage 1.10 -object_list VDD_MED
set_voltage 0.95 -object_list VDD_LO
# VDD_INT is switched between VDD_LO (0.95 V) and VDD_HI (1.25 V).
set_voltage 1.25 -min 0.95 -object_list VDD_INT
set_voltage 0.0  -object_list VSS

# Clock. Setup uncertainty is 5% of the period. The source latency models the
# clock insertion delay that CTS adds in Innovus (about 0.37 ns).
create_clock $CLK -name $CLK -period $clk_period \
  -waveform [list 0.0 [expr {$clk_period / 2.0}]]

set_clock_uncertainty -setup $clock_skew [get_clocks $CLK]
set_clock_uncertainty -hold  0.05        [get_clocks $CLK]
set_clock_latency     -source 0.4        [get_clocks $CLK]

set_input_delay  $input_delay  -clock $CLK \
  [remove_from_collection [all_inputs] [get_ports $CLK]]
set_output_delay $output_delay -clock $CLK [all_outputs]

set compile_fix_multiple_port_nets true
set_fix_hold [all_clocks]

# Compile
compile_ultra -no_autoungroup

# Second pass: design-rule fixing only, for residual cap/fanout violations.
compile_ultra -only_design_rule -incremental

# Outputs
write -format verilog -hierarchy -output PE.vg
write_sdc PE.sdc

# Reports
report_area      -hierarchy          > PE.area
report_cell                         > PE.cell
report_hierarchy                    > PE.hier
report_power     -hierarchy         > PE.pow
report_timing    -nworst 10         > PE.tim
report_timing -delay max -nworst 10 > PE.setup
report_timing -delay min -nworst 10 > PE.hold
report_constraint -all_violators -max_capacitance > PE.caprpt
report_constraint -all_violators -max_fanout      > PE.fanoutrpt

check_timing
check_design
redirect -tee PE.rpt { report_qor }
redirect -append -tee PE.rpt { report_power }

exit
analyze -format verilog mux2.v
analyze -format verilog pe_ctrl.v
analyze -format verilog MAC.v
analyze -format verilog SPad.v
analyze -format verilog top.v
