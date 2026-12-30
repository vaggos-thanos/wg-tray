WG Tray 0.5.2

The tray checks the signed feed at startup and every 15 minutes while running, even with the popup closed. A yellow **!** marks an available update. Click **Update** on the home screen and approve the system prompt. Automatic checks never start installation. You can turn them off in Settings.

After a verified upgrade, only WG Tray relaunches on Windows and Mint. On Fedora KDE choose **Reload Plasma** or **Later**. WG Tray leaves tunnel services running.

From 0.5.1, use **Settings → Updates → Download & install** once (**Update WG Tray** in Windows Settings). On Mint click **Restart WG Tray** this time. From 0.5.0 or earlier use the previous installer or download action. Custom Linux source channels remain download-only.

Linux now supports routed launch of compatible Flatpaks in Include and Bypass modes. Quit the app completely, select it in **Routing → Apps**, choose **Apply apps**, then **Run** from WG Tray with the tunnel active. Starting it from the desktop does not use this routing group. Snap remains unsupported.

- **Windows 10/11 x64** · Run the EXE. The installer has no Authenticode signature. Keep SmartScreen and UAC enabled.
- **Fedora 44 KDE x86_64** · Install the RPM with dnf and reload Plasma.
- **Linux Mint 22.x amd64** · Install the DEB with apt and reopen WG Tray.
- The two tarballs contain the Linux source installers. Existing custom channels continue to work.

The signed manifest covers all five downloads. Check the [verification instructions](https://github.com/vaggos-thanos/wg-tray/tree/main/release). Package files have no separate publisher signature. This is preview software. Verify VPN routing, IPv6 and DNS on your machine before relying on it.
