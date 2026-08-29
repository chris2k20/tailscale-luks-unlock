# Testing the real boot artifact

A successful Dracut build is not proof that remote unlock works. Test the
generated initramfs and then the actual boot boundary.

## 1. Source checks

```bash
sudo tools/validate-source.sh
```

The script checks shell syntax, required hardening directives, file modes, and
obvious credential filenames. Run ShellCheck as well when available.

## 2. Archive contents

```bash
kernel=$(uname -r)
initrd=REPLACE_WITH_PLATFORM_INITRAMFS_PATH
test -r "$initrd"
sudo lsinitrd -m "$initrd"
sudo lsinitrd "$initrd" > /run/remote-unlock-lsinitrd.txt
```

Prove the archive contains:

- `remote-unlock`, `systemd-networkd`, `systemd-resolved`, and
  `kernel-network-modules`;
- the measured NIC driver and `tun` (or proof that it is built into the kernel);
- `tailscale`, `tailscaled`, `sshd`, the required OpenSSH helper, the root login
  shell, `systemd-tty-ask-password-agent`, `ip`, and `ss`;
- both units and their `sysinit.target.wants` links;
- the dedicated Tailscale state, host key, exactly approved public key, and
  network file;
- no normal `/var/lib/tailscale/tailscaled.state`.

Do not paste the archive listing into a public issue: metadata can expose
identities and fingerprints.

## 3. Extracted archive checks

Use an absolute initramfs path. Extract under `/run`, because it is normally
memory-backed and disappears at reboot:

```bash
extract=$(sudo mktemp -d /run/remote-unlock-initrd.XXXXXX)
sudo sh -c 'cd "$1" && lsinitrd --unpack "$2"' sh "$extract" "$initrd"

sudo systemd-analyze verify --root="$extract" \
  tailscaled-initramfs.service remote-unlock-sshd.service
sudo sh -n "$extract/usr/local/sbin/start-remote-unlock-sshd"
sudo sh -n "$extract/usr/local/sbin/remote-luks-dispatch"
sudo ssh-keygen -lf "$extract/etc/ssh/ssh_host_ed25519_key.pub"
sudo ssh-keygen -lf "$extract/root/.ssh/authorized_keys"

root_shell=$(sudo awk -F: '$1 == "root" { print $7; exit }' \
  "$extract/etc/passwd")
sudo test -x "$extract$root_shell"
```

Compare both fingerprints with the approved records. Verify file ownership and
modes. Confirm the embedded state is the dedicated state, not the normal one.

The literal string `tskey-auth-` exists in vendor Tailscale binaries, so a
recursive marker match is not by itself evidence of a leaked auth key. Search
non-vendor files and, if retained securely for the duration of the rollout,
search for the exact one-time key. Delete that key regardless.

## 4. Run OpenSSH from the extracted initramfs

This catches missing shells and shared libraries that a host-side `sshd -t`
misses. The helper requires root, an unused local TCP port, and the private key
matching the public key embedded in the initramfs:

```bash
sudo tools/test-extracted-sshd.sh \
  --initrd "$initrd" \
  --identity /path/to/approved-admin-private-key
```

The helper bind-mounts `/dev` because `/run` is often mounted `nodev`, creates
the runtime directory normally supplied by systemd, starts the extracted sshd
on loopback port 19726, proves `status` succeeds, and proves `uname` is rejected
with exit status 126. The high loopback port avoids colliding with the host's
normal SSH service; it does not change the shipped pre-boot default of TCP 22.
The helper cleans up its listener, mount, and extraction tree.

## 5. Tailscale state check

Using a copy of the extracted state, start a temporary `tailscaled` with
`--tun=userspace-networking` and a temporary socket. Verify it reaches
`Running`, has the intended hostname and only the intended tag, has no accepted
routes/DNS/exit node/Tailscale SSH, and does not modify the normal state.

Always stop the temporary daemon and remove its copied state/runtime directory.

## 6. Real boot matrix

The first real boot is mandatory. Capture timings and results for:

| Boundary | Required result |
|---|---|
| pre-boot Tailscale identity | online |
| administrator to TCP 22 | reachable |
| administrator to an unrelated TCP port | denied/timeout |
| second Tailnet device to TCP 22 | denied |
| SSH host key | exact pinned fingerprint |
| approved public key | accepted |
| forbidden command | exit 126 |
| interactive prompt | existing LUKS passphrase accepted |
| switch-root | pre-boot services stop cleanly |
| normal Tailscale identity | returns unchanged |
| root filesystem/systemd | mounted and healthy |
| application/cluster boundary | actually healthy |

Also test a wrong passphrase, a real network outage, and a fallback-kernel boot
when your recovery plan permits. If a case is not tested, say so explicitly.
