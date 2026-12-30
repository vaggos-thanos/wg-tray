#!/usr/bin/env bash
set -euo pipefail
[[ $EUID -ne 0 ]] || { echo 'Run as regular user (not sudo).' >&2; exit 1; }
user=$(id -un)
[[ $user =~ ^[a-zA-Z_][a-zA-Z0-9_.-]*[$]?$ ]] || { echo 'Unsupported username; configure manually.' >&2; exit 1; }
rule=/etc/polkit-1/rules.d/49-wg-tray-mint-toggle.rules
if sudo test -e "$rule" || sudo test -L "$rule"; then echo "Rule already exists: $rule; refusing overwrite." >&2; exit 1; fi
printf 'Allow %s to start/stop existing root-owned WireGuard profiles without password? [y/N] ' "$user"
read -r answer
[[ $answer == y || $answer == Y ]] || exit 0
work=$(mktemp); trap 'rm -f -- "$work"' EXIT
cat > "$work" <<RULE
polkit.addRule(function(action, subject) {
    if (action.id === "dev.vaggos.wgtray.toggle" &&
        subject.user === "$user" && subject.local && subject.active) {
        return polkit.Result.YES;
    }
});
RULE
sudo install -o root -g root -m 0644 "$work" "$rule"
printf 'Installed toggle-only rule. Undo with sudo rm %s\n' "$rule"
