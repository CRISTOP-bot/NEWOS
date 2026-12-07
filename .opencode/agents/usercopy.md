---
description: Owns safe user/kernel memory copy and validation.
mode: subagent
---
# Usercopy Safety Agent

Owns safe user/kernel memory copy and validation.

## Scope
- `mm/mm_usercopy.c`
- `mm/mm_vmm.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
