WG Tray 0.5.1 adds **Download & install** to the native tray. This release installs the new updater. If you are using 0.5.0, use its existing download or installer flow once. Look for **v0.5.1** in the footer.

- Future official updates recheck the signed release and SHA-256 and request normal system approval. Daily checks never initiate installation.
- Fedora KDE and Mint use the system package manager and confirm the installed version. Choose **Reload Plasma** on Fedora or **Restart WG Tray** on Mint when convenient.
- Windows updates use the existing installer without a second wizard. UAC stays enabled and the tray restarts after file verification. The standalone installer retains setup and repair options.
- Existing profiles and tunnel services are kept. Custom Linux source channels remain download-only.

- **Windows 10/11 x64** · Run the EXE. The installer has no Authenticode signature. Keep SmartScreen and UAC enabled.
- **Fedora 44 KDE x86_64** · Install the RPM with dnf and reload Plasma.
- **Linux Mint 22.x amd64** · Install the DEB with apt and reopen WG Tray.
- The two tarballs contain the Linux source installers. Existing custom channels continue to work.

The signed manifest covers all five downloads. Check the [verification instructions](https://github.com/vaggos-thanos/wg-tray/tree/main/release). Package files have no separate publisher signature. This is preview software. Verify VPN routing, IPv6 and DNS on your machine before relying on it.
