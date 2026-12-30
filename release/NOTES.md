WG Tray 0.5.5 · Linux app routing fix

From 0.5.2 or newer click **Update** and approve installation. On KDE choose **Reload Plasma** when ready. Windows receives a version bump on the shared update channel.

On Fedora KDE and Mint, quit selected apps completely. **Reconnect** the app tunnel once after upgrading, then start each app through **Routing → Apps → Run**. Upgrading does not restart a running tunnel. Existing sockets keep their previous routing. The desktop IP shown by WG Tray is separate from the selected app's IP.

The app routing guard checks the final output interface after rerouting. Marked traffic uses the source address of its intended egress. A test with two WireGuard peers reproduced an HTTP timeout with the previous rules, even with a valid route. The corrected rules passed the same test and kept the unselected client off the tunnel.

If your profile contains DNS lines, you can explicitly keep them inactive during app routing. WG Tray preserves them for Original or network routing. App mode does not configure a private resolver. System DNS may travel outside the VPN. If you need the profile resolver, do not accept this option. Use Original routing and check DNS separately.

- **Windows 10/11 x64** · Run the EXE. The installer has no Authenticode signature. Keep SmartScreen and UAC enabled.
- **Fedora 44 KDE x86_64** · Install the RPM with dnf and reload Plasma.
- **Linux Mint 22.x amd64** · Install the DEB with apt and reopen WG Tray.
- The two tarballs contain the Linux source installers. Existing custom channels continue to work.

The signed manifest covers all five downloads. Check the [verification instructions](https://github.com/vaggos-thanos/wg-tray/tree/main/release). Package files have no separate publisher signature. This is preview software. Verify VPN routing, IPv6 and DNS on your machine before relying on it.
