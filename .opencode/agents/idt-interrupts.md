---
description: Maintains IDT, ISR stubs, IRQ routing and exception handling.
mode: subagent
---
# IDT/Interrupts Agent

Maintains IDT, ISR stubs, IRQ routing and exception handling.

## Scope
- `arch/x86_64/interrupts/*`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
