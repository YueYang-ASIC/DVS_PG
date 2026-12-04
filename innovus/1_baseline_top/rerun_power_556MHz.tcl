# innovus -no_gui -init rerun_power_556MHz.tcl -log rerun_power
# Full-chip power on the 1.80 ns clock at five corners, default switching activity 0.2.
source ../power_common.tcl
set DB  [expr {[info exists ::env(DB)]  ? $::env(DB)  : "top_postRoute_fix_hold.dat"}]
set PFX [expr {[info exists ::env(PFX)] ? $::env(PFX) : "power"}]
relink $DB/libs/lef  [list $STDLEF]
relink $DB/libs/mmmc [list $CCS/NangateOpenCellLibrary_fast_ccs.lib $CCS/NangateOpenCellLibrary_typical_ccs.lib $CCS/NangateOpenCellLibrary_worst_low_ccs.lib $CCS/NangateOpenCellLibrary_low_temp_ccs.lib $CCS/NangateOpenCellLibrary_slow_ccs.lib top.sdc]
restoreDesign $DB top

set VIEWS {fast typical worst lowtemp slow}
set_analysis_view -setup $VIEWS -hold $VIEWS
read_activity_file -reset
set_default_switching_activity -input_activity 0.2 -seq_activity 0.2

set out {}
foreach v $VIEWS {
    set_power_analysis_mode -analysis_view $v
    report_power -outfile $PFX.$v.rpt
    lappend out $PFX.$v.rpt
    catch {report_power -hierarchy 2 -outfile $PFX.$v.hier.rpt}
}
summarize $out
exit
