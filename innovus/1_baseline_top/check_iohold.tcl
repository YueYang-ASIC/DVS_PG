# innovus -no_gui -init check_iohold.tcl -log check_iohold
# Hold check of the final chip with the inputs held IO_HOLD ns (default 0.40) after the clock
# edge, as for the PE macros, and the cell area of each block. The design is not modified.
source ../power_common.tcl
set DB   [expr {[info exists ::env(DB)] ? $::env(DB) : "top_postRoute_fix_hold.dat"}]
set HOLD [expr {[info exists ::env(IO_HOLD)] ? $::env(IO_HOLD) : 0.40}]
relink $DB/libs/lef  [list $STDLEF]
relink $DB/libs/mmmc [list $CCS/NangateOpenCellLibrary_fast_ccs.lib $CCS/NangateOpenCellLibrary_typical_ccs.lib $CCS/NangateOpenCellLibrary_worst_low_ccs.lib $CCS/NangateOpenCellLibrary_low_temp_ccs.lib $CCS/NangateOpenCellLibrary_slow_ccs.lib top.sdc]
restoreDesign $DB top
set_analysis_view -setup {worst} -hold {fast}

set_interactive_constraint_modes [all_constraint_modes -active]
set_input_delay -clock clk -min $HOLD [remove_from_collection [all_inputs] [get_ports clk]]
set_interactive_constraint_modes {}

timeDesign -postRoute -hold -prefix top_iohold -outDir timingReports
reportGateCount -level 2 -limit 100 -outfile top_final.gateCount
exit
