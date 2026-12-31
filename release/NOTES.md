WG Tray 0.5.7 · Linux traffic graph

Click **Update** and approve installation. On KDE choose **Reload Plasma** when ready. Windows receives a version bump on the shared update channel.

Open an active tunnel to see its combined download and upload graph. The first valid measurement appears as a point. The line grows on each new sample, including low and idle traffic. Reopening details no longer erases the graph. WG Tray retains up to 40 readings per active tunnel in memory and discards stale history after a minute without a sample.

The detail view reads the interface byte counters once a second while visible. This requires no extra privileged command. If the counters are unavailable, the graph uses normal WireGuard refreshes. The main panel retains its configured refresh interval. No changes to routing or tunnel configuration.

- **Windows 10/11 x64** · Run the EXE. The installer has no Authenticode signature. Keep SmartScreen and UAC enabled.
- **Fedora 44 KDE x86_64** · Install the RPM with dnf and reload Plasma.
- **Linux Mint 22.x amd64** · Install the DEB with apt and reopen WG Tray.
- The two tarballs contain the Linux source installers. Existing custom channels continue to work.

The signed manifest covers all five downloads. Check the [verification instructions](https://github.com/vaggos-thanos/wg-tray/tree/main/release). Package files have no separate publisher signature. This is preview software. Verify VPN routing, IPv6 and DNS on your machine before relying on it.
