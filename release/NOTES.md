WG Tray 0.5.6 · Linux desktop launch

From 0.5.2 or newer click **Update** and approve installation. On KDE choose **Reload Plasma** when ready. Windows receives a version bump on the shared update channel.

**Use the normal app icon.** On Fedora KDE and Linux Mint, quit the selected app completely, turn on the tunnel and open it from the applications menu or a pinned launcher that uses the same desktop ID. Saved selections carry over. Include and Bypass both work at launch. When the selected tunnel is off, the original command runs normally. Restart the app after changing its routing or turning the tunnel on.

WG Tray creates per-user shortcuts in `$XDG_DATA_HOME/applications` (normally `~/.local/share/applications`) and removes its unmodified copies when no profile selects them. It keeps existing custom launchers intact. No additional daemon or system-wide changes are required. If a pinned icon points directly at an old file, unpin it and pin the entry from the menu again.

Use **Run** for manual paths, custom shortcuts and unsupported desktop commands. Direct terminal commands, independent services, existing sockets and separate D-Bus activation are outside menu integration. System DNS can travel outside the VPN. Check the IP inside the app. Before uninstalling, restore Original routing. To clean up generated entries manually after closing WG Tray, run `/usr/libexec/wg-tray-flatpak --restore` as your desktop user.

- **Windows 10/11 x64** · Run the EXE. The installer has no Authenticode signature. Keep SmartScreen and UAC enabled.
- **Fedora 44 KDE x86_64** · Install the RPM with dnf and reload Plasma.
- **Linux Mint 22.x amd64** · Install the DEB with apt and reopen WG Tray.
- The two tarballs contain the Linux source installers. Existing custom channels continue to work.

The signed manifest covers all five downloads. Check the [verification instructions](https://github.com/vaggos-thanos/wg-tray/tree/main/release). Package files have no separate publisher signature. This is preview software. Verify VPN routing, IPv6 and DNS on your machine before relying on it.
