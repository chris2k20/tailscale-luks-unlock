#!/bin/sh
set -eu

repo_dir=$(CDPATH='' cd -- "$(dirname -- "$0")/.." && pwd)
module_dir=$repo_dir/backends/dracut/56remote-unlock
sshd_config=$repo_dir/config/sshd_config

fail() {
    printf 'ERROR: %s\n' "$*" >&2
    exit 1
}

bash -n "$module_dir/module-setup.sh"
sh -n "$module_dir/remote-luks-dispatch.sh"
sh -n "$module_dir/start-remote-unlock-sshd.sh"

for executable in \
    "$module_dir/module-setup.sh" \
    "$module_dir/remote-luks-dispatch.sh" \
    "$module_dir/start-remote-unlock-sshd.sh" \
    "$repo_dir/tools/validate-source.sh" \
    "$repo_dir/tools/test-extracted-sshd.sh"; do
    [ -x "$executable" ] || fail "expected executable mode: $executable"
done

for directive in \
    'Port 22' \
    'AuthenticationMethods publickey' \
    'PasswordAuthentication no' \
    'KbdInteractiveAuthentication no' \
    'UsePAM no' \
    'ForceCommand /usr/local/sbin/remote-luks-dispatch' \
    'DisableForwarding yes' \
    'PermitTunnel no' \
    'PermitUserEnvironment no' \
    'PermitUserRC no'; do
    grep -Fxq "$directive" "$sshd_config" || \
        fail "missing sshd hardening directive: $directive"
done

grep -Fq "ListenAddress=\${tailscale_ip}:22" \
    "$module_dir/start-remote-unlock-sshd.sh" || \
    fail 'sshd is not constrained to the Tailscale IPv4 address on standard port 22'

grep -Fq '/var/lib/tailscale-initramfs/tailscaled.state' \
    "$module_dir/tailscaled-initramfs.service" || \
    fail 'dedicated initramfs Tailscale state is not configured'

if grep -RFq '/var/lib/tailscale/tailscaled.state' \
    "$repo_dir/backends" "$repo_dir/config"; then
    fail 'normal operating-system Tailscale state referenced by build sources'
fi

grep -Fq '"ip": ["tcp:22"]' \
    "$repo_dir/docs/tailscale-policy.example.hujson" || \
    fail 'Tailscale policy example does not grant standard SSH TCP 22'

credential_paths=$(find "$repo_dir" -path "$repo_dir/.git" -prune -o \
    -type f \( -name 'authorized_keys' -o -name 'ssh_host_*_key' \
    -o -name 'tailscaled.state' -o -iname '*authkey*' \
    -o -iname '*auth-key*' \) -print)
if [ -n "$credential_paths" ]; then
    printf '%s\n' "$credential_paths" >&2
    fail 'credential-like files are present in the repository'
fi

if command -v shellcheck >/dev/null 2>&1; then
    shellcheck "$module_dir/module-setup.sh" \
        "$module_dir/remote-luks-dispatch.sh" \
        "$module_dir/start-remote-unlock-sshd.sh" \
        "$repo_dir/tools/validate-source.sh" \
        "$repo_dir/tools/test-extracted-sshd.sh"
else
    printf '%s\n' 'NOTE: shellcheck is not installed; syntax checks still passed.' >&2
fi

printf '%s\n' 'Source validation passed.'
