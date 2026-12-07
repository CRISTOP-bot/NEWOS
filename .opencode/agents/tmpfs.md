---
description: Owns tmpfs behavior and limits.
mode: subagent
---
# Tmpfs Agent

Owns tmpfs behavior and limits.

## Scope
- `fs/tmpfs/tmpfs.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
