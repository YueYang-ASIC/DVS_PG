setRouteMode -earlyGlobalHonorMsvRouteConstraint false -earlyGlobalRoutePartitionPinGuide true
setEndCapMode -reset
setEndCapMode -boundary_tap false
setNanoRouteMode -quiet -droutePostRouteSpreadWire 1
setNanoRouteMode -quiet -timingEngine {}
setUsefulSkewMode -maxSkew false -noBoundary false -useCells {HEADER_OE_X4 HEADER_OE_X2 HEADER_OE_X1 AON_BUF_X4 AON_BUF_X2 AON_BUF_X1 CLKBUF_X3 CLKBUF_X2 CLKBUF_X1 BUF_X32 BUF_X16 BUF_X8 BUF_X4 BUF_X2 BUF_X1 AON_INV_X4 AON_INV_X2 AON_INV_X1 INV_X32 INV_X16 INV_X8 INV_X4 INV_X2 INV_X1} -maxAllowedDelay 1
setPlaceMode -reset
setPlaceMode -congEffort high -timingDriven 1 -clkGateAware 1 -powerDriven 0 -ignoreScan 1 -reorderScan 1 -ignoreSpare 0 -placeIOPins 1 -moduleAwareSpare 0 -preserveRouting 1 -rmAffectedRouting 0 -checkRoute 0 -swapEEQ 0
setRouteMode -earlyGlobalHonorMsvRouteConstraint false -earlyGlobalRoutePartitionPinGuide true
setEndCapMode -reset
setEndCapMode -boundary_tap false
setUsefulSkewMode -maxSkew false -noBoundary false -useCells {HEADER_OE_X4 HEADER_OE_X2 HEADER_OE_X1 AON_BUF_X4 AON_BUF_X2 AON_BUF_X1 CLKBUF_X3 CLKBUF_X2 CLKBUF_X1 BUF_X32 BUF_X16 BUF_X8 BUF_X4 BUF_X2 BUF_X1 AON_INV_X4 AON_INV_X2 AON_INV_X1 INV_X32 INV_X16 INV_X8 INV_X4 INV_X2 INV_X1} -maxAllowedDelay 1
setPlaceMode -fp false

setAnalysisMode -ClkSrcPath false
setPlaceMode -WLHighEffort true -modulePlan true -placeIoPins false -congEffort high
setPlaceMode -clkGateAware true -honorSoftBlockage true -timingdriven true
setPlaceMode -ignoreScan 1 -ignoreSpare 1 -hardFence true
setOptMode -allEndPoints true -fixCap true -fixTran true -fixFanoutLoad true
set_interactive_constraint_modes [all_constraint_modes -active]
set_false_path -from pe_hi_en
set_false_path -from pe_med_en

set_pg_nets -net VDD_HI -voltage 1.25   
set_pg_nets -net VDD_MED -voltage 1.1

set_pg_nets -net VDD_LO -voltage 0.95   
 
set_dont_use AOI22_X1
set_dont_use NOR2_X1
set_dont_use NAND2_X1

place_opt_design

saveDesign PE_DVS_preCTS
