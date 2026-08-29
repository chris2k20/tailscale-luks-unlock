# Security policy

## Reporting a vulnerability

Please do not open a public issue for a suspected vulnerability or for logs that
may contain credentials, private Tailnet data, host fingerprints, device names,
or boot metadata.

Use GitHub's private vulnerability reporting for this repository:

https://github.com/chris2k20/ubuntu-tailscale-luks-unlock/security/advisories/new

Include the affected commit, threat scenario, reproducible steps with all
secrets replaced, and any proposed mitigation. Do not send real auth keys,
Tailscale state files, SSH private keys, LUKS metadata dumps, or passphrases.

## Supported versions

Until tagged releases exist, only the current `main` branch receives security
fixes. The tested platform scope is documented in the README. Other platforms
must be treated as unverified.
