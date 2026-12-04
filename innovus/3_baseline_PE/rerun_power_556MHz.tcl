# innovus -no_gui -init rerun_power_556MHz.tcl -log rerun_power
# Baseline PE power from the saved design: check_1p49ns (as saved), 556MHz (1.80 ns clock),
# and 556MHz LO_125C (0.95 V at the slow corner the DVS-PG PE uses).
source ../power_common.tcl
# Saved design (env PHASE0_DB overrides)
set DB [expr {[info exists ::env(PHASE0_DB)] ? $::env(PHASE0_DB) : "PE_baseline_final.dat"}]
relink $DB/libs/lef  [list $STDLEF]
relink $DB/libs/mmmc [list $CCS/NangateOpenCellLibrary_fast_ccs.lib $CCS/NangateOpenCellLibrary_typical_ccs.lib \
                           $CCS/NangateOpenCellLibrary_worst_low_ccs.lib PE.sdc]
restoreDesign $DB PE

set out {}
proc run3 {tag fix_clock} {
    global out
    foreach v {VDD_HI VDD_MED VDD_LO} s {HI MED LO} {
        set_analysis_view -setup $v -hold VDD_HI -leakage $v -dynamic $v
        if {$fix_clock} { clock_1p8ns }
        set f PE_baseline.$tag.power_$s.rpt
        report_power -outfile $f
        lappend out $f
    }
}
run3 check_1p49ns 0
run3 556MHz 1

# 0.95 V at the slow corner
create_library_set  -name VDD_LO_125C -timing [list $CCS/NangateOpenCellLibrary_slow_ccs.lib]
create_delay_corner -name VDD_LO_125C -library_set VDD_LO_125C -rc_corner [lindex [all_rc_corners] 0]
create_analysis_view -name VDD_LO_125C -constraint_mode [lindex [all_constraint_modes -active] 0] -delay_corner VDD_LO_125C
set_analysis_view -setup VDD_LO_125C -hold VDD_HI -leakage VDD_LO_125C -dynamic VDD_LO_125C
clock_1p8ns
report_power -outfile PE_baseline.556MHz.power_LO_125C.rpt
lappend out PE_baseline.556MHz.power_LO_125C.rpt

summarize $out
exit
