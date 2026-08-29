#!/bin/sh
set -eu

socket=/run/tailscale-initramfs/tailscaled.sock

while :; do
    tailscale_ip=$(/usr/bin/tailscale --socket="$socket" ip -4 2>/dev/null || true)
    case "$tailscale_ip" in
        100.*)
            exec /usr/sbin/sshd -D -e -f /etc/ssh/sshd_config \
                -o "ListenAddress=${tailscale_ip}:22"
            ;;
    esac
    /usr/bin/sleep 5
done
