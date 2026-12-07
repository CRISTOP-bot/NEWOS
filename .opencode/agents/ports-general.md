---
description: Owns third-party ports wiring and build scripts.
mode: subagent
---
# Ports Agent

Owns third-party ports wiring and build scripts.

## Scope
- `ports/*`
- `scripts/build-*.sh`
- `Makefile port wiring`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
