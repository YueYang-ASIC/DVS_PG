 
floorPlan -s 79.8 84.0 1.4 1.4 1.4 1.4
 

# Follow-pin rails, then VDD/VSS stripes on metal6
setSrouteMode -viaConnectToShape { noshape }
sroute -connect { corePin } \
    -layerChangeRange { metal1(1) metal10(10) } \
    -nets { VDD VSS } \
    -allowJogging 1 \
    -allowLayerChange 1

setAddStripeMode \
    -stacked_via_top_layer    metal10 \
    -stacked_via_bottom_layer metal1 \
    -spacing_type edge_to_edge \
    -orthogonal_only true

addStripe \
    -nets { VDD VSS } \
    -layer metal6 \
    -direction vertical \
    -width 1.0 \
    -spacing 1.0 \
    -set_to_set_distance 20 \
    -extend_to design_boundary \
    -create_pins 1 \
    -start_from left \
    -start_offset 20

verifyConnectivity -type special -error 1000 -warning 50
saveFPlan  PE_baseline.fp
saveDesign PE_baseline_pre_placement
