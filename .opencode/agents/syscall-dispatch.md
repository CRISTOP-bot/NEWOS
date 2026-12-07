---
description: Owns syscall entry/dispatch tables and ABI mapping.
mode: subagent
---
# Syscall Dispatch Agent

Owns syscall entry/dispatch tables and ABI mapping.

## Scope
- `syscall/syscall_dispatch.c`
- `include/abi/syscall_abi.h`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
