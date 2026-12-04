#!/bin/sh
# Place and route, fix hold, report power on the 1.80 ns clock, and check input hold.
innovus -no_gui -init run_full_flow.tcl -log flow < /dev/null && innovus -no_gui -init fix_hold.tcl -log fix_hold < /dev/null && innovus -no_gui -init rerun_power_556MHz.tcl -log rerun_power < /dev/null && innovus -no_gui -init check_iohold.tcl -log check_iohold < /dev/null
