WG Tray 0.5.3 fixes split-tunnel activation on Fedora 44 with SELinux enforcing. From 0.5.2 click **Update**, approve the package and choose **Reload Plasma** when convenient. Retry the tunnel before starting your selected apps.

- Fedora moves routing locks, state and nftables transactions into /run/wg-tray. The RPM installs a scoped SELinux module and a root-only tmpfiles directory. SELinux stays enabled. No profile migration or automatic tunnel restart.
- Fedora and Mint identify common activation failures with fixed messages. Raw logs and keys stay out of the popup.
- Windows keeps the 0.5.2 behavior on the shared release channel.

- **Windows 10/11 x64** · Run the EXE. The installer has no Authenticode signature. Keep SmartScreen and UAC enabled.
- **Fedora 44 KDE x86_64** · Install the RPM with dnf and reload Plasma.
- **Linux Mint 22.x amd64** · Install the DEB with apt and reopen WG Tray.
- The two tarballs contain the Linux source installers. Existing custom channels continue to work.

The signed manifest covers all five downloads. Check the [verification instructions](https://github.com/vaggos-thanos/wg-tray/tree/main/release). Package files have no separate publisher signature. This is preview software. Verify VPN routing, IPv6 and DNS on your machine before relying on it.
