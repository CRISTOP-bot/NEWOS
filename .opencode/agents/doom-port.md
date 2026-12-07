---
description: Owns DOOM port/build/integration.
mode: subagent
---
# DOOM Port Agent

Owns DOOM port/build/integration.

## Scope
- `ports/doom/*`
- `scripts/build-doom.sh`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
