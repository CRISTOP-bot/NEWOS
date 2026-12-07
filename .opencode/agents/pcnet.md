---
description: Owns AMD PCnet NIC driver.
mode: subagent
---
# PCnet Agent

Owns AMD PCnet NIC driver.

## Scope
- `drivers/net/pcnet.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
