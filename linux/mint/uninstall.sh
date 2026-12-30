#!/usr/bin/env bash
set -euo pipefail
if [[ -n $(sudo find /etc/wireguard -maxdepth 1 -type f -name '*.conf' -exec grep -l '^# WGTRAY-ROUTING ' {} + 2>/dev/null || true) ]]; then
  echo 'Restore Original routing on every managed split profile before removing WG Tray.' >&2
  exit 1
fi
if sudo test -e /run/wgtray-routing.state || compgen -G "/run/wgtray-network-*.state" >/dev/null; then
  echo 'Disconnect the active split profile or recover routing state before removing WG Tray.' >&2
  exit 1
fi
sudo apt-get remove wg-tray-mint
sudo rm -f /usr/share/wg-tray/official.svg
printf 'Removed application only. Existing WireGuard configs, tunnel state and local Polkit rules were not modified. Quit any running WG Tray instance from the tray.\n'
