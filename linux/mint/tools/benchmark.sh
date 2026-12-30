#!/usr/bin/env bash
set -euo pipefail
seconds=${1:-60}
[[ $seconds =~ ^[1-9][0-9]*$ ]] || exit 2
pid=$(pgrep -u "$(id -u)" -x wg-tray | head -n1)
[[ -n $pid ]] || { echo 'WG Tray not running'; exit 1; }
read_ticks(){ awk '{print $14+$15}' "/proc/$pid/stat"; }
show_mem(){ awk '/^(Rss|Pss):/{print}' "/proc/$pid/smaps_rollup"; }
show_mem
start=$(read_ticks); sleep "$seconds"; end=$(read_ticks)
awk -v d="$((end-start))" -v hz="$(getconf CLK_TCK)" -v s="$seconds" 'BEGIN{printf "Average CPU: %.3f%% of one logical CPU\n",100*d/hz/s}'
show_mem
