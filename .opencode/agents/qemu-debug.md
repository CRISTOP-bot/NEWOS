---
description: Owns debug-exit and QEMU integration helpers.
mode: subagent
---
# QEMU Debug Agent

Owns debug-exit and QEMU integration helpers.

## Scope
- `drivers/qemu/qemu_debug.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
