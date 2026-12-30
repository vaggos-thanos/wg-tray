Name:           wg-tray
Version:        0.5.2
Release:        1%{?dist}
Summary:        Independent native Plasma frontend for wg-quick
License:        MIT
Source0:        %{name}-%{version}.tar.gz
BuildRequires:  cmake
BuildRequires:  gcc-c++
BuildRequires:  qt6-qtbase-devel
BuildRequires:  qt6-qtdeclarative-devel
Requires:       plasma-workspace
Requires:       /usr/bin/dnf
Requires:       /usr/bin/rpm
Requires:       qt6-qtdeclarative
Requires:       qt6-qtsvg
Requires:       wireguard-tools
Requires:       polkit
Requires:       systemd
Requires:       iproute
Requires:       curl
Requires:       openssl
Requires:       python3
Requires:       nftables
%description
Native KDE Plasma widget for managing root-owned wg-quick profiles. No permanent helper daemon. Independent software, not affiliated with WireGuard.
%prep
%autosetup
%build
%cmake -DQML_INSTALL_DIR=%{_libdir}/qt6/qml -DCMAKE_INSTALL_LIBEXECDIR=libexec
%cmake_build
%check
%ctest
%install
%cmake_install
%preun
if [ "$1" -eq 0 ]; then
  if [ -e /run/wgtray-routing.state ] || ls /run/wgtray-network-*.state >/dev/null 2>&1 || grep -qs '^# WGTRAY-ROUTING ' /etc/wireguard/*.conf; then
    echo "Restore Original routing and disconnect managed split profiles before uninstalling WG Tray." >&2
    exit 1
  fi
fi
%files
%license LICENSE
%doc README.md PREVIOUS-README.md
%{_libexecdir}/wg-tray-helper
%{_datadir}/wg-tray/release-public.pem
%{_libexecdir}/wg-tray-update-check
%{_libexecdir}/wg-tray-flatpak
%{_libexecdir}/wg-tray-route-hook
%{_libexecdir}/wg-tray-network-hook
%{_prefix}/lib/systemd/user/wgtrayapps.slice
%{_libdir}/qt6/qml/Local/WgTray/
%{_datadir}/plasma/plasmoids/dev.vaggos.wgtray/
%{_datadir}/polkit-1/actions/dev.vaggos.wgtray.policy
%{_datadir}/icons/hicolor/scalable/apps/dev.vaggos.wgtray.svg
%changelog
* Thu Dec 31 2026 WG Tray contributors - 0.5.2-1
- Add a gated Flatpak launcher and tray update indicators.
* Wed Dec 30 2026 WG Tray contributors - 0.5.1-1
- Install signed feed updates from the tray.
* Wed Dec 30 2026 WG Tray contributors - 0.5.0-1
- New compact panel, per-tunnel traffic and routing controls.
* Wed Dec 30 2026 WG Tray contributors - 0.4.5-1
- Verified update checks and native package downloads.
* Wed Dec 30 2026 WG Tray contributors - 0.4.4-1
- Live app selection and optional verified release check.
* Wed Dec 30 2026 WG Tray contributors - 0.3.0-1
- Per-profile network tables, application inventory icons and login startup.
