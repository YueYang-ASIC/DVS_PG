set init_verilog   PE.vg
set init_top_cell  PE
set init_mmmc_file PE.view
setDesignMode -process 45
set init_pwr_net VDD
set init_gnd_net VSS

set init_lef_file {
  /synopsys/Nangate_FreePDK45/NangateOpenCellLibrary_PDKv1_3_v2010_12/Back_End/lef/NangateOpenCellLibrary.lef
}
 
set init_import_mode { -keepEmptyModule 1 -treatUndefinedCellAsBbox 0 -useLefDef56 1}
set init_assign_buffer {1}
set init_design_settop 0
set defHierChar /
set ::TimeLib::tsgMarkCellLatchConstructFlag 1

init_design

clearGlobalNets

globalNetConnect VDD -type pgpin -pin VDD -inst *
globalNetConnect VSS -type pgpin -pin VSS -inst *
globalNetConnect VDD -type tiehi -pin VDD -inst *
globalNetConnect VSS -type tielo -pin VSS -inst *
 
