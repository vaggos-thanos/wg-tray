# WG Tray

A native desktop tray for switching WireGuard tunnels and choosing which applications or networks use them. WG Tray works with existing profiles on Windows, Fedora KDE and Linux Mint.

**0.5.1 · Preview** — This repository contains the source and build scripts. Verify routing on your machine before relying on it for sensitive traffic.

| Platform | Desktop | Backend | Build and installation |
| --- | --- | --- | --- |
| Windows 10 and 11 x64 | WinForms on .NET Framework 4.8 | WireGuard for Windows, WireSock for app routing | [Windows guide](windows/README.md) |
| Fedora x86_64 | KDE Plasma 6 widget | wg-quick, systemd and nftables | [Fedora guide](linux/fedora/README.md) |
| Linux Mint 22.x amd64 | Qt 6 tray | wg-quick, systemd and nftables | [Mint guide](linux/mint/README.md) |

## What's new in 0.5.1

**Settings → Updates → Download & install** runs the verified upgrade inside WG Tray. On Windows choose **Update WG Tray** in Settings. Approve the normal system prompt. Windows relaunches the tray, Mint offers **Restart WG Tray** and Fedora KDE offers **Reload Plasma** or **Later**. Installation does not change saved profiles or request tunnel restarts.

If you are running 0.5.0 or earlier, install this release once through the previous download flow. The new button appears when a newer stable release is available to 0.5.1. Custom Linux source channels keep their download-only behavior.

## 0.5.0

- Open a tunnel to see transfer rates, recent traffic and the last handshake where available. Closing the popup stops periodic traffic sampling.
- Use Settings to change the theme, hide your public IP on screen or turn off IP lookup. Masking alone keeps the lookup enabled.
- Reconnect a managed tunnel from its detail view. WG Tray checks for routing conflicts again before bringing it back up. Traffic may use the regular network during restart. Check the final state if a restart fails.
- On Linux, search by application name, desktop ID or source. Use **+ Executable** to add an AppImage. Read the limitations below before choosing an app.

## Downloads

[Website](https://wgtray.vaggos.dev) · [GitHub Releases](https://github.com/vaggos-thanos/wg-tray/releases/latest) · [Verification](release/README.md)

Choose the x64 Windows setup, the Fedora 44 KDE RPM or the Linux Mint 22.x DEB. From 0.4.5, check for updates in Settings. Users on 0.4.4 and earlier should install 0.5.1 manually once.

## Get started from source

Clone this repository and run the relevant commands from its root. Review the build and install scripts first. They install dependencies and request administrator approval when needed.

**Windows** — Run the following in Windows PowerShell 5.1. Install NSIS 3 and put makensis.exe on PATH to generate the installer. The build uses the .NET Framework compiler. Run the generated installer as a normal user.

~~~powershell
cd windows
.\Build.ps1
.\dist\WG-Tray-0.5.1-Setup-x64.exe
~~~

**Fedora KDE or Linux Mint** — Choose the appropriate directory and run the installer as your desktop user. The installer builds and tests a local RPM or DEB. It keeps existing profiles in /etc/wireguard.

~~~bash
cd linux/fedora  # use linux/mint on Linux Mint
./install.sh
~~~

## Using app routing

- On Windows, open **Routing → Apps** and choose the executable paths. **Apply & reconnect** restarts the WireSock connection once. Traffic can use the regular network during this gap.
- On Linux, **Apply apps** edits the launch list without restarting the tunnel. Close existing instances, then use **Run** in WG Tray. Removed applications should be started normally. Selecting a name does not reroute running processes. Flatpak and Snap launchers are detected but unsupported for routed launch in this version.
- Multiple native tunnels can coexist when address ranges, routes and DNS settings are compatible. Review conflict warnings. A running interface alone does not establish a successful handshake.

## Privacy and limitations

Public IP lookup sends requests to ip-api.com over plain HTTP. Turn it off in Settings if you prefer. The displayed IP belongs to the tray process. Check DNS, IPv6 and per-app routing independently. WG Tray does not guarantee leak protection.

Treat configurations as secrets. Only import trusted profiles. Linux wg-quick hooks can execute privileged commands. See [security guidance](SECURITY.md) before sharing diagnostics.

Opening the tray checks https://updates.vaggos.dev/stable.json at most once a day. Disable daily checks in Settings. Clients verify the signed manifest and download digest. Installation requires user action. The EXE, RPM and DEB do not carry separate publisher signatures.

## Development

See [CONTRIBUTING.md](CONTRIBUTING.md) for offline tests and integration checks. Native platform installation, VPN routing and recovery need real-machine testing.

## License

WG Tray is distributed under the [MIT license](LICENSE). It is an independent project. WireGuard and WireSock are third-party products with their own terms. Their drivers and installers are not included. The WG Tray icon is generated from the project's own artwork.
