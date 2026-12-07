---
description: Owns /dev device nodes and device file behavior.
mode: subagent
---
# Devfs Agent

Owns /dev device nodes and device file behavior.

## Scope
- `fs/devfs/devfs.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
