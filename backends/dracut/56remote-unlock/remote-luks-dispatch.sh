#!/bin/sh
set -eu

socket=/run/tailscale-initramfs/tailscaled.sock

show_status() {
    printf '%s\n' 'Early-boot remote unlock status'
    printf '%s\n' 'Network addresses:'
    /usr/bin/ip -brief address 2>&1 || true
    printf '%s\n' 'Routes:'
    /usr/bin/ip route show 2>&1 || true
    printf '%s\n' 'Tailscale:'
    /usr/bin/tailscale --socket="$socket" status --peers=false 2>&1 || true
    printf '%s\n' 'Listening TCP sockets:'
    /usr/bin/ss -ltn 2>&1 || true
    printf '%s\n' 'Pending password requests:'
    systemd-tty-ask-password-agent --list 2>&1 || true
    printf '%s\n' 'Relevant units:'
    systemctl --no-pager --full status systemd-networkd.service \
        tailscaled-initramfs.service remote-unlock-sshd.service 2>&1 || true
    printf '%s\n' 'Recent early-boot log entries:'
    journalctl -b --no-pager -n 80 \
        -u systemd-networkd.service \
        -u tailscaled-initramfs.service \
        -u remote-unlock-sshd.service 2>&1 || true
}

case "${SSH_ORIGINAL_COMMAND:-}" in
    ""|unlock)
        printf '%s\n\n' 'This machine is waiting for LUKS unlock.'
        printf '%s\n' 'Enter the existing LUKS passphrase when prompted.'
        printf '%s\n\n' 'systemd-cryptsetup handles the passphrase; this dispatcher does not store it.'
        exec systemd-tty-ask-password-agent --watch
        ;;
    status)
        show_status
        ;;
    *)
        printf '%s\n' 'Only the commands "unlock" and "status" are permitted.' >&2
        exit 126
        ;;
esac
