# Shared helpers for the place-and-route runs.
# Fetch the netlist and SDC written by the matching Synthesis/<name> run.
proc fetch_netlist {synth_dir files} {
    foreach f $files {
        set src [file join $synth_dir $f]
        if {[file exists $src]} { file copy -force $src . } \
        elseif {![file exists $f]} { error "V2: $f not found here or in $synth_dir. Run the synthesis first." }
    }
}
# Scale saved pin offsets to the new die and snap them to routing tracks
# (0.19 um pitch top/bottom, 0.14 um left/right).
proc load_scaled_io {in old_w old_h} {
    set box [lindex [dbGet top.fPlan.box] 0]
    set sx [expr {([lindex $box 2]-[lindex $box 0])/$old_w}]
    set sy [expr {([lindex $box 3]-[lindex $box 1])/$old_h}]
    set fi [open $in r]; set fo [open scaled.io w]; set s $sx; set p 0.19; set c 0.095; set last -1.0
    while {[gets $fi line] >= 0} {
        if {[regexp {^\s*\((top|bottom)\s*$} $line]} { set s $sx; set p 0.19; set c 0.095; set last -1.0 }
        if {[regexp {^\s*\((left|right)\s*$} $line]} { set s $sy; set p 0.14; set c 0.07;  set last -1.0 }
        if {[regexp {offset=([0-9.]+)} $line -> v]} {
            set n [expr {round(($v*$s - $c)/$p)}]
            set o [expr {$c + $n*$p}]
            # keep the pins in order and at least one track apart
            if {$o <= $last + 1e-6} { set o [expr {$last + $p}] }
            set last $o
            regsub {offset=[0-9.]+} $line [format "offset=%.4f" $o] line
        }
        puts $fo $line
    }
    close $fi; close $fo
    if {[catch {loadIoFile scaled.io} msg]} { puts "V2 WARNING: loadIoFile failed ($msg); pins will be placed automatically" }
}
# Standard-cell area (fillers excluded), instance count and die size.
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

# Reorder cell instances (seeded) for an independent place-and-route run; the tools are
# order-sensitive. Declarations and assigns stay in place.
proc shuffle_netlist {file seed} {
    expr {srand($seed)}
    set fh [open $file r]; set txt [read $fh]; close $fh
    set out ""
    set rest $txt
    while {[regexp -indices {\mmodule\M} $rest mpos]} {
        set endpos [string first "endmodule" $rest [lindex $mpos 0]]
        append out [string range $rest 0 [expr {[lindex $mpos 0]-1}]]
        set body [string range $rest [lindex $mpos 0] [expr {$endpos-1}]]
        set rest [string range $rest [expr {$endpos+9}] end]
        set stmts [split $body ";"]
        set tail [lindex $stmts end]; set stmts [lrange $stmts 0 end-1]
        set keep {}; set inst {}
        foreach s $stmts {
            set t [string trimleft $s]
            if {[regexp {^(module|input|output|inout|wire|tri|supply0|supply1|assign|reg|parameter)\M} $t]} { lappend keep $s } else { lappend inst $s }
        }
        # Fisher-Yates shuffle of the instance statements
        for {set i [expr {[llength $inst]-1}]} {$i > 0} {incr i -1} {
            set j [expr {int(rand()*($i+1))}]
            set tmp [lindex $inst $i]; lset inst $i [lindex $inst $j]; lset inst $j $tmp
        }
        foreach s [concat $keep $inst] { append out $s ";" }
        append out $tail "endmodule"
    }
    append out $rest
    set fh [open $file w]; puts -nonewline $fh $out; close $fh
}
