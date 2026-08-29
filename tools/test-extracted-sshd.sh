#!/bin/bash
set -euo pipefail

usage() {
    cat <<'EOF'
Usage: sudo tools/test-extracted-sshd.sh --initrd PATH --identity PATH [--port PORT]

Starts the OpenSSH binary from an extracted initramfs on 127.0.0.1:19726,
proves the forced status command is reachable, and proves a shell command is
rejected with exit status 126. The identity must match the public key embedded
in the initramfs.
EOF
}

initrd=
identity=
port=19726

while (($#)); do
    case "$1" in
        --initrd)
            initrd=${2:-}
            shift 2
            ;;
        --identity)
            identity=${2:-}
            shift 2
            ;;
        --port)
            port=${2:-}
            shift 2
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            printf 'Unknown argument: %s\n' "$1" >&2
            usage >&2
            exit 2
            ;;
    esac
done

[[ $EUID -eq 0 ]] || { printf '%s\n' 'Run this helper as root.' >&2; exit 1; }
[[ -r $initrd ]] || { printf 'Initramfs is not readable: %s\n' "$initrd" >&2; exit 1; }
[[ -r $identity ]] || { printf 'Identity is not readable: %s\n' "$identity" >&2; exit 1; }
if [[ ! $port =~ ^[0-9]+$ ]] || ((port < 1024 || port > 65535)); then
    printf 'Invalid unprivileged TCP port: %s\n' "$port" >&2
    exit 1
fi

for binary in chroot findmnt lsinitrd mountpoint ssh ssh-keygen umount; do
    command -v "$binary" >/dev/null 2>&1 || {
        printf 'Required binary not found: %s\n' "$binary" >&2
        exit 1
    }
done

extract=$(mktemp -d /run/remote-unlock-sshd-test.XXXXXX)
sshd_pid=
dev_mounted=false

cleanup() {
    local status=$?
    trap - EXIT INT TERM
    if [[ -n $sshd_pid ]] && kill -0 "$sshd_pid" 2>/dev/null; then
        kill "$sshd_pid" 2>/dev/null || true
        wait "$sshd_pid" 2>/dev/null || true
    fi
    if [[ $dev_mounted == true ]] && mountpoint -q "$extract/dev"; then
        umount "$extract/dev" || true
    fi
    rm -rf -- "$extract"
    exit "$status"
}
trap cleanup EXIT INT TERM

(
    cd "$extract"
    lsinitrd --unpack "$initrd"
)

for required in \
    /usr/sbin/sshd \
    /etc/ssh/sshd_config \
    /etc/ssh/ssh_host_ed25519_key.pub \
    /root/.ssh/authorized_keys \
    /usr/local/sbin/remote-luks-dispatch \
    /etc/passwd; do
    [[ -e $extract$required ]] || {
        printf 'Missing from extracted initramfs: %s\n' "$required" >&2
        exit 1
    }
done

root_shell=$(awk -F: '$1 == "root" { print $7; exit }' "$extract/etc/passwd")
[[ -n $root_shell && -x $extract$root_shell ]] || {
    printf 'Root login shell is absent or not executable: %s\n' "${root_shell:-unset}" >&2
    exit 1
}

mkdir -p "$extract/run/sshd"
mount --bind /dev "$extract/dev"
dev_mounted=true

chroot "$extract" /usr/sbin/sshd -t -f /etc/ssh/sshd_config

known_hosts=$extract/run/known_hosts
awk -v endpoint="[127.0.0.1]:$port" \
    'NF >= 2 { print endpoint, $1, $2 }' \
    "$extract/etc/ssh/ssh_host_ed25519_key.pub" > "$known_hosts"

chroot "$extract" /usr/sbin/sshd -D -e \
    -f /etc/ssh/sshd_config \
    -o "ListenAddress=127.0.0.1:$port" \
    -o PidFile=/run/sshd-initramfs-test.pid \
    >"$extract/run/sshd-initramfs-test.log" 2>&1 &
sshd_pid=$!

for _attempt in {1..20}; do
    if ssh -F /dev/null \
        -o BatchMode=yes \
        -o ConnectTimeout=1 \
        -o IdentitiesOnly=yes \
        -o StrictHostKeyChecking=yes \
        -o UserKnownHostsFile="$known_hosts" \
        -i "$identity" -p "$port" root@127.0.0.1 status \
        >"$extract/run/status.out" 2>"$extract/run/status.err"; then
        break
    fi
    sleep 0.25
done

if ! grep -Fq 'Early-boot remote unlock status' "$extract/run/status.out"; then
    printf '%s\n' 'Allowed status command failed.' >&2
    sed -n '1,120p' "$extract/run/status.err" >&2
    sed -n '1,120p' "$extract/run/sshd-initramfs-test.log" >&2
    exit 1
fi

set +e
ssh -F /dev/null \
    -o BatchMode=yes \
    -o ConnectTimeout=2 \
    -o IdentitiesOnly=yes \
    -o StrictHostKeyChecking=yes \
    -o UserKnownHostsFile="$known_hosts" \
    -i "$identity" -p "$port" root@127.0.0.1 uname \
    >"$extract/run/forbidden.out" 2>"$extract/run/forbidden.err"
forbidden_status=$?
set -e

if ((forbidden_status != 126)); then
    printf 'Forbidden command returned %d instead of 126.\n' "$forbidden_status" >&2
    sed -n '1,120p' "$extract/run/forbidden.err" >&2
    exit 1
fi

printf '%s\n' 'Extracted-initramfs OpenSSH test passed.'
