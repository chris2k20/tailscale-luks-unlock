# Backends

A backend owns the early-boot runtime: initramfs build integration, network
startup, Tailscale daemon lifecycle, restricted OpenSSH lifecycle, the LUKS
password-agent bridge, and switch-root cleanup.

The only current backend is `dracut/`. It requires Dracut, systemd in the
initramfs, systemd-cryptsetup password requests, and systemd-networkd. An
`initramfs-tools`, mkinitcpio, or non-systemd implementation belongs in a
separate backend and must preserve the same threat-model constraints and test
boundary rather than wrapping the Dracut scripts superficially.
