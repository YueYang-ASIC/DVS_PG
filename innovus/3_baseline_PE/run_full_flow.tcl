# innovus -no_gui -init run_full_flow.tcl -log flow
# Baseline PE: steps 1-7, with the same input hold condition as 4_dvs_pg_PE.
source ../flow_common.tcl
# env SYNTH_DIR overrides the synthesis folder (run_seeds.sh)
set SYNTH_DIR [expr {[info exists ::env(SYNTH_DIR)] ? $::env(SYNTH_DIR) : "../../Synthesis/3_baseline_PE"}]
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
foreach step {1_init_design 2_fp 3_place 4_cts 5_route 6_post_route_fix_hold 7_drc} {
    source $step.cmd
}
final_checks PE_baseline
redirect io_hold_check.rpt {report_timing -early -from [get_ports {filt_in[10]}]}
exit
