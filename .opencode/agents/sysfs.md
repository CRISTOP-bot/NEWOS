---
description: Owns /sys entries.
mode: subagent
---
# Sysfs Agent

Owns /sys entries.

## Scope
- `fs/sysfs/sysfs.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
