---
description: Owns boot sequence from Limine/MB2/PVH entry to kmain and userspace handoff.
mode: subagent
---
# Boot Flow Agent

Owns boot sequence from Limine/MB2/PVH entry to kmain and userspace handoff.

## Scope
- `arch/x86_64/boot/*`
- `core/core_init.c`
- `docs/boot.md`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
