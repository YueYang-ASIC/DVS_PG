# DVS-PG PE floorplan: die size, pins, PE_DOMAIN and PE_CTRL_DOMAIN boxes.

# Dimensions in um; 2_2_fp_reorg.cmd repeats them.
set pe_w        90  ;# core width
set pe_h        84  ;# core height, a multiple of the row height
set IO_MARGIN    1.4
set PGateOffset 16.0
set SITE_H       1.4
set W_DVS        2.0 
set CTRL_ROWS    4
set CTRL_H      [expr {$CTRL_ROWS * $SITE_H}]  ;# 5.6

set HI_X0  [expr {$pe_w/4.0 - 2}]                ;# VDD_HI column
set MED_X0 [expr {$pe_w/4.0 - 2 + $PGateOffset}]  ;# VDD_MED column
set LO_X0  [expr {$pe_w/4.0 - 2 - $PGateOffset}]  ;# VDD_LO column
set HALF   [expr {$pe_w / 2.0}]                      ;# mirror half-pitch

setDesignMode -topRoutingLayer    9
setDesignMode -bottomRoutingLayer 2

set die_w [expr {2*$IO_MARGIN + $pe_w}]
set die_h [expr {2*$IO_MARGIN + $pe_h + $CTRL_H}]

floorPlan \
    -d $die_w $die_h \
    $IO_MARGIN $IO_MARGIN $IO_MARGIN $IO_MARGIN \
    -noSnapToGrid
loadIoFile PE_RS.io

# Coordinates
set core_x0  $IO_MARGIN                            ;# 1.4
set core_x1  [expr {$IO_MARGIN + $pe_w}]           ;# 91.4

set PE_Y0    $IO_MARGIN                            ;# 1.4
set PE_Y1    [expr {$IO_MARGIN + $pe_h}]           ;# 85.4

# PE_CTRL_DOMAIN (above PE_DOMAIN, always-on VDD_HI)
set CTRL_Y0  $PE_Y1                                ;# 85.4
set CTRL_Y1  [expr {$PE_Y1 + $CTRL_H}]             ;# 91.0

# PE_DOMAIN: full height including HEADER rows
modifyPowerDomainAttr PE_DOMAIN \
    -box $core_x0 $PE_Y0 $core_x1 $PE_Y1
setObjFPlanBox Group PE_DOMAIN \
    $core_x0 $PE_Y0 $core_x1 $PE_Y1

# PE_CTRL_DOMAIN: above PE_DOMAIN (ISO + DVS ctrl, VDD_HI)
modifyPowerDomainAttr PE_CTRL_DOMAIN \
    -box $core_x0 $CTRL_Y0 $core_x1 $CTRL_Y1
setObjFPlanBox Group PE_CTRL_DOMAIN \
    $core_x0 $CTRL_Y0 $core_x1 $CTRL_Y1

# All PE submodules go in PE_DOMAIN
setObjFPlanBox Module spad_pe      $core_x0 $PE_Y0 $core_x1 $PE_Y1
setObjFPlanBox Module mac_0        $core_x0 $PE_Y0 $core_x1 $PE_Y1
setObjFPlanBox Module mux2_sum_in  $core_x0 $PE_Y0 $core_x1 $PE_Y1
setObjFPlanBox Module pe_ctrl_inst $core_x0 $PE_Y0 $core_x1 $PE_Y1

fit
saveDesign PE_DVS_prefp
