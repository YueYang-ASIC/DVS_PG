#!/bin/sh
# Independent runs in seed_<n>/ (this folder is seed 0):  ./run_seeds.sh 1 2 3 4 5
[ $# -eq 0 ] && set -- 1 2 3 4 5
for s in "$@"; do
  d=seed_$s; rm -rf $d; mkdir $d
  cp *.cmd *.view rerun_power_556MHz.tcl run_full_flow.tcl $d/
  cp *.upf *.io $d/ 2>/dev/null
  # the scripts in seed_<n>/ source ../flow_common.tcl and ../power_common.tcl
  cp ../flow_common.tcl ../power_common.tcl .
  ( cd $d && SEED=$s SYNTH_DIR=../../../Synthesis/3_baseline_PE innovus -no_gui -init run_full_flow.tcl -log flow < /dev/null > flow.out 2>&1 \
        && innovus -no_gui -init rerun_power_556MHz.tcl -log rerun_power < /dev/null > power.out 2>&1 )
  echo "seed $s done"
done
./seed_summary.sh
