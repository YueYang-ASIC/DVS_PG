set STDCELL_LEF /synopsys/Nangate_FreePDK45/NangateOpenCellLibrary_PDKv1_3_v2010_12/Back_End/lef/NangateOpenCellLibrary.lef
set LP_LEF      /synopsys/Nangate_FreePDK45/NangateOpenCellLibrary_PDKv1_3_v2010_12/Low_Power/Back_End/lef/LowPowerOpenCellLibrary.lef

set init_verilog        PE.vg
set init_top_cell       PE
set init_mmmc_file      PE.view
set init_lef_file       [list $STDCELL_LEF $LP_LEF]

set init_pwr_net        {VDD_HI VDD_MED VDD_LO VDD_INT}
set init_gnd_net        VSS
setDesignMode -process 45
set init_design_settop  0
set defHierChar         /
set ::TimeLib::tsgMarkCellLatchConstructFlag 1

suppressMessage IMPLF-40     ;# duplicate SITE in the low-power LEF
suppressMessage IMPEXT-2773
suppressMessage IMPEXT-2766
suppressMessage IMPPSO-306
suppressMessage IMPPP-133
suppressMessage IMPSR-511    ;# HEADER_X4 rows: follow-pin skipped on purpose
suppressMessage IMPSR-2506   ;# sroute skips the PE_CTRL_DOMAIN boundary
suppressMessage IMPPP-4021   ;# stripes positioned over the HEADER pins
suppressMessage IMPLF-223    ;# duplicate LEF VIA
suppressMessage IMPLF-151    ;# duplicate VIARULE
suppressMessage IMPMSMV-7102 ;# false positive on the switch control ports
suppressMessage IMPMSMV-3501 ;# no power state table needed for place and route
suppressMessage IMPSP-7207   ;# isolation-cell fanout is outside the macro
suppressMessage IMPESI-2013  ;# HEADER SLEEP pin voltage; -control_supply_set unsupported in Innovus 20.1
suppressMessage IMPMSMV-1810 ;# sleep_* voltage mismatch, same cause
suppressMessage IMPFP-9996   ;# HEADER_X4 SYMMETRY Y mismatch
suppressMessage IMPREPO-231  ;# HEADER_X4 is dont_use; placed by addPowerSwitch
suppressMessage TCLCMD-1461  ;# set_units not supported in Innovus 20.1

init_design
read_power_intent -1801 DVS_PG_PE.upf
commit_power_intent
 

# metal10 is reserved for the DVS power stripes; signal routing stops at metal9.
setDesignMode -topRoutingLayer    9
setDesignMode -bottomRoutingLayer 2
setNanoRouteMode -drouteUseMultiCutViaEffort         high
setNanoRouteMode -routeWithViaInPin                  false
setNanoRouteMode -routeWithViaOnlyForStandardCellPin false
setMultiCpuUsage -localCpu 8

globalNetConnect VDD_INT -type pgpin -pin VDD  -inst *
globalNetConnect VSS     -type pgpin -pin VSS  -inst *
globalNetConnect VSS     -type tielo -pin VSS  -inst * 
globalNetConnect VDD_HI  -type pgpin -pin VDD -powerDomain PE_CTRL_DOMAIN -override
globalNetConnect VDD_HI  -type pgpin -pin VDD  -inst {isoI_PE_ISO_*} -override 

globalNetConnect VDD_HI  -type pgpin -pin VDD  -inst {FE_*} -override 
applyGlobalNets
