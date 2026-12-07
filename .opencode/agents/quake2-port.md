---
description: Owns Quake2 port/build/integration.
mode: subagent
---
# Quake2 Port Agent

Owns Quake2 port/build/integration.

## Scope
- `ports/quake2-newos/*`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
