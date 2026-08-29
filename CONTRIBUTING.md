# Contributing

Thank you for helping make remote unlock safer and more reproducible.

## Before opening a change

- Open an issue first for changes to the trust model, credential lifecycle,
  boot sequence, or supported platforms.
- Never include a LUKS passphrase, auth key, Tailscale state, private SSH key,
  real Tailnet address/name, or production fingerprint in an issue, commit,
  test fixture, or log.
- Keep examples host-neutral and use documentation addresses/placeholders.
- Preserve the distinction between a static build test and a real boot/unlock
  test.

## Pull requests

1. Create a focused branch and explain the failure mode or use case.
2. Run `tools/validate-source.sh` and report the result.
3. For Dracut/SSH/network changes, include an `lsinitrd` inspection and the
   extracted-initramfs SSH test.
4. Claims of support for another OS, Dracut version, network topology, or boot
   security design require a platform adapter and reproducible end-to-end test
   matrix as defined in [docs/platforms.md](docs/platforms.md).
5. Update the threat model and operations docs when a security boundary changes.

It is acceptable to submit an untested idea as an issue. It is not acceptable
to describe it as production-tested.

## Style

- Shell scripts must pass their relevant `bash -n`/`sh -n` check and ShellCheck.
- Prefer portable POSIX shell for initramfs runtime scripts; the Dracut module
  setup file is Bash because Dracut's module API is Bash.
- Quote variables, fail closed, validate host-provided values, and clean up
  temporary mounts/processes/files.
- Keep security-relevant commands explicit and reviewable.

By participating, be respectful, specific, and evidence-driven. Security
reports should follow [SECURITY.md](SECURITY.md), not a public issue.
