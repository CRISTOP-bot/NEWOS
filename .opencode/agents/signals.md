---
description: Owns signal delivery/handling semantics.
mode: subagent
---
# Signals Agent

Owns signal delivery/handling semantics.

## Scope
- `process/proc_signal.c`
- `kernel/include/process/proc_signal.h`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
