# Clock-tree cells: large drive strengths keep the tree shallow; AON cells for
# the always-on domain.
set_ccopt_property buffer_cells   { BUF_X16 BUF_X32 CLKBUF_X3 AON_BUF_X1 AON_BUF_X2 AON_BUF_X4}
set_ccopt_property inverter_cells { INV_X2 INV_X4 INV_X8 INV_X16 INV_X32  AON_INV_X2 AON_INV_X4 }
set_ccopt_property target_skew 0.2
set_ccopt_property max_fanout 10  
 
create_ccopt_clock_tree_spec
set_interactive_constraint_modes [all_constraint_modes -active]
set_false_path -from pe_hi_en
set_false_path -from pe_med_en
ccopt_design 
 
# Post-CTS optimization
setUsefulSkewMode -maxSkew false -noBoundary false \
    -useCells {CLKBUF_X3 CLKBUF_X2 CLKBUF_X1 \
               BUF_X32 BUF_X16 BUF_X8 BUF_X4 BUF_X2 BUF_X1 \
               INV_X32 INV_X16 INV_X8 INV_X4 INV_X2 INV_X1
} \
    -maxAllowedDelay 1

setOptMode -effort high -powerEffort high -leakageToDynamicRatio 1 \
           -reclaimArea true -allEndPoints true \
           -setupTargetSlack 0.001 -holdTargetSlack 0.001 \
           -maxDensity 0.95 -drcMargin 0 -usefulSkew true
setOptMode -fixCap true -fixTran true -fixFanoutLoad true
 
optDesign -postCTS
optDesign -postCTS -hold
 
timeDesign -postCTS       -pathReports -slackReports -numPaths 50 \
           -prefix postCTS_opt_setup -outDir timingReports
timeDesign -postCTS -hold -pathReports -slackReports -numPaths 50 \
           -prefix postCTS_opt_hold  -outDir timingReports
  
reportCapViolation    -noGlobalNets -useDrcMargin -outfile PE_DVS.postCTS.capviol.rpt
reportTranViolation   -noGlobalNets -useDrcMargin -outfile PE_DVS.postCTS.tranviol.rpt
reportFanoutViolation -noGlobalNets               -outfile PE_DVS.postCTS.fanoutviol.rpt

saveDesign PE_DVS_postCTS
