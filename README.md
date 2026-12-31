# WG Tray

A native desktop tray for switching WireGuard tunnels and choosing which applications or networks use them. WG Tray works with existing profiles on Windows, Fedora KDE and Linux Mint.

**0.5.7 · Preview** — This repository contains the source and build scripts. Verify routing on your machine before relying on it for sensitive traffic.

| Platform | Desktop | Backend | Build and installation |
| --- | --- | --- | --- |
| Windows 10 and 11 x64 | WinForms on .NET Framework 4.8 | WireGuard for Windows, WireSock for app routing | [Windows guide](windows/README.md) |
| Fedora x86_64 | KDE Plasma 6 widget | wg-quick, systemd and nftables | [Fedora guide](linux/fedora/README.md) |
| Linux Mint 22.x amd64 | Qt 6 tray | wg-quick, systemd and nftables | [Mint guide](linux/mint/README.md) |

## What's new in 0.5.7

Open an active tunnel to see its combined download and upload graph. The first valid measurement appears as a point. The line grows on each new sample, including low and idle traffic. Reopening details no longer erases the graph. WG Tray retains up to 40 readings per active tunnel in memory and discards stale history after a minute without a sample.

The detail view reads the interface byte counters once a second while visible. This requires no extra privileged command. If the counters are unavailable, the graph uses normal WireGuard refreshes. The main panel retains its configured refresh interval. No changes to routing or tunnel configuration.

## 0.5.6

**Use the normal app icon.** On Fedora KDE and Linux Mint, quit the selected app completely, turn on the tunnel and open it from the applications menu or a pinned launcher that uses the same desktop ID. Saved selections carry over. Include and Bypass both work at launch. When the selected tunnel is off, the original command runs normally. Restart the app after changing its routing or turning the tunnel on.

WG Tray creates per-user shortcuts in `$XDG_DATA_HOME/applications` (normally `~/.local/share/applications`) and removes its unmodified copies when no profile selects them. It keeps existing custom launchers intact. No additional daemon or system-wide changes are required. If a pinned icon points directly at an old file, unpin it and pin the entry from the menu again.

Use **Run** for manual paths, custom shortcuts and unsupported desktop commands. Direct terminal commands, independent services, existing sockets and separate D-Bus activation are outside menu integration. System DNS can travel outside the VPN. Check the IP inside the app. Before uninstalling, restore Original routing. To clean up generated entries manually after closing WG Tray, run `/usr/libexec/wg-tray-flatpak --restore` as your desktop user.

## 0.5.5

On Fedora KDE and Mint, quit selected apps completely. **Reconnect** the app tunnel once after upgrading, then reopen the apps. Upgrading does not restart a running tunnel. Existing sockets keep their previous routing. The desktop IP shown by WG Tray is separate from the selected app's IP.

The app routing guard checks the final output interface after rerouting. Marked traffic uses the source address of its intended egress. A test with two WireGuard peers reproduced an HTTP timeout with the previous rules, even with a valid route. The corrected rules passed the same test and kept the unselected client off the tunnel.

If your profile contains DNS lines, you can explicitly keep them inactive during app routing. WG Tray preserves them for Original or network routing. App mode does not configure a private resolver. System DNS may travel outside the VPN. If you need the profile resolver, do not accept this option. Use Original routing and check DNS separately.

## 0.5.4

On Fedora KDE and Linux Mint open a tunnel and select **Edit config**. The editor loads the original WireGuard profile, including private keys. Generated routing blocks stay out of the editor. App selections and split routing are preserved on save. **Export** still writes the complete configuration.

You can start editing while connected. Use **Disconnect** in the editor when ready, review the draft, confirm that you trust the configuration and select **Save**. Reconnect manually. Traffic may use the regular network while disconnected. A changed file revision or incompatible routing stops the save. With SaveConfig enabled, disconnecting can itself change the revision. Reopen the profile in that case.

## 0.5.3

Fedora uses a private runtime directory and a targeted SELinux module for split routing. Keep enforcing mode enabled. Both Linux versions now explain common activation failures without displaying command output. From 0.5.2, click **Update** and approve installation.

## 0.5.2

The tray checks the signed feed at startup and every 15 minutes while running, even with the popup closed. A yellow **!** marks an available update. Click **Update** on the home screen and approve the system prompt. Automatic checks never start installation. You can turn them off in Settings.

After a verified upgrade, only WG Tray relaunches on Windows and Mint. On Fedora KDE choose **Reload Plasma** or **Later**. WG Tray leaves tunnel services running.

From 0.5.1, use **Settings → Updates → Download & install** once (**Update WG Tray** in Windows Settings). On Mint click **Restart WG Tray** this time. From 0.5.0 or earlier use the previous installer or download action. Custom Linux source channels remain download-only.

Linux now supports routed launch of compatible Flatpaks in Include and Bypass modes. Quit the app completely, select it in **Routing → Apps**, choose **Apply apps**, then open it from the menu with the tunnel active (0.5.6+). Snap remains unsupported.

## 0.5.0

- Open a tunnel to see transfer rates, recent traffic and the last handshake where available. Closing the popup stops periodic traffic sampling.
- Use Settings to change the theme, hide your public IP on screen or turn off IP lookup. Masking alone keeps the lookup enabled.
- Reconnect a managed tunnel from its detail view. WG Tray checks for routing conflicts again before bringing it back up. Traffic may use the regular network during restart. Check the final state if a restart fails.
- On Linux, search by application name, desktop ID or source. Use **+ Executable** to add an AppImage. Read the limitations below before choosing an app.

## Downloads

[Website](https://wgtray.vaggos.dev) · [GitHub Releases](https://github.com/vaggos-thanos/wg-tray/releases/latest) · [Verification](release/README.md)

Choose the x64 Windows setup, the Fedora 44 KDE RPM or the Linux Mint 22.x DEB. From 0.4.5, check for updates in Settings. Users on 0.4.4 and earlier should install 0.5.7 manually once.

## Get started from source

Clone this repository and run the relevant commands from its root. Review the build and install scripts first. They install dependencies and request administrator approval when needed.

**Windows** — Run the following in Windows PowerShell 5.1. Install NSIS 3 and put makensis.exe on PATH to generate the installer. The build uses the .NET Framework compiler. Run the generated installer as a normal user.

~~~powershell
cd windows
.\Build.ps1
.\dist\WG-Tray-0.5.7-Setup-x64.exe
~~~

**Fedora KDE or Linux Mint** — Choose the appropriate directory and run the installer as your desktop user. The installer builds and tests a local RPM or DEB. It keeps existing profiles in /etc/wireguard.

~~~bash
cd linux/fedora  # use linux/mint on Linux Mint
./install.sh
~~~

## Using app routing

- On Windows, open **Routing → Apps** and choose the executable paths. **Apply & reconnect** restarts the WireSock connection once. Traffic can use the regular network during this gap.
- On Linux, **Apply apps** edits the launch list without restarting the tunnel. Close existing instances, then reopen from the menu. Removed applications should be started normally. Selecting a name does not reroute running processes. Flatpaks use their default command. Check per-app traffic, including DNS and IPv6, before relying on routing.
- Multiple native tunnels can coexist when address ranges, routes and DNS settings are compatible. Review conflict warnings. A running interface alone does not establish a successful handshake.

## Privacy and limitations

Public IP lookup sends requests to ip-api.com over plain HTTP. Turn it off in Settings if you prefer. The displayed IP belongs to the tray process. Check DNS, IPv6 and per-app routing independently. WG Tray does not guarantee leak protection.

Treat configurations as secrets. Only import trusted profiles. Linux wg-quick hooks can execute privileged commands. See [security guidance](SECURITY.md) before sharing diagnostics.

WG Tray checks https://updates.vaggos.dev/stable.json at startup and every 15 minutes unless disabled in Settings. Clients verify the signed manifest and download digest. Installation requires user action. The EXE, RPM and DEB do not carry separate publisher signatures.

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md) for offline tests and integration checks. Native platform installation, VPN routing and recovery need real-machine testing.

## License

WG Tray is distributed under the [MIT license](LICENSE). It is an independent project. WireGuard and WireSock are third-party products with their own terms. Their drivers and installers are not included. The WG Tray icon is generated from the project's own artwork.
