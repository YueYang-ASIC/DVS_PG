# DVS-PG PE power network: header switches, DVS rails, VDD_INT/VSS mesh.

# Dimensions in um; must match 2_1_prefp.cmd.
set pe_w        90 ;# core width
set pe_h        84;# core height
set IO_MARGIN    1.4
set PGateOffset 16.0
set W_DVS        2.0   ;# DVS rail stripe width
set SITE_H       1.4   ;# row height
set SKIP_ROWS    8
set CTRL_ROWS    4
set CTRL_H      [expr {$CTRL_ROWS * $SITE_H}]  ;# 5.6, PE_CTRL_DOMAIN height

# Header switch column x-positions; the right column of each rail is at X0 + HALF
set HI_X0  [expr {$pe_w/4.0 - 4}]               ;# VDD_HI column
set MED_X0 [expr {$pe_w/4.0 - 4 + $PGateOffset}] ;# VDD_MED column
set LO_X0  [expr {$pe_w/4.0 - 4 - $PGateOffset}] ;# VDD_LO column
set HALF   [expr {$pe_w / 2.0 +4}]                     ;# 49
 
# Coordinates
set core_x0  $IO_MARGIN                            ;# 1.4
set core_x1  [expr {$IO_MARGIN + $pe_w}]           ;# 91.4

set PE_Y0    $IO_MARGIN                            ;# 1.4
set PE_Y1    [expr {$IO_MARGIN + $pe_h}]           ;# 85.4

# PE_CTRL_DOMAIN (above PE_DOMAIN, always-on VDD_HI)
set CTRL_Y0  $PE_Y1                                ;# 85.4
set CTRL_Y1  [expr {$PE_Y1 + $CTRL_H}]             ;# 91.0

# Top of the VDD_INT metal2 stripes
set INT_Y1  [expr {$PE_Y1   }]               ;# 85.4

# VSS metal2 stripe y-range, one row inset at each end to avoid the header rows
set PE_VSS_Y1  [expr {$PE_Y1 -1.4 }]               ;# 84.0
set PE_VSS_Y0  [expr {$PE_Y0 +1.4}]               ;# 2.8

# 1. Standard cells take VDD from the switched VDD_INT; PE_CTRL_DOMAIN and the
#    isolation cells stay on VDD_HI.
globalNetConnect VDD_INT -type pgpin -pin VDD  -inst * -override
globalNetConnect VSS     -type pgpin -pin VSS  -inst * -override 
globalNetConnect VDD_HI  -type pgpin -pin VDD  -powerDomain PE_CTRL_DOMAIN -override 
globalNetConnect VDD_HI  -type pgpin -pin VDD  -inst {isoI_PE_ISO_*} -override 
applyGlobalNets

# 2. Follow-pin rails: VSS, VDD_INT in PE_DOMAIN, VDD_HI in PE_CTRL_DOMAIN
setSrouteMode -viaConnectToShape { padring ring stripe blockring blockpin noshape blockwire corewire followpin iowire noshape }
sroute -connect { blockPin padPin padRing corePin floatingStripe } -layerChangeRange { metal1(1) metal1(1) } -blockPinTarget { nearestTarget } -padPinPortConnect { allPort oneGeom } -padPinTarget { nearestTarget } -corePinTarget { firstAfterRowEnd } -floatingStripeTarget { blockring padring ring stripe ringpin blockpin followpin } -allowJogging 1 -crossoverViaLayerRange { metal1(1) metal10(10) } -nets { VSS } -allowLayerChange 1 -blockPin useLef -targetViaLayerRange { metal1(1) metal10(10) }
selectObject Group PE_DOMAIN
setSrouteMode -viaConnectToShape { padring ring stripe blockring blockpin noshape blockwire corewire followpin iowire noshape }
sroute -connect { blockPin padPin padRing corePin floatingStripe } -layerChangeRange { metal1(1) metal10(10) } -blockPinTarget { nearestTarget } -padPinPortConnect { allPort oneGeom } -padPinTarget { nearestTarget } -corePinTarget { firstAfterRowEnd } -floatingStripeTarget { blockring padring ring stripe ringpin blockpin followpin } -allowJogging 1 -powerDomains { PE_DOMAIN } -crossoverViaLayerRange { metal1(1) metal10(10) } -nets { VDD_INT } -allowLayerChange 1 -blockPin useLef -targetViaLayerRange { metal1(1) metal10(10) }

 
setSrouteMode -viaConnectToShape { padring ring stripe blockring blockpin noshape blockwire corewire followpin iowire noshape }
sroute -connect { blockPin padPin padRing corePin floatingStripe } -layerChangeRange { metal1(1) metal10(10) } -blockPinTarget { nearestTarget } -padPinPortConnect { allPort oneGeom } -padPinTarget { nearestTarget } -corePinTarget { firstAfterRowEnd } -floatingStripeTarget { blockring padring ring stripe ringpin blockpin followpin } -allowJogging 1 -powerDomains { PE_CTRL_DOMAIN } -crossoverViaLayerRange { metal1(1) metal10(10) } -nets { VDD_HI } -allowLayerChange 1 -blockPin useLef -targetViaLayerRange { metal1(1) metal10(10) }


# 3-5. Two header switch columns per rail (VVDD to the rail, VDD to VDD_INT);
#      the right column is offset by HALF.
# 3. VDD_HI power switch (PS_HI)
addPowerSwitch -column -instancePrefix SW_HI_0 \
    -powerDomain PE_DOMAIN \
    -globalSwitchCellName HEADER_X4 \
    -1801PowerSwitchRuleName PS_HI \
    -bottomOffset 0 \
    -leftOffset $HI_X0 \
    -horizontalPitch $pe_w \
    -skipRows $SKIP_ROWS\
    -noDoubleHeightCheck

addPowerSwitch -column -instancePrefix SW_HI_1 \
    -powerDomain PE_DOMAIN \
    -globalSwitchCellName HEADER_X4 \
    -1801PowerSwitchRuleName PS_HI \
    -bottomOffset 0 \
    -leftOffset [expr {$HI_X0 + $HALF}] \
    -horizontalPitch $pe_w \
    -skipRows $SKIP_ROWS\
    -noDoubleHeightCheck \
    -incremental true
 
 
globalNetConnect VDD_HI  -type pgpin -pin VVDD  -inst {SW_HI_0* SW_HI_1*} -override
globalNetConnect VDD_INT -type pgpin -pin VDD -inst {SW_HI_0* SW_HI_1*} -override
globalNetConnect VSS     -type pgpin -pin VSS  -inst {SW_HI_0* SW_HI_1*} -override
applyGlobalNets

# 4. VDD_MED power switch (PS_MED)
addPowerSwitch -column -instancePrefix SW_MED_0 \
    -powerDomain PE_DOMAIN \
    -globalSwitchCellName HEADER_X4 \
    -1801PowerSwitchRuleName PS_MED \
    -bottomOffset 0 \
    -leftOffset $MED_X0 \
    -horizontalPitch $pe_w \
    -skipRows $SKIP_ROWS\
    -noDoubleHeightCheck \
    -incremental true

addPowerSwitch -column -instancePrefix SW_MED_1 \
    -powerDomain PE_DOMAIN \
    -globalSwitchCellName HEADER_X4 \
    -1801PowerSwitchRuleName PS_MED \
    -bottomOffset 0 \
    -leftOffset [expr {$MED_X0 + $HALF}] \
    -horizontalPitch $pe_w \
    -skipRows $SKIP_ROWS\
    -noDoubleHeightCheck \
    -incremental true

globalNetConnect VDD_MED -type pgpin -pin VVDD  -inst {SW_MED_0* SW_MED_1*} -override
globalNetConnect VDD_INT -type pgpin -pin VDD -inst {SW_MED_0* SW_MED_1*} -override
globalNetConnect VSS     -type pgpin -pin VSS  -inst {SW_MED_0* SW_MED_1*} -override
applyGlobalNets

# 5. VDD_LO power switch (PS_LO)
addPowerSwitch -column -instancePrefix SW_LO_0 \
    -powerDomain PE_DOMAIN \
    -globalSwitchCellName HEADER_X4 \
    -1801PowerSwitchRuleName PS_LO \
    -bottomOffset 0 \
    -leftOffset $LO_X0 \
    -horizontalPitch $pe_w \
    -skipRows $SKIP_ROWS\
    -noDoubleHeightCheck \
    -incremental true

addPowerSwitch -column -instancePrefix SW_LO_1 \
    -powerDomain PE_DOMAIN \
    -globalSwitchCellName HEADER_X4 \
    -1801PowerSwitchRuleName PS_LO \
    -bottomOffset 0 \
    -leftOffset [expr {$LO_X0 + $HALF}] \
    -horizontalPitch $pe_w \
    -skipRows $SKIP_ROWS\
    -noDoubleHeightCheck \
    -incremental true
 

globalNetConnect VDD_LO  -type pgpin -pin VVDD  -inst {SW_LO_0* SW_LO_1*} -override
globalNetConnect VDD_INT -type pgpin -pin VDD -inst {SW_LO_0* SW_LO_1*} -override
globalNetConnect VSS     -type pgpin -pin VSS  -inst {SW_LO_0* SW_LO_1*} -override
applyGlobalNets

# 6. DVS supply stripes on metal10 (VDD_HI / VDD_MED / VDD_LO), two per rail,
#    at X0 and X0+HALF above the header columns. Stacked vias (metal1-metal10)
#    connect each stripe down to the header switch pins.
setAddStripeMode \
    -ignore_block_check false \
    -break_at none \
    -route_over_rows_only false \
    -rows_without_stripes_only false \
    -extend_to_closest_target none \
    -stop_at_last_wire_for_area false \
    -partial_set_thru_domain false \
    -ignore_nondefault_domains true \
    -trim_antenna_back_to_shape none \
    -spacing_type edge_to_edge \
    -spacing_from_block 0 \
    -stripe_min_length stripe_width \
    -stacked_via_top_layer metal10 \
    -stacked_via_bottom_layer metal1 \
    -via_using_exact_crossover_size false \
    -split_vias false \
    -orthogonal_only true \
    -allow_jog {padcore_ring block_ring} \
    -skip_via_on_pin {} \
    -skip_via_on_wire_shape {noshape}

# VDD_HI @ HI_X0 and HI_X0+HALF
addStripe -nets VDD_HI -layer metal10 -direction vertical \
    -width $W_DVS -set_to_set_distance $HALF \
    -start_offset $HI_X0 \
    -extend_to design_boundary -create_pins 1 -start_from left \
    -switch_layer_over_obs false -max_same_layer_jog_length 0.8 \
    -padcore_ring_top_layer_limit metal10 \
    -padcore_ring_bottom_layer_limit metal1 \
    -block_ring_top_layer_limit metal10 \
    -block_ring_bottom_layer_limit metal1 \
    -use_wire_group 0 -snap_wire_center_to_grid None

# VDD_MED @ MED_X0 and MED_X0+HALF
addStripe -nets VDD_MED -layer metal10 -direction vertical \
    -width $W_DVS -set_to_set_distance $HALF \
    -start_offset $MED_X0 \
    -extend_to design_boundary -create_pins 1 -start_from left \
    -switch_layer_over_obs false -max_same_layer_jog_length 0.8 \
    -padcore_ring_top_layer_limit metal10 \
    -padcore_ring_bottom_layer_limit metal1 \
    -block_ring_top_layer_limit metal10 \
    -block_ring_bottom_layer_limit metal1 \
    -use_wire_group 0 -snap_wire_center_to_grid None

# VDD_LO @ LO_X0 and LO_X0+HALF
addStripe -nets VDD_LO -layer metal10 -direction vertical \
    -width $W_DVS -set_to_set_distance $HALF \
    -start_offset $LO_X0 \
    -extend_to design_boundary -create_pins 1 -start_from left \
    -switch_layer_over_obs false -max_same_layer_jog_length 0.8 \
    -padcore_ring_top_layer_limit metal10 \
    -padcore_ring_bottom_layer_limit metal1 \
    -block_ring_top_layer_limit metal10 \
    -block_ring_bottom_layer_limit metal1 \
    -use_wire_group 0 -snap_wire_center_to_grid None

# 7. VDD_INT/VSS stripe pairs on metal10, in the gaps between the DVS stripes
set PAIR_S  1.25
set W_INT   1.5
set GAP_A  [expr {($LO_X0  + $HI_X0)  / 2.0 + 2}]        ;# between LO and HI
set GAP_B  [expr {($HI_X0  + $MED_X0) / 2.0 + 2}]        ;# between HI and MED
set GAP_C  [expr {($MED_X0 + $LO_X0 + $HALF) / 2.0 + 2}] ;# between MED and the right LO column

setAddStripeMode \
    -stacked_via_top_layer metal10 \
    -stacked_via_bottom_layer metal1 \
    -ignore_nondefault_domains true \
    -orthogonal_only true \
    -allow_jog {padcore_ring block_ring} \
    -skip_via_on_wire_shape {noshape}

foreach gap [list $GAP_A $GAP_B $GAP_C] {
    addStripe -nets VDD_INT -layer metal10 -direction vertical \
        -width $W_INT \
        -set_to_set_distance $HALF \
        -start_offset [expr {$gap - $PAIR_S}] \
        -extend_to design_boundary -create_pins 1 -start_from left \
        -switch_layer_over_obs false -max_same_layer_jog_length 0.8 \
        -padcore_ring_top_layer_limit metal10 \
        -padcore_ring_bottom_layer_limit metal1 \
        -block_ring_top_layer_limit metal10 \
        -block_ring_bottom_layer_limit metal1 \
        -use_wire_group 0 -snap_wire_center_to_grid None
}

setAddStripeMode \
    -stacked_via_top_layer metal10 \
    -stacked_via_bottom_layer metal1 \
    -skip_via_on_pin {standardcell} \
    -skip_via_on_wire_shape {noshape}

foreach gap [list $GAP_A $GAP_B $GAP_C] {
    addStripe -nets VSS -layer metal10 -direction vertical \
        -width $W_INT \
        -set_to_set_distance $HALF \
        -start_offset [expr {$gap + $PAIR_S}] \
        -extend_to design_boundary -create_pins 1 -start_from left \
        -switch_layer_over_obs false -max_same_layer_jog_length 0.8 \
        -padcore_ring_top_layer_limit metal10 \
        -padcore_ring_bottom_layer_limit metal1 \
        -block_ring_top_layer_limit metal10 \
        -block_ring_bottom_layer_limit metal1 \
        -use_wire_group 0 -snap_wire_center_to_grid None
}

# 8. Local metal2 stripes in PE_DOMAIN: VDD_INT, interleaved with VSS
foreach x_off {6.75 22.75 38.9 55.75 71.75} {
    addStripe -nets VDD_INT -layer metal2 -direction vertical \
        -width 0.17 \
        -number_of_sets 1 \
        -start_offset $x_off \
        -area [list $core_x0 $PE_Y0 $core_x1 $INT_Y1] \
        -create_pins 1 \
        -use_wire_group 0 \
        -snap_wire_center_to_grid None
}

foreach x_off {9 25 41.3 58 74 } {
    addStripe -nets VSS -layer metal2 -direction vertical \
        -width 0.17 \
        -number_of_sets 1 \
        -start_offset $x_off \
        -area [list $core_x0 $PE_VSS_Y0 $core_x1 $PE_VSS_Y1] \
        -create_pins 1 \
        -use_wire_group 0 \
        -snap_wire_center_to_grid None
}

 
 
 

# 9. Power-network checks, rail voltages, save
verifyConnectivity -type special -report pdn.rpt
verify_drc -limit 100000
fixVia -minCut 
fixVia -short 

set_pg_nets -net VDD_HI -voltage 1.25   
set_pg_nets -net VDD_MED -voltage 1.1
set_pg_nets -net VDD_LO -voltage 0.95   
 

# VDD_INT should show non-zero sources and sinks
report_net -net VDD_INT -output VDD_INT_fp_check.rpt


saveFPlan PE_DVS.fp
saveDesign PE_DVS_prePlacement
