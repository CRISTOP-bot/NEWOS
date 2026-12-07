---
description: Owns ext4 read/support code.
mode: subagent
---
# ext4 Agent

Owns ext4 read/support code.

## Scope
- `fs/ext4/ext4fs.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
