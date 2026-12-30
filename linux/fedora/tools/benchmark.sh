#!/usr/bin/env bash
set -euo pipefail
pid=$(pgrep -u "$UID" -x plasmashell | head -n1)
[[ -n $pid ]] || { echo 'plasmashell not found'; exit 1; }
seconds=${1:-30}; [[ $seconds =~ ^[0-9]+$ ]] && ((seconds>=5 && seconds<=600)) || exit 2
sample(){ awk '/^(Rss|Pss|Private_Clean|Private_Dirty):/{print}' "/proc/$pid/smaps_rollup"; }
ticks(){ awk '{print $14+$15}' "/proc/$pid/stat"; }
start=$(ticks); echo "=== Before ${seconds}s sampling ==="; sample
sleep "$seconds"
end=$(ticks); echo '=== After ==='; sample
awk -v d="$((end-start))" -v hz="$(getconf CLK_TCK)" -v s="$seconds" 'BEGIN{printf "Whole plasmashell CPU: %.3f%% of one logical CPU\n",d/hz/s*100}'
pgrep -a -f '^/usr/libexec/wg-tray-helper( |$)' || echo 'No helper active at sample end.'
echo 'Compare against the same desktop with widget disabled; these are whole-process values, not isolated widget usage.'
