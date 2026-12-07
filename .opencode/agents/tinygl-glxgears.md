---
description: Owns TinyGL and glxgears demo port.
mode: subagent
---
# TinyGL/Glxgears Agent

Owns TinyGL and glxgears demo port.

## Scope
- `ports/glxgears-newos/*`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
