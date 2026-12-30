# WG Tray release owner kit · Linux 0.4.4

The simplest setup uses a public GitHub Releases repository for the two Linux archives and the small stable.json envelope. Private source code can stay in a separate repository. Anyone can download public assets, including the source in these Linux archives. For private distribution, serve all files over a restricted HTTPS network accessible to clients. No GitHub token belongs in WG Tray.

An optional alternative uses an HTTPS subdomain on OVH for just stable.json and GitHub for the assets. The workstation signs each release. The web server has no signing credentials, database or update daemon. No publish, DNS change or deployment has been performed. The owner chooses and provisions the release repository or server separately.

## Check the tools locally

Run python3 test-feed.py on Linux with Python 3.10+ and OpenSSL. It generates a temporary test key and tests both target types with a simulated HTTPS transport. The copy of wg-tray-update-check in this kit is for this test. Each Linux installer includes the checker for its own platform.

## One-time release identity

Run on a trusted Linux workstation. Use an encrypted key, keep an offline backup, never put the private file in the release directory, Git repository, CI logs or web root. The following commands refuse to overwrite a previously created signing directory.

~~~bash
set -eu
umask 077
KEYDIR="$HOME/.wgtray-release"
mkdir -m 700 "$KEYDIR"
openssl genpkey -algorithm RSA -aes-256-cbc -pkeyopt rsa_keygen_bits:3072 -out "$KEYDIR/private.pem"
openssl pkey -in "$KEYDIR/private.pem" -pubout -out "$KEYDIR/release-public.pem"
sha256sum "$KEYDIR/release-public.pem"
~~~

Provide users the public PEM and fingerprint via an independent trusted channel. There is no production signing key in this kit. To rotate it, repeat the trusted public-key installation on each device.

## Sign and publish

Create a clean assets directory. Put wg-tray-0.4.4.tar.gz and wg-tray-mint-0.4.4.tar.gz in it. The optional WG-Tray-0.4.4-Setup-x64.exe gets a hash in the same manifest. Windows 0.4.4 still uses its existing manual installer/hash flow and does not read stable.json. Set REPO to a public release repository you control. The commands below assume the shell is in this kit, the assets directory is alongside it, gh is logged in and the repository already exists with a default branch. The release step is a deliberate public action.

~~~bash
V=0.4.4
REPO=OWNER/REPOSITORY
A=../assets
python3 sign-release.py "$V" "https://github.com/$REPO/releases/download/v$V" "$A" "$HOME/.wgtray-release/private.pem"
gh release create "v$V" --repo "$REPO" --latest --title "WG Tray $V" --notes "Linux release" "$A/wg-tray-$V.tar.gz" "$A/wg-tray-mint-$V.tar.gz" "$A/stable.json"
~~~

If including the Windows installer, add its path to the release command as well. Never replace an asset after signing. The URL in each record points to the exact version tag. Renew stable.json before its 90-day expiry, even without a new version. Expired feeds fail closed. For an immutable release repository, distribute the refreshed envelope via OVH or publish a new release. For the OVH variant serve stable.json at a stable HTTPS URL with a short cache duration, for example https://updates.example.org/wg-tray/stable.json. Publish the envelope last, after testing all asset URLs.

## Connect a Linux desktop

Run as a normal user after authenticating the public key. Replace OWNER and REPOSITORY, or supply your OVH URL. Compare the fingerprint printed by the script with the owner's trusted copy before accepting.

~~~bash
./enable-feed.sh https://github.com/OWNER/REPOSITORY/releases/latest/download/stable.json ./release-public.pem
~~~

Open Settings > Check updates. A client on the same release sees no newer version. A newer release enables Download. The checker verifies a signed, expiring envelope and the SHA-256 of the platform archive. It saves an archive under Downloads without executing it or replacing an existing file. Extract it into a fresh directory, review the installer and run ./install.sh as your normal desktop user. The desktop does not poll. The signature authenticates the release metadata and file digest. It does not provide platform code signing, automatic installation or protection against withholding fresh updates before expiry.

Disable this channel by removing only /etc/wg-tray/feed-url and /etc/wg-tray/release-public.pem. Neither file belongs to /etc/wireguard. The optional future package-manager solution would require distribution-specific builds, signed APT metadata for Mint and signed RPMs and repository metadata for Fedora.
