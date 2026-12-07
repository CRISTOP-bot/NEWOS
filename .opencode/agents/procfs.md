---
description: Owns /proc entries and process/system reporting.
mode: subagent
---
# Procfs Agent

Owns /proc entries and process/system reporting.

## Scope
- `fs/procfs/procfs.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
