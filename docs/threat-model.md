# Threat model

## Goal

Permit one explicitly authorized administrator device to provide the existing
LUKS passphrase remotely, before root is mounted, without storing that
passphrase or modifying LUKS keyslots.

## Assets

- the LUKS passphrase and encrypted root data;
- the dedicated pre-boot Tailscale identity;
- the pre-boot SSH host private key;
- the administrator's SSH private key;
- availability of the machine and its recovery boot path;
- isolation of the rest of the Tailnet.

## Trust boundaries

1. Firmware, bootloader, kernel, and initramfs execute before encrypted root.
2. The physical network supplies DHCP and Internet reachability.
3. Tailscale authenticates the pre-boot node and enforces network policy.
4. OpenSSH authenticates the administrator key and protects the interactive
   passphrase channel.
5. systemd-cryptsetup owns the pending prompt and consumes the passphrase.

## Defended scenarios

- unsolicited LAN or Internet SSH access: sshd binds only to the Tailscale IP;
- Tailnet users outside the explicit policy: deny-by-default grant design;
- password guessing: password and keyboard-interactive SSH auth are disabled;
- remote shell expansion: a forced dispatcher permits only `unlock` and
  `status`; forwarding, tunnels, X11, environment, and user rc files are off;
- reuse of the normal OS identity: the initramfs has a separate state file;
- passphrase persistence by this project: it is read by systemd's password
  agent and is not written to disk by the dispatcher.

## Explicitly not defended

- **Read access to `/boot`:** the attacker can clone the embedded Tailscale
  state and SSH host key.
- **Write access to the boot chain:** without a correctly designed verified
  boot path, the attacker can replace the initramfs and capture the next
  passphrase.
- **Compromised administrator endpoint:** its SSH key and entered passphrase can
  be stolen.
- **Compromised Tailscale control plane/account:** policy or device identity can
  be changed.
- **Availability attacks:** DHCP, Internet, Tailscale, boot configuration, or
  the tagged node can be disrupted, requiring local recovery.
- **A vulnerability in bundled early-boot binaries:** Tailscale, OpenSSH,
  systemd, and their libraries become part of the initramfs attack surface.

## Credential lifecycle

The one-time auth key is only a provisioning credential and must be deleted
immediately after `tailscale up`. The resulting Tailscale state and SSH host
private key are long-lived credentials embedded in every rebuilt initramfs.

If `/boot`, the machine, a backup image, or either private credential may have
been exposed:

1. remove the pre-boot device from the Tailscale admin console;
2. deny its tag while rotating;
3. create a new one-off tagged auth key and new state;
4. generate a new SSH host key;
5. rebuild and re-test the current initramfs;
6. update the pinned host fingerprint on administrator devices;
7. investigate boot-chain integrity before entering a LUKS passphrase again.

## Policy caveat

Tailscale grants are additive. A narrow grant never overrides a broader grant.
The complete policy, including legacy ACLs/grants, must be reviewed. A
successful `tailscale ping` is not proof that TCP 9726 is allowed or that other
TCP ports are denied.
