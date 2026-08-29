#!/bin/bash
# Dracut provides these variables and helper functions at module build time.
# shellcheck disable=SC2154

config_dir=/etc/remote-luks-unlock

config_value() {
    local key=$1
    sed -n "s/^${key}=//p" "${config_dir}/build.conf" | tail -n 1
}

nic_driver() {
    local driver
    driver=$(config_value REMOTE_UNLOCK_NIC_DRIVER)
    case "$driver" in
        ""|*[!A-Za-z0-9_-]*)
            dfatal "REMOTE_UNLOCK_NIC_DRIVER is missing or invalid"
            return 1
            ;;
    esac
    printf '%s\n' "$driver"
}

root_shell() {
    local shell
    shell=$(awk -F: '$1 == "root" { print $7; exit }' /etc/passwd)
    if [[ -z "$shell" || ! -x "$shell" ]]; then
        dfatal "root login shell is missing or not executable: ${shell:-unset}"
        return 1
    fi
    printf '%s\n' "$shell"
}

check() {
    require_binaries awk bash sed sleep tail tailscale tailscaled sshd \
        systemd-tty-ask-password-agent ip ss || return 1
    [[ -r /var/lib/tailscale-initramfs/tailscaled.state ]] || return 1
    [[ -r "${config_dir}/authorized_keys" ]] || return 1
    [[ -r "${config_dir}/ssh_host_ed25519_key" ]] || return 1
    [[ -r "${config_dir}/ssh_host_ed25519_key.pub" ]] || return 1
    [[ -r "${config_dir}/sshd_config" ]] || return 1
    [[ -r "${config_dir}/20-wired.network" ]] || return 1
    [[ -r "${config_dir}/build.conf" ]] || return 1
    nic_driver >/dev/null || return 1
    root_shell >/dev/null || return 1
    return 0
}

depends() {
    echo "systemd-networkd systemd-resolved kernel-network-modules"
    return 0
}

installkernel() {
    local driver
    driver=$(nic_driver) || return 1
    instmods "$driver" tun
}

install() {
    local helper_dir shell

    shell=$(root_shell) || return 1
    inst_binary "$shell"
    # Resolve host package paths, then install stable paths used by the initrd
    # units and scripts. This avoids assuming a distribution's /usr layout.
    inst_binary "$(command -v tailscale)" /usr/bin/tailscale
    inst_binary "$(command -v tailscaled)" /usr/sbin/tailscaled
    inst_binary "$(command -v sshd)" /usr/sbin/sshd
    inst_binary "$(command -v systemd-tty-ask-password-agent)" \
        /usr/bin/systemd-tty-ask-password-agent
    inst_binary "$(command -v ip)" /usr/bin/ip
    inst_binary "$(command -v ss)" /usr/bin/ss
    inst_binary "$(command -v sleep)" /usr/bin/sleep

    for helper_dir in /usr/lib/ssh /usr/lib64/misc /usr/lib/misc \
        /usr/libexec/openssh /usr/libexec/ssh /usr/lib/openssh; do
        if [[ -f "${helper_dir}/sshd-session" ]]; then
            inst_multiple -o "${helper_dir}/sshd-session" \
                "${helper_dir}/sshd-auth" "${helper_dir}/sftp-server"
            break
        fi
    done

    mkdir -p "${initdir}/root/.ssh"
    mkdir -p "${initdir}/var/lib/tailscale-initramfs"
    mkdir -p "${initdir}/etc/ssh" "${initdir}/var/log" \
        "${initdir}/var/empty/sshd"
    chmod 0700 "${initdir}/root/.ssh" \
        "${initdir}/var/lib/tailscale-initramfs"
    chmod 0755 "${initdir}/etc/ssh" "${initdir}/var/log" \
        "${initdir}/var/empty/sshd"
    touch "${initdir}/var/log/lastlog"

    /usr/bin/install -m 0600 "${config_dir}/authorized_keys" \
        "${initdir}/root/.ssh/authorized_keys"
    /usr/bin/install -m 0600 "${config_dir}/ssh_host_ed25519_key" \
        "${initdir}/etc/ssh/ssh_host_ed25519_key"
    inst_simple "${config_dir}/ssh_host_ed25519_key.pub" \
        /etc/ssh/ssh_host_ed25519_key.pub
    inst_simple "${config_dir}/sshd_config" /etc/ssh/sshd_config
    inst_simple "${config_dir}/20-wired.network" \
        /etc/systemd/network/20-remote-unlock.network
    /usr/bin/install -m 0600 \
        /var/lib/tailscale-initramfs/tailscaled.state \
        "${initdir}/var/lib/tailscale-initramfs/tailscaled.state"

    inst_simple "${moddir}/tailscaled-initramfs.service" \
        "${systemdsystemunitdir}/tailscaled-initramfs.service"
    inst_simple "${moddir}/remote-unlock-sshd.service" \
        "${systemdsystemunitdir}/remote-unlock-sshd.service"
    inst_simple "${moddir}/start-remote-unlock-sshd.sh" \
        /usr/local/sbin/start-remote-unlock-sshd
    inst_simple "${moddir}/remote-luks-dispatch.sh" \
        /usr/local/sbin/remote-luks-dispatch

    if ! grep -q '^sshd:' "${initdir}/etc/passwd" 2>/dev/null; then
        { grep '^sshd:' "${dracutsysrootdir}/etc/passwd" || \
          echo 'sshd:x:74:74:Privilege-separated SSH:/var/empty/sshd:/sbin/nologin'; } \
            >> "${initdir}/etc/passwd"
        grep -q '^sshd:' "${initdir}/etc/group" 2>/dev/null || \
            { grep '^sshd:' "${dracutsysrootdir}/etc/group" || \
              echo 'sshd:x:74:'; } >> "${initdir}/etc/group"
    fi

    "$SYSTEMCTL" -q --root "${initdir}" enable tailscaled-initramfs.service
    "$SYSTEMCTL" -q --root "${initdir}" enable remote-unlock-sshd.service
}
