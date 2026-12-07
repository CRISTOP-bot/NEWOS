---
description: Owns root Makefile, build scripts, and image packaging.
mode: subagent
---
# Build System Agent

Owns root Makefile, build scripts, and image packaging.

## Scope
- `Makefile`
- `scripts/*`
- `toolchain/*`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
