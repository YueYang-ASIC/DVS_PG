# innovus -no_gui -init fix_hold.tcl -log fix_hold
# Post-route hold fix of top_postRoute_fix_setup.dat (setup on worst, hold on fast), without
# degrading setup. Writes top_postRoute_fix_hold.dat, the final chip.
proc area_summary {name} {
    set a 0.0; set n 0
    foreach i [dbGet top.insts] { if {[string match "FILL*" [dbGet $i.name]]} continue; set a [expr {$a+[dbGet $i.area]}]; incr n }
    set d [lindex [dbGet top.fPlan.box] 0]
    set fh [open $name.area.rpt w]
    puts $fh "Design            : $name"
    puts $fh "Instances         : $n"
    puts $fh "Std-cell area um2 : $a"
    puts $fh "Die box um        : $d"
    puts $fh "Die area um2      : [expr {([lindex $d 2]-[lindex $d 0])*([lindex $d 3]-[lindex $d 1])}]"
    close $fh
}
proc final_checks {name} {
    timeDesign -postRoute       -prefix ${name}_final      -outDir timingReports
    timeDesign -postRoute -hold -prefix ${name}_final_hold -outDir timingReports
    verify_drc -report $name.drc.rpt -limit 1000
    verifyConnectivity -type all -error 1000 -warning 50 -report $name.conn.rpt
    area_summary $name
}
source ../power_common.tcl
set DB top_postRoute_fix_setup.dat
relink $DB/libs/lef  [list $STDLEF]
relink $DB/libs/mmmc [list $CCS/NangateOpenCellLibrary_fast_ccs.lib $CCS/NangateOpenCellLibrary_typical_ccs.lib $CCS/NangateOpenCellLibrary_worst_low_ccs.lib $CCS/NangateOpenCellLibrary_low_temp_ccs.lib $CCS/NangateOpenCellLibrary_slow_ccs.lib top.sdc]
restoreDesign $DB top
set_analysis_view -setup {worst} -hold {fast}

timeDesign -postRoute -hold -prefix top_holdfix_before -outDir timingReports

setOptMode -effort high -holdTargetSlack 0.001 -setupTargetSlack 0.0 -fixHoldAllowSetupTnsDegrade false -holdFixingCells {BUF_X1 BUF_X2 CLKBUF_X1 CLKBUF_X2 CLKBUF_X3} -maxDensity 0.95
optDesign -postRoute -hold
optDesign -postRoute -hold

saveDesign top_postRoute_fix_hold
final_checks top_holdfix
exit
