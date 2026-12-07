---
description: Owns process/thread scheduling and context switching.
mode: subagent
---
# Scheduler Agent

Owns process/thread scheduling and context switching.

## Scope
- `process/sched.c`
- `arch/x86_64/threading/x86_context.S`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
