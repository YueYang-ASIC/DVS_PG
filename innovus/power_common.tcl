# Helpers for the power reports on the 1.80 ns (556 MHz) clock.
set LIBROOT /synopsys/Nangate_FreePDK45/NangateOpenCellLibrary_PDKv1_3_v2010_12
set CCS     $LIBROOT/Front_End/Liberty/CCS
set LPLIB   $LIBROOT/Low_Power/Front_End/Liberty/NLDM
set STDLEF  $LIBROOT/Back_End/lef/NangateOpenCellLibrary.lef
set LPLEF   $LIBROOT/Low_Power/Back_End/lef/LowPowerOpenCellLibrary.lef

# Restore library links missing from an archived <db>/libs.
proc relink {dir files} {
    file mkdir $dir
    foreach f $files {
        set t [file join $dir [file tail $f]]
        if {![file exists $t]} {
            if {![file exists $f]} { puts "PHASE0 WARNING: missing library file $f"; continue }
            file link -symbolic $t [file normalize $f]
        }
    }
}

# Put the clock on 1.80 ns. The clock tree stays propagated, otherwise its power is lost.
proc clock_1p8ns {} {
    set_interactive_constraint_modes [all_constraint_modes -active]
    create_clock -name clk -period 1.8 -waveform {0 0.9} [get_ports clk]
    set_propagated_clock [all_clocks]
}

# One line per report so the result can be checked at a glance.
proc summarize {files} {
    puts "\n===== PHASE 0 SUMMARY ====="
    foreach f $files {
        if {![file exists $f]} { puts [format "%-46s MISSING" $f]; continue }
        set fh [open $f r]; set txt [read $fh]; close $fh
        set p "?"; set r "?"
        regexp {Total Power:\s+([0-9.]+)} $txt -> p
        regexp {Clock Toggle Rate:\s+([0-9.]+)} $txt -> r
        puts [format "%-46s %10s mW   clock toggle %9s MHz" $f $p $r]
    }
    puts "A 1.80 ns clock shows as 1111.1 MHz, a 1.49 ns clock as 1342.3 MHz, the 10 ns testbench clock as 199.9 MHz.\n"
}
