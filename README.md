# Remote LUKS unlock over Tailscale

A distribution-oriented project for bringing up a dedicated Tailscale identity
and a tightly restricted OpenSSH server **before the encrypted root filesystem
is unlocked**. The current backend targets Dracut with systemd-cryptsetup;
Ubuntu 26.04 is the primary reference platform, not a hard-coded product
boundary.

The administrator connects to TCP 22 over Tailscale, authenticates with a
public key, and enters the existing LUKS passphrase into systemd's pending
password prompt. The passphrase is not stored, no LUKS keyslot is added, and
the normal operating-system Tailscale identity is never copied into the
initramfs.

> [!WARNING]
> This changes the boot path of an encrypted machine. A broken initramfs can
> make the machine require local recovery. Read the threat model, keep an
> unchanged fallback kernel/initramfs, and perform the first boot with a local
> console available.

## Evidence and current validation status

The host-specific deployment from which this project was extracted completed a
real end-to-end boot and unlock on:

- Ubuntu 26.04 LTS
- Dracut 110 with systemd-cryptsetup
- wired Ethernet with DHCP
- Tailscale 1.102.x
- OpenSSH 10.x

That deployment proved pre-boot Tailscale connectivity on a nonstandard SSH
port, denial of an unrelated port, pinned SSH host key, public-key login,
forced-command restrictions, interactive LUKS unlock, clean switch-root,
return of the normal Tailscale identity, and healthy host/cluster services.

The exact sanitized, host-neutral commit in this repository has passed source
syntax, ShellCheck, credential/identifier leak checks, and CI. It has **not yet
been boot-tested on a second clean machine**. Its dynamic NIC-driver handling
and Dracut module number 56 are intentional generalizations of the tested
host-specific deployment. Until that independent boot test exists, this is a
reviewable reference/candidate implementation, not a guaranteed installer.
The public default is now standard SSH TCP 22; that exact port change is part
of the candidate configuration and has not yet had a separate physical boot.

The underlying test did not intentionally exercise a wrong passphrase, a real
Internet outage, a full power cycle, or booting the preserved fallback kernel.
Policy tests covered an unauthorized second device, but a second live device
was not used during the boot test.

See the [platform matrix](docs/platforms.md). Other Dracut distributions can
share the backend and contribute platform adapters, but they are not supported
until their complete boot boundary is reproduced. `initramfs-tools`, Dropbear,
Wi-Fi, bonded/VLAN interfaces, Secure Boot configurations, and TPM-bound unlock
remain separate engineering work.

## Architecture

```text
power on
   |
   v
unencrypted /boot loads Dracut initramfs
   |
   +-- systemd-networkd obtains wired DHCP
   +-- tailscaled uses a dedicated pre-boot state
   +-- sshd binds only to the pre-boot Tailscale IPv4 address:22
   |      public key only + forced command + no forwarding
   |
administrator: ssh root@server-unlock
   |
   v
systemd-tty-ask-password-agent receives the existing LUKS passphrase
   |
   v
root opens -> initrd services stop -> switch-root
   |
   v
normal operating system boots with its separate, unchanged Tailscale identity
```

The initramfs SSH account can run only:

- `unlock` (also the default for an interactive login)
- `status` (read-only early-boot diagnostics)

Everything else exits with status 126. Password login, PAM, agent/TCP
forwarding, tunnels, X11, user environment files, and shell access are disabled.

## Start here

1. Read [the threat model](docs/threat-model.md).
2. Check [the platform matrix](docs/platforms.md), then fill out the inventory
   and stop-gates in [installation.md](docs/installation.md).
3. Restrict the pre-boot node with a deny-by-default Tailscale policy, starting
   from [the policy example](docs/tailscale-policy.example.hujson).
4. Generate unique host-local SSH and Tailscale credentials. Never commit them.
5. Install and customize the Dracut backend and common configuration.
6. Build only the current initramfs and run every check in
   [testing.md](docs/testing.md).
7. Reboot only with local recovery available, then prove the complete boundary:
   Tailscale online, TCP 22 reachable from the authorized device and denied
   from an unauthorized device, public-key login, interactive unlock, clean
   switch-root, and healthy normal services.

This is deliberately a manual, reviewable rollout. The exact NIC, driver,
permanent MAC address, root login shell, LUKS topology, bootloader parameters,
and Tailscale policy must be measured on each machine.

## Repository layout

```text
backends/dracut/       shared Dracut backend
config/                distribution-neutral host configuration examples
platforms/             package, bootloader, and build adapters by distribution
docs/                  installation, security, testing, and operations
tools/                 non-destructive source/archive checks
```

Module number `56` follows Dracut's current recommendation that out-of-tree
modules use numbers 50-59. The module name is `remote-unlock`.

## Security summary

- The pre-boot Tailscale state and SSH host private key are embedded in the
  **unencrypted initramfs**. Anyone who can read `/boot` can clone them.
- Anyone who can modify `/boot` can replace the early boot environment and
  capture the passphrase unless your verified-boot design prevents it.
- Tailscale policy is a primary security boundary. Grants are additive; a broad
  existing grant can silently defeat a narrow unlock rule.
- A tagged Tailscale node normally has key expiry disabled. Remove the device
  and rotate the embedded state immediately if the server or `/boot` may be
  compromised.
- Tailscale connectivity does not replace SSH host-key verification.

See [SECURITY.md](SECURITY.md) for reporting vulnerabilities.

## Important implementation lessons

- OpenSSH rejects a valid key before authentication if the root account's
  configured login shell is missing from the initramfs. This module discovers
  and installs the actual root shell; the extracted-initramfs SSH test verifies
  it again.
- `lsinitrd` proves presence, not usability. The test procedure starts the
  OpenSSH binary from an extracted initramfs chroot and verifies both an allowed
  and a forbidden command.
- `tailscale ping` is not proof that a TCP grant works. Test the real TCP port
  and keep policy tests alongside the grant.
- Searching every extracted file for the generic `tskey-auth-` marker produces
  false positives in vendor Tailscale binaries. Check unexpected files and your
  actual one-time key separately.

## Upstream references

- [Tailscale grants syntax](https://tailscale.com/docs/reference/syntax/grants)
- [Tailscale auth keys](https://tailscale.com/docs/features/access-control/auth-keys)
- [Tailscale tags](https://tailscale.com/docs/features/tags)
- [Tailscale node key expiry](https://tailscale.com/docs/features/access-control/key-expiry)
- [Dracut out-of-tree module guidance](https://dracut-ng.github.io/dracut/developer/modules.html)
- [Dracut manual and `lsinitrd`](https://dracut-ng.github.io/dracut/man/dracut.8.html)

## Contributing

Issues and pull requests are welcome. Please read [CONTRIBUTING.md](CONTRIBUTING.md).
Claims of support for another distribution or boot stack need reproducible test
evidence; a successful build alone is not an end-to-end result.

## License

[MIT](LICENSE)
