# Platform matrix and adapter contract

The project is distribution-oriented, but the current executable backend is
specifically Dracut plus systemd-cryptsetup and systemd-networkd. Distribution
independence means keeping the security protocol and backend separate from
package, bootloader, image-path, and build-command details. It does not mean
that every Linux distribution works without testing.

## Current matrix

| Platform | Backend | Status | Evidence |
|---|---|---|---|
| Ubuntu 26.04 LTS, Dracut 110 | Dracut/systemd | Primary reference | Host-specific predecessor completed real remote unlock and service recovery; public generalized code and TCP 22 still need an independent physical boot |
| Other Ubuntu releases using Dracut | Dracut/systemd | Unverified | No end-to-end evidence |
| Fedora/RHEL-family | Dracut/systemd | Candidate for an adapter | Package layout, crypto module, SELinux, bootloader, and image build not verified |
| openSUSE-family | Dracut/systemd | Candidate for an adapter | Package layout, crypto module, AppArmor, bootloader, and image build not verified |
| Debian/Ubuntu using `initramfs-tools` | None | Unsupported | Requires a separate backend; do not install the Dracut module into this stack |
| Non-systemd initramfs | None | Unsupported | Password-agent and unit lifecycle require a different backend |

Only the Ubuntu adapter currently exists. “Candidate” means contributors can
reuse and test the backend; it is not a support claim.

## What belongs in a platform adapter

Each adapter under `platforms/<distribution>/` must document:

- supported distribution releases and exact tested package versions;
- package names and repositories for Dracut networking, cryptsetup integration,
  OpenSSH, Tailscale, and networking utilities;
- binary/helper locations and the OpenSSH privilege-separation account;
- mandatory access-control-system handling such as SELinux or AppArmor;
- bootloader configuration and how `rd.neednet=1` is merged safely;
- current and fallback initramfs paths;
- the command that rebuilds exactly one intended kernel image;
- local/out-of-band recovery procedure;
- known warnings and failure modes;
- a completed matrix from [testing.md](testing.md).

## Promotion levels

Use these labels consistently:

1. **Proposal:** design only; no generated artifact.
2. **Build-verified:** source, Dracut build, archive inspection, and extracted
   chroot SSH test passed.
3. **Boot-verified:** real pre-boot Tailscale, authorized TCP 22, unauthorized
   denial, interactive LUKS unlock, switch-root, and normal service recovery
   passed.
4. **Primary reference:** maintained adapter with repeatable boot evidence on a
   named release.

A booting kernel or `tailscale ping` alone does not promote an adapter.
