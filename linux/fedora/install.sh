#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -ne 0 ]] || { echo 'Run as your regular user, not sudo.' >&2; exit 1; }
cd -- "$(dirname -- "${BASH_SOURCE[0]}")"
source /etc/os-release
[[ ${ID:-} == fedora ]] || { echo 'This installer targets Fedora KDE.' >&2; exit 1; }
[[ $(uname -m) == x86_64 ]] || { echo 'This candidate targets x86_64.' >&2; exit 1; }
command -v plasmashell >/dev/null || { echo 'KDE Plasma is required.' >&2; exit 1; }
version=$(plasmashell --version 2>/dev/null || true)
[[ $version == *' 6.'* ]] || { echo "Expected Plasma 6, found: $version" >&2; exit 1; }
echo 'Installing build requirements (no tunnel operations)…'
sudo dnf install -y cmake gcc-c++ make rpm-build redhat-rpm-config python3 qt6-qtbase-devel qt6-qtdeclarative-devel wireguard-tools polkit curl nftables openssl
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
mkdir -p "$work/rpm" "$work/src/wg-tray-0.4.5"
for f in CMakeLists.txt LICENSE README.md PREVIOUS-README.md src plasmoid polkit tests tools packaging install.sh uninstall.sh; do cp -a -- "$f" "$work/src/wg-tray-0.4.5/"; done
mkdir -p "$work/rpm/"{BUILD,BUILDROOT,RPMS,SOURCES,SPECS,SRPMS}
tar -C "$work/src" -czf "$work/rpm/SOURCES/wg-tray-0.4.5.tar.gz" wg-tray-0.4.5
rpmbuild -bb --define "_topdir $work/rpm" packaging/wg-tray.spec
rpmfile=$(find "$work/rpm/RPMS" -type f -name 'wg-tray-0.4.5-*.rpm' ! -name '*debuginfo*' ! -name '*debugsource*' -print -quit)
[[ -f "$rpmfile" ]] || { echo 'RPM not found; stopping.' >&2; exit 1; }
mkdir -p dist
cp -- "$rpmfile" dist/
sudo dnf install -y "$rpmfile"
if [[ ! -e /etc/wireguard && ! -L /etc/wireguard ]]; then sudo install -d -o root -g root -m 0700 /etc/wireguard; fi
systemctl --user daemon-reload || true
printf '\nInstalled. Existing WireGuard configurations and running tunnels were not modified.\nLog out and back in (or restart Plasma after saving your work), then System Tray Settings > Entries > WG Tray > Always shown.\nRPM: %s/dist/%s\n' "$PWD" "$(basename "$rpmfile")"
