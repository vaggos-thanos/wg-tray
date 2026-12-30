WG Tray 0.5.0 brings a compact native popup to Fedora KDE, Linux Mint and Windows. Open a tunnel for a traffic graph, handshake status, startup and routing. Settings includes theme selection, diagnostics and IP masking. Turn off public IP lookup separately to stop requests.

- Reconnect checks for conflicts before restoring the connection. Traffic may use the ordinary network during the gap. A failed restart can leave the tunnel disconnected.
- On Linux, choose apps by name or source and add executable AppImages. Relaunch selected apps from WG Tray. Flatpak and Snap entries are visible but remain unsupported for routed launch.
- Windows shows native WireGuard adapter traffic when available. WireSock counters and restricted handshake information are marked unavailable.
- From 0.4.5, check for updates in Settings. After upgrading, look for **v0.5.0** in the footer.

- **Windows 10/11 x64** · Run the EXE. The installer has no Authenticode signature. Keep SmartScreen and UAC enabled.
- **Fedora 44 KDE x86_64** · Install the RPM with dnf and reload Plasma.
- **Linux Mint 22.x amd64** · Install the DEB with apt and reopen WG Tray.
- The two tarballs contain the Linux source installers. Existing custom channels continue to work.

The signed manifest covers all five downloads. Check the [verification instructions](https://github.com/vaggos-thanos/wg-tray/tree/main/release). Package files have no separate publisher signature. This is preview software. Verify VPN routing, IPv6 and DNS on your machine before relying on it.
