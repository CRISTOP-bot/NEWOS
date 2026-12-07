---
description: Owns PCI bus enumeration and device helpers.
mode: subagent
---
# PCI Agent

Owns PCI bus enumeration and device helpers.

## Scope
- `drivers/pci/*`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
