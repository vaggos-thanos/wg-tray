#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -ne 0 ]] || { echo 'Run as regular user.' >&2; exit 1; }
if [[ -n $(sudo find /etc/wireguard -maxdepth 1 -type f -name '*.conf' -exec grep -l '^# WGTRAY-ROUTING ' {} + 2>/dev/null || true) ]]; then
  echo 'Restore Original routing on every managed split profile before removing WG Tray.' >&2
  exit 1
fi
if sudo find /run/wg-tray -maxdepth 1 -name "*.state" -print -quit 2>/dev/null | grep -q . || sudo test -e /run/wgtray-routing.state || compgen -G "/run/wgtray-network-*.state" >/dev/null; then
  echo 'Disconnect the active split profile or recover routing state before removing WG Tray.' >&2
  exit 1
fi
sudo rm -f -- /usr/share/plasma/plasmoids/dev.vaggos.wgtray/contents/images/official.svg
sudo dnf remove -y --no-autoremove wg-tray
printf 'Removed WG Tray. /etc/wireguard, wireguard-tools and tunnel services were not changed. Log out/in to unload the widget.\n'
