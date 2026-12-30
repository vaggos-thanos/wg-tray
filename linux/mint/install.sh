#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -ne 0 ]] || { echo 'Run as your regular user, not sudo.' >&2; exit 1; }
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
source /etc/os-release
[[ ${ID:-} == linuxmint && ${VERSION_ID:-} == 22* ]] || { echo 'This source installer targets Linux Mint 22.x (Ubuntu 24.04 base).' >&2; exit 1; }
[[ $(dpkg --print-architecture) == amd64 ]] || { echo 'This candidate targets amd64.' >&2; exit 1; }
sudo apt-get update
sudo apt-get install -y cmake g++ make dpkg-dev python3 qt6-base-dev qt6-declarative-dev qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-layouts qml6-module-qtquick-templates qml6-module-qtquick-window qml6-module-qtqml-workerscript libqt6svg6 qt6-wayland wireguard-tools pkexec polkitd curl openssl nftables iproute2 fonts-noto-color-emoji adwaita-icon-theme
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cmake -S . -B "$work/build" -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$work/build" -j"${WGTRAY_JOBS:-3}"
ctest --test-dir "$work/build" --output-on-failure
stage="$work/stage"
DESTDIR="$stage" cmake --install "$work/build"
mkdir -p "$work/debian" "$stage/DEBIAN" dist
cat > "$work/debian/control" <<'CONTROL'
Source: wg-tray-mint
Section: net
Priority: optional
Maintainer: WG Tray local build <local@localhost>

Package: wg-tray-mint
Architecture: amd64
Description: Independent WireGuard tray frontend
CONTROL
libs=$(cd "$work"; dpkg-shlibdeps -O -e"$stage/usr/bin/wg-tray" -e"$stage/usr/libexec/wg-tray-helper" | sed -n 's/^shlibs:Depends=//p')
[[ -n $libs ]] || { echo 'Could not calculate runtime dependencies' >&2; exit 1; }
cat > "$stage/DEBIAN/control" <<CONTROL
Package: wg-tray-mint
Version: 0.4.4
Architecture: amd64
Maintainer: WG Tray local build <local@localhost>
Section: net
Priority: optional
Depends: $libs, wireguard-tools, pkexec, polkitd, curl, python3, openssl, nftables, iproute2, qml6-module-qtquick, qml6-module-qtquick-controls, qml6-module-qtquick-layouts, qml6-module-qtquick-templates, qml6-module-qtquick-window, qml6-module-qtqml-workerscript, libqt6svg6, fonts-noto-color-emoji, adwaita-icon-theme
Recommends: qt6-wayland
Description: Independent WireGuard tray frontend for Linux Mint
 Native Qt tray application for existing wg-quick profiles.
CONTROL
cat > "$stage/DEBIAN/prerm" <<'PRERM'
#!/bin/sh
set -e
if [ "$1" = remove ] || [ "$1" = purge ]; then
  if [ -e /run/wgtray-routing.state ] || ls /run/wgtray-network-*.state >/dev/null 2>&1 || grep -qs '^# WGTRAY-ROUTING ' /etc/wireguard/*.conf; then
    echo "Restore Original routing and disconnect managed split profiles before uninstalling WG Tray." >&2
    exit 1
  fi
fi
PRERM
chmod 0755 "$stage/DEBIAN/prerm"
package="$PWD/dist/wg-tray-mint_0.4.4_amd64.deb"
dpkg-deb --root-owner-group --build "$stage" "$package"
sudo apt-get install -y "$package"
if [[ ! -e /etc/wireguard && ! -L /etc/wireguard ]]; then sudo install -d -o root -g root -m 0700 /etc/wireguard; fi
systemctl --user daemon-reload || true
printf '\nInstalled: %s\nRun wg-tray from the app menu or terminal. Existing tunnels and configuration files were not modified.\n' "$package"
