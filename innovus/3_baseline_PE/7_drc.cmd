
addFiller \
    -cell {FILLCELL_X32 FILLCELL_X16 FILLCELL_X8 \
           FILLCELL_X4 FILLCELL_X2 FILLCELL_X1} \
    -prefix FILLER \
    -doDRC

# ECO route to fix DRC violations caused by the fillers
ecoRoute -fix_drc

set_verify_drc_mode \
    -disable_rules         {} \
    -check_ndr_spacing     auto \
    -check_only            default \
    -check_same_via_cell   false \
    -exclude_pg_net        false \
    -ignore_trial_route    false \
    -ignore_cell_blockage  false \
    -use_min_spacing_on_block_obs auto \
    -report                PE_baseline.drc.rpt \
    -limit                 1000

verify_drc
set_verify_drc_mode -area {0 0 0 0}

verifyConnectivity -type all \
                   -error   1000 \
                   -warning 50 \
                   -report  PE_baseline_post_route.conn.rpt
 

saveDesign PE_baseline_final
