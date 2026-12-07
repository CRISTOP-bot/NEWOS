---
description: Owns 16550 serial console/debug output.
mode: subagent
---
# Serial Agent

Owns 16550 serial console/debug output.

## Scope
- `drivers/serial/serial_16550.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
