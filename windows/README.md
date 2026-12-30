# WG Tray 0.5.3 · Windows x64

Run WG-Tray-0.5.3-Setup-x64.exe normally on Windows 10/11 x64. No extraction, SDK, NSIS installation or compiler is required for end users. This is a precompiled, unsigned test release. Verify the SHA-256 against the release you trust. Do not disable SmartScreen, UAC, driver signing or managed execution policies. Windows PowerShell 5.1 and permission to run local scripts are required. The installer uses a 32-bit NSIS bootstrap to launch the native 64-bit wizard.

## 0.5.2 · In-app upgrades

From 0.5.1 use **Settings → Update WG Tray → Download & install** once. Starting with 0.5.2, the tray checks at startup and every 15 minutes even when hidden, unless disabled in Settings. Look for a yellow **!** and click **Update** on the home screen to install a newer stable release. The tray rechecks the signed release, digest, installer identity and version. Setup tests the candidate and checks the existing dependencies. Approve UAC. The old tray then exits, setup replaces and verifies the program files, and the new tray opens the result page. Your sign-in preferences are kept. For repair or missing dependencies use the standalone wizard.

## 0.5.0 · Traffic and reconnect

The footer shows the installed version. For active native tunnels, WG Tray matches Windows WireGuard adapters by name and samples byte counters while Home or a tunnel detail view is visible. The graph shows combined download and upload rates. Last handshake uses the newest peer timestamp if the standard user can read it. WireSock metrics and inaccessible counters show as unavailable. No elevation is requested for statistics.

Use **Settings → Hide IP on screen** to mask the address and location. Disable **Show public IP** to stop lookup requests. **Diagnostics** shows profile counts and backend status. **Reconnect** is available for active, locally managed profiles. The connection gap can expose traffic on the normal network. Check the state after a failed restart.

## 0.4.5 · Signed update discovery

Opening the popup checks https://updates.vaggos.dev/stable.json at most once per day. Settings → Update WG Tray lets you disable this, check now or review a newer installer. A valid RSA signature, unexpired metadata and an exact versioned GitHub URL are required for automatic discovery. WG Tray verifies SHA-256 before launching setup on your click. Windows may show an unknown publisher because the installer itself has no Authenticode signature.

## 0.4.4 · Edit an active app tunnel

Install over the previous version. Select an existing WireSock app tunnel, open Routing > Apps, edit the selection and press Apply & reconnect once. Both Only selected apps and Except selected apps work. Start at sign-in is preserved. Done closes an unchanged selection without a restart. Keep at least one app in the list. An empty list is rejected before disconnect to avoid unexpectedly routing the whole desktop.

WireSock requires a disconnect before it can replace an active profile. During the gap, traffic may go directly over the ordinary connection. The tray does not reset or disable the kill switch. A lock retained across disconnect can block DNS and affect reconnection. Check WireSock's own settings. Global split-tunneling overrides can supersede profile rules. Reopen any existing connections in the changed applications to test the new routes.

The tray validates and stages the previous and proposed WG Tray configurations, checks the current profile, requests one disconnect, waits for Not connected, replaces the profile, connects and checks the reported profile before saving locally. On a failure it attempts to restore the previous saved WG Tray configuration when the state permits. It does not capture out-of-band edits made directly in WireSock. If recovery cannot be confirmed, check WireSock and the actual connection before sending traffic. Never rely on a reconnect as a leak prevention mechanism.

Cross-build tests include a simulated WireSock CLI state machine. Windows validation should include add and remove with sign-in enabled, unchanged list, a locked connection, failed import and per-application routing checks. The CLI status parser needs recognized English output.
Vendor documentation https://wiresock.net/documentation/wiresock-secure-connect/wiresock-connect-cli.html

## 0.4.3 · First activation of an imported profile

Run setup directly over 0.4.1 or 0.4.2. Keep the existing imported profile. If you only need the local profile, you can clear the optional official profile discovery checkbox. Click ON once and approve the WG Tray management request if expected. A running service does not confirm a handshake. Check connectivity separately.

- The error panel sits below the tunnel list. Click for details. For administrative errors choose Yes to copy the diagnostic. It includes the action, stage, helper line number and an optional numeric return code. No profile contents, path, SID or network addresses are included. Never send a config, ZIP or private keys.
- A cancelled UAC launch has its own message. A plain PowerShell exit without a stage means the helper did not return a structured result. E2/E3 cover the protected directory and signed client. E4 covers ownership and state. E5 through E8 cover reading, validating and storing local configuration and owner metadata. E9/E10 refer to service verification and WireGuard installation. E12 through E16 cover startup mode, service start and access delegation. E18 means a partial registration could not be matched. Check the official WireGuard log locally for service errors. Avoid deleting service or registry entries by hand.
- Replacing an existing protected configuration uses an explicit null backup filename. A new registration records ownership before writing files. After a successful install and path check, failure to set startup or delegate service access triggers a verified uninstall attempt. An uncertain rollback is reported. A failed install, interruption or timeout can leave a protected file, owner marker or running service. Check the current state before retrying.
- If an interrupted registration has left a service and no local installation hash, the next requested toggle can recover it with UAC only if the owner SID, service path and protected configuration match. Recovery preserves the service's current startup setting. Review Start at boot afterward. A conflicting service or an unowned destination is left alone.
- Cross-built using Microsoft .NET Framework 4.8 reference assemblies. The test suite uses dummy data, simulated commands and file replacement in a temporary directory. Windows PowerShell 5.1, real UAC and WireGuard service control require a Windows host. For acceptance test first ON, OFF, ON, denied UAC and retry, and confirm the second normal activation needs no elevation.

## 0.4.2 · Official WireGuard profiles

Run the new setup directly over 0.4.1. Leave "Link existing WireGuard profiles on launch" checked. It defaults on for the first scan. Setup uses its existing elevation to enumerate only .conf.dpapi filenames in the standard WireGuard configuration directory. The inventory is handed off in memory, then queued under HKCU for the next tray launch. No raw keys or protected config bytes are copied by discovery. Look for "WireGuard · linked" in the list. There is no background polling.

- Settings > Sync WireGuard scans again on demand with UAC. It adds names and never updates, deletes, or takes control of existing profiles. Name comparisons ignore case. A removed or renamed profile can leave a stale link until manually unlinked. Changes to a linked profile are read by WireGuard itself on its next service start. If UAC requires another user's credentials and the shared memory cannot be opened, use the ZIP path below.
- Linking never connects a tunnel, changes its startup, or edits the original. If an official tunnel service already exists, disable that tunnel in the official client first. Only the first requested activation of an idle linked profile enrolls its WireGuard tunnel service with administrator approval. Subsequent switches use the existing service delegation. Start at boot can be enabled after enrollment. Do not have both programs manage the same service at once.
- Links use the original routes. Because the app cannot inspect their protected AllowedIPs, it treats any other active tunnel as a potential conflict. Disable startup and disconnect a WG Tray-enrolled link before unlinking it. Unlink removes only the local link and its WG Tray-created service, leaving the official profile intact.
- To edit per-app or network routing, export the ZIP from the official WireGuard UI. Select + or Settings > Import .conf or ZIP. The app reads root-level .conf entries in memory, without extracting the ZIP. Existing local entries are preserved. Matching idle, unenrolled links become editable local profiles on confirmation. Enrolled links must first be unlinked. External services and invalid inputs are skipped. The exported ZIP contains private keys: keep it private. Limits are 16 MiB compressed and expanded, 1,024 entries, 256 KiB per profile and 32 characters per tunnel name.
- Validation on Windows should include an idle, an active and an already imported profile. Confirm the active tunnel stays up during discovery, a repeat sync adds zero duplicates and unlinking leaves the original in WireGuard. Actual Windows SCM, named memory between UAC levels and WireGuard integration remain unverified in the cross-build environment.

## 0.4.1 runtime compatibility fix

The Windows build now uses Microsoft .NET Framework 4.8 reference assemblies exclusively. The old build incorrectly linked Queue and several string calls to the build host runtime. The wizard runs the binary's offline --self-test before replacing any program files. When Launch is checked, the wizard waits for an acknowledgement from the Windows Forms message loop. This checks app startup, not VPN connectivity. A failure at that last stage leaves the installed files in place and is logged.

## Installation and updates

- The wizard offers Install, Update or Repair. Review the vendor agreements before accepting installation. It requests missing software using WinGet's exact IDs WireGuard.WireGuard and NTKERNEL.WireSockVPNClient, with silent installation and acceptance of source and package terms. It keeps compatible installs, requires the WireSock Secure Connect CLI with -on-conflict (3.9.6+), and requests an upgrade for incompatible WireSock. Disconnect WireSock first if its driver needs an upgrade. It never silently unlocks a network lock.
- If the WinGet alias is missing, the wizard tries the pinned vendor releases (WireGuard 1.1.1 MSI and WireSock 3.10.1.0 x64). These URLs can expire. A failed or cancelled WinGet operation stops rather than silently retrying an installer. Framework 4.8, if missing, uses Microsoft's installer. The WireSock installer may install its own desktop runtime. Internet access, vendor prompts, UAC or a restart can be required. Driver or executable validation failures stop installation. Driver detection checks for signed matching PnP devices or services and does not prove routing works.
- Existing installs can be upgraded by opening the newer setup. The previous 0.3 tray must exit through its right-click menu. 0.4 can receive a graceful exit request when idle. Setup stages program files in a protected directory, checks hashes before and after copying, and tries to roll them back if the elevated file install fails. Vendor updates, power failures and post-install startup changes are outside that rollback. Setup does not replace profiles, service configs or tunnel services. Same-user sign-in startup is preserved by default.
- In Settings > Update WG Tray > Advanced, select a newer local installer or enter its direct HTTPS URL (no redirects, max 32 MiB), then paste the SHA-256 from the trusted release. Verify and open installer checks the digest and product/version metadata and starts setup. This manual path opens the standalone wizard. A checksum is not a publisher signature.
- Logs are under %LOCALAPPDATA%\WGTray\SetupLogs. If the wizard refuses to start, check local Windows policies. Quit the old tray if it is still running. No need to uninstall first.
- WireSock Secure Connect Free is intended for personal, educational and nonprofit use. Review terms for your deployment. Third-party binaries and drivers are not included.

## Use

Click the tray W. Use + to import a standard .conf or export ZIP, the switch to connect, or the row to edit startup, routing or remove a profile. Different profiles can use nonoverlapping native routes. Overlapping routes or addresses show a warning. A confirmed switch disconnects the previous managed tunnel before connecting the next one and may leave traffic direct if the second connection fails. External and multiple conflicts require manual resolution. Only one WireSock app tunnel is supported and it cannot run alongside native tunnels here.

Select Original to retain the source AllowedIPs, Networks for include/bypass CIDRs, Apps for include/bypass executable paths. Disconnect and disable startup before switching between native and app routing or editing native routes. App routing requires one peer. Use Browse for executables absent from the Start menu and App Paths scan. Child processes may need individual selection. App startup requires WG Tray launch at sign-in. Native service startup is available after first enrollment. Enrollment, boot and privileged changes use UAC. The tray never requires elevation for ordinary delegated service start/stop.

The popup sizes itself to the list. Use mouse wheel or Page Up / Page Down for long lists and Escape to go back. The logo changes with state. Address, route, availability, resume, opening the popup and local actions drive refresh. There is no permanent five-second loop. A change made externally inside WireSock that raises no network event may only be detected on reopening. WireSock status parsing requires recognized English CLI output. Unknown output prevents unsafe toggles.

Settings > Show public IP uses ip-api.com over plain HTTP with a local rate limit and server backoff. The displayed IP is the desktop process's public IP, not proof of any individual application's route. City and country are estimates. Check DNS, IPv6 and per-app routing independently. The local profile at %LOCALAPPDATA%\WGTray\profiles.json uses current-user DPAPI for original config text. Do not share it. The original source .conf and temporary provisioning files contain secrets. Enrolled configs in %ProgramData%\WGTray\configs have restricted access. Keep your exports safe.

To remove, first disable startup and disconnect, remove enrolled native profiles, quit the tray and use Windows Installed apps. Uninstall preserves vendor dependencies and profile data.

## Source build and validation

Windows: Build.ps1 uses the built-in .NET Framework compiler, C# 5, and the supplied .ico. With NSIS 3 makensis.exe on PATH it also makes the installer. Linux cross-build: bash build.sh with Mono 6, libgdiplus, PowerShell 7, NSIS 3, Mono.Cecil 0.11.x (CECIL environment variable pointing to the DLL) and Microsoft.NETFramework.ReferenceAssemblies.net48 NuGet package 1.0.3 (NET48_REF pointing to its extracted build/.NETFramework/v4.8 directory). The cross-build additionally audits assembly, type and member references against that directory without host GAC fallback. The previews in dist are generated by the same drawing primitives as the popup. Source zip contains no VPN configs. Windows runtime, installer, UAC, upgrade/rollback and live tunneling require actual Windows validation. Do not treat this build as verified leak protection.

References
- https://wiresock.net/wiresock-secure-connect/download-wiresock-vpn-client/
- https://wiresock.net/documentation/wiresock-secure-connect/wiresock-connect-cli.html
- https://download.wireguard.com/windows-client/
- https://learn.microsoft.com/windows/package-manager/winget/install

- https://git.zx2c4.com/wireguard-windows/plain/docs/enterprise.md
