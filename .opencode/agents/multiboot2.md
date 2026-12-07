---
description: Maintains Multiboot2 header/entry compatibility.
mode: subagent
---
# Multiboot2 Agent

Maintains Multiboot2 header/entry compatibility.

## Scope
- `arch/x86_64/boot/x86_multiboot2.S`
- `x86_boot.S`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
