# Operations

## Routine unlock

1. Power on or reboot the machine through the approved operational process.
2. Wait for the dedicated unlock node to appear online.
3. Connect from the specifically allowed administrator device:

   ```bash
   ssh -p 9726 root@REPLACE_WITH_UNLOCK_NAME
   ```

4. Verify any changed host-key fingerprint out of band before proceeding.
5. Enter the existing LUKS passphrase at the systemd prompt.
6. Confirm the unlock node goes offline and the normal node/service boundary
   returns healthy.

Use `ssh -p 9726 root@REPLACE_WITH_UNLOCK_NAME status` for diagnostics without
starting the interactive password watcher.

## Before every reboot

Inventory active users, SSH sessions, package operations, jobs, VMs,
containers, agent processes, and cluster workloads. A reboot can destroy
in-process work even when storage is durable. Record named affected work and
obtain explicit approval before proceeding.

## After relevant upgrades

Re-run the complete artifact test after changes to:

- kernel or Dracut;
- Tailscale or OpenSSH;
- NIC/firmware/driver;
- root account shell;
- systemd/cryptsetup;
- bootloader/kernel parameters;
- Tailscale access policy or administrator identity.

Every initramfs rebuild embeds fresh copies of the host-local credentials and
binaries. Verify the output rather than assuming the previous test still
applies.

## Credential rotation

For a planned rotation, deny access to the old unlock node, provision a new
dedicated state with a new one-off tagged auth key, generate a new SSH host key,
rebuild the current initramfs, complete all static/chroot tests, then perform a
controlled boot. Remove the old Tailscale device and old known-host entry only
after recording why they changed.

## Decommissioning

Remove the unlock device from Tailscale, remove its grant/tag ownership if no
longer used, delete the host-local pre-boot state and SSH keys, remove the
Dracut module/configuration, rebuild only the intended initramfs, and test the
remaining local unlock path before relying on it.
