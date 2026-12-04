set TECH ../../tech/gpdk045.tch
set OUT  ./IR_HI
file mkdir $OUT

# Rail voltages and view, as in rerun_power_556MHz.tcl
set_pg_nets -net VDD_HI  -voltage 1.25
set_pg_nets -net VDD_MED -voltage 1.1
set_pg_nets -net VDD_LO  -voltage 0.95
set_analysis_view -setup VDD_HI -hold VDD_HI -leakage VDD_HI -dynamic VDD_HI

# 1.80 ns clock
set_interactive_constraint_modes [all_constraint_modes -active]
create_clock -name clk -period 1.8 -waveform {0 0.9} [get_ports clk]
set_propagated_clock [all_clocks]

# Static power and per-instance currents
set_power_analysis_mode -reset
set_power_analysis_mode -method static -analysis_view VDD_HI -corner max -create_binary_db true -write_static_currents true -honor_negative_energy true -ignore_control_signals true
set_power_output_dir -reset
set_power_output_dir $OUT
set_default_switching_activity -reset
set_default_switching_activity -input_activity 0.2 -period 1.8
report_power -outfile $OUT/PE_HI_static.rpt
report_power -rail_analysis_format VS -outfile $OUT/PE.rpt

# Voltage sources: one per VDD_HI header switch, at the cell center on metal1
set pp [open $OUT/VDD_INT.pp w]
set n 0
foreach inst [dbGet -p top.insts.name SW_HI_*] {
    set b [lindex [dbGet $inst.box] 0]
    set x [expr {([lindex $b 0] + [lindex $b 2]) / 2.0}]
    set y [expr {([lindex $b 1] + [lindex $b 3]) / 2.0}]
    incr n
    puts $pp [format "VDD_INTvsrc%d %.3f %.3f metal1" $n $x $y]
}
close $pp 


# Rail analysis
set_rail_analysis_mode -method era_static -power_switch_eco false -generate_movies false -save_voltage_waveforms false -accuracy xd -analysis_view VDD_HI -process_techgen_em_rules false -enable_rlrp_analysis false -extraction_tech_file $TECH -vsrc_search_distance 50 -ignore_shorts false -enable_manufacturing_effects false -report_via_current_direction false
set_pg_nets -net VDD_INT -voltage 1.25 -threshold 1.1875 -force
set_power_data -reset
set_power_data -format current -scale 1 $OUT/static_VDD_INT.ptiavg
set_power_pads -reset
set_power_pads -net VDD_INT -format xy -file $OUT/VDD_INT.pp
analyze_rail -type net -results_directory $OUT VDD_INT
 