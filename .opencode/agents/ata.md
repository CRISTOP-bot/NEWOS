---
description: Owns ATA/IDE driver.
mode: subagent
---
# ATA Agent

Owns ATA/IDE driver.

## Scope
- `drivers/block/ata.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
