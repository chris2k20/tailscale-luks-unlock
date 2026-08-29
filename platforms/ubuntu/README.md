# Ubuntu 26.04 adapter

Status: **primary reference with a qualification**. The host-specific
predecessor completed a real Dracut/Tailscale/OpenSSH/LUKS boot and service
recovery on Ubuntu 26.04. The generalized public backend, including its default
TCP 22 configuration, still needs an independent boot on a clean machine.

Use this adapter only when inspection proves the machine uses Dracut and
systemd-cryptsetup. Ubuntu installations using `initramfs-tools` need a
different backend.

## Packages and paths

The reference required `dracut-network` in addition to already installed
Dracut, cryptsetup, OpenSSH server, Tailscale, and iproute tools:

```bash
sudo apt-get update
sudo apt-get install dracut-network
```

Re-run the inventory in [installation.md](../../docs/installation.md). On the
reference system, `update-initramfs` was a Dracut-aware wrapper; verify that on
the target rather than inferring it from the command name:

```bash
command -v update-initramfs dracut lsinitrd
dpkg -l | grep -E 'dracut|initramfs-tools|cryptsetup|openssh|tailscale'
```

## GRUB

Review `90-remote-luks-unlock-grub.cfg.example`. Merge `rd.neednet=1` with all
existing `GRUB_CMDLINE_LINUX` parameters. Do not copy the example over an
existing value blindly.

Install the reviewed file as
`/etc/default/grub.d/90-remote-luks-unlock.cfg`, then render to a temporary file
before updating the active configuration:

```bash
sudo grub-mkconfig -o /run/grub.cfg.remote-unlock-test
sudo grub-script-check /run/grub.cfg.remote-unlock-test
grep -m1 -E '^[[:space:]]*linux[[:space:]]' /run/grub.cfg.remote-unlock-test
sudo update-grub
```

The example keeps the recovery menu visible for five seconds. Confirm both the
current and fallback kernel/initramfs remain present in the rendered menu.

## Build exactly one image

Preserve the known-good fallback and update only the running kernel:

```bash
current_kernel=$(uname -r)
sudo update-initramfs -u -k "$current_kernel"
sudo lsinitrd "/boot/initrd.img-$current_kernel" >/dev/null
unset current_kernel
```

Do not use `-k all` while an unchanged fallback image is the recovery path.
Continue with the complete [artifact test](../../docs/testing.md), then compare
the fallback image hash with the pre-change value.

## Known reference-environment warnings

- Early Tailscale could warn that systemd-resolved's D-Bus API was unavailable
  even with Tailnet DNS disabled; control-plane connectivity still had to be
  proven rather than assumed.
- `tailscaled --cleanup` could warn about missing iptables helpers during
  switch-root; the only acceptable result was proof that the pre-boot daemon
  stopped and the normal network stack recovered cleanly.
