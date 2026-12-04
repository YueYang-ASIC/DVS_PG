#!/bin/sh
# Place and route, then report power on the 1.80 ns clock.
innovus -no_gui -init run_full_flow.tcl -log flow < /dev/null && innovus -no_gui -init rerun_power_556MHz.tcl -log rerun_power < /dev/null
