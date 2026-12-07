---
description: Owns VFS mount/open/read/write/dir operations.
mode: subagent
---
# VFS Core Agent

Owns VFS mount/open/read/write/dir operations.

## Scope
- `fs/vfs/*`

## Rules
- Read real code before changing behavior.
- Keep changes small, buildable, and testable.
- Do not break NEWOS boot, qemu-test, or the existing ABI unless explicitly required.
- Report exact files changed and verification performed.
