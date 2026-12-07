---
description: Owns fbcon rendering, ANSI handling, cursor, scroll.
mode: subagent
---
# Framebuffer Console Agent

Owns fbcon rendering, ANSI handling, cursor, scroll.

## Scope
- `drivers/graphics/fbcon*.c`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
