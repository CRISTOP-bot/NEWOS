---
description: Owns ACPI table discovery/parsing.
mode: subagent
---
# ACPI Agent

Owns ACPI table discovery/parsing.

## Scope
- `drivers/acpi/acpi.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
