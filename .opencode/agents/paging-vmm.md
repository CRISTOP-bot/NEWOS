---
description: Owns paging, virtual memory mappings, and address space management.
mode: subagent
---
# Paging/VMM Agent

Owns paging, virtual memory mappings, and address space management.

## Scope
- `arch/x86_64/memory/x86_paging.c`
- `mm/mm_vmm.c`
- `mm/mm_address_space.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
