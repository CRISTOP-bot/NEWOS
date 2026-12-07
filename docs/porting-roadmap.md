# Userland ports and ARM64 roadmap

This document records what is already available in NEWOS and the prerequisites
for the requested editor, compiler, and second architecture. A directory or
config file is not evidence that an architecture or program can boot and run.

## Requested programs

### Nano

`/bin/nano` is a genuine GNU nano (8.4, GPL-3.0-or-later) port, not an alias:
the vendored fork lives in `ports/nano`, the binary is a static musl
`ET_EXEC` built with a static ncursesw (fallback `linux`/`xterm` terminfo
compiled in), and it runs through the Linux `syscall` entry like
`/bin/busybox`. The terminal work it needed is in the kernel: `pselect6`/
`select`/`poll` readiness with timeouts, `fsync`/`fdatasync` as no-op
successes, `chmod`/`fchmod` recorded on the inode, and `readlink` returning
`-EINVAL` so realpath works without symlinks. fbcon implements the ANSI/VT100
subset ncurses emits (SGR 16/256 colors, bold, reverse, cursor movement,
erase/insert/delete line and chars) and paints a real reverse-video block
cursor. GNU nano replaces the retired Kilo editor at `/bin/nano`; initramfs
installs `/usr/etc/nanorc` with autoindent, line numbers and C/C++/shell/
Makefile/nanorc highlighting. Limits: no spell checker and no external
filters (`fork`/`execve` do not exist). See `ports/nano/README.md`.

### Compilers

`toolchain/` builds a host-executed `x86_64-elf` cross compiler used to build
NEWOS itself. It is not an executable that runs in NEWOS, and it is the only
GCC in the project. Its GCC source is the official GCC 16.1.0 release tarball,
downloaded and verified by `toolchain/build.sh` on demand (the former optional
`toolchain/upstream-gcc` submodule was removed); pinned versions for binutils,
GCC, and newlib live in that script.

The on-system compiler is **TinyCC**, not GCC: `/bin/tcc` is TinyCC 0.9.27
(LGPL-2.1-or-later) built from the vendored fork in `ports/tcc`. `tcc -c`
writes x86-64 ELF objects, and `tcc -nostdlib -run /etc/tcc-hello.c` compiles,
relocates and runs a freestanding program **in the same process** — no
`fork`/`execve` needed. TCC's x86-64 image base (`0x400000`) matches the NEWOS
user load address. A full `tcc hello.c -o hello` link needs the NEWOS SDK
(headers, `crt0.o`, `libc.a`) on board; that package is built by `make sdk-pkg`
and embedded at `/tmp/newos-sdk.new`. TCC is not GCC: no C++/Objective-C, no
full libtcc1, and no programs that need libc without the SDK.

A native GCC port is **not planned**: it needs a hosted target toolchain and
substantial OS support (reliable `fork`/`exec`, large address spaces, signals,
a hosted libc), while TCC already compiles and runs code on the machine. See
`ports/tcc/README.md`.

### Git

`/bin/git` is a genuine upstream Git (2.49.0, GPL-2.0-only) port: a static
musl `ET_EXEC` monolithic binary built from the upstream source with
networking and scripting optional deps disabled (`NO_CURL`, `NO_OPENSSL`,
`NO_GETTEXT`, `NO_PERL`, `NO_PYTHON`, `NO_TCLTK`), running through the Linux
`syscall` entry like `/bin/busybox`. The binary is checked in at `ports/git/git`
with its build recipe in `scripts/build-git.sh`.

Limits are structural: NEWOS has no `fork`/`execve` and no IP network stack /
socket ABI, so porcelain that shells out (pager, editor, hooks, helpers) and
all network transports (clone/fetch/push over https/ssh/git://) do not work.
The port is **experimental and local-only** — useful as a syscall-coverage
starting point, not a fully working VCS on NEWOS today. See
`ports/git/README.md`.

## Port inventory

| Component | NEWOS status | Next useful action |
| --- | --- | --- |
| Kilo | Retired; GNU nano 8.4 is `/bin/nano` | No action (see `ports/nano/README.md`) |
| Lua | `user/programs/lua/` exists | Audit runtime coverage and package integration |
| TinyGL | `ports/glxgears-newos` builds a real 300-frame demo; `/bin/glxgears` is embedded in every ISO | Keep the NEWOS math/libc shim small; audit TinyGL for larger demos |
| GNU coreutils | Static musl package installs under `/usr/bin` and runs through the Linux `syscall` entry (tested `echo`, `arch`, `true`); individual tools may still need missing Linux interfaces | Document per-tool limits; a real NEWOS libc port remains the long-term path |
| TCC | Ported: `/bin/tcc` 0.9.27 (LGPL-2.1), `-c` + in-process `-run` | SDK package (headers/crt0/libc.a) for full links; keep license/source with `ports/tcc` |
| GNU nano | Ported: `/bin/nano` 8.4 (GPL-3.0+), static ncursesw, kernel select/fsync/chmod support, fbcon colors and `/usr/etc/nanorc` syntax highlighting | Spell checker and external filters stay out until fork/exec exists |
| fastfetch | Ported: `/bin/fastfetch` (upstream v2.72, MIT), static musl ET_EXEC through the Linux `syscall` entry, NEWOS ASCII logo; /proc and /sys modules report real data | Modules needing fork/exec, DRM/sockets or hwmon stay inactive; see `ports/fastfetch/README.md` |
| git | Ported: `/bin/git` 2.49.0 (GPL-2.0-only), static musl ET_EXEC through the Linux `syscall` entry, monolithic build (no curl/OpenSSL/gettext/perl/python) | No fork/exec and no IP stack/socket ABI mean most porcelain and all network transports do not work; local in-process plumbing only, experimental. See `ports/git/README.md` |
| lua | Ported: `/bin/lua` 5.4.7 (MIT), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec (`os.execute`/popen unavailable). See `ports/lua/README.md` |
| sqlite3 | Ported: `/bin/sqlite3` 3.49.2 (public domain), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec (`.shell` unavailable); VFS-backed DB files only as persistence allows. See `ports/sqlite3/README.md` |
| quickjs | Ported: `/bin/qjs` (QuickJS 2024-01-13, MIT), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec and no sockets. See `ports/quickjs/README.md` |
| dos2unix | Ported: `/bin/dos2unix` 7.5.2 (BSD-2-Clause), static musl ET_EXEC through the Linux `syscall` entry | Local file conversion only. See `ports/dos2unix/README.md` |
| nyancat | Ported: `/bin/nyancat` (NCSA), static musl ET_EXEC through the Linux `syscall` entry | Terminal animation; depends on console/TTY behavior. See `ports/nyancat/README.md` |
| nasm | Ported: `/bin/nasm` 2.16.03 (BSD-2-Clause), static musl ET_EXEC through the Linux `syscall` entry | Single-process assembler; output to VFS files. See `ports/nasm/README.md` |
| figlet | Ported: `/bin/figlet` 2.2.5 (BSD-3-Clause), static musl ET_EXEC through the Linux `syscall` entry | Needs font files in VFS for full use. See `ports/figlet/README.md` |
| patch | Ported: `/bin/patch` 2.7.6 (GPL-3.0+), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec for shell/ed helpers. See `ports/patch/README.md` |
| bzip2 | Ported: `/bin/bzip2` 1.0.8 (bzip2 license), static musl ET_EXEC through the Linux `syscall` entry | Single binary also acts as bunzip2/bzcat by argv[0]. See `ports/bzip2/README.md` |
| mksh | Ported: `/bin/mksh` R59c (MirOS), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec; limited job control. See `ports/mksh/README.md` |
| sed | Ported: `/bin/sed` 4.9 (GPL-3.0+), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec. See `ports/sed/README.md` |
| lz4 | Ported: `/bin/lz4` 1.10.0 (BSD-2-Clause/GPLv2), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec. See `ports/lz4/README.md` |
| mawk | Ported: `/bin/mawk` 1.3.4-20250131 (GPL-2.0), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec. See `ports/mawk/README.md` |
| zstd | Ported: `/bin/zstd` 1.5.7 (BSD/GPLv2), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec. See `ports/zstd/README.md` |
| xz | Ported: `/bin/xz` 5.4.6 (public domain/permissive), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec. See `ports/xz/README.md` |
| gzip | Ported: `/bin/gzip` 1.13 (GPL-3.0+), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec. See `ports/gzip/README.md` |
| less | Ported: `/bin/less` 668 (GPL-3.0+), static musl+ncursesw ET_EXEC through the Linux `syscall` entry | No fork/exec; pager over VFS/TTY. See `ports/less/README.md` |
| bc | Ported: `/bin/bc` 1.07.1 (GPL-2.0+), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec. See `ports/bc/README.md` |
| diff | Ported: `/bin/diff` 3.10 (GPL-3.0+), static musl ET_EXEC through the Linux `syscall` entry | No fork/exec. See `ports/diffutils/README.md` |
| AHCI and ext4 | NEWOS has AHCI and ext4 source trees, but storage is not a complete persistent user-facing system | Finish block-device/VFS integration and persistence before relying on disk-backed toolchains |
| e1000, RTL8139, VirtIO and lwIP | NEWOS has a PCnet driver and loopback self-test, but no IP stack or socket ABI | Port concepts and tests selectively; implement the network stack before promising full networking |

## ARM64 status and implementation sequence

`configs/arm64/debug.config` is only a config placeholder. There is currently
no `arch/arm64/` implementation and the Makefile's boot, assembly, linker and
QEMU paths are x86-64-specific. ARM64 compatibility is therefore not
implemented yet.

An ARM64 port needs, at minimum:

1. Architecture-neutral kernel interfaces for CPU state, interrupt control,
   context switching, timers, page tables, atomics and boot memory maps.
2. AArch64 boot entry and linker layout, exception vectors, EL setup, MMU,
   interrupt controller/timer, context switch and user syscall entry/return.
3. A boot protocol and QEMU `virt` machine path, initially serial-only.
4. Architecture-specific compiler flags and user ELF ABI, plus ARM64 CI/QEMU
   boot and syscall tests.
5. Drivers and graphics after a stable serial console, memory, timer and
   interrupt path work.

Keep x86-64 as the working reference until ARM64 can independently build,
boot, run the kernel self-tests, and launch the same shell. Do not enable
`ARCH=arm64` as a supported build before those gates pass.
