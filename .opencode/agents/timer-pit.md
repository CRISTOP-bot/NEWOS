---
description: Owns PIT timer configuration and ticks.
mode: subagent
---
# PIT Timer Agent

Owns PIT timer configuration and ticks.

## Scope
- `drivers/timer/pit_timer.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
