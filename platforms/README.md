# Platform adapters

Platform adapters contain only distribution-specific package, bootloader,
image-path, mandatory-access-control, and recovery instructions. Shared runtime
logic stays in `backends/`; shared security and host configuration stays in
`config/` and `docs/`.

See [the platform matrix](../docs/platforms.md) before using or adding an
adapter. A new directory without the required evidence remains a proposal.
