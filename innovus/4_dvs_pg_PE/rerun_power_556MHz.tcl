# innovus -no_gui -init rerun_power_556MHz.tcl -log rerun_power
# DVS-PG PE power from the saved design: check_1p49ns (as saved) and 556MHz (1.80 ns clock).
source ../power_common.tcl
# Saved design (env PHASE0_DB overrides)
set DB [expr {[info exists ::env(PHASE0_DB)] ? $::env(PHASE0_DB) : "PE_DVS_postRoute.dat"}]
relink $DB/libs/lef  [list $STDLEF $LPLEF]
relink $DB/libs/mmmc [list $CCS/NangateOpenCellLibrary_fast_ccs.lib $CCS/NangateOpenCellLibrary_typical_ccs.lib \
                           $CCS/NangateOpenCellLibrary_slow_ccs.lib \
                           $LPLIB/LowPowerOpenCellLibrary_fast.lib $LPLIB/LowPowerOpenCellLibrary_typical.lib \
                           $LPLIB/LowPowerOpenCellLibrary_slow.lib]
restoreDesign $DB PE

# rail voltages
set_pg_nets -net VDD_HI  -voltage 1.25
set_pg_nets -net VDD_MED -voltage 1.1
set_pg_nets -net VDD_LO  -voltage 0.95

set out {}
proc run3 {tag fix_clock} {
    global out
    foreach v {VDD_HI VDD_MED VDD_LO} s {HI MED LO} {
        set_analysis_view -setup $v -hold VDD_HI -leakage $v -dynamic $v
        if {$fix_clock} { clock_1p8ns }
        set f PE_DVS.$tag.power_$s.rpt
        report_power -outfile $f
        lappend out $f
    }
}
run3 check_1p49ns 0
run3 556MHz 1
catch {reportPowerDomain -outfile PE_DVS.556MHz.power_domain.rpt}

summarize $out
exit
