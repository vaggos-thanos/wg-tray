#!/usr/bin/env bash
set -euo pipefail
if [[ $# != 2 || $1 != https://* || $1 =~ [[:space:]] || ! -f $2 ]]; then
  echo "Usage: ./enable-feed.sh HTTPS_STABLE_JSON_URL trusted-release-public.pem" >&2
  exit 2
fi
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
openssl pkey -pubin -in "$2" -pubout -out "$work/release-public.pem"
printf '%s\n' "$1" > "$work/feed-url"
sha256sum "$work/release-public.pem"
echo "Check the public key fingerprint against a trusted copy before continuing."
read -r -p "Type TRUST to configure this channel: " choice
[[ $choice == TRUST ]] || exit 1
sudo install -d -o root -g root -m 0755 /etc/wg-tray
sudo install -o root -g root -m 0644 "$work/release-public.pem" "$work/feed-url" /etc/wg-tray/
echo 'Channel configured. Open WG Tray > Settings > Check updates.'
