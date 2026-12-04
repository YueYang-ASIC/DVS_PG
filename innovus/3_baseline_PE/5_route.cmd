
setNanoRouteMode -quiet -routeWithTimingDriven   1
setNanoRouteMode -quiet -routeWithSiDriven       1
setNanoRouteMode -quiet -routeTopRoutingLayer    7
setNanoRouteMode -quiet -routeBottomRoutingLayer 1
setNanoRouteMode -quiet -drouteEndIteration      default

sroute -connect {blockPin corePin} \
       -nets {VDD VSS}

routeDesign -globalDetail

reset_parasitics
extractRC
rcOut -spef PE_baseline.spef

setAnalysisMode -analysisType onChipVariation -cppr both

redirect -quiet \
    {set honorDomain [getAnalysisMode -honorClockDomains]} > /dev/null

timeDesign -postRoute \
    -pathReports -slackReports \
    -numPaths 50 \
    -prefix baseline_postRoute \
    -outDir timingReports

timeDesign -postRoute -hold \
    -pathReports -slackReports \
    -numPaths 50 \
    -prefix baseline_postRoute_hold \
    -outDir timingReports

saveDesign PE_baseline_postRoute
