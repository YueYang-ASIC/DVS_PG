
setDesignMode -topRoutingLayer    7
setDesignMode -bottomRoutingLayer 1

setRouteMode -earlyGlobalHonorMsvRouteConstraint false \
             -earlyGlobalRoutePartitionPinGuide true
setEndCapMode -reset
setEndCapMode -boundary_tap false

setUsefulSkewMode -maxSkew false -noBoundary false \
    -useCells {CLKBUF_X3 CLKBUF_X2 CLKBUF_X1 \
               BUF_X32 BUF_X16 BUF_X8 BUF_X4 BUF_X2 BUF_X1 \
               INV_X32 INV_X16 INV_X8 INV_X4 INV_X2 INV_X1} \
    -maxAllowedDelay 5

setOptMode -effort high \
           -powerEffort high \
           -leakageToDynamicRatio 1 \
           -reclaimArea true \
           -simplifyNetlist true \
           -allEndPoints true \
           -setupTargetSlack 0.01 \
           -holdTargetSlack 0.01 \
           -maxDensity 1 \
           -drcMargin 0 \
           -usefulSkew true

setOptMode -fixCap false -fixTran false -fixFanoutLoad false
setDelayCalMode -engine default -siAware true

optDesign -postRoute -hold -incr
optDesign -postRoute -hold -incr

timeDesign -postRoute \
    -prefix baseline_postRoute_hold_fix \
    -outDir timingReports
timeDesign -postRoute -hold \
    -prefix baseline_postRoute_hold_fix_hold \
    -outDir timingReports
 

saveDesign PE_baseline_postRoute_final
