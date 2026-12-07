---
description: Owns OpenRC service manager and init integration.
mode: subagent
---
# OpenRC Agent

Owns OpenRC service manager and init integration.

## Scope
- `userland/user/programs/openrc/*`
- `userland/user/rootfs/openrc/*`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
