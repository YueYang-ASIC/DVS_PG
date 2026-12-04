# innovus -no_gui -init run_full_flow.tcl -log flow
# DVS-PG PE: steps 1-5b with the input hold condition, then DRC. Power is reported from PE_DVS_postRoute.
source ../flow_common.tcl
# env SYNTH_DIR overrides the synthesis folder (run_seeds.sh)
set SYNTH_DIR [expr {[info exists ::env(SYNTH_DIR)] ? $::env(SYNTH_DIR) : "../../Synthesis/4_dvs_pg_PE"}]
fetch_netlist $SYNTH_DIR {PE.vg PE.sdc}
# DC names the top module "top"; the flow scripts expect "PE".
exec sed -i {s/^module top /module PE /} PE.vg
# Input hold condition: inputs stay stable IO_HOLD ns (default 0.40, env IO_HOLD) after the
# nominal clock edge, to cover clock skew at the input registers. Hold analysis only.
proc io_hold {sdc hold} {
    set fi [open $sdc r]; set out {}; set n 0
    while {[gets $fi line] >= 0} {
        if {[regexp {^set_input_delay -clock clk\s+([0-9.]+)\s+(\[get_ports .*\])\s*$} $line -> v port]
            && ![regexp {VDD|VSS|pe_hi_en|pe_med_en} $port]} {
            lappend out "set_input_delay -clock clk -max $v $port"
            lappend out "set_input_delay -clock clk -min $hold $port"
            incr n
        } else { lappend out $line }
    }
    close $fi
    set fo [open $sdc w]; puts $fo [join $out "\n"]; close $fo
}
io_hold PE.sdc [expr {[info exists ::env(IO_HOLD)] ? $::env(IO_HOLD) : 0.40}]
# env SEED reorders the netlist instances for an independent run
if {[info exists ::env(SEED)]} { shuffle_netlist PE.vg $::env(SEED) }
foreach step {1_init_design 2_1_prefp 2_2_fp_reorg 3_placement 4_cts 5_nanoroute 5b_post_route_fix_hold} {
    source $step.cmd
}
timeDesign -postRoute       -prefix PE_DVS_final      -outDir timingReports
timeDesign -postRoute -hold -prefix PE_DVS_final_hold -outDir timingReports
area_summary PE_DVS
# Earliest input path, to confirm the IO_HOLD condition is applied
redirect io_hold_check.rpt {report_timing -early -from [get_ports {filt_in[10]}]}
source 6_drc.cmd
exit
