# Security

Never put WireGuard exports, private or preshared keys, release signing keys, account tokens, personal IP addresses or raw diagnostic logs into public issues or pull requests. Use synthetic profiles and documentation-only addresses.

If you discover a security problem, use GitHub's private vulnerability reporting option when available. If it is unavailable, ask the maintainer to arrange a private channel without disclosing details publicly.

Run the tray as a regular user. Review configuration hooks and privileged changes before approving them. Do not disable UAC, driver signature enforcement or Polkit to work around an installation error.

A split tunnel must be tested with the actual application, its child processes, DNS, IPv6 and network interruptions. A desktop IP check cannot establish which route an application used.
