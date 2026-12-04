#!/bin/sh
# One line per run: total power at 1.25 / 1.10 / 0.95 V on the 1.80 ns clock, and clock-network power at 1.25 V.
p () { grep -m1 '^Total Power:' "$1" 2>/dev/null | awk '{print $3}'; }
c () { grep -m1 '^Clock (Combinational)' "$1" 2>/dev/null | awk '{print $6}'; }
printf '%-8s %10s %10s %10s %10s %12s\n' run HI_mW MED_mW LO_mW LO125_mW clock_HI_mW
for d in . seed_*; do [ -d "$d" ] || continue
  printf '%-8s %10s %10s %10s %10s %12s\n' "$d" "$(p $d/PE_baseline.556MHz.power_HI.rpt)" "$(p $d/PE_baseline.556MHz.power_MED.rpt)" "$(p $d/PE_baseline.556MHz.power_LO.rpt)" "$(p $d/PE_baseline.556MHz.power_LO_125C.rpt)" "$(c $d/PE_baseline.556MHz.power_HI.rpt)"
done
echo
# Setup and hold WNS, violating hold paths, and reg-to-reg hold WNS.
g () { zcat "$1" 2>/dev/null | grep "$2" | head -1 | awk -F'|' -v c="$3" '{gsub(/ /,"",$c); print $c}'; }
printf '%-8s %12s %12s %10s %16s\n' run setup_WNS hold_WNS viol_paths reg2reg_hold
for d in . seed_*; do [ -d "$d" ] || continue
  h=$d/timingReports/PE_baseline_final_hold_hold.summary.gz; [ -f "$h" ] || continue
  u=$d/timingReports/PE_baseline_final.summary.gz
  printf '%-8s %12s %12s %10s %16s\n' "$d" "$(g $u 'WNS (ns)' 3)" "$(g $h 'WNS (ns)' 3)" "$(g $h 'Violating Paths' 3)" "$(g $h 'WNS (ns)' 4)"
done
