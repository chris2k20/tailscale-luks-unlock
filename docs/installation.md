# Installation runbook

This is a gate-based rollout, not a universal installer. Record the measured
values for the target host and stop when a gate is not satisfied.

## 0. Safety gates

Do not continue unless all of the following are true:

- the host uses Ubuntu 26.04, Dracut, and systemd-cryptsetup;
- the encrypted root can be unlocked locally with the existing passphrase;
- a working local or out-of-band console will be available for the first boot;
- an older, known-good kernel and initramfs remain selectable in GRUB;
- `/boot` has enough free space for a new initramfs;
- the machine has a wired interface that works with DHCP during early boot;
- Secure Boot implications have been understood for this exact machine;
- the normal Tailscale node and the pre-boot node will use different state files;
- no reboot will occur while important work is running.

Never add the LUKS passphrase, an auth key, a private SSH key, or a Tailscale
state file to Git, logs, chat, shell arguments, or issue reports.

## 1. Inventory the machine

Run the following read-only checks on the target and save non-secret results in
your own change record:

```bash
hostnamectl
uname -a
cat /etc/os-release
lsblk -o NAME,TYPE,FSTYPE,UUID,SIZE,MOUNTPOINTS
findmnt
cat /etc/crypttab
cat /etc/fstab
cryptsetup luksDump /dev/REPLACE_WITH_LUKS_DEVICE

bootctl status || true
efibootmgr -v || true
mokutil --sb-state || true
ls -lh /boot/vmlinuz-* /boot/initrd.img-*
sha256sum /boot/initrd.img-*
df -h /boot

ip -brief link
ip -brief address
ip route
networkctl status
ethtool -i REPLACE_WITH_INTERFACE

tailscale version
tailscale status
tailscale debug prefs

command -v update-initramfs dracut lsinitrd
dpkg -l | grep -E 'dracut|initramfs-tools|cryptsetup|openssh|tailscale'
getent passwd root
```

Record at least the current kernel, fallback kernel, LUKS device/UUID, physical
interface, permanent MAC address, kernel driver, root login shell, normal
Tailscale identity, and intended unlock identity.

## 2. Make and verify a recovery backup

Back up `/boot` and the relevant boot, Dracut, crypttab, fstab, SSH, firewall,
and Tailscale configuration to storage protected by the encrypted root volume.
Generate `SHA256SUMS` and actually run `sha256sum -c` against it. Do not include
the backup or its secrets in this repository.

Keep the hash of the fallback initramfs. Later, prove it did not change.

## 3. Establish the Tailnet boundary first

Start with [tailscale-policy.example.hujson](tailscale-policy.example.hujson),
merge it into the complete existing policy, and replace every placeholder.

Tailscale grants are additive. A broad existing rule such as `*` to `*:*`
still grants access even if a narrow unlock rule is added. Remove or narrow
that rule without breaking required production access.

Before provisioning the unlock identity, policy tests must prove:

- the designated administrator can reach the unlock tag on TCP 9726;
- the same administrator cannot reach TCP 22;
- a second device cannot reach TCP 9726;
- the unlock tag cannot initiate connections to normal nodes or subnets.

## 4. Install host-independent files

Install the additional network module and create protected directories:

```bash
sudo apt-get update
sudo apt-get install dracut-network
sudo install -d -m 0700 /etc/remote-luks-unlock
sudo install -d -m 0700 /var/lib/tailscale-initramfs
```

From a checked-out copy of this repository on the server:

```bash
sudo install -d -m 0755 /usr/lib/dracut/modules.d/56remote-unlock
sudo install -m 0755 dracut/56remote-unlock/module-setup.sh \
  dracut/56remote-unlock/remote-luks-dispatch.sh \
  dracut/56remote-unlock/start-remote-unlock-sshd.sh \
  /usr/lib/dracut/modules.d/56remote-unlock/
sudo install -m 0644 dracut/56remote-unlock/*.service \
  /usr/lib/dracut/modules.d/56remote-unlock/
sudo install -m 0644 config/sshd_config \
  /etc/remote-luks-unlock/sshd_config
sudo install -m 0644 config/90-remote-luks-unlock.conf \
  /etc/dracut.conf.d/90-remote-luks-unlock.conf
```

Do not copy the example network/build files unchanged.

## 5. Create host-specific, non-secret configuration

Copy `config/build.conf.example` to
`/etc/remote-luks-unlock/build.conf` and set the exact driver returned by
`ethtool -i`. Only letters, digits, `_`, and `-` are accepted.

Copy `config/20-remote-unlock.network.example` to
`/etc/remote-luks-unlock/20-wired.network` and set the physical interface's
permanent MAC address. Matching by permanent MAC is more stable than assuming
an interface name.

Set both files to root ownership and mode 0644.

Review the GRUB example and merge `rd.neednet=1` with existing kernel
parameters; never overwrite an existing `GRUB_CMDLINE_LINUX` blindly. Install
the reviewed result as `/etc/default/grub.d/90-remote-luks-unlock.cfg`.

## 6. Create dedicated SSH material

Choose exactly one approved administrator public key and verify its fingerprint:

```bash
ssh-keygen -lf /path/to/approved-admin-key.pub
sudo install -m 0600 /path/to/approved-admin-key.pub \
  /etc/remote-luks-unlock/authorized_keys
sudo ssh-keygen -q -t ed25519 \
  -C 'preboot remote-unlock host key' \
  -f /etc/remote-luks-unlock/ssh_host_ed25519_key -N ''
sudo ssh-keygen -lf /etc/remote-luks-unlock/ssh_host_ed25519_key.pub
```

Record the host-key fingerprint out of band. The first remote connection must
verify it; `StrictHostKeyChecking=no` is not acceptable for the unlock path.

## 7. Provision a separate Tailscale state

In the Tailscale admin console, create a short-lived, one-off, non-ephemeral
auth key carrying only the unlock tag. A one-off key is automatically revoked
after use. A tagged device normally has node-key expiry disabled, so loss or
cloning of this state requires explicit device removal and rotation.

Hash the normal state before starting:

```bash
sudo sha256sum /var/lib/tailscale/tailscaled.state
```

Start a second daemon in userspace mode so it does not disturb the normal
`tailscale0` interface. Read the auth key without putting it in shell history or
the process list:

```bash
sudo install -d -m 0700 /run/tailscale-initramfs-provision
sudo install -d -m 0700 /var/lib/tailscale-initramfs
sudo bash -c 'umask 077; IFS= read -r -s -p "Auth key: " key; printf "\n" >&2; printf "%s\n" "$key" > /run/remote-unlock-authkey; unset key' \
  </dev/tty

sudo /usr/sbin/tailscaled \
  --state=/var/lib/tailscale-initramfs/tailscaled.state \
  --socket=/run/tailscale-initramfs-provision/tailscaled.sock \
  --tun=userspace-networking \
  >/run/tailscale-initramfs-provision/tailscaled.log 2>&1 &
provision_pid=$!

sudo /usr/bin/tailscale \
  --socket=/run/tailscale-initramfs-provision/tailscaled.sock up \
  --auth-key=file:/run/remote-unlock-authkey \
  --hostname=REPLACE_WITH_HOST_UNLOCK \
  --advertise-tags=tag:luks-unlock \
  --accept-dns=false --accept-routes=false --ssh=false --netfilter-mode=off

sudo rm -f /run/remote-unlock-authkey
sudo kill "$provision_pid"
wait "$provision_pid" || true
sudo rm -rf /run/tailscale-initramfs-provision
unset provision_pid
```

The command intentionally avoids putting the key into an argument and disables
terminal echo while it is entered. Alternatively transfer a mode-0600 file over
an already authenticated channel and delete both copies immediately.

Verify the new state is mode 0600, reports the intended hostname/tag/IP through
a temporary userspace daemon, and is a different file from the normal state.
Re-run the normal-state hash and confirm it is unchanged. Ensure no temporary
daemon or auth-key file remains. In the admin console, verify the tag and key
expiry status.

## 8. Validate configuration and build one initramfs

Run the repository checks and the local OpenSSH configuration test:

```bash
sudo tools/validate-source.sh
sudo /usr/sbin/sshd -t -f /etc/remote-luks-unlock/sshd_config
```

Render GRUB to a temporary file before replacing the active configuration:

```bash
sudo grub-mkconfig -o /run/grub.cfg.remote-unlock-test
sudo grub-script-check /run/grub.cfg.remote-unlock-test
grep -m1 -E '^[[:space:]]*linux[[:space:]]' /run/grub.cfg.remote-unlock-test
sudo update-grub
```

Build only the current kernel, preserving the fallback image:

```bash
current_kernel=$(uname -r)
sudo update-initramfs -u -k "$current_kernel"
unset current_kernel
```

Do not use `-k all` while the older fallback is your recovery path.

## 9. Prove the generated artifact

Complete every static and extracted-chroot check in [testing.md](testing.md).
Confirm again that the fallback initramfs hash is unchanged.

## 10. Controlled first boot

Before rebooting, inventory active sessions, jobs, virtual machines,
containers, and cluster workloads. Obtain explicit approval for any known
interruption. Keep the local console open and the existing LUKS passphrase
available.

From the designated administrator device, watch for the unlock node, then:

```bash
ssh-keygen -R '[REPLACE_WITH_UNLOCK_NAME]:9726'
ssh -p 9726 root@REPLACE_WITH_UNLOCK_NAME status
ssh -p 9726 root@REPLACE_WITH_UNLOCK_NAME
```

Compare the presented fingerprint with the separately recorded fingerprint.
Enter the existing LUKS passphrase only at the systemd prompt.

After switch-root, prove that the pre-boot node went offline, the normal node
came online with its original state, the root filesystem is mounted, systemd
is healthy, and application/cluster services recovered. Document actual
outputs and timings, including any failed attempts.
