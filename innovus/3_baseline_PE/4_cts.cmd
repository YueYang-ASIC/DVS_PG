
getMultiCpuUsage -localCpu

setDesignMode -topRoutingLayer    7
setDesignMode -bottomRoutingLayer 1

set_ccopt_property target_max_trans 0.340
set_ccopt_property target_skew      0.050

set_ccopt_property buffer_cells \
    {BUF_X1 BUF_X2 BUF_X4 BUF_X8 BUF_X16 BUF_X32 \
     CLKBUF_X1 CLKBUF_X2 CLKBUF_X3}
set_ccopt_property inverter_cells \
    {INV_X1 INV_X2 INV_X4 INV_X8 INV_X16 INV_X32}

create_ccopt_clock_tree_spec
ccopt_design

redirect -quiet \
    {set honorDomain [getAnalysisMode -honorClockDomains]} > /dev/null

timeDesign -postCTS \
    -pathReports -slackReports \
    -numPaths 50 \
    -prefix baseline_postCTS \
    -outDir timingReports

timeDesign -postCTS -hold \
    -pathReports -slackReports \
    -numPaths 50 \
    -prefix baseline_postCTS_hold \
    -outDir timingReports

saveDesign PE_baseline_post_CTS
