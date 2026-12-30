# WG Tray releases

[Download](https://wgtray.vaggos.dev/) · [All versions](https://github.com/vaggos-thanos/wg-tray/releases) · [Signed feed](https://updates.vaggos.dev/stable.json)

## Verify a download

The public key in this directory has the following SHA-256 fingerprint, calculated over the exact PEM bytes including LF endings.

~~~text
f89c52d10137996547742fc2bc77c028fe93f6659787076f955e2e9b085378e6
~~~

Compare the fingerprint with an independent trusted copy. From a trusted checkout, use Python 3 and OpenSSL. Keep the downloaded filename unchanged.

~~~sh
python3 release/verify.py ~/Downloads/WG-Tray-0.5.1-Setup-x64.exe
python3 release/verify.py ~/Downloads/wg-tray-mint_0.5.1_amd64.deb
python3 release/verify.py ~/Downloads/wg-tray-0.5.1.fc44.x86_64.rpm
~~~

The verifier checks the signed manifest and compares the SHA-256 digest. For an offline check use `--manifest /path/to/stable.json` from the same release before it expires. SHA256SUMS also helps detect accidental damage. The executable lacks an Authenticode signature and the DEB and RPM do not carry separate publisher signatures. Never disable UAC, driver signing or SmartScreen.

## Desktop updates

Install 0.5.1 manually once if upgrading from 0.4.4 or earlier. Opening the tray triggers one automatic check per 24 hours at most. Settings provides a switch and manual check. The feed receives a normal HTTPS request, including the public IP of the tray process. No profile contents are sent.

For the first upgrade to 0.5.1 use the previous installer or download action. Starting with 0.5.1, **Download & install** verifies a fresh stable manifest and package digest. On Windows, WG Tray also checks installer identity and version, requests UAC and waits for the replacement UI to start. Setup in tray mode verifies existing vendor requirements. Run the standalone setup for prerequisite repair.

Linux sends the signed envelope and bounded package bytes to the installed helper through a pipe. The administrator stage independently verifies the pinned key, release version, target and bytes, then uses a private staging directory and the native package manager. Both stages check the installed version. The package transaction can require network access. No changes to the authentication policy or unattended installs are needed.

Run `python3 release/test-feed.py release/wg-tray-update-check linux/*/tools/wg-tray-update-check` for offline validation, including a simulated Polkit and package-manager handoff.

The optional custom Linux channel still supports the original tarball format. Use `enable-feed.sh` with a trusted HTTPS feed and public key. If either override file exists in /etc/wg-tray, the bundled key is not used. Restore the default by moving both override files out of that directory. The offline signing tool is for a separate, owner-managed channel.

## Publishing

The build workflow tests PRs on GitHub-hosted machines with read-only repository access. Do not register a permanent LAN runner on this public repository. To cut a release, update release/VERSION, the matching package and app versions, tests and release/NOTES.md together. Review before merging to main. An unpublished version on main triggers publication after all three builds pass. Reruns preserve existing versions.

The publish job uses a short-lived GitHub OIDC token with an audience bound to the exact release request. The Cloudflare Worker verifies the issuer, repository and owner IDs, branch, workflow, event, runner and request digest. It signs a fixed set of release URLs and hashes with RSA-3072 and SHA-256. The private key is a Worker secret. Protect write access to main, the workflow, and the Cloudflare account. There is no exported backup of the initial signing key. Rotate by delivering a trusted app update containing a new public key before retiring the old one.

Run `python3 release/test-feed.py` and `node web/test.mjs` for offline tests. Run `python3 release/check-live.py` for a read-only public check. To deploy website changes, bundle the source with `python3 web/bundle.py` and upload the resulting ES module to the existing wg-tray-public Worker, preserving its RELEASE_RSA secret and custom domains. Release links update automatically after verification.

## Expiry and recovery

The manifest lasts 90 days. The scheduled job on the 1st and 15th checks whether less than 45 days remain. It verifies the current signature, version and GitHub asset digests before signing exactly the same files again. Only the supplementary renewal.json is replaced. The original signed envelope and packages stay unchanged. The Worker accepts a renewal only for the same version and identical asset records. An expired feed fails closed. Check scheduled Actions after periods of inactivity. If renewal has lapsed, or immutable releases prevent a new attachment, publish a new tested version.
