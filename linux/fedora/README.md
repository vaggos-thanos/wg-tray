# WG Tray 0.5.7 · Linux

Native low-resource WireGuard frontend. Fedora KDE Plasma 6 and Linux Mint 22.x amd64 share the same routing and IP-detection implementation. Existing profiles remain in /etc/wireguard, with root-only permissions.

## 0.5.7 · Traffic graph

Open an active tunnel to see its combined download and upload graph. The first valid measurement appears as a point. The line grows on each new sample, including low and idle traffic. Reopening details no longer erases the graph. WG Tray retains up to 40 readings per active tunnel in memory and discards stale history after a minute without a sample.

The detail view reads the interface byte counters once a second while visible. This requires no extra privileged command. If the counters are unavailable, the graph uses normal WireGuard refreshes. The main panel retains its configured refresh interval. No changes to routing or tunnel configuration.

## 0.5.6 · Desktop launch

**Use the normal app icon.** On Fedora KDE and Linux Mint, quit the selected app completely, turn on the tunnel and open it from the applications menu or a pinned launcher that uses the same desktop ID. Saved selections carry over. Include and Bypass both work at launch. When the selected tunnel is off, the original command runs normally. Restart the app after changing its routing or turning the tunnel on.

WG Tray creates per-user shortcuts in `$XDG_DATA_HOME/applications` (normally `~/.local/share/applications`) and removes its unmodified copies when no profile selects them. It keeps existing custom launchers intact. No additional daemon or system-wide changes are required. If a pinned icon points directly at an old file, unpin it and pin the entry from the menu again.

Use **Run** for manual paths, custom shortcuts and unsupported desktop commands. Direct terminal commands, independent services, existing sockets and separate D-Bus activation are outside menu integration. System DNS can travel outside the VPN. Check the IP inside the app. Before uninstalling, restore Original routing. To clean up generated entries manually after closing WG Tray, run `/usr/libexec/wg-tray-flatpak --restore` as your desktop user.

## 0.5.5 · App routing

On Fedora KDE and Mint, quit selected apps completely. **Reconnect** the app tunnel once after upgrading, then reopen the apps. Upgrading does not restart a running tunnel. Existing sockets keep their previous routing. The desktop IP shown by WG Tray is separate from the selected app's IP.

The app routing guard checks the final output interface after rerouting. Marked traffic uses the source address of its intended egress. A test with two WireGuard peers reproduced an HTTP timeout with the previous rules, even with a valid route. The corrected rules passed the same test and kept the unselected client off the tunnel.

If your profile contains DNS lines, you can explicitly keep them inactive during app routing. WG Tray preserves them for Original or network routing. App mode does not configure a private resolver. System DNS may travel outside the VPN. If you need the profile resolver, do not accept this option. Use Original routing and check DNS separately.

## 0.5.4 · Edit config

On Fedora KDE and Linux Mint open a tunnel and select **Edit config**. The editor loads the original WireGuard profile, including private keys. Generated routing blocks stay out of the editor. App selections and split routing are preserved on save. **Export** still writes the complete configuration.

You can start editing while connected. Use **Disconnect** in the editor when ready, review the draft, confirm that you trust the configuration and select **Save**. Reconnect manually. Traffic may use the regular network while disconnected. A changed file revision or incompatible routing stops the save. With SaveConfig enabled, disconnecting can itself change the revision. Reopen the profile in that case.

## Install / upgrade
Extract the appropriate archive and run `./install.sh` as your ordinary desktop user. The installer builds, runs core tests, creates a local RPM/DEB and installs it. No tunnel operations or config edits during package installation; existing Polkit configuration is retained. Reload the Plasma widget or quit/relaunch the Mint tray. Save work before restarting Plasma. Back up /etc/wireguard securely before testing changes.

## 0.5.3 · Fedora 44 split routing

Use **Update** on the home screen and approve the RPM. Choose **Reload Plasma** when ready. Retry the tunnel before launching apps. No profile edits or VPN restarts are part of installation.

The RPM installs the wgtray SELinux module at priority 200 in the targeted policy store. The systemd tmpfiles entry creates /run/wg-tray as root with mode 0700. The hook can manage its private runtime files and inspect cgroup directory metadata. The nftables domain can read transactions. The module grants no writes to the generic /run type or cgroup controls. Removing the RPM removes the module. Older live state is recognized until disconnect.

To check the installation, run `sudo semodule -lfull | grep wgtray` and `sudo ls -ldZ /run/wg-tray`. Expect wgtray_runtime_t on the directory. Keep SELinux enforcing. Never remove lock or state files while tunnels are running.

## 0.5.2 · Updates and Flatpak launch

The tray checks the signed feed at startup and every 15 minutes while running, even with the popup closed. A yellow **!** marks an available update. Click **Update** on the home screen and approve the system prompt. Automatic checks never start installation. You can turn them off in Settings.

After a verified upgrade, only WG Tray relaunches on Windows and Mint. On Fedora KDE choose **Reload Plasma** or **Later**. WG Tray leaves tunnel services running.

From 0.5.1, use **Settings → Updates → Download & install** once (**Update WG Tray** in Windows Settings). On Mint click **Restart WG Tray** this time. From 0.5.0 or earlier use the previous installer or download action. Custom Linux source channels remain download-only.

The helper checks the signed release and package digest again before running apt or dnf. If installation fails, check the installed version and package manager before retrying.

Linux now supports routed launch of compatible Flatpaks in Include and Bypass modes. Quit the app completely, select it in **Routing → Apps**, choose **Apply apps**, then open it from the menu with the tunnel active (0.5.6+). Snap remains unsupported.

Test with the exported Stremio Flatpak entry. This requires a user systemd session, cgroup v2, busctl, Flatpak and a runtime with /bin/sh. An unprivileged launcher starts a waiting shell inside the sandbox. It asks user systemd to place that process in the routing slice and verifies the cgroup and active profile before releasing the default app command. A failed check stops launch. No Flatpak permission overrides are applied. Custom commands, existing sockets, separate background services and portal traffic are outside this mechanism. Check the actual app connection, DNS and IPv6 independently.

## 0.5.0

The compact popup shows the installed version, switches and aggregate rates. Select a tunnel for its recent traffic, handshake, startup, routing and configuration. Uptime is measured from the first observation. A recent handshake alone cannot verify the route used by a particular app.

**Settings** includes System, Light and Dark themes, diagnostics, a 2–30 second sampling interval while open, and separate controls for masking the IP and disabling lookup. The geographic lookup now shows city and country code when available. Masking leaves requests enabled. Configuration editors and exported files can still contain private addresses and keys.

**Reconnect** briefly stops an active managed tunnel. Traffic could leave via the regular network during the gap. A changed revision or conflicting route can leave the tunnel off. Inspect the result before resuming sensitive traffic.

Use **Settings → Check for updates** and **Download** on 0.4.5 or 0.5.0. Install the verified package with your package manager and reload the desktop widget or tray. Check the version in the footer.

## 0.4.4 changes

- Choose an existing Apps tunnel and open Routing. Change the selected native programs, then use Apply apps or Apply + run. The latter saves the whole selection and starts the chosen program. The user list changes without stopping wg-quick, rewriting /etc/wireguard or disabling login startup. An empty list here means no selected launches, not a change to the routing mode. In Bypass mode unselected traffic is still subject to the original VPN routes.
- Fully close an existing app before launching it from the editor. Reopen removed apps normally. Running processes and existing sockets stay in their current routing group. Changing routing mode, Include/Bypass direction, networks or root configuration still requires a disconnected tunnel.
- Dynamic WG Tray logo with idle, active, unknown and error states. Settings and routing have dedicated views. The previous optional icon download is no longer needed.

## Features from 0.3.0
- App inventory searches standard desktop entries plus both standard user/system Flatpak export locations. Stremio Flatpak is listed when its exported desktop entry is installed; app names, source and real theme/exported icons are visible. Search by app name, desktop ID or source.
- Bare executables and AppImages can be added by absolute executable path. Native apps launch from the routing editor after connection; close prior instances first.
- Network Include/Bypass saves use an independent table/priority per profile: table 60000–64095, priority 16000–20095. Resources derive from the interface name, are checked before use, and never intentionally overwrite other rules. Disjoint profiles can run simultaneously. Hash collision or occupied system resources fails the operation. IPv4 and IPv6 supported.
- Existing split configs from 0.2.0 remain readable and work with the old hook. To migrate a network profile, disconnect, open Routing, and save the same rules again. No automatic migration while active. App routing retains its one legacy scope; do not activate two app-routing profiles concurrently.
- Startup: ordinary and network profiles use systemd boot startup. App routing uses a per-user desktop login preference (one app profile), since its slice requires the user session. Logout/login with the tray enabled to test. Conflicting active routes cause login startup to skip and display a warning. Boot startup warns about known overlaps when enabled; if accepted, systemd still controls boot ordering.
- Connect and startup conflict warnings consider AllowedIPs, address networks, overlapping legacy resources and network slot collisions. A warning is not evidence that concurrent full tunnels are safe: routing precedence, DNS and endpoint reachability must be tested. App bypass is not guaranteed to bypass other active VPNs.
- IP/country refresh reacts immediately after enable/disable and on netlink route/address events (with rate-limit protection). Existing 40 requests/min local budget and ip-api X-Rl/X-Ttl handling retained. Desktop IP probe is not a measurement of every isolated app's exit IP.

## Privileges and safety
Only previously delegated inspect/toggle operations remain passwordless. Boot enable/disable and configuration edits need administrator authorization. App login preference is local; it does not confer any privilege. The 0.3.0 package adds a one-shot network hook; no permanent privileged daemon. Old application classifier remains experimental and requires cgroup v2/nftables support. DNS, existing sockets, out-of-scope child processes and other VPNs are not isolated by the app-launch mechanism. Do not use this as a guaranteed kill switch.

For uninstall/downgrade, disconnect managed split profiles and restore Original in Routing first. Both legacy and new state files are guarded. For recovery on a local console, inspect `/run/wgtray-routing.state` or `/run/wgtray-network-*.state` (non-secret ownership markers), `ip -4 rule show`, `ip -6 rule show`, and the corresponding route table. Never flush global policy rules. For a known orphan network state and a confirmed-down tunnel, the administrator can run `sudo /usr/libexec/wg-tray-network-hook down NAME networks-include 0` (or networks-bypass) using the exact interface name and mode. Never remove state markers without cleaning up rules.

## Verification

Both Qt targets compiled on Debian with Qt 6.8 and installed into staging directories. Each passed 35 core, 70 geolocation and 319 routing checks. The Mint QML panel was exercised offscreen using a simulated active cgroup. The signing and download checks used a temporary test key and simulated transport. Fedora Plasma, actual target package installation, real VPN routing, boot and login integration and live HTTPS publication remain unverified. No measured memory/CPU figures yet. Older notes are in PREVIOUS-README.md.

## Attended acceptance checklist
1. Install without modifying current tunnel state. Verify original profile toggles and immediate public IP refresh.
2. Use two disposable network VPN profiles with disjoint remote CIDRs and different interface addresses. Save rules, activate both. Verify each destination and each endpoint with ip route get; disable one and ensure the other remains active.
3. Try overlapping routes: warning must name the other profile. Cancel and verify no changes. Test explicit boot startup only for known-compatible tunnels.
4. Open Apps: verify installed Stremio, Flatpak source and icons, add executable AppImage if needed. Test a native app launched through the editor, IPv4/IPv6 and DNS independently; close existing instances first. Verify login startup and warning when another incompatible profile is active.
5. Check teardown; only owned routing state/rules must disappear. Restore Original and compare to your root-only backup; verify no secrets in logs.
