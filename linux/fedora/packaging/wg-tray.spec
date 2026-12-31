Name:           wg-tray
Version:        0.5.7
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
Requires:       policycoreutils
Requires:       selinux-policy-targeted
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
install -Dm0644 packaging/wgtray.cil %{buildroot}%{_datadir}/wg-tray/wgtray.cil
install -Dm0644 packaging/wg-tray.tmpfiles %{buildroot}%{_prefix}/lib/tmpfiles.d/wg-tray.conf
%post
/usr/sbin/semodule -s targeted -X 200 -i %{_datadir}/wg-tray/wgtray.cil || exit 1
/usr/bin/systemd-tmpfiles --create wg-tray.conf || exit 1
/usr/sbin/restorecon -R /run/wg-tray || exit 1
%preun
if [ "$1" -eq 0 ]; then
  if ls /run/wg-tray/*.state >/dev/null 2>&1 || [ -e /run/wgtray-routing.state ] || ls /run/wgtray-network-*.state >/dev/null 2>&1 || grep -qs '^# WGTRAY-ROUTING ' /etc/wireguard/*.conf; then
    echo "Restore Original routing and disconnect managed split profiles before uninstalling WG Tray." >&2
    exit 1
  fi
fi
%postun
if [ "$1" -eq 0 ]; then
  rm -f /run/wg-tray/routing.lock /run/wg-tray/network.lock
  rmdir /run/wg-tray 2>/dev/null || :
  /usr/sbin/semodule -s targeted -X 200 -r wgtray || :
fi
%files
%{_datadir}/wg-tray/wgtray.cil
%{_prefix}/lib/tmpfiles.d/wg-tray.conf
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
* Thu Dec 31 2026 WG Tray contributors - 0.5.7-1
- Keep per-interface traffic history and sample the visible graph.
* Thu Dec 31 2026 WG Tray contributors - 0.5.6-1
- Route selected applications from regular desktop launchers.
* Thu Dec 31 2026 WG Tray contributors - 0.5.5-1
- Check final egress and correct marked app packet source addresses.
* Thu Dec 31 2026 WG Tray contributors - 0.5.4-1
- Edit base profiles directly from the tunnel and preserve routing.
* Thu Dec 31 2026 WG Tray contributors - 0.5.3-1
- Isolate split routing runtime files and label them for SELinux.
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
