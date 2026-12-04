
set_ccopt_property buffer_cells \
    {BUF_X1 BUF_X2 BUF_X4 BUF_X8 BUF_X16 BUF_X32 \
     CLKBUF_X1 CLKBUF_X2 CLKBUF_X3}
set_ccopt_property inverter_cells \
    {INV_X1 INV_X2 INV_X4 INV_X8 INV_X16 INV_X32}

# Placement may use all layers; CTS and routing are limited to metal1-metal7.
setDesignMode -topRoutingLayer    10
setDesignMode -bottomRoutingLayer 1

place_opt_design

setOptMode -fixCap true -fixTran true -fixFanoutLoad true
optDesign -preCTS
setOptMode -fixCap false -fixTran false -fixFanoutLoad false
optDesign -preCTS -incr

setRouteMode -earlyGlobalHonorMsvRouteConstraint false \
             -earlyGlobalRoutePartitionPinGuide true
setEndCapMode -reset
setEndCapMode -boundary_tap false
setNanoRouteMode -quiet -droutePostRouteSpreadWire 1
setNanoRouteMode -quiet -timingEngine {}

setUsefulSkewMode -maxSkew true -noBoundary false \
    -useCells {CLKBUF_X3 CLKBUF_X2 CLKBUF_X1 \
               BUF_X32 BUF_X16 BUF_X8 BUF_X4 BUF_X2 BUF_X1 \
               INV_X32 INV_X16 INV_X8 INV_X4 INV_X2 INV_X1} \
    -maxAllowedDelay 5

setOptMode -effort high \
           -powerEffort high \
           -leakageToDynamicRatio 1 \
           -reclaimArea true \
           -simplifyNetlist true \
           -allEndPoints false \
           -setupTargetSlack 0.1 \
           -holdTargetSlack 0 \
           -maxDensity 0.95 \
           -drcMargin 0 \
           -usefulSkew true

setOptMode -fixCap false -fixTran false -fixFanoutLoad false
optDesign -preCTS -incr

timeDesign -preCTS -prefix place_baseline -outDir timingReports 
saveDesign PE_baseline_pre_CTS
