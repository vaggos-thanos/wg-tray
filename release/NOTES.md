WG Tray 0.5.4 · Edit config from tunnel details

On Fedora KDE and Linux Mint open a tunnel and select **Edit config**. The editor loads the original WireGuard profile, including private keys. Generated routing blocks stay out of the editor. App selections and split routing are preserved on save. **Export** still writes the complete configuration.

You can start editing while connected. Use **Disconnect** in the editor when ready, review the draft, confirm that you trust the configuration and select **Save**. Reconnect manually. Traffic may use the regular network while disconnected. A changed file revision or incompatible routing stops the save. With SaveConfig enabled, disconnecting can itself change the revision. Reopen the profile in that case.

From 0.5.2 or 0.5.3 click **Update** and approve installation. On KDE choose **Reload Plasma** when ready. Windows receives a version bump on the shared update channel.

- **Windows 10/11 x64** · Run the EXE. The installer has no Authenticode signature. Keep SmartScreen and UAC enabled.
- **Fedora 44 KDE x86_64** · Install the RPM with dnf and reload Plasma.
- **Linux Mint 22.x amd64** · Install the DEB with apt and reopen WG Tray.
- The two tarballs contain the Linux source installers. Existing custom channels continue to work.

The signed manifest covers all five downloads. Check the [verification instructions](https://github.com/vaggos-thanos/wg-tray/tree/main/release). Package files have no separate publisher signature. This is preview software. Verify VPN routing, IPv6 and DNS on your machine before relying on it.
