#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -ne 0 ]] || { echo 'Run as your regular user, not sudo.' >&2; exit 1; }
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
source /etc/os-release
[[ ${ID:-} == linuxmint && ${VERSION_ID:-} == 22* ]] || { echo 'This source installer targets Linux Mint 22.x (Ubuntu 24.04 base).' >&2; exit 1; }
[[ $(dpkg --print-architecture) == amd64 ]] || { echo 'This candidate targets amd64.' >&2; exit 1; }
sudo apt-get update
sudo apt-get install -y cmake g++ make dpkg-dev python3 qt6-base-dev qt6-declarative-dev qml6-module-qtquick qml6-module-qtquick-controls qml6-module-qtquick-layouts qml6-module-qtquick-templates qml6-module-qtquick-window qml6-module-qtqml-workerscript libqt6svg6 qt6-wayland wireguard-tools pkexec polkitd curl openssl nftables iproute2 fonts-noto-color-emoji adwaita-icon-theme
./build-deb.sh
package="$PWD/dist/wg-tray-mint_0.4.4_amd64.deb"
sudo apt-get install -y "$package"
if [[ ! -e /etc/wireguard && ! -L /etc/wireguard ]]; then sudo install -d -o root -g root -m 0700 /etc/wireguard; fi
systemctl --user daemon-reload || true
printf '\nInstalled: %s\nRun wg-tray from the app menu or terminal. Existing tunnels and configuration files were not modified.\n' "$package"
