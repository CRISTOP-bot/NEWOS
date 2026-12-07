---
description: Owns framebuffer device registration and info.
mode: subagent
---
# Framebuffer Driver Agent

Owns framebuffer device registration and info.

## Scope
- `drivers/graphics/fb.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
