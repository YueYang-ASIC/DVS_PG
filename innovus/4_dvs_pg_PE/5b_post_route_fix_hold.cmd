# Hold is analysed at all three rail corners, so a fix has to hold at every rail.
set_interactive_constraint_modes [all_constraint_modes -active]
set_false_path -from pe_hi_en
set_false_path -from pe_med_en

setOptMode -effort high -powerEffort high -leakageToDynamicRatio 1 \
           -reclaimArea true -allEndPoints true \
           -setupTargetSlack 0.001 -holdTargetSlack 0.001 \
           -maxDensity 1 -drcMargin 0 -usefulSkew false
setOptMode -fixCap false -fixTran false -fixFanoutLoad false
setDelayCalMode -engine default -siAware true

optDesign -postRoute -hold -incr
optDesign -postRoute -hold -incr

timeDesign -postRoute       -pathReports -slackReports -numPaths 50 \
           -prefix postRoute_holdfix_setup -outDir timingReports
timeDesign -postRoute -hold -pathReports -slackReports -numPaths 50 \
           -prefix postRoute_holdfix_hold  -outDir timingReports
 
saveDesign PE_DVS_postRoute
