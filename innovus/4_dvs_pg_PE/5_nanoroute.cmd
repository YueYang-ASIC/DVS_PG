setNanoRouteMode -quiet -routeWithTimingDriven  1
setNanoRouteMode -quiet -routeWithSiDriven      1
setNanoRouteMode -quiet -routeTopRoutingLayer    default
setNanoRouteMode -quiet -routeBottomRoutingLayer default
setNanoRouteMode -quiet -drouteEndIteration      default
setNanoRouteMode -quiet -routeWithTimingDriven   true
setNanoRouteMode -quiet -routeWithSiDriven       true
set_interactive_constraint_modes [all_constraint_modes -active]
set_false_path -from pe_hi_en
set_false_path -from pe_med_en
routeDesign -globalDetail

reset_parasitics
extractRC
rcOut -spef PE_DVS.spef

setAnalysisMode -analysisType onChipVariation -cppr both
redirect -quiet {set honorDomain [getAnalysisMode -honorClockDomains]} > /dev/null
 


set_interactive_constraint_modes [all_constraint_modes -active]
set_false_path -from pe_hi_en
set_false_path -from pe_med_en

optDesign -postRoute -setup


timeDesign -postRoute -pathReports -slackReports -numPaths 50 \
           -prefix postRoute_setup -outDir timingReports
saveDesign PE_DVS_postRoute
