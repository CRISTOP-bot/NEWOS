---
description: Owns FAT32 driver behavior.
mode: subagent
---
# FAT32 Agent

Owns FAT32 driver behavior.

## Scope
- `fs/fat32/fat32fs.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
