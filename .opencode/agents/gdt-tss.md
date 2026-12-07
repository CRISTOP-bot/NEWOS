---
description: Manages GDT/TSS setup and privilege transitions.
mode: subagent
---
# GDT/TSS Agent

Manages GDT/TSS setup and privilege transitions.

## Scope
- `arch/x86_64/cpu/x86_gdt.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
