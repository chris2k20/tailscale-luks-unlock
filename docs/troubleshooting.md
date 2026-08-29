# Troubleshooting

## Unlock node never appears

Use the local console and inspect the initramfs journal. Common causes are a
missing NIC driver, an incorrect permanent MAC, no DHCP/Internet, missing
`rd.neednet=1`, a disabled/revoked Tailscale device, or a missing unit link.

Prove the physical interface has an address and route before debugging
Tailscale. Then inspect `tailscaled-initramfs.service`.

## Tailscale is online but TCP 9726 is closed

The SSH service waits for a `100.x` address before binding. Inspect
`remote-unlock-sshd.service`, `/run/sshd`, the effective sshd configuration,
and listening sockets. A connection refused immediately after Tailscale appears
can be the short startup gap; persistent refusal is a failure.

## `Permission denied (publickey)` with the correct key

Do not assume the key is wrong. OpenSSH validates the account before key
authentication. Check in the extracted initramfs:

- `root` exists in `/etc/passwd`;
- its configured shell exists and is executable;
- `/root`, `/root/.ssh`, and `authorized_keys` ownership/modes are strict;
- the required OpenSSH session helper and libraries exist;
- the offered key fingerprint exactly matches the embedded key.

A missing root login shell caused the first real failure of the reference
deployment even though a host-side SSH test passed.

## Chroot test fails on `/dev/null`

An extraction directory under `/run` can inherit a `nodev` mount. Bind-mount
the host `/dev` into the extracted tree for the test, and unmount it during
cleanup. Also create `/run/sshd`, which the real systemd unit creates through
`RuntimeDirectory=sshd`.

## `tailscaled --cleanup` warns about iptables

Early boot may not contain full iptables tooling. A cleanup warning was seen in
the tested environment while switch-root still completed. Treat it as a known
warning only after proving that the pre-boot daemon stopped, the initramfs
interface disappeared, and the normal network/Tailscale stack came up cleanly.

## systemd-resolved D-Bus warnings

An early-boot Tailscale daemon can warn that resolved's D-Bus API is unavailable
even with Tailnet DNS disabled. The tested environment still connected through
bootstrap resolution. Do not suppress the warning blindly; prove DNS/control
plane connectivity and keep it documented as an environment-specific result.

## `tailscale ping` succeeds despite a deny expectation

Tailscale discovery/TSMP reachability is not a TCP authorization test. Use
compiled policy tests and a real TCP connection attempt to the target port.
