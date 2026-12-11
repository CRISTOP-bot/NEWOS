# NEWOS Build System
# ============================================================================
# A complete, layered build system for the NEWOS operating system.
#
# Primary targets (full list: make help):
#   make / make all  - fetch pinned submodules, build x86_64-elf toolchain,
#                      Limine system ISO, and the NEWOS TinyGL demo
#   make bootstrap   - fetch all pinned component and nested source submodules
#   make fast        - build only the system ISO with host tools (no GCC build)
#   make limine      - Limine-flavour kernel (BIOS+UEFI graphics path)
#   make iso         - GRUB multiboot2 ISO
#   make qemu-test   - automated test suite in QEMU (exit 1 = PASS)
#   make toolchain   - build the x86_64-elf cross toolchain under toolchain/out
#   make clean       - remove build/ artifacts (not source modules or toolchain)
#
# All source checkouts and generated files stay under this repository.
# The graphical session is the VOXEL classic desktop from ports/voxel;
# no other compositor is built or shipped.
# Host packages listed in docs/build.md remain prerequisites.
#
# Options: V=0 (short log, default), V=1 (full commands),
#   ARCH=x86_64, CROSS_PREFIX=x86_64-elf-, CONFIG=path/to/config

# ---------------------------------------------------------------------------
# Configuration
# ---------------------------------------------------------------------------
ARCH            ?= x86_64
CONFIG          ?= configs/$(ARCH)/debug.config
# Single source of truth for the version string embedded in the kernel and
# userland (see VERSION). NEWOS_VERSION_ID drops the development suffix.
NEWOS_VERSION    := $(shell cat VERSION)
NEWOS_VERSION_ID := $(firstword $(subst -, ,$(NEWOS_VERSION)))
SUPPORTED_ARCHES := x86_64
ifeq ($(filter $(ARCH),$(SUPPORTED_ARCHES)),)
$(error ARCH='$(ARCH)' is not implemented yet; supported architecture: x86_64 (see docs/porting-roadmap.md))
endif
# Cross toolchain prefix for direct/low-level targets (empty = host gcc/ld).
# The complete `make all` pipeline builds and uses x86_64-elf- automatically;
# `make fast` deliberately uses the host compiler for a quicker system build.
CROSS_PREFIX    ?=
BUILD_DIR       := build
KERNEL_BIN      := $(BUILD_DIR)/images/newos-$(ARCH).elf
ISO_IMG         := $(BUILD_DIR)/images/newos-$(ARCH).iso
DISK_IMG        := $(BUILD_DIR)/images/newos-$(ARCH).img

# Limine boot flavour: the same kernel objects, linked high-half only
# (scripts/limine.ld) so Limine maps it without a slide.
LIMINE_BIN      := $(BUILD_DIR)/images/newos-$(ARCH)-limine.elf
LIMINE_ISO      := $(BUILD_DIR)/images/newos-$(ARCH)-limine.iso
LIMINE_ROOT     := $(BUILD_DIR)/limine-root
LIMINE_BINS     := $(BUILD_DIR)/limine-bins
# The kernel always boots nsh.  An empty cmdline therefore means a text
# session; the Limine menu also exposes a separate "NEWOS (GUI)" entry with
# gui=1, and users can run /bin/voxel from nsh.  The test target overrides
# this with test_mode=1 (which keeps the shell and never starts the GUI).
LIMINE_CMDLINE  ?=

CC              := $(CROSS_PREFIX)gcc
LD              := $(CROSS_PREFIX)ld
AR              := $(CROSS_PREFIX)ar
NASM            := nasm
QEMU            := qemu-system-x86_64
# Interactive QEMU targets use GTK without a host-drawn pointer: grab-on-hover
# hides the host cursor while the guest is focused and show-cursor=off stops
# QEMU from painting a second arrow over the NEWOS compositor cursor.
QEMU_DISPLAY    ?= -display gtk,grab-on-hover=on,show-cursor=off

# ---------------------------------------------------------------------------
# Verbosity (Linux-kernel style): V=0 (default) prints short one-line tags
# ("  CC      drivers/foo.c"); V=1 prints every command in full.
# Usage: make fast / make fast V=1.
# ---------------------------------------------------------------------------
V ?= 0
# ANSI colors (Linux-kernel-style pretty output).
COLOR_RESET  := \033[0m
COLOR_GREEN  := \033[1;32m
COLOR_CYAN   := \033[1;36m
COLOR_YELLOW := \033[1;33m
ifeq ($(V),0)
Q := @
E := @printf '$(COLOR_GREEN)%s$(COLOR_RESET)\n'
else
Q :=
E := @:
endif

CFLAGS          := -c -Wall -Wextra -Werror -Wno-unused-parameter -ffreestanding \
                   -nostdlib -fno-stack-protector -fno-pic -fno-pie -mno-red-zone \
                   -mno-sse -mno-mmx -fno-builtin -fno-exceptions \
                   -fno-asynchronous-unwind-tables -mgeneral-regs-only \
                   -mcmodel=kernel \
                   -DNEWOS_VERSION='"$(NEWOS_VERSION)"' \
                   -DNEWOS_VERSION_ID='"$(NEWOS_VERSION_ID)"' \
                   -O2 -g -MMD

ASFLAGS         := -f elf64
LDFLAGS         := -n --gc-sections -T arch/$(ARCH)/linker.ld

# ---------------------------------------------------------------------------
# Source discovery
#
# Explicit per-domain ledger. Every list here is verified against actual
# files at runtime by the build; do not add wildcards that match nothing
# (dead globs silently break the build).
# ---------------------------------------------------------------------------

# arch/<plat>: machine-facing implementation
ARCH_SRCS_C     := arch/$(ARCH)/boot/x86_boot.c arch/$(ARCH)/boot/x86_multiboot2.c \
                   arch/$(ARCH)/boot/x86_pvh.c arch/$(ARCH)/boot/limine.c \
                   arch/$(ARCH)/cpu/x86_cpuid.c \
                   arch/$(ARCH)/cpu/x86_fpu.c \
                   arch/$(ARCH)/cpu/x86_vendor.c arch/$(ARCH)/cpu/x86_gdt.c \
                   arch/$(ARCH)/cpu/x86_cpuinfo.c \
                   arch/$(ARCH)/interrupts/x86_idt.c \
                   arch/$(ARCH)/interrupts/x86_pic.c arch/$(ARCH)/interrupts/x86_irq.c \
                   arch/$(ARCH)/memory/x86_paging.c \
                   arch/$(ARCH)/memory/x86_devmap.c
ARCH_SRCS_ASM   := arch/$(ARCH)/boot/x86_entry.S arch/$(ARCH)/boot/limine_entry.S \
                   arch/$(ARCH)/interrupts/x86_interrupt.S \
                   arch/$(ARCH)/threading/x86_context.S \
                   arch/$(ARCH)/threading/x86_fpu.S

# core: kernel core (log, oops, init) and privileged subsystems
CORE_SRCS       := core/core_panic.c core/core_printk.c process/elf_loader.c \
                    core/core_cmdline.c core/core_init.c \
                    core/core_selftest.c core/core_oops.c \
                    core/core_console.c core/core_time.c \
                    process/proc_process.c process/proc_signal.c syscall/syscall_dispatch.c \
                    syscall/syscall_posix.c \
                    process/proc_thread.c process/sched.c \
                    sys/wait_queue.c sys/work_queue.c sys/pty.c sys/tty.c

# mm: memory-management domain
MM_SRCS         := mm/mm_heap.c mm/mm_kmalloc.c mm/mm_debug.c \
                    mm/mm_slab/slab.c mm/mm_pmm_alloc.c mm/mm_pmm_bitmap.c \
                    mm/mm_pmm_buddy.c mm/mm_frame.c mm/mm_usercopy.c \
                    mm/mm_address_space.c mm/mm_vmm.c

# storage: VFS and backends
FS_SRCS         := fs/devfs/devfs.c fs/initramfs/initramfs.c fs/tmpfs/tmpfs.c \
                    fs/vfs/vfs_inode.c fs/vfs/vfs_core.c \
                    fs/ext4/ext4fs.c fs/fat32/fat32fs.c \
                    fs/iso9660/iso9660.c fs/romfs/romfs.c \
                    fs/procfs/procfs.c fs/sysfs/sysfs.c

# network stack: poll-mode IPv4 core, UDP/TCP/DHCP transports, sockets and
# the wireless virtual-radio backend. net/nic.c is the adapter registry.
NET_SRCS        := net/net_stack.c net/nic.c net/net_socket.c \
                   net/net_udp.c net/net_tcp.c net/net_dhcp.c net/net_dns.c \
                   net/wifi.c

# drivers: hardware-facing services
DRV_SRCS        := drivers/console/tty_console.c drivers/console/vga_text_console.c \
                     drivers/core/device_core.c \
                     drivers/core/driver_core.c drivers/qemu/qemu_debug.c \
                     drivers/block_dev.c drivers/graphics/fb.c \
                     drivers/graphics/fbcon.c drivers/graphics/fbcon_draw.c \
                     drivers/graphics/fbcon_csi.c \
                     drivers/block/ata.c \
                     drivers/input/ps2_keyboard.c drivers/input/ps2_mouse.c \
                     drivers/pci/pci_bus.c drivers/pci/pci_chipset.c \
                     drivers/pci/pci_ids.c \
                     drivers/net/pcnet.c \
                     drivers/net/e1000.c \
                     drivers/audio/hda.c drivers/audio/audio_backend.c \
                     drivers/gpu/bga.c \
                     drivers/acpi/acpi.c drivers/ahci/ahci.c \
                      drivers/serial/serial_16550.c drivers/timer/pit_timer.c \
                      drivers/timer/cmos_rtc.c

# Console font for fbcon (fetched once, cached under build/).
FONT_HDR        := $(BUILD_DIR)/font8x8_basic.h

# ipc, lib/kernel: reusable kernel-side utilities
IPC_SRCS        := ipc/ipc_pipe.c
LIB_SRCS        := lib/kernel/iru_bitmap.c lib/kernel/iru_format.c \
                   lib/kernel/iru_lock.c lib/kernel/iru_memory.c \
                   lib/kernel/iru_ringbuf.c lib/kernel/iru_string.c

# libc: freestanding C library for userland (POSIX I/O, heap, mmap, termios).
# Built as a static archive; programs opt in (see the frotz link rule).
LIBC_SRCS       := libc/src/string.c libc/src/stdlib.c \
                   libc/src/stdio.c libc/src/malloc.c libc/src/unistd.c \
                   libc/src/syscall.c libc/src/mman.c libc/src/errno.c \
                   libc/src/signal.c libc/src/termios.c libc/src/ioctl.c \
                   libc/src/setjmp.c libc/src/locale.c libc/src/stat.c
# Floating point is confined to these libc objects: the userland policy is
# integer-only (-mgeneral-regs-only), and they are the only exceptions, compiled
# with that flag filtered out exactly like the TinyGL port. Everything else in
# libc.a reaches them through plain integer-callable entry points
# (__fcvt, strtod, the math functions), so a program that never asks for a
# float conversion never executes an FP instruction. time.c is here for one
# reason: difftime returns a double, which needs an FP return register.
LIBC_FP_SRCS    := libc/src/math.c libc/src/printf_flo.c libc/src/strtod.c \
                   libc/src/time.c
FP_CFLAGS       = $(filter-out -mgeneral-regs-only,$(USER_CFLAGS))
LIBC_OBJS       := $(patsubst %.c,$(BUILD_DIR)/obj/%.o,$(LIBC_SRCS) $(LIBC_FP_SRCS))
LIBC_HEADERS    := $(wildcard libc/include/*.h libc/include/sys/*.h \
                          libc/src/*.h)
LIBC_A          := $(BUILD_DIR)/userland/libc.a
# Top-level sysroot: the C SDK lives at sysroot/usr/{include,lib} (see
# sysroot/README.md).  `make sdk` (re)populates it in-tree; toolchain/
# newos-gcc drives `-L`/`-isystem`/link-script straight out of it.
SDK_ROOT        := sysroot
SDK_HEADERS     := $(SDK_ROOT)/usr/include/.newos-headers
SDK_LIBC        := $(SDK_ROOT)/usr/lib/libc.a
SDK_LIBNSH      := $(SDK_ROOT)/usr/lib/libnsh.a
SDK_CRT0        := $(SDK_ROOT)/usr/lib/crt0.o
SDK_LD          := $(SDK_ROOT)/usr/lib/app.ld

KERNEL_SRCS_C   := $(CORE_SRCS) $(MM_SRCS) $(FS_SRCS) $(DRV_SRCS) \
                   $(IPC_SRCS) $(LIB_SRCS) $(NET_SRCS) \
                   crypto/crypto_sha256.c crypto/crypto_chacha20.c

# ---------------------------------------------------------------------------
# Userland paths (definitions precede the object list, which uses them)
# ---------------------------------------------------------------------------
HELLO_DIR       := user/programs/hello
HELLO_OBJ       := $(BUILD_DIR)/userland/hello.o
HELLO_BIN       := $(BUILD_DIR)/userland/hello.elf
HELLO_EMBED     := $(BUILD_DIR)/obj/userland/hello.bin.o

INIT_DIR        := user/programs/init
INIT_OBJ        := $(BUILD_DIR)/userland/init.o
INIT_BIN        := $(BUILD_DIR)/userland/init.elf
INIT_EMBED      := $(BUILD_DIR)/obj/userland/init.bin.o

# Shared userland library + entry stub, linked into every /bin tool. The
# library is two translation units (syscall/string core + formatter), so the
# object list is derived from the sources and the rules below iterate over it.
NSHLIB_SRC      := user/lib/nshlib.c user/lib/nshfmt.c user/lib/nshnet.c
NSHLIB_OBJ      := $(patsubst user/lib/%.c,$(BUILD_DIR)/userland/%.o,$(NSHLIB_SRC))
START_OBJ       := $(BUILD_DIR)/userland/start.o
APP_LD          := user/lib/app.ld

# Generated test images (BMP + PPM), embedded into initramfs as /etc/*.
SPLASH_BMP      := $(BUILD_DIR)/splash.bmp
TEST_PPM        := $(BUILD_DIR)/test.ppm
SPLASH_EMBED    := $(BUILD_DIR)/obj/userland/splash.bin.o
PPM_EMBED       := $(BUILD_DIR)/obj/userland/testppm.bin.o

# Desktop wallpaper: a brand asset in the one raster format the NEWOS img
# codec decodes (24-bit uncompressed BMP), embedded as /etc/wallpaper.bmp.
WALLPAPER_BMP   := $(BUILD_DIR)/wallpaper.bmp
WALLPAPER_EMBED := $(BUILD_DIR)/obj/userland/wallpaper.bin.o

# The /bin toolbox: one directory per command, each holding <name>_main.c
# with a standard main(argc, argv). Installed into the root fs by initramfs.
# Most coreutils come from /bin/busybox (nsh falls back to `busybox <applet>`
# when no native /bin/<name> exists). touch/rm stay native: OpenRC's init
# scripts use them, and BusyBox's touch needs utimensat which NEWOS lacks.
PROG_NAMES      := touch rm cp img vid newpkg frotz \
                    ping wget curl ifconfig nslookup dns wifi beep \
                    root sudo hostname newinstall sysrestore
PROG_OBJS       := $(patsubst %,$(BUILD_DIR)/userland/%.o,$(PROG_NAMES))
PROG_BINS       := $(patsubst %,$(BUILD_DIR)/userland/%.elf,$(PROG_NAMES))
PROG_EMBEDS     := $(patsubst %,$(BUILD_DIR)/obj/userland/%.bin.o,$(PROG_NAMES))

# --- OpenRC service manager (/sbin) --------------------------------------
# Native port of OpenRC: /sbin/openrc solves runlevels and drives the init
# scripts, /sbin/openrc-init is the PID 1 that supervises the console, and
# rc-status/rc-update/rc-service are its operators. They are listed apart from
# PROG_NAMES because each links a second object (librc) besides nshlib+crt0.
# Declared BEFORE OBJS: `OBJS :=` expands immediately (see AGENT.md).
RC_DIR          := user/programs/openrc
RC_LIBRC        := $(BUILD_DIR)/userland/librc.o
RC_NAMES        := openrc openrc-init rc-status rc-update rc-service
RC_OBJS         := $(patsubst %,$(BUILD_DIR)/userland/%.o,$(RC_NAMES))
RC_BINS         := $(patsubst %,$(BUILD_DIR)/userland/%.elf,$(RC_NAMES))
RC_EMBEDS       := $(patsubst %,$(BUILD_DIR)/obj/userland/%.bin.o,$(RC_NAMES))

# The OpenRC configuration tree (/etc/rc.conf, /etc/inittab, /etc/conf.d,
# /etc/init.d, /etc/runlevels) packed into one blob that the kernel installs
# at rootfs build time. scripts/pack-openrc.py walks the source directory, so
# adding a service or a runlevel entry is a file operation, not a build edit.
RC_ROOTFS_SRC   := user/rootfs/openrc
RC_ROOTFS_TREE  := $(wildcard $(RC_ROOTFS_SRC)/etc/* $(RC_ROOTFS_SRC)/etc/*/* \
                               $(RC_ROOTFS_SRC)/etc/*/*/*)
ORCF            := $(BUILD_DIR)/images/openrc-rootfs.orcf
ORCF_EMBED      := $(BUILD_DIR)/obj/userland/openrc_rootfs_orcf.bin.o
# Host-built static Linux/musl programs (same model as /bin/busybox). Their
# sources live in ports/tcc and ports/nano; the checked-in binaries keep a
# normal image build offline. See scripts/build-tcc.sh / build-nano.sh.
NANO_BIN        := ports/nano/nano
NANO_EMBED      := $(BUILD_DIR)/obj/userland/nano.bin.o
TCC_BIN         := ports/tcc/tcc
TCC_EMBED       := $(BUILD_DIR)/obj/userland/tcc.bin.o
# Upstream fastfetch (MIT) built as a static Linux ET_EXEC through the
# same compatibility path as busybox/nano/tcc. See scripts/build-fastfetch.sh.
FASTFETCH_BIN   := ports/fastfetch/fastfetch
FASTFETCH_EMBED := $(BUILD_DIR)/obj/userland/fastfetch.bin.o
# Upstream git (GPL-2.0) built as a static Linux/musl ET_EXEC through the
# same compatibility path as busybox/nano/tcc. See scripts/build-git.sh.
GIT_BIN         := ports/git/git
GIT_EMBED       := $(BUILD_DIR)/obj/userland/git.bin.o
# Dropbear SSH (MIT) static musl ET_EXEC multi-call binary (dbclient/scp/dropbearkey).
DROPBEAR_BIN    := ports/dropbear/dropbearmulti
DROPBEAR_EMBED  := $(BUILD_DIR)/obj/userland/dropbear.bin.o
# GNU binutils 2.44 (GPLv3, fork CRISTOP-bot/binutils-newos): static musl
# ET_EXEC tools for x86_64-elf objects; see scripts/build-binutils-newos.sh.
BU_AS_BIN    := ports/binutils-newos/as
BU_AS_EMBED  := $(BUILD_DIR)/obj/userland/as.bin.o
BU_LD_BIN    := ports/binutils-newos/ld
BU_LD_EMBED  := $(BUILD_DIR)/obj/userland/ld.bin.o
BU_AR_BIN    := ports/binutils-newos/ar
BU_AR_EMBED  := $(BUILD_DIR)/obj/userland/ar.bin.o
BU_NM_BIN    := ports/binutils-newos/nm
BU_NM_EMBED  := $(BUILD_DIR)/obj/userland/nm.bin.o
BU_OBJCOPY_BIN    := ports/binutils-newos/objcopy
BU_OBJCOPY_EMBED  := $(BUILD_DIR)/obj/userland/objcopy.bin.o
BU_OBJDUMP_BIN    := ports/binutils-newos/objdump
BU_OBJDUMP_EMBED  := $(BUILD_DIR)/obj/userland/objdump.bin.o
BU_READELF_BIN    := ports/binutils-newos/readelf
BU_READELF_EMBED  := $(BUILD_DIR)/obj/userland/readelf.bin.o
BU_SIZE_BIN    := ports/binutils-newos/size
BU_SIZE_EMBED  := $(BUILD_DIR)/obj/userland/size.bin.o
BU_STRIP_BIN    := ports/binutils-newos/strip
BU_STRIP_EMBED  := $(BUILD_DIR)/obj/userland/strip.bin.o
BU_RANLIB_BIN    := ports/binutils-newos/ranlib
BU_RANLIB_EMBED  := $(BUILD_DIR)/obj/userland/ranlib.bin.o
BU_STRINGS_BIN    := ports/binutils-newos/strings
BU_STRINGS_EMBED  := $(BUILD_DIR)/obj/userland/strings.bin.o
BU_ADDR2LINE_BIN    := ports/binutils-newos/addr2line
BU_ADDR2LINE_EMBED  := $(BUILD_DIR)/obj/userland/addr2line.bin.o
# Upstream Lua (MIT) static musl ET_EXEC via Linux SYSCALL entry.
LUA_BIN         := ports/lua/lua
LUA_EMBED       := $(BUILD_DIR)/obj/userland/lua.bin.o
# Upstream SQLite3 shell (public domain) static musl ET_EXEC via Linux SYSCALL entry.
SQLITE3_BIN     := ports/sqlite3/sqlite3
SQLITE3_EMBED   := $(BUILD_DIR)/obj/userland/sqlite3.bin.o
# Upstream QuickJS qjs (MIT) static musl ET_EXEC via Linux SYSCALL entry.
QJS_BIN         := ports/quickjs/qjs
QJS_EMBED       := $(BUILD_DIR)/obj/userland/qjs.bin.o
# Upstream dos2unix (BSD-2-Clause) static musl ET_EXEC via Linux SYSCALL entry.
DOS2UNIX_BIN    := ports/dos2unix/dos2unix
DOS2UNIX_EMBED  := $(BUILD_DIR)/obj/userland/dos2unix.bin.o
# Upstream nyancat (NCSA) static musl ET_EXEC via Linux SYSCALL entry.
NYANCAT_BIN     := ports/nyancat/nyancat
NYANCAT_EMBED   := $(BUILD_DIR)/obj/userland/nyancat.bin.o
# Upstream NASM (BSD-2-Clause) static musl ET_EXEC via Linux SYSCALL entry.
NASM_BIN        := ports/nasm/nasm
NASM_EMBED      := $(BUILD_DIR)/obj/userland/nasm.bin.o
# Upstream figlet (BSD-3-Clause) static musl ET_EXEC via Linux SYSCALL entry.
FIGLET_BIN      := ports/figlet/figlet
FIGLET_EMBED    := $(BUILD_DIR)/obj/userland/figlet.bin.o
# Upstream GNU patch (GPL-3.0+) static musl ET_EXEC via Linux SYSCALL entry.
PATCH_BIN       := ports/patch/patch
PATCH_EMBED     := $(BUILD_DIR)/obj/userland/patch.bin.o
# Upstream bzip2 (bzip2-1.0.6 license) static musl ET_EXEC.
BZIP2_BIN       := ports/bzip2/bzip2
BZIP2_EMBED     := $(BUILD_DIR)/obj/userland/bzip2.bin.o
# Upstream mksh (MirOS) static musl ET_EXEC.
MKSH_BIN        := ports/mksh/mksh
MKSH_EMBED      := $(BUILD_DIR)/obj/userland/mksh.bin.o
# Upstream GNU sed (GPL-3.0+) static musl ET_EXEC.
SED_BIN         := ports/sed/sed
SED_EMBED       := $(BUILD_DIR)/obj/userland/sed.bin.o
# Upstream lz4 (BSD 2-Clause) static musl ET_EXEC.
LZ4_BIN         := ports/lz4/lz4
LZ4_EMBED       := $(BUILD_DIR)/obj/userland/lz4.bin.o
# Upstream mawk (GPL-2.0) static musl ET_EXEC.
MAWK_BIN        := ports/mawk/mawk
MAWK_EMBED      := $(BUILD_DIR)/obj/userland/mawk.bin.o
# Upstream zstd (BSD/GPLv2) static musl ET_EXEC.
ZSTD_BIN        := ports/zstd/zstd
ZSTD_EMBED      := $(BUILD_DIR)/obj/userland/zstd.bin.o
# Upstream xz (public domain/permissive) static musl ET_EXEC.
XZ_BIN          := ports/xz/xz
XZ_EMBED        := $(BUILD_DIR)/obj/userland/xz.bin.o
# Upstream gzip (GPL-3.0+) static musl ET_EXEC.
GZIP_BIN        := ports/gzip/gzip
GZIP_EMBED      := $(BUILD_DIR)/obj/userland/gzip.bin.o
# Upstream less (GPL-3.0+) static musl+ncurses ET_EXEC.
LESS_BIN        := ports/less/less
LESS_EMBED      := $(BUILD_DIR)/obj/userland/less.bin.o
# Upstream bc (GPL-2.0+) static musl ET_EXEC.
BC_BIN          := ports/bc/bc
BC_EMBED        := $(BUILD_DIR)/obj/userland/bc.bin.o
# Upstream diffutils (GPL-3.0+) static musl ET_EXEC.
DIFF_BIN        := ports/diffutils/diff
DIFF_EMBED      := $(BUILD_DIR)/obj/userland/diff.bin.o
# VOXEL (MIT): software graphics stack + classic desktop. Built from the
# vendored source with the host compiler against the NEWOS sysroot.
VOXEL_DIR       := ports/voxel
VOXEL_SRCS      := $(wildcard $(VOXEL_DIR)/demo/*.c $(VOXEL_DIR)/src/*/*.c \
                     $(VOXEL_DIR)/src/*/*/*.c $(VOXEL_DIR)/apps/*/*.c) \
                     $(VOXEL_DIR)/voxel.ld
VOXEL_BIN       := $(BUILD_DIR)/voxel.elf
VOXEL_EMBED     := $(BUILD_DIR)/obj/userland/voxel.bin.o
# Quake 2 (GPL-2.0, id Software) native port with framebuffer+audio backends.
Q2_BIN          := $(BUILD_DIR)/quake2.elf
Q2_EMBED        := $(BUILD_DIR)/obj/userland/quake2.bin.o
Q2_PAK_SRC      := ports/quake2-newos/baseq2/pak0.pak
Q2_PAK_EMBED    := $(BUILD_DIR)/obj/userland/q2pak0.bin.o

# newpkg carries a second translation unit: the portable `.new` format core
# (shared with the host test driver). Linked explicitly with libc.a.
NEWPKG_FORMAT_OBJ := $(BUILD_DIR)/userland/newpkg_format.o

# Sample `.new` package embedded for live QEMU exercises (/tmp/*.new).
# Built from the already-linked hello ELF through the host builder script.
NEWPKG_SAMPLE_NEWSPEC := packages/hello-new.newspec
NEWPKG_PKGDIR         := $(BUILD_DIR)/packages
NEWPKG_HELLO_NEW      := $(NEWPKG_PKGDIR)/hello-new-1.0.0-x86_64.new
NEWPKG_SAMPLE_NEW     := $(BUILD_DIR)/sample.new
SAMPLE_NEW_EMBED      := $(BUILD_DIR)/obj/userland/sample_new.bin.o

# Demo Z-code story checked in with the frotz port (tools/frotz/tests),
# installed by initramfs as /usr/share/zcode/mini.z3 (demo: `frotz /usr/
# share/zcode/mini.z3`; real-game story files are user-supplied). Declared
# before OBJS on purpose: OBJS expands immediately (see AGENT.md).
MINI_Z3_SRC      := tools/frotz/tests/mini.z3
MINI_Z3_EMBED    := $(BUILD_DIR)/obj/userland/mini_z3.bin.o

# The DOOM shareware IWAD that ships with the port (id Software's released
# 1.9 shareware data; see user/programs/doom/data/doom1.wad.copyright).
# initramfs installs it at /usr/share/doom/doom1.wad, which is where
# /bin/doom's IWAD search looks first. Declared before OBJS for the same
# reason as MINI_Z3_EMBED.
DOOM_DIR         := user/programs/doom
DOOM_MAIN        := $(BUILD_DIR)/userland/doom.o
DOOM_BIN         := $(BUILD_DIR)/userland/doom.elf
DOOM_EMBED       := $(BUILD_DIR)/obj/userland/doom.bin.o
DOOM_WAD_SRC     := $(DOOM_DIR)/data/doom1.wad
DOOM_WAD_EMBED   := $(BUILD_DIR)/obj/userland/doom1_wad.bin.o

# Shell boot script (nsh runs /etc/nsh.rc before the prompt). Commented-out
# by default so a normal boot stays interactive; edit it to script a session,
# or point `make qemu-rc` at a generated one for automated runs.
NSH_RC_SRC        := user/rootfs/nsh.rc
NSH_RC            := $(BUILD_DIR)/nsh.rc
NSH_RC_EMBED      := $(BUILD_DIR)/obj/userland/nsh_rc.bin.o

# System nano configuration. nano's compiled-in SYSCONFDIR is /usr/etc, so
# initramfs installs this blob as /usr/etc/nanorc (syntax colors + defaults).
NANORC_SRC        := user/rootfs/nanorc
NANORC            := $(BUILD_DIR)/nanorc
NANORC_EMBED      := $(BUILD_DIR)/obj/userland/nanorc.bin.o

# --- GNU tools (host-built, static musl) ---------------------------------
# The optional upstream GNU package is cross-built on the host against musl.
# These static Linux ET_EXEC files can be mapped by elf_loader.c, but their
# Linux syscall-instruction/TLS ABI is not implemented by NEWOS; installation
# under /usr/bin is packaging only and does not make them runnable yet.
# scripts/build-gnu.sh stages them under $(GNU_STAGE)/<tool>, and
# scripts/pack-gnu.sh turns that stage into one `.new` archive.
#
# One archive rather than one embed per tool: 68 coreutils are 10 MiB, and
# shipping them through the package manager is both smaller in the build
# tree and the thing actually being tested.
#
# Declared BEFORE OBJS on purpose: `OBJS :=` expands immediately, so a
# later definition would silently drop the embeds (see AGENT.md).
GNU_STAGE       := ports/stage
GNU_STAGE_INPUTS := $(wildcard $(GNU_STAGE)/*)
GNU_PKG_VERSION := 9.7
GNU_PKG         := $(BUILD_DIR)/gnu-coreutils.new
GNU_PKG_EMBED   := $(BUILD_DIR)/obj/userland/gnu_coreutils.bin.o

# NEWOS C SDK package: the generated sysroot (libc headers, libc.a, libnsh.a,
# crt0.o, app.ld) plus TinyCC's own include/ directory, packed with the same
# `.new` builder the package manager uses and staged at /tmp. Installing it
# is what turns `/bin/tcc -c` into a full on-board compile+link:
#   newpkg install /tmp/newos-sdk.new
SDK_PKG         := $(BUILD_DIR)/newos-sdk.new
SDK_PKG_EMBED   := $(BUILD_DIR)/obj/userland/newos_sdk.bin.o

# Complete upstream BusyBox (official 1.35.0 x86_64-linux-musl build,
# 402 applets).  It is a static ET_EXEC and now runs on NEWOS through the
# Linux-compatible SYSCALL entry in arch/x86_64/interrupts/x86_interrupt.S.
# The binary is checked in so a build never needs network access; BusyBox is
# GPLv2, so ports/busybox/ records the exact source URL, SHA-256 and license.
BUSYBOX_BIN     := ports/busybox/busybox
BUSYBOX_EMBED   := $(BUILD_DIR)/obj/userland/busybox.bin.o

# TinyGL gears demo, built with the host compiler and NEWOS libc so it is
# part of the normal image.  The port's own Makefile remains available for
# cross-toolchain builds, but no user has to run it to get /bin/glxgears.
GLXGEARS_DIR    := ports/glxgears-newos
TINYGL_DIR      := $(GLXGEARS_DIR)/vendor/tinygl
GLXGEARS_PORT_SRCS := glxgears_newos.c allocator.c
GLXGEARS_TINY_SRCS := api.c arrays.c clear.c clip.c get.c image_util.c \
                      init.c light.c list.c matrix.c misc.c msghandling.c \
                      select.c specbuf.c texture.c vertex.c zbuffer.c \
                      zline.c zmath.c zpostprocess.c zraster.c ztext.c \
                      ztriangle.c
GLXGEARS_PORT_OBJS := $(patsubst %.c,$(BUILD_DIR)/userland/glxgears/%.o,$(GLXGEARS_PORT_SRCS))
GLXGEARS_TINY_OBJS := $(patsubst %.c,$(BUILD_DIR)/userland/glxgears/tinygl_%.o,$(GLXGEARS_TINY_SRCS))
GLXGEARS_MATH_OBJ  := $(BUILD_DIR)/userland/glxgears/math.o
GLXGEARS_BIN       := $(BUILD_DIR)/userland/glxgears.elf
GLXGEARS_EMBED     := $(BUILD_DIR)/obj/userland/glxgears.bin.o

# Package the checked-in staged tools directly; `make gnu` refreshes this
# same stage from upstream. They install under /usr/bin, preserving native
# NEWOS commands under /bin.
$(GNU_PKG): $(GNU_STAGE_INPUTS) scripts/pack-gnu.sh tools/newpkg/newpkg-build.py | dirs ports-assets
	$(Q)bash scripts/pack-gnu.sh $(GNU_STAGE) $@ $(GNU_PKG_VERSION)

# The blob symbol is derived from the operand name: gnu-coreutils.new ->
# _binary_gnu_coreutils_new_{start,end}.
$(GNU_PKG_EMBED): $(GNU_PKG)
	$(Q)mkdir -p $(dir $@)
	$(E) "  GEMB $(notdir $<)"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/gnu_coreutils.bin.o gnu-coreutils.new

# SDK archive: depends on the generated sysroot, so `make` populates it first.
$(SDK_PKG): $(SDK_HEADERS) $(SDK_LIBC) $(SDK_LIBNSH) $(SDK_CRT0) $(SDK_LD) \
    scripts/pack-sdk.sh tools/newpkg/newpkg-build.py | dirs
	$(E) "  SDK $(notdir $@)"
	$(Q)bash scripts/pack-sdk.sh $(SDK_ROOT) $@ $(NEWOS_VERSION)

$(SDK_PKG_EMBED): $(SDK_PKG)
	$(Q)mkdir -p $(dir $@)
	$(E) "  GEN     newos-sdk.new"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/newos_sdk.bin.o newos-sdk.new

# The binary is an opaque ET_EXEC blob (not linked into the kernel); only the
# initramfs copies it to /bin/busybox.  Keep the embed name stable for the
# _binary_busybox_elf_* symbols used by the VFS initializer.
$(BUSYBOX_EMBED): $(BUSYBOX_BIN) | dirs
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $(BUSYBOX_BIN) $(BUILD_DIR)/busybox.elf
	$(E) "  GEN     busybox ($(notdir $(BUSYBOX_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/busybox.bin.o busybox.elf

gnu: | dirs ports-assets
	$(E) "Building GNU tools with musl (Docker) ..."
	$(Q)bash scripts/build-gnu.sh stage ports/stage
	$(Q)rm -f $(GNU_PKG)

gnu-pkg: $(GNU_PKG)
	$(Q)ls -la $(GNU_PKG)

.PHONY: gnu gnu-pkg ports-assets

# Expand the compact binary payload kept in NEWOS-ports before packaging.
# This is a no-op when the staged marker and pinned source archive are present.
ports-assets:
	$(Q)test -x ports/scripts/restore-assets.sh || { echo "ports submodule is missing; run: git submodule update --init ports" >&2; exit 1; }
	$(Q)test -f ports/stage/.built -a -f ports/distfiles/coreutils-9.7.tar.xz || bash ports/scripts/restore-assets.sh

# Keep the linked tool ELFs: they chain into embeds through a pattern rule
# and make would otherwise delete them as intermediates after every build.
# $(KERNEL_BIN) goes the same way: `make all` reaches it through the ISO
# chain, and a plain `make all` would otherwise remove the -kernel image
# that `make qemu`/scripts/qemu-shell.py boot.
.SECONDARY: $(PROG_BINS) $(RC_BINS) $(GLXGEARS_BIN) $(KERNEL_BIN)

OBJS_C          := $(patsubst %.c,$(BUILD_DIR)/obj/%.o,$(KERNEL_SRCS_C) $(ARCH_SRCS_C))
OBJS_ASM        := $(patsubst %.S,$(BUILD_DIR)/obj/%.o,$(ARCH_SRCS_ASM))
OBJS            := $(OBJS_C) $(OBJS_ASM) $(HELLO_EMBED) $(INIT_EMBED) \
                   $(PROG_EMBEDS) $(RC_EMBEDS) $(ORCF_EMBED) \
                   $(SPLASH_EMBED) $(PPM_EMBED) $(WALLPAPER_EMBED) \
                   $(SAMPLE_NEW_EMBED) $(NSH_RC_EMBED) \
                   $(NANO_EMBED) $(DROPBEAR_EMBED) $(BU_AS_EMBED) $(BU_LD_EMBED) $(BU_AR_EMBED) $(BU_NM_EMBED) $(BU_OBJCOPY_EMBED) $(BU_OBJDUMP_EMBED) $(BU_READELF_EMBED) $(BU_SIZE_EMBED) $(BU_STRIP_EMBED) $(BU_RANLIB_EMBED) $(BU_STRINGS_EMBED) $(BU_ADDR2LINE_EMBED) $(BUSYBOX_EMBED) $(GLXGEARS_EMBED) \
                   $(TCC_EMBED) $(VOXEL_EMBED) $(Q2_EMBED) $(Q2_PAK_EMBED) $(SDK_PKG_EMBED) $(MINI_Z3_EMBED) \
                   $(FASTFETCH_EMBED) $(GIT_EMBED) $(LUA_EMBED) $(SQLITE3_EMBED) $(QJS_EMBED) $(DOS2UNIX_EMBED) $(NYANCAT_EMBED) $(NASM_EMBED) $(FIGLET_EMBED) $(PATCH_EMBED) $(BZIP2_EMBED) $(MKSH_EMBED) $(SED_EMBED) $(LZ4_EMBED) $(MAWK_EMBED) $(ZSTD_EMBED) $(XZ_EMBED) $(GZIP_EMBED) $(LESS_EMBED) $(BC_EMBED) $(DIFF_EMBED) $(NANORC_EMBED) $(DOOM_EMBED) $(DOOM_WAD_EMBED) \


INCLUDE         := -Iinclude -I. -Ilib/kernel -Iarch/$(ARCH)/include \
                   -I$(BUILD_DIR)

# ---------------------------------------------------------------------------
# Userland build + embed
# ---------------------------------------------------------------------------

# Userland is freestanding but has access to the full instruction set
# (no -mno-red-zone, the program runs with a normal SysV stack).
USER_CFLAGS     := -c -O2 -ffreestanding -nostdlib -fno-pic -fno-pie \
                   -fno-stack-protector -fno-builtin -fno-asynchronous-unwind-tables \
                   -fno-exceptions -mgeneral-regs-only -Wall -Wextra -Werror \
                   -DNEWOS_VERSION='"$(NEWOS_VERSION)"' \
                   -DNEWOS_VERSION_ID='"$(NEWOS_VERSION_ID)"' \
                   -Ilibc/include -Iuserland/user -Iinclude

$(HELLO_OBJ): $(HELLO_DIR)/hello_main.c
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $<"
	$(Q)$(CC) $(USER_CFLAGS) -o $@ $<

$(HELLO_BIN): $(HELLO_OBJ) $(HELLO_DIR)/linker.ld
	$(Q)mkdir -p $(dir $@)
	$(E) "  LD      $@"
	$(Q)$(LD) -n -static -nostdlib -T $(HELLO_DIR)/linker.ld -o $@ $(HELLO_OBJ)

# Embed hello.elf as an opaque blob. The linker derives the exported symbols
# from the input file name, so the link runs from $(BUILD_DIR) with the file
# named exactly `hello.elf` -> _binary_hello_elf_{start,end,size}.
$(HELLO_EMBED): $(HELLO_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $(HELLO_BIN) $(BUILD_DIR)/hello.elf
	$(E) "  GEN     $<"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/hello.bin.o hello.elf

$(INIT_OBJ): $(INIT_DIR)/shell_main.c user/lib/nshlib.h
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $<"
	$(Q)$(CC) $(USER_CFLAGS) -o $@ $<

$(INIT_BIN): $(INIT_OBJ) $(INIT_DIR)/linker.ld $(NSHLIB_OBJ) $(START_OBJ)
	$(Q)mkdir -p $(dir $@)
	$(E) "  LD      $@"
	$(Q)$(LD) -n -static -nostdlib -T $(INIT_DIR)/linker.ld -o $@ \
	  $(INIT_OBJ) $(NSHLIB_OBJ) $(START_OBJ)

# Roaming init shell, embedded as `init.elf` -> _binary_init_elf_{start,end,size}.
$(INIT_EMBED): $(INIT_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $(INIT_BIN) $(BUILD_DIR)/init.elf
	$(E) "  GEN     $<"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/init.bin.o init.elf

# --- /bin toolbox ------------------------------------------------------
# Each tool is a standard main() linked with the shared lib + entry stub,
# then embedded as _binary_<name>_elf_{start,end,size} for initramfs.

# One object per nshlib source (explicit rules per file, because a pattern
# with two stems cannot pick the matching source on its own).
define NSHLIB_RULE
$(BUILD_DIR)/userland/$(notdir $(1:.c=.o)): $(1) user/lib/nshlib.h
	$$(Q)mkdir -p $$(dir $$@)
	$$(E) "  CC      $$<"
	$$(Q)$$(CC) $$(USER_CFLAGS) -o $$@ $$<
endef
$(foreach f,$(NSHLIB_SRC),$(eval $(call NSHLIB_RULE,$(f))))

# The canonical entry stub is the nasm version. Hosts without nasm (a minimal
# SDK-only checkout) can use the byte-for-byte equivalent GAS copy shipped in
# sdk/crt0; the kernel's own assembly still requires nasm as usual.
NASM_AVAILABLE := $(shell command -v $(NASM) 2>/dev/null)
ifeq ($(NASM_AVAILABLE),)
START_SRC := sdk/crt0/crt0.S
else
START_SRC := user/lib/start.S
endif

$(START_OBJ): $(START_SRC)
	$(Q)mkdir -p $(dir $@)
	$(E) "  AS      $<"
ifeq ($(NASM_AVAILABLE),)
	$(Q)$(CC) $(USER_CFLAGS) -o $@ $<
else
	$(Q)$(NASM) -f elf64 -o $@ $<
endif

$(BUILD_DIR)/userland/%.elf: $(BUILD_DIR)/userland/%.o \
    $(NSHLIB_OBJ) $(START_OBJ) $(APP_LD)
	$(Q)mkdir -p $(dir $@)
	$(E) "  LD      $@"
	$(Q)$(LD) -n -static -nostdlib -T $(APP_LD) -o $@ $(filter %.o,$^)

# One explicit compile rule per tool (a pattern with two stems is not
# expressible: the source lives at user/programs/<name>/<name>_main.c).
define PROG_COMPILE_RULE
$(BUILD_DIR)/userland/$(1).o: user/programs/$(1)/$(1)_main.c user/lib/nshlib.h VERSION
	$(Q)mkdir -p $$(dir $$@)
	$(E) "  CC      $$<"
	$(Q)$$(CC) $$(USER_CFLAGS) -o $$@ $$<
endef
$(foreach p,$(PROG_NAMES),$(eval $(call PROG_COMPILE_RULE,$(p))))

# --- /sbin OpenRC tools --------------------------------------------------
# One shared core (librc) plus nshlib, linked into each of the five commands.
# The directory names keep upstream's hyphens (openrc-init, rc-status), the
# C files use underscores, so the source name is the substituted stem.

$(RC_LIBRC): $(RC_DIR)/librc/librc.c $(RC_DIR)/librc/librc.h \
    user/lib/nshlib.h VERSION
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (librc)"
	$(Q)$(CC) $(USER_CFLAGS) -o $@ $<

define RC_COMPILE_RULE
$(BUILD_DIR)/userland/$(1).o: $(RC_DIR)/$(1)/$(subst -,_,$(1))_main.c \
    $(RC_DIR)/librc/librc.h user/lib/nshlib.h VERSION
	$(Q)mkdir -p $$(dir $$@)
	$(E) "  CC      $$< (/sbin)"
	$(Q)$$(CC) $$(USER_CFLAGS) -o $$@ $$<
endef
$(foreach r,$(RC_NAMES),$(eval $(call RC_COMPILE_RULE,$(r))))

$(RC_BINS): $(BUILD_DIR)/userland/%.elf: $(BUILD_DIR)/userland/%.o \
    $(RC_LIBRC) $(NSHLIB_OBJ) $(START_OBJ) $(APP_LD)
	$(Q)mkdir -p $(dir $@)
	$(E) "  LD      $@ +librc"
	$(Q)$(LD) -n -static -nostdlib -T $(APP_LD) -o $@ \
	  $(BUILD_DIR)/userland/$*.o $(RC_LIBRC) $(NSHLIB_OBJ) $(START_OBJ)

# OpenRC configuration tree: one blob, installed by the kernel at /etc.
$(ORCF): $(RC_ROOTFS_TREE) scripts/pack-openrc.py | dirs
	$(Q)mkdir -p $(dir $@)
	$(E) "  ORCF $(RC_ROOTFS_SRC)"
	$(Q)python3 scripts/pack-openrc.py $(RC_ROOTFS_SRC) $@

$(ORCF_EMBED): $(ORCF)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $(ORCF) $(BUILD_DIR)/openrc-rootfs.orcf
	$(E) "  GEN     openrc-rootfs.orcf"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/openrc_rootfs_orcf.bin.o openrc-rootfs.orcf

# --- TinyGL glxgears ---------------------------------------------------
# The demo uses floating point and TinyGL, so it cannot use the normal
# -mgeneral-regs-only userland flags.  It still links the NEWOS libc and the
# local math.c instead of a host libm.
GLXGEARS_CFLAGS := $(filter-out -mgeneral-regs-only,$(USER_CFLAGS)) \
                   -std=gnu99 -Wno-error -Wno-implicit-fallthrough \
                   -Iuserland/user/lib \
                   -I$(TINYGL_DIR)/include -I$(TINYGL_DIR)/src \
                   -DNO_DEBUG_OUTPUT -DTGL_FEATURE_RENDER_BITS=32

$(BUILD_DIR)/userland/glxgears/%.o: $(GLXGEARS_DIR)/src/%.c
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (glxgears)"
	$(Q)$(CC) $(GLXGEARS_CFLAGS) -o $@ $<

$(BUILD_DIR)/userland/glxgears/tinygl_%.o: $(TINYGL_DIR)/src/%.c
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (TinyGL)"
	$(Q)$(CC) $(GLXGEARS_CFLAGS) -o $@ $<

$(GLXGEARS_MATH_OBJ): libc/src/math.c libc/include/math.h
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (libm)"
	$(Q)$(CC) $(GLXGEARS_CFLAGS) -o $@ $<

$(GLXGEARS_BIN): $(GLXGEARS_PORT_OBJS) $(GLXGEARS_TINY_OBJS) \
    $(GLXGEARS_MATH_OBJ) $(NSHLIB_OBJ) $(START_OBJ) $(LIBC_A) $(APP_LD)
	$(Q)mkdir -p $(dir $@)
	$(E) "  LD      $@ +TinyGL"
	$(Q)$(LD) -n -static -nostdlib -T $(APP_LD) -o $@ \
	  $(filter %.o,$^) $(filter %.a,$^)

$(BUILD_DIR)/obj/userland/%.bin.o: $(BUILD_DIR)/userland/%.elf
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/$*.elf
	$(E) "  GEN     $<"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/$*.bin.o $*.elf

# GNU nano and tcc are checked-in static Linux/musl binaries built from the
# vendored forks in ports/. They are data blobs to the kernel: initramfs
# exposes them as /bin/nano and /bin/tcc, and they run through the same
# Linux-compatible SYSCALL path as /bin/busybox.
$(NANO_EMBED): $(NANO_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/nano.elf
	$(E) "  GEN     nano ($(notdir $(NANO_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/nano.bin.o nano.elf

$(DROPBEAR_EMBED): $(DROPBEAR_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/dropbear.elf
	$(E) "  GEN     dropbear ($(notdir $(DROPBEAR_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/dropbear.bin.o dropbear.elf

$(BU_AS_EMBED): $(BU_AS_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/as.elf
	$(E) "  GEN     as ($(notdir $(BU_AS_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/as.bin.o as.elf

$(BU_LD_EMBED): $(BU_LD_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/ld.elf
	$(E) "  GEN     ld ($(notdir $(BU_LD_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/ld.bin.o ld.elf

$(BU_AR_EMBED): $(BU_AR_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/ar.elf
	$(E) "  GEN     ar ($(notdir $(BU_AR_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/ar.bin.o ar.elf

$(BU_NM_EMBED): $(BU_NM_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/nm.elf
	$(E) "  GEN     nm ($(notdir $(BU_NM_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/nm.bin.o nm.elf

$(BU_OBJCOPY_EMBED): $(BU_OBJCOPY_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/objcopy.elf
	$(E) "  GEN     objcopy ($(notdir $(BU_OBJCOPY_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/objcopy.bin.o objcopy.elf

$(BU_OBJDUMP_EMBED): $(BU_OBJDUMP_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/objdump.elf
	$(E) "  GEN     objdump ($(notdir $(BU_OBJDUMP_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/objdump.bin.o objdump.elf

$(BU_READELF_EMBED): $(BU_READELF_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/readelf.elf
	$(E) "  GEN     readelf ($(notdir $(BU_READELF_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/readelf.bin.o readelf.elf

$(BU_SIZE_EMBED): $(BU_SIZE_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/size.elf
	$(E) "  GEN     size ($(notdir $(BU_SIZE_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/size.bin.o size.elf

$(BU_STRIP_EMBED): $(BU_STRIP_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/strip.elf
	$(E) "  GEN     strip ($(notdir $(BU_STRIP_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/strip.bin.o strip.elf

$(BU_RANLIB_EMBED): $(BU_RANLIB_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/ranlib.elf
	$(E) "  GEN     ranlib ($(notdir $(BU_RANLIB_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/ranlib.bin.o ranlib.elf

$(BU_STRINGS_EMBED): $(BU_STRINGS_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/strings.elf
	$(E) "  GEN     strings ($(notdir $(BU_STRINGS_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/strings.bin.o strings.elf

$(BU_ADDR2LINE_EMBED): $(BU_ADDR2LINE_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/addr2line.elf
	$(E) "  GEN     addr2line ($(notdir $(BU_ADDR2LINE_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/addr2line.bin.o addr2line.elf

$(TCC_EMBED): $(TCC_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/tcc.elf
	$(E) "  GEN     tcc ($(notdir $(TCC_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/tcc.bin.o tcc.elf

# Upstream fastfetch: static Linux ET_EXEC embedded as /bin/fastfetch.
$(FASTFETCH_EMBED): $(FASTFETCH_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/fastfetch.elf
	$(E) "  GEN     fastfetch ($(notdir $(FASTFETCH_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/fastfetch.bin.o fastfetch.elf

# Upstream git: static Linux/musl ET_EXEC embedded as /bin/git.
$(GIT_EMBED): $(GIT_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/git.elf
	$(E) "  GEN     git ($(notdir $(GIT_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/git.bin.o git.elf

# Upstream Lua: static Linux/musl ET_EXEC embedded as /bin/lua.
$(LUA_EMBED): $(LUA_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/lua.elf
	$(E) "  GEN     lua ($(notdir $(LUA_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/lua.bin.o lua.elf

# Upstream SQLite3 shell: static Linux/musl ET_EXEC embedded as /bin/sqlite3.
$(SQLITE3_EMBED): $(SQLITE3_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/sqlite3.elf
	$(E) "  GEN     sqlite3 ($(notdir $(SQLITE3_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/sqlite3.bin.o sqlite3.elf

# Upstream QuickJS qjs: static Linux/musl ET_EXEC embedded as /bin/qjs.
$(QJS_EMBED): $(QJS_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/qjs.elf
	$(E) "  GEN     qjs ($(notdir $(QJS_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/qjs.bin.o qjs.elf

# Upstream dos2unix: static Linux/musl ET_EXEC embedded as /bin/dos2unix.
$(DOS2UNIX_EMBED): $(DOS2UNIX_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/dos2unix.elf
	$(E) "  GEN     dos2unix ($(notdir $(DOS2UNIX_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/dos2unix.bin.o dos2unix.elf

# Upstream nyancat: static Linux/musl ET_EXEC embedded as /bin/nyancat.
$(NYANCAT_EMBED): $(NYANCAT_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/nyancat.elf
	$(E) "  GEN     nyancat ($(notdir $(NYANCAT_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/nyancat.bin.o nyancat.elf

# Upstream NASM: static Linux/musl ET_EXEC embedded as /bin/nasm.
$(NASM_EMBED): $(NASM_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/nasm.elf
	$(E) "  GEN     nasm ($(notdir $(NASM_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/nasm.bin.o nasm.elf

# Upstream figlet: static Linux/musl ET_EXEC embedded as /bin/figlet.
$(FIGLET_EMBED): $(FIGLET_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/figlet.elf
	$(E) "  GEN     figlet ($(notdir $(FIGLET_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/figlet.bin.o figlet.elf

# Upstream GNU patch: static Linux/musl ET_EXEC embedded as /bin/patch.
$(PATCH_EMBED): $(PATCH_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/patch.elf
	$(E) "  GEN     patch ($(notdir $(PATCH_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/patch.bin.o patch.elf

# Upstream bzip2: static Linux/musl ET_EXEC embedded as /bin/bzip2.
$(BZIP2_EMBED): $(BZIP2_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/bzip2.elf
	$(E) "  GEN     bzip2 ($(notdir $(BZIP2_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/bzip2.bin.o bzip2.elf

# Upstream mksh: static Linux/musl ET_EXEC embedded as /bin/mksh.
$(MKSH_EMBED): $(MKSH_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/mksh.elf
	$(E) "  GEN     mksh ($(notdir $(MKSH_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/mksh.bin.o mksh.elf

# Upstream GNU sed: static Linux/musl ET_EXEC embedded as /bin/sed.
$(SED_EMBED): $(SED_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/sed.elf
	$(E) "  GEN     sed ($(notdir $(SED_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/sed.bin.o sed.elf

# Upstream lz4: static Linux/musl ET_EXEC embedded as /bin/lz4.
$(LZ4_EMBED): $(LZ4_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/lz4.elf
	$(E) "  GEN     lz4 ($(notdir $(LZ4_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/lz4.bin.o lz4.elf

# Upstream mawk: static Linux/musl ET_EXEC embedded as /bin/mawk.
$(MAWK_EMBED): $(MAWK_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/mawk.elf
	$(E) "  GEN     mawk ($(notdir $(MAWK_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/mawk.bin.o mawk.elf

# Upstream zstd: static Linux/musl ET_EXEC embedded as /bin/zstd.
$(ZSTD_EMBED): $(ZSTD_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/zstd.elf
	$(E) "  GEN     zstd ($(notdir $(ZSTD_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/zstd.bin.o zstd.elf

# Upstream xz: static Linux/musl ET_EXEC embedded as /bin/xz.
$(XZ_EMBED): $(XZ_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/xz.elf
	$(E) "  GEN     xz ($(notdir $(XZ_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/xz.bin.o xz.elf

# Upstream gzip: static Linux/musl ET_EXEC embedded as /bin/gzip.
$(GZIP_EMBED): $(GZIP_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/gzip.elf
	$(E) "  GEN     gzip ($(notdir $(GZIP_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/gzip.bin.o gzip.elf

# Upstream less: static Linux/musl ET_EXEC embedded as /bin/less.
$(LESS_EMBED): $(LESS_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/less.elf
	$(E) "  GEN     less ($(notdir $(LESS_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/less.bin.o less.elf

# Upstream bc: static Linux/musl ET_EXEC embedded as /bin/bc.
$(BC_EMBED): $(BC_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/bc.elf
	$(E) "  GEN     bc ($(notdir $(BC_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/bc.bin.o bc.elf

# Upstream diff: static Linux/musl ET_EXEC embedded as /bin/diff.
$(DIFF_EMBED): $(DIFF_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $(BUILD_DIR)/diff.elf
	$(E) "  GEN     diff ($(notdir $(DIFF_BIN)))"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/diff.bin.o diff.elf

# VOXEL is NEWOS-native source (no libc dependency of its own): compile it
# against the sysroot and expose the demo as /bin/voxel.
$(VOXEL_BIN): $(VOXEL_SRCS) scripts/build-voxel.sh | $(SDK_LIBC) $(SDK_LIBNSH) $(SDK_CRT0) $(SDK_LD)
	$(E) "  VOXEL $(notdir $@)"
	$(Q)CC="$(CC)" bash scripts/build-voxel.sh $@

$(VOXEL_EMBED): $(VOXEL_BIN)
	$(Q)mkdir -p $(dir $@)
	$(E) "  GEN     voxel"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/voxel.bin.o voxel.elf

# Quake 2 port: build via its own Makefile, then embed the ELF.
$(Q2_BIN): $(SDK_HEADERS) ports/quake2-newos/Makefile.newos $(shell find ports/quake2-newos -name '*.c' -o -name '*.h' -o -name '*.ld')
	$(E) "  Q2   quake2"
	$(Q)$(MAKE) -C ports/quake2-newos -f Makefile.newos ROOT=$(CURDIR) CC=$(CC)
	$(Q)cp ports/quake2-newos/build/quake2.elf $@

$(Q2_EMBED): $(Q2_BIN)
	$(Q)mkdir -p $(dir $@)
	$(E) "  GEN     quake2"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/quake2.bin.o quake2.elf

# Quake 2 game data (pak0.pak): embedded as an opaque blob, installed at
# /baseq2/pak0.pak so the engine's FS_InitFilesystem finds it.
$(Q2_PAK_EMBED): $(Q2_PAK_SRC) | dirs
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $(Q2_PAK_SRC) $(BUILD_DIR)/q2pak0.pak
	$(E) "  GEN     $(notdir $<)"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/q2pak0.bin.o q2pak0.pak

# --- newpkg: toolbox tool + portable format core -------------------------
# newpkg_main.c comes from the data-driven rule above; the format core is
# an extra object linked explicitly (explicit rules win over the pattern
# rule, same mechanism as frotz+libc below).

$(NEWPKG_FORMAT_OBJ): user/programs/newpkg/newpkg_format.c \
    user/programs/newpkg/newpkg_format.h user/lib/nshlib.h
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $<"
	$(Q)$(CC) $(USER_CFLAGS) -o $@ $<

# newpkg's implementation is split in sibling translation units (the
# main() verbs plus the package/db/install core). One explicit compile rule
# per module: the shared NEWPKG_* limits/prototypes header is the glue.
$(BUILD_DIR)/userland/newpkg_cmds.o: user/programs/newpkg/newpkg_cmds.c \
    user/programs/newpkg/newpkg_internal.h user/programs/newpkg/newpkg_format.h \
    user/lib/nshlib.h
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (newpkg/cmds)"
	$(Q)$(CC) $(USER_CFLAGS) -o $@ $<

$(BUILD_DIR)/userland/newpkg_pkg.o: user/programs/newpkg/newpkg_pkg.c \
    user/programs/newpkg/newpkg_internal.h user/programs/newpkg/newpkg_format.h \
    user/lib/nshlib.h
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (newpkg/pkg)"
	$(Q)$(CC) $(USER_CFLAGS) -o $@ $<

$(BUILD_DIR)/userland/newpkg_util.o: user/programs/newpkg/newpkg_util.c \
    user/programs/newpkg/newpkg_internal.h user/programs/newpkg/newpkg_format.h \
    user/lib/nshlib.h
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (newpkg/util)"
	$(Q)$(CC) $(USER_CFLAGS) -o $@ $<

$(BUILD_DIR)/userland/newpkg_inflate.o: user/programs/newpkg/newpkg_inflate.c \
    user/programs/newpkg/newpkg_inflate.h user/programs/newpkg/newpkg_internal.h \
    user/programs/newpkg/newpkg_format.h user/lib/nshlib.h
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (newpkg/inflate)"
	$(Q)$(CC) $(USER_CFLAGS) -o $@ $<

$(BUILD_DIR)/userland/newpkg_repo.o: user/programs/newpkg/newpkg_repo.c user/lib/nshlib.h user/programs/newpkg/newpkg_internal.h user/programs/newpkg/newpkg_format.h
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (newpkg/repo)"
	$(Q)$(CC) $(USER_CFLAGS) -o $@ $<

$(BUILD_DIR)/userland/newpkg.elf: $(BUILD_DIR)/userland/newpkg.o \
    $(BUILD_DIR)/userland/newpkg_cmds.o \
    $(BUILD_DIR)/userland/newpkg_pkg.o \
    $(BUILD_DIR)/userland/newpkg_util.o \
    $(BUILD_DIR)/userland/newpkg_repo.o \
    $(BUILD_DIR)/userland/newpkg_inflate.o \
    $(NEWPKG_FORMAT_OBJ) $(NSHLIB_OBJ) $(START_OBJ) $(APP_LD)
	$(Q)mkdir -p $(dir $@)
	$(E) "  LD      $@ +newpkg"
	$(Q)$(LD) -n -static -nostdlib -T $(APP_LD) -o $@ \
	  $(BUILD_DIR)/userland/newpkg.o $(BUILD_DIR)/userland/newpkg_cmds.o \
	  $(BUILD_DIR)/userland/newpkg_pkg.o $(BUILD_DIR)/userland/newpkg_util.o \
	  $(BUILD_DIR)/userland/newpkg_repo.o \
	  $(BUILD_DIR)/userland/newpkg_inflate.o $(NEWPKG_FORMAT_OBJ) \
	  $(NSHLIB_OBJ) $(START_OBJ)

# Sample `.new` package (host builder, deterministic bytes) + embed as an
# opaque blob for live exercises: sample.new -> _binary_sample_new_*.
# The distributable artifact keeps its real file name under
# build/packages/; the embed is a copy of those exact bytes.
$(NEWPKG_HELLO_NEW): $(HELLO_BIN) $(NEWPKG_SAMPLE_NEWSPEC) \
    tools/newpkg/newpkg-build.py | dirs
	$(Q)mkdir -p $(dir $@)
	$(E) "  NEWPKG $@"
	$(Q)python3 tools/newpkg/newpkg-build.py $(NEWPKG_SAMPLE_NEWSPEC) \
	  -o $@ --root .

$(NEWPKG_SAMPLE_NEW): $(NEWPKG_HELLO_NEW)
	$(Q)cp $< $@

$(SAMPLE_NEW_EMBED): $(NEWPKG_SAMPLE_NEW)
	$(Q)mkdir -p $(dir $@)
	$(E) "  GEN     $<"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/sample_new.bin.o sample.new

# Demo story blob: mini.z3 -> _binary_mini_z3_{start,end}. Installed by
# initramfs at /usr/share/zcode/mini.z3.
$(MINI_Z3_EMBED): $(MINI_Z3_SRC) | dirs
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $(MINI_Z3_SRC) $(BUILD_DIR)/mini.z3
	$(E) "  GEN     mini.z3 (demo story)"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/mini_z3.bin.o mini.z3

# --- libc (static archive for userland) --------------------------------
# Compiled with the userland flags (NOT the kernel -mcmodel=kernel ones).

$(BUILD_DIR)/obj/libc/%.o: libc/%.c $(LIBC_HEADERS) | dirs
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $<"
	$(Q)$(CC) $(USER_CFLAGS) -o $@ $<

# The FP-capable libc objects (math, float printf, strtod, time) override the
# userland integer policy. The target must be the object, not the source.
define LIBC_FP_RULE
$(BUILD_DIR)/obj/$(1:.c=.o): $(1) $(LIBC_HEADERS) | dirs
	$(Q)mkdir -p $$(dir $$@)
	$(E) "  UFCC $$<"
	$(Q)$$(CC) $$(FP_CFLAGS) -o $$@ $$<
endef
$(foreach f,$(LIBC_FP_SRCS),$(eval $(call LIBC_FP_RULE,$(f))))

$(LIBC_A): $(LIBC_OBJS) | dirs
	$(Q)mkdir -p $(dir $@)
	$(E) "  AR      $@"
	$(Q)$(AR) rcs $@ $(LIBC_OBJS)

# C application SDK: cross compiler users link against NEWOS libc and the
# syscall/startup shim, never the host/newlib syscall layer.
$(SDK_HEADERS): $(LIBC_HEADERS) include/abi/syscall_abi.h \
    user/lib/nshlib.h sdk/include/newos/nsh.h
	$(Q)mkdir -p $(SDK_ROOT)/usr/include/newos
	$(Q)cp -R libc/include/. $(SDK_ROOT)/usr/include/
	$(Q)cp include/abi/syscall_abi.h $(SDK_ROOT)/usr/include/newos/syscall_abi.h
	$(Q)cp user/lib/nshlib.h $(SDK_ROOT)/usr/include/nshlib.h
	$(Q)cp sdk/include/newos/nsh.h $(SDK_ROOT)/usr/include/newos/nsh.h
	$(Q)touch $@

$(SDK_LIBC): $(LIBC_A)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $@

$(SDK_LIBNSH): $(NSHLIB_OBJ)
	$(Q)mkdir -p $(dir $@)
	$(Q)rm -f $@
	$(Q)$(AR) rcs $@ $(NSHLIB_OBJ)

$(SDK_CRT0): $(START_OBJ)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $@

$(SDK_LD): user/lib/app.ld
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $@

.PHONY: sdk
sdk: $(SDK_HEADERS) $(SDK_LIBC) $(SDK_LIBNSH) $(SDK_CRT0) $(SDK_LD)
	$(E) "NEWOS sysroot ready: $(SDK_ROOT)"

# `.new` archive of the same sysroot, embedded at /tmp for the on-board tcc.
sdk-pkg: $(SDK_PKG)
	$(Q)ls -la $(SDK_PKG)

.PHONY: sdk-pkg

# Developer-facing SDK: host compiler driver, template and examples. It only
# consumes the generated sysroot, so it builds with the host compiler even
# when nasm (needed by the in-tree start.o) is unavailable.
sdk-examples:
	$(Q)$(MAKE) -C sdk check

.PHONY: sdk-examples

# --- frotz: Z-machine interpreter (upstream Frotz 2.44, GPL-2+) -----------
# Ported source lives in user/programs/frotz/ (one TU per upstream file);
# frotz_main.c is the NEWOS toolbox entry, frotz_run.c is the renamed
# upstream main.c. It links NEWOS libc.a explicitly.
# gnu99: upstream is ANSI C (typedef's bool, K&R-era syntax); the default
# -std=c23 breaks it. -Wno-error=unterminated-string-initialization keeps
# the upstream exact-6-byte game serial records intact. -fcommon: upstream
# 2.44 relies on commons merging for the duplicated `f_setup`/`do_more_
# prompts` definitions in the dumb driver (pre-gcc10 default).
# GCC 15+ knows -Wunterminated-string-initialization; older compilers reject
# the -Wno-error spelling outright, so probe once and pass it only when the
# host/cross compiler accepts it.
FROTZ_WNO_UNTERM := $(shell $(CC) -Wno-error=unterminated-string-initialization \
                    -x c -c /dev/null -o /dev/null >/dev/null 2>&1 && \
                    echo -Wno-error=unterminated-string-initialization)
FROTZ_CFLAGS   := $(USER_CFLAGS) -std=gnu99 $(FROTZ_WNO_UNTERM) -fcommon
FROTZ_DIR      := user/programs/frotz
FROTZ_SRCS     := buffer.c err.c fastmem.c files.c frotz_run.c hotkey.c \
                  input.c math.c object.c process.c quetzal.c random.c \
                  redirect.c screen.c sound.c stream.c table.c text.c \
                  variable.c dumb_init.c dumb_input.c dumb_output.c \
                  dumb_pic.c
FROTZ_OBJS     := $(patsubst %.c,$(BUILD_DIR)/userland/frotz/%.o,$(FROTZ_SRCS))
FROTZ_HEADERS  := $(FROTZ_DIR)/frotz.h $(FROTZ_DIR)/setup.h \
                  $(FROTZ_DIR)/dumb_frotz.h

$(BUILD_DIR)/userland/frotz.o $(FROTZ_OBJS): $(FROTZ_HEADERS) $(LIBC_HEADERS)

$(BUILD_DIR)/userland/frotz/%.o: $(FROTZ_DIR)/%.c
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (frotz)"
	$(Q)$(CC) $(FROTZ_CFLAGS) -o $@ $<

$(BUILD_DIR)/userland/frotz.elf: $(BUILD_DIR)/userland/frotz.o $(FROTZ_OBJS) \
    $(NSHLIB_OBJ) $(START_OBJ) $(LIBC_A) $(APP_LD)
	$(Q)mkdir -p $(dir $@)
	$(E) "  LD      $@ +frotz"
	$(Q)$(LD) -n -static -nostdlib -T $(APP_LD) -o $@ \
	  $(filter %.o,$^) $(filter %.a,$^)

# --- doom: id Software's released DOOM 1.10 engine ----------------------
# One fork per upstream translation unit under user/programs/doom/, plus the
# NEWOS I_ layer (i_video/i_sound/i_system/i_net) that replaces the X11,
# DMX/OSS, DOS-timing and DOOMCOM drivers; doom_main.c is the toolbox entry.
# See user/programs/doom/README.upstream for provenance and patches/.
#
# -mgeneral-regs-only must go: the engine needs SSE doubles (atan in
# am_map.c, the FixedDiv reciprocal in m_fixed.c), exactly like the TinyGL
# and frotz-with-libm ports. -std=gnu99 + -fcommon because 1993 ANSI C relies
# on implicit-int leftovers, K&R-style declarations and shared tentative
# definitions; -Wno-error keeps the upstream warnings audible but not fatal,
# while the four NEWOS I_ files compile under the full -Werror policy.
# -DLINUX -DNORMALUNIX is upstream Makefile.i386's own pair: it selects the
# POSIX include blocks and the values.h/alloca.h the released sources expect.
DOOM_NATIVE_CFLAGS := $(USER_CFLAGS) -std=gnu99
DOOM_CFLAGS        := $(filter-out -mgeneral-regs-only,$(USER_CFLAGS)) \
                      -std=gnu99 -fcommon -Wno-error \
                      -I$(DOOM_DIR)/compat -DLINUX -DNORMALUNIX
DOOM_NATIVE_SRCS   := i_video.c i_sound.c i_system.c i_net.c
DOOM_SRCS          := $(filter-out doom_main.c $(DOOM_NATIVE_SRCS),$(notdir \
                                   $(wildcard $(DOOM_DIR)/*.c)))
DOOM_OBJS          := $(patsubst %.c,$(BUILD_DIR)/userland/doom/%.o,$(DOOM_SRCS))
DOOM_NATIVE_OBJS   := $(patsubst %.c,$(BUILD_DIR)/userland/doom/%.o,$(DOOM_NATIVE_SRCS))

# NEWOS-written I_ layer: its own explicit rules, so they win over the
# pattern rule below and keep the strict -Werror userland policy.
define DOOM_NATIVE_RULE
$(BUILD_DIR)/userland/doom/$(1).o: $(DOOM_DIR)/$(1).c $(LIBC_HEADERS)
	$(Q)mkdir -p $$(dir $$@)
	$(E) "  CC      $$< (doom/NEWOS)"
	$(Q)$$(CC) $$(DOOM_NATIVE_CFLAGS) -o $$@ $$<
endef
$(foreach d,$(DOOM_NATIVE_SRCS),$(eval $(call DOOM_NATIVE_RULE,$(d))))

$(BUILD_DIR)/userland/doom/%.o: $(DOOM_DIR)/%.c $(LIBC_HEADERS)
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (doom)"
	$(Q)$(CC) $(DOOM_CFLAGS) -o $@ $<

# The toolbox entry is NEWOS code but includes the engine's headers, so it
# needs the same -std=gnu99 (doomtype.h uses `false`/`true` as enumerators,
# which C23 made keywords) while keeping the strict -Werror policy.
$(DOOM_MAIN): $(DOOM_DIR)/doom_main.c $(DOOM_DIR)/doomdef.h $(LIBC_HEADERS)
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $< (doom/NEWOS)"
	$(Q)$(CC) $(DOOM_NATIVE_CFLAGS) -o $@ $<

$(DOOM_BIN): $(DOOM_MAIN) $(DOOM_OBJS) $(DOOM_NATIVE_OBJS) \
    $(NSHLIB_OBJ) $(START_OBJ) $(LIBC_A) $(APP_LD)
	$(Q)mkdir -p $(dir $@)
	$(E) "  LD      $@ +doom"
	$(Q)$(LD) -n -static -nostdlib -T $(APP_LD) -o $@ \
	  $(filter %.o,$^) $(filter %.a,$^)

# doom.elf -> _binary_doom_elf_{start,end} for the /bin table (same naming
# trick as every other embedded program: the link runs from $(BUILD_DIR)).
$(DOOM_EMBED): $(DOOM_BIN)
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $(DOOM_BIN) $(BUILD_DIR)/doom.elf
	$(E) "  GEN     $<"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/doom.bin.o doom.elf

# Shareware IWAD: copied under its fixed name so the blob symbols are
# _binary_doom1_wad_{start,end} (same trick as mini.z3).
$(DOOM_WAD_EMBED): $(DOOM_WAD_SRC) | dirs
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $(DOOM_WAD_SRC) $(BUILD_DIR)/doom1.wad
	$(E) "  GEN     $<"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/doom1_wad.bin.o doom1.wad


# The font is fetched once and cached; the images are generated locally
# with python3 (no external image tools needed).

$(FONT_HDR): bc/font8x8_basic.h scripts/fetch-font.sh
	$(Q)bash scripts/fetch-font.sh $(FONT_HDR)

$(TEST_PPM): scripts/gen-images.py
	$(Q)mkdir -p $(dir $(TEST_PPM))
	$(E) "  GEN test images"
	$(Q)python3 scripts/gen-images.py $(TEST_PPM)

# The boot splash is a brand asset, not a generated placeholder: brand/ is
# the single source of truth. It is copied into $(BUILD_DIR) under the fixed
# name so the blob symbol below keeps its expected name.
$(SPLASH_BMP): brand/newos-splash.bmp
	$(Q)mkdir -p $(dir $(SPLASH_BMP))
	$(E) "  BRAND $<"
	$(Q)cp $< $@

# Embed the images as opaque blobs for initramfs (/etc/splash.bmp,
# /etc/test.ppm). The linker derives symbol names from the operand
# string, so the link runs from $(BUILD_DIR): splash.bmp ->
# _binary_splash_bmp_{start,end}, test.ppm -> _binary_test_ppm_*
# (the generated files already carry exactly those names).
$(SPLASH_EMBED): $(SPLASH_BMP)
	$(Q)mkdir -p $(dir $@)
	$(E) "  GEN     $<"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/splash.bin.o splash.bmp

# The wallpaper follows the splash's rule: copied into $(BUILD_DIR) under its
# fixed name so the blob symbol stays wallpaper.bmp -> _binary_wallpaper_bmp_*.
$(WALLPAPER_BMP): brand/newos-wallpaper.bmp
	$(Q)mkdir -p $(dir $(WALLPAPER_BMP))
	$(E) "  BRAND $<"
	$(Q)cp $< $@

$(WALLPAPER_EMBED): $(WALLPAPER_BMP)
	$(Q)mkdir -p $(dir $@)
	$(E) "  GEN     $<"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/wallpaper.bin.o wallpaper.bmp

$(PPM_EMBED): $(TEST_PPM)
	$(Q)mkdir -p $(dir $@)
	$(E) "  GEN     $<"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/testppm.bin.o test.ppm

# The boot script is copied under its fixed name for the same reason as the
# splash: the blob symbol is derived from the operand, nsh.rc ->
# _binary_nsh_rc_{start,end}.
$(NSH_RC): $(NSH_RC_SRC)
	$(Q)mkdir -p $(dir $@)
	$(E) "  RC  $<"
	$(Q)cp $< $@

$(NSH_RC_EMBED): $(NSH_RC)
	$(Q)mkdir -p $(dir $@)
	$(E) "  GEN     $<"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/nsh_rc.bin.o nsh.rc

# System nanorc: copied under its fixed name so the blob symbol stays
# nanorc -> _binary_nanorc_{start,end}.
$(NANORC): $(NANORC_SRC)
	$(Q)mkdir -p $(dir $@)
	$(E) "  RC  $<"
	$(Q)cp $< $@

$(NANORC_EMBED): $(NANORC)
	$(Q)mkdir -p $(dir $@)
	$(E) "  GEN     $<"
	$(Q)cd $(BUILD_DIR) && $(LD) -r -b binary -o obj/userland/nanorc.bin.o nanorc

# fb.c needs the generated font header.
$(BUILD_DIR)/obj/drivers/graphics/fb.o: $(FONT_HDR)

# ---------------------------------------------------------------------------
# Rules
# ---------------------------------------------------------------------------
.PHONY: all bootstrap bootstrap-fast fast clean qemu qemu-debug qemu-test qemu-bga qemu-network qemu-disk iso \
        qemu-limine qemu-limine-gui qemu-limine-test limine toolchain sdk check-config dirs ports-assets \
        lint-layers check-newpkg check-frotz check-web web brand qemu-shell sdk-examples \
        check-installer \
        build-info help system-image-build \
        vbox vbox-setup vbox-test FORCE

.DEFAULT_GOAL := all

# Delete half-written targets when a recipe fails (no corrupt artifacts).
.DELETE_ON_ERROR:

# `make` is the complete superproject entry point. Bootstrap is a separate
# prerequisite with no source-file prerequisites, so it runs before a nested
# make expands the source ledger from the initialized component submodules.
# `git submodule update` checks out only the commits pinned by this repo.
all: bootstrap
	$(Q)$(MAKE) --no-print-directory toolchain
	$(Q)PATH="$(CURDIR)/toolchain/out/bin:$$PATH" $(MAKE) --no-print-directory CROSS_PREFIX=x86_64-elf- system-image-build
	$(Q)PATH="$(CURDIR)/toolchain/out/bin:$$PATH" $(MAKE) --no-print-directory CROSS_PREFIX=x86_64-elf- glxgears-newos glxgears-pkg

# Initialize every first-party and nested source repository at its pinned SHA.
# Build products are kept in build/ and toolchain/out/ inside this checkout.
bootstrap:
	$(Q)git -C "$(CURDIR)" rev-parse --show-toplevel >/dev/null 2>&1 || { echo "ERROR: run make from a Git checkout of NEWOS" >&2; exit 1; }
	$(Q)git submodule sync --recursive
	$(Q)git submodule update --init --recursive

# Fast local alternative: bootstrap only the sources the system image uses,
# then build the Limine ISO with host gcc/ld. It deliberately skips the cross
# toolchain and the optional graphics demo.
bootstrap-fast:
	$(Q)git -C "$(CURDIR)" rev-parse --show-toplevel >/dev/null 2>&1 || { echo "ERROR: run make from a Git checkout of NEWOS" >&2; exit 1; }
	$(Q)git submodule sync --recursive -- kernel userland ports
	$(Q)git submodule update --init --recursive -- kernel userland ports

fast: bootstrap-fast
	$(Q)$(MAKE) --no-print-directory CROSS_PREFIX= system-image-build

# Actual system image rules are reached through recursive make after bootstrap.
system-image-build: build-info $(KERNEL_BIN) $(LIMINE_ISO)

# One-line build configuration banner (always printed for `all`).
build-info:
	@echo "NEWOS build: ARCH=$(ARCH) CONFIG=$(CONFIG) V=$(V)"
	@echo "  CC='$(CC)' LD='$(LD)' AR='$(AR)' CROSS_PREFIX='$(CROSS_PREFIX)'"
	@echo "  git: $$(git rev-parse --short HEAD 2>/dev/null || echo nogit)/$$(git diff --quiet 2>/dev/null && echo clean || echo dirty)"

help:
	@echo "NEWOS build targets:"
	@echo "  make / make all        bootstrap sources, build x86_64-elf, kernel + ISO + TinyGL demo"
	@echo "  make bootstrap         fetch all pinned recursive submodules into this checkout"
	@echo "  make fast              host-compiler system ISO only (skips toolchain and demo)"
	@echo "  make bootstrap-fast    fetch only kernel/userland/ports (no GCC sources)"
	@echo "  make build/images/newos-x86_64.elf          standalone PVH/multiboot2 kernel"
	@echo "  make limine            Limine-flavour kernel"
	@echo "  make iso               GRUB multiboot2 ISO"
	@echo "  make build/images/newos-x86_64-limine.iso   BIOS+UEFI Limine ISO"
	@echo "  make qemu              boot in QEMU (serial console)"
	@echo "  make qemu-debug        boot with GDB server on :1234"
	@echo "  make qemu-test         automated test suite in QEMU (exit 1 = PASS)"
	@echo "  make qemu-limine       boot Limine (text shell; GUI is a menu entry)"
	@echo "  make qemu-limine-gui   boot Limine with gui=1"
	@echo "  make qemu-limine-test  suite through the Limine ISO"
	@echo "  make vbox              boot the Limine ISO in VirtualBox (GUI)"
	@echo "  make vbox-test         headless VirtualBox boot + serial check"
	@echo "  make qemu-network      boot with user-mode networking"
	@echo "  make qemu-disk         boot from a 64 MiB FAT32 disk image (persistent /fat)"
	@echo "  make test-persistence  install a .new, reboot, verify it survived (v0.3)"
	@echo "  make check-installer   guided installer + sysrestore reboot test"
	@echo "  make check-newpkg      package system tests (no QEMU needed)"
	@echo "  make sdk               populate sysroot/ (headers, libc.a, crt0.o)"
	@echo "  make sdk-examples      build and check sdk/examples with the host SDK"
	@echo "  make sdk-pkg           pack the SDK as the .new embedded at /tmp"
	@echo "  make glxgears-pkg      package the TinyGL demo as a native .new"
	@echo "  make check-frotz       frotz port host tests (mini.z3 story)"
	@echo "  make check-web         validate website links and assets"
	@echo "  make web               serve web/ at http://localhost:8000"
	@echo "  make brand             regenerate the brand/ SVG family"
	@echo "  make qemu-shell        run a scripted nsh session (CMDS=file)"
	@echo "  make lint-layers       layering contract check only"
	@echo "  make toolchain         bootstrap sources and build x86_64-elf under toolchain/out"
	@echo "  make CROSS_PREFIX=x86_64-elf- sdk  populate sysroot/usr C SDK"
	@echo "  make clean             remove build/ entirely"
	@echo "Options: V=0 (short log, default), V=1 (full commands),
	@echo "  ARCH=x86_64, CROSS_PREFIX=x86_64-elf-, CONFIG=path/to/config"

dirs:
	$(Q)mkdir -p $(BUILD_DIR)/obj

check-config:
	$(Q)test -f $(CONFIG) && echo "Using config: $(CONFIG)" || { \
	  echo "ERROR: config $(CONFIG) not found"; exit 1; }

lint-layers:
	$(Q)bash scripts/ci/lint_layering.sh

# check-newpkg: native package system tests (no QEMU needed).
#  1. C unit driver for the portable format core (CRC, header, metadata,
#     manifest, paths, versions, deps, arch gate): 80+ assertions.
#  2. End-to-end suite driving the REAL newpkg_main.c (compiled for the
#     host against a syscall jail): install/remove/list/files, conflicts,
#     deps incl. circular, corrupt/truncated/arch-mismatch packages.
check-newpkg: $(NEWPKG_SAMPLE_NEW) | dirs
	$(Q)gcc -DNEWPKG_HOST -Wall -Wextra -Werror \
	  -o $(BUILD_DIR)/newpkg-host-test \
	  user/programs/newpkg/newpkg_format.c tools/newpkg/host-test.c
	$(Q)$(BUILD_DIR)/newpkg-host-test
	$(Q)gcc -DNEWPKG_HOST -Wall -Wextra -Werror -Iuserland/user \
	  -o $(BUILD_DIR)/newpkg-host \
	  user/programs/newpkg/newpkg_format.c \
	  user/programs/newpkg/newpkg_main.c \
	  user/programs/newpkg/newpkg_cmds.c \
	  user/programs/newpkg/newpkg_pkg.c \
	  user/programs/newpkg/newpkg_util.c \
	  user/programs/newpkg/newpkg_repo.c \
	  user/lib/nshnet.c \
	  tools/newpkg/posix-shim.c
	$(Q)NEWPKG_HOST_BIN=$(BUILD_DIR)/newpkg-host \
	  python3 tools/newpkg/tests/test_newpkg.py

# fastfetch-port: rebuild the checked-in upstream fastfetch binary for NEWOS
# (static Linux ET_EXEC, runs through the Linux SYSCALL compatibility path).
# The binary is committed so a normal image build stays offline.
.PHONY: fastfetch-port
fastfetch-port:
	$(E) "Building upstream fastfetch (static) for NEWOS ..."
	$(Q)bash scripts/build-fastfetch.sh $(FASTFETCH_BIN)

# git-port: rebuild the checked-in upstream git binary for NEWOS
# (static Linux ET_EXEC, runs through the Linux SYSCALL compatibility path).
# The binary is committed so a normal image build stays offline.
.PHONY: git-port
git-port:
	$(E) "Building upstream git (static) for NEWOS ..."
	$(Q)bash scripts/build-git.sh $(GIT_BIN)

.PHONY: lua-port
lua-port:
	$(E) "Building upstream lua (static) for NEWOS ..."
	$(Q)bash scripts/build-lua.sh $(LUA_BIN)

.PHONY: sqlite3-port
sqlite3-port:
	$(E) "Building upstream sqlite3 (static) for NEWOS ..."
	$(Q)bash scripts/build-sqlite3.sh $(SQLITE3_BIN)

.PHONY: qjs-port
qjs-port:
	$(E) "Building upstream quickjs (static) for NEWOS ..."
	$(Q)bash scripts/build-quickjs.sh $(QJS_BIN)

.PHONY: dos2unix-port
dos2unix-port:
	$(E) "Building upstream dos2unix (static) for NEWOS ..."
	$(Q)bash scripts/build-dos2unix.sh $(DOS2UNIX_BIN)

.PHONY: nyancat-port
nyancat-port:
	$(E) "Building upstream nyancat (static) for NEWOS ..."
	$(Q)bash scripts/build-nyancat.sh $(NYANCAT_BIN)

.PHONY: nasm-port
nasm-port:
	$(E) "Building upstream nasm (static) for NEWOS ..."
	$(Q)bash scripts/build-nasm.sh $(NASM_BIN)

.PHONY: figlet-port
figlet-port:
	$(E) "Building upstream figlet (static) for NEWOS ..."
	$(Q)bash scripts/build-figlet.sh $(FIGLET_BIN)

.PHONY: patch-port
patch-port:
	$(E) "Building upstream patch (static) for NEWOS ..."
	$(Q)bash scripts/build-patch.sh $(PATCH_BIN)

.PHONY: bzip2-port
bzip2-port:
	$(E) "Building upstream bzip2 (static) for NEWOS ..."
	$(Q)bash scripts/build-bzip2.sh $(BZIP2_BIN)

.PHONY: mksh-port
mksh-port:
	$(E) "Building upstream mksh (static) for NEWOS ..."
	$(Q)bash scripts/build-mksh.sh $(MKSH_BIN)

# repo: regenerate the full Debian-like repository (all built .new packages)
# from the build outputs. The result in repo/ can be served by any static
# HTTP server; the on-board `newpkg` client can then `repo add` its URL.
# test-persistence: v0.3 acceptance — install a .new, reboot with the same
# FAT32 disk, verify the package is still installed.
.PHONY: test-persistence
test-persistence: $(KERNEL_BIN) check-newpkg
	$(E) "Running v0.3 persistence test (reboot on FAT32) ..."
	$(Q)bash scripts/test-persistence.sh $(KERNEL_BIN)

# check-installer: guided-installer acceptance — run /bin/newinstall with an
# answer file on a FAT32 disk, reboot with the same image and verify that
# /sbin/sysrestore replayed hostname, user, session and packages.
.PHONY: check-installer
check-installer: $(KERNEL_BIN) check-newpkg
	$(E) "Running installer test (newinstall -> reboot -> sysrestore) ..."
	$(Q)bash scripts/test-installer.sh $(KERNEL_BIN)

.PHONY: repo
repo: $(NEWPKG_SAMPLE_NEW)
	$(Q)mkdir -p repo $(BUILD_DIR)/repo-stage
	$(Q)rm -f $(BUILD_DIR)/repo-stage/*.new
	$(Q)for f in $(BUILD_DIR)/packages/*.new $(BUILD_DIR)/gnu-coreutils.new $(BUILD_DIR)/newos-sdk.new; do \
	  test -f "$$f" && cp "$$f" $(BUILD_DIR)/repo-stage/; \
	done
	$(Q)python3 tools/newpkg/newpkg-repo.py build $(BUILD_DIR)/repo-stage repo
	$(Q)python3 tools/newpkg/newpkg-repo.py verify repo
	$(Q)echo "repo: ready in ./repo (serve with: python3 -m http.server 8080 -d repo)"

# check-frotz: host functional test for the /bin/frotz port (upstream
# Frotz 2.44, GPL-2+). Compiles the ported units against the host libc
# and drives the committed mini.z3 story: banner, one line read and
# deterministic regeneration. No QEMU needed.
check-frotz: | dirs
	$(Q)bash tools/frotz/check-frotz.sh $(BUILD_DIR)/frotz-check

# The static site has no build step; this validates every local link/asset
# and catches unreferenced files under web/assets.
check-web:
	$(Q)python3 scripts/check-web.py

web: check-web
	$(E) "Serving the NEWOS site at http://localhost:8000 (Ctrl+C to stop)"
	$(Q)cd web && python3 -m http.server 8000

# Regenerate the whole brand SVG family from its single source script and
# refresh the copies the static website serves.
brand:
	$(Q)python3 scripts/gen-brand.py
	$(Q)mkdir -p web/assets/app-icons
	$(Q)cp brand/app-icons/*.svg web/assets/app-icons/
	$(Q)cp brand/newos-1024.png web/assets/newos-1024.png
	$(E) "Regenerated brand/ and refreshed web/assets"

$(BUILD_DIR)/obj/%.o: %.c VERSION | dirs
	$(Q)mkdir -p $(dir $@)
	$(E) "  CC      $<"
	$(Q)$(CC) $(CFLAGS) $(INCLUDE) -o $@ $<

$(BUILD_DIR)/obj/%.o: %.S VERSION | dirs
	$(Q)mkdir -p $(dir $@)
	$(E) "  AS      $<"
	$(Q)$(NASM) $(ASFLAGS) -o $@ $<

$(KERNEL_BIN): $(OBJS) lint-layers | check-config dirs
	$(Q)mkdir -p $(dir $@)
	$(E) "  LD      $(KERNEL_BIN)"
	$(Q)$(LD) $(LDFLAGS) -o $@ $(OBJS)
	$(E) "  SIZE"
	$(Q)size $@
	$(E) "=== Build complete: $(KERNEL_BIN) ==="

iso: $(KERNEL_BIN)
	$(Q)mkdir -p $(dir $(ISO_IMG)) $(BUILD_DIR)/iso/boot/grub
	$(Q)cp $(KERNEL_BIN) $(BUILD_DIR)/iso/boot/newos.elf
	$(Q)printf 'set timeout=0\nset default=0\nserial --unit=0 --speed=115200 --stop=1\nterminal_input serial\nterminal_output serial\nmenuentry "NEWOS (text shell)" {\n  multiboot2 /boot/newos.elf\n  boot\n}\nmenuentry "NEWOS (GUI)" {\n  multiboot2 /boot/newos.elf gui=1\n  boot\n}\nmenuentry "NEWOS (test mode)" {\n  multiboot2 /boot/newos.elf test_mode=1\n  boot\n}\n' \
	  > $(BUILD_DIR)/iso/boot/grub/grub.cfg
	$(Q)grub-mkrescue --arcs-boot -o $(ISO_IMG) $(BUILD_DIR)/iso 2>/dev/null >/dev/null || \
	  xorriso -as mkisofs -b boot/grub/eltorito.img -no-emul-boot \
	  -boot-load-size 4 -boot-info-table --grub2-boot-info \
	  --grub2-mbr /usr/lib/grub/i386-pc/boot.img \
	  -o $(ISO_IMG) $(BUILD_DIR)/iso >/dev/null
	$(Q)python3 scripts/iso/fixup_iso.py $(ISO_IMG)
	$(E) "ISO created: $(ISO_IMG)"

# Limine bootloader binaries (bios + uefi CD boot images), cached under
# $(BUILD_DIR)/limine-bins. The release tag can be overridden.
LIMINE_RELEASE  ?= v12.9.0

$(LIMINE_ROOT)/limine.conf: FORCE | dirs
	$(Q)mkdir -p $(LIMINE_ROOT)
	$(Q)printf 'timeout: 2\nserial: yes\ninterface_resolution: 1280x800\nwallpaper: boot():/boot/newos-limine.png\nwallpaper_style: stretched\nbackdrop: 000000\nterm_margin: 64\ninterface_branding: NEWOS\ninterface_branding_colour: ff7a3c\n\n/NEWOS (text shell)\n    protocol: limine\n    path: boot():/boot/newos-limine.elf\n' > $@
	$(Q)if [ -n "$(LIMINE_CMDLINE)" ]; then \
	  printf '    cmdline: $(LIMINE_CMDLINE)\n' >> $@; fi
	$(Q)printf '\n/NEWOS (GUI)\n    protocol: limine\n    path: boot():/boot/newos-limine.elf\n    cmdline: gui=1\n' >> $@

$(LIMINE_ROOT)/boot/newos-limine.png: brand/newos-limine.png | dirs
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $< $@

$(LIMINE_ROOT)/boot/newos-limine.elf: $(LIMINE_BIN) | dirs
	$(Q)mkdir -p $(dir $@)
	$(Q)cp $(LIMINE_BIN) $@

$(LIMINE_BINS)/limine-bios-cd.bin: $(LIMINE_BINS)/limine
	$(E) "  LIMINE binaries present in $(LIMINE_BINS)"

$(LIMINE_BINS)/limine:
	$(Q)bash scripts/fetch-limine.sh $(LIMINE_RELEASE) $(LIMINE_BINS)

$(LIMINE_BIN): $(OBJS) lint-layers | check-config dirs
	$(Q)mkdir -p $(dir $@)
	$(E) "  LD      $(LIMINE_BIN)"
	$(Q)$(LD) -n --gc-sections -T scripts/limine.ld -o $@ $(OBJS)
	$(E) "  SIZE"
	$(Q)size $@

$(LIMINE_ISO): $(LIMINE_BIN) $(LIMINE_ROOT)/limine.conf \
               $(LIMINE_ROOT)/boot/newos-limine.elf \
               $(LIMINE_ROOT)/boot/newos-limine.png \
               $(LIMINE_BINS)/limine-bios-cd.bin
	$(Q)mkdir -p $(dir $(LIMINE_ISO)) $(LIMINE_ROOT)/boot $(LIMINE_ROOT)/EFI/BOOT
	$(Q)cp $(LIMINE_BINS)/limine-bios-cd.bin $(LIMINE_ROOT)/boot/
	$(Q)cp $(LIMINE_BINS)/limine-uefi-cd.bin $(LIMINE_ROOT)/boot/
	$(Q)cp $(LIMINE_BINS)/limine-bios.sys $(LIMINE_ROOT)/
	$(Q)cp $(LIMINE_BINS)/BOOTX64.EFI $(LIMINE_ROOT)/EFI/BOOT/
	$(Q)rm -f $(LIMINE_ISO)
	$(Q)xorriso -as mkisofs -R -r -J \
	  -b boot/limine-bios-cd.bin -no-emul-boot -boot-load-size 4 \
	  -boot-info-table -hfsplus -apm-block-size 2048 \
	  --efi-boot boot/limine-uefi-cd.bin -efi-boot-part --efi-boot-image \
	  --protective-msdos-label -volid NEWOS \
	  -o $(LIMINE_ISO) $(LIMINE_ROOT) >/dev/null 2>/tmp/newos-xorriso.log || { cat /tmp/newos-xorriso.log; exit 1; }
	$(Q)$(LIMINE_BINS)/limine bios-install $(LIMINE_ISO) >/dev/null
	$(E) "Limine ISO created: $(LIMINE_ISO)"

limine: $(LIMINE_BIN)

# Cross toolchain component: builds binutils+GCC+newlib for x86_64-elf under
# toolchain/out/. The full `make all` pipeline uses this toolchain by default.
toolchain: bootstrap
	$(Q)bash toolchain/build.sh

# Userspace graphics demo. The normal image already contains /bin/glxgears;
# the target is kept as a direct build entry point for the standalone port.
.PHONY: glxgears-newos glxgears-pkg
glxgears-newos: $(GLXGEARS_BIN)
	$(E) "glxgears: $(GLXGEARS_BIN)"

# The demo ships as a native .new package too, so the spec under packages/
# has a real build target instead of sitting unused.
GLXGEARS_PKG := $(BUILD_DIR)/packages/glxgears-newos-0.1.0-x86_64.new
glxgears-pkg: glxgears-newos
	$(Q)mkdir -p $(dir $(GLXGEARS_PKG))
	$(E) "  NEWPKG $(GLXGEARS_PKG)"
	$(Q)python3 tools/newpkg/newpkg-build.py \
	  packages/glxgears-newos.newspec -o $(GLXGEARS_PKG) --root .

qemu-limine: $(LIMINE_ISO)
	$(E) "Booting NEWOS (Limine, text shell; choose GUI in the menu) ..."
	$(Q)$(QEMU) -cdrom $(LIMINE_ISO) -boot order=d -serial stdio -no-reboot \
	  -m 256M $(QEMU_DISPLAY)

# Same image, but boot the GUI entry directly for quick visual checks.
qemu-limine-gui: LIMINE_CMDLINE := gui=1
qemu-limine-gui: $(LIMINE_ISO)
	$(E) "Booting NEWOS (Limine, gui=1) in QEMU ..."
	$(Q)$(QEMU) -cdrom $(LIMINE_ISO) -boot order=d -serial stdio -no-reboot \
	  -m 256M $(QEMU_DISPLAY)

# Target-specific variable: LIMINE_CMDLINE reaches the ISO via the FORCE-prereq
# limine.conf, adding a `cmdline:` option to the boot entry (test_mode).
# qemu-bga: verify the BGA/VBE GPU driver with a real bochs-display device.
# The bga-gpu ktest asserts the framebuffer geometry/address match the GPU's
# scanout, and a screendump must report the 1024x768 mode the driver set.
qemu-bga: $(KERNEL_BIN)
	$(E) "Running BGA GPU driver test (bochs-display) ..."
	$(Q)status=0; $(QEMU) -kernel $(KERNEL_BIN) -serial stdio -no-reboot \
	  -m 256M -display none -device isa-debug-exit,iobase=0xf4 \
	  -vga none -device bochs-display -append "test_mode=1" || status=$$?; \
	echo "QEMU exit status: $$status"; \
	if [ "$$status" -ne 1 ]; then \
	  echo "qemu-bga: FAIL (expected QEMU exit status 1)"; exit 1; \
	fi; \
	echo "qemu-bga: PASS"

qemu-limine-test: LIMINE_CMDLINE := test_mode=1
qemu-limine-test: $(LIMINE_ISO)
	$(E) "Running automated test suite through Limine in QEMU ..."
	$(Q)status=0; $(QEMU) -cdrom $(LIMINE_ISO) -boot order=d -serial stdio -no-reboot -m 256M \
	  -display none -device isa-debug-exit,iobase=0xf4 -device pcnet || status=$$?; \
	echo "QEMU exit status: $$status"; \
	if [ "$$status" -ne 1 ]; then \
	  echo "qemu-limine-test: FAIL (expected QEMU exit status 1)"; exit 1; \
	fi; \
	echo "qemu-limine-test: PASS"

# --- Oracle VM VirtualBox --------------------------------------------------
# The Limine ISO boots on VirtualBox's legacy BIOS with a VMSVGA display:
# Limine picks a VESA mode, the kernel drives the linear framebuffer (fbcon)
# and PS/2 keyboard/mouse work out of the box. `vbox-setup` creates the VM
# once; `vbox` opens it with a window, `vbox-test` runs it headless and
# checks the serial log for the green suite result.
VBOX_VM     ?= NEWOS-Limine
VBOX_SERIAL ?= /tmp/newos-vbox-serial.log

vbox-setup: $(LIMINE_ISO)
	$(E) "Creating VirtualBox VM $(VBOX_VM) ..."
	$(Q)VBoxManage createvm --name $(VBOX_VM) --ostype Linux_64 --register \
	  --basefolder "$$HOME/VirtualBox VMs" >/dev/null 2>&1 || true
	$(Q)VBoxManage modifyvm $(VBOX_VM) --memory 512 --vram 16 \
	  --firmware bios --boot1 dvd --boot2 none --acpi on --chipset piix3 \
	  --mouse ps2 --keyboard ps2 --graphicscontroller vmsvga \
	  --audio-driver null --nic1 none --uart1 0x3F8 4 \
	  --uart-mode1 file $(VBOX_SERIAL)
	$(Q)VBoxManage storagectl $(VBOX_VM) --name IDE --add ide \
	  --controller PIIX4 >/dev/null 2>&1 || true
	$(Q)VBoxManage storageattach $(VBOX_VM) --storagectl IDE --port 1 \
	  --device 0 --type dvddrive --medium $(CURDIR)/$(LIMINE_ISO)

vbox: vbox-setup
	$(E) "Starting $(VBOX_VM) in VirtualBox ..."
	$(Q)VBoxManage startvm $(VBOX_VM)

vbox-test: vbox-setup
	$(E) "Headless VirtualBox boot test (serial log: $(VBOX_SERIAL)) ..."
	$(Q)VBoxManage controlvm $(VBOX_VM) poweroff >/dev/null 2>&1 || true
	$(Q)rm -f $(VBOX_SERIAL)
	$(Q)VBoxManage startvm $(VBOX_VM) --type headless >/dev/null
	$(Q)for i in $$(seq 1 40); do \
	  grep -q '=== 11 tests, 0 failures ===' $(VBOX_SERIAL) 2>/dev/null && break; \
	  sleep 1; \
	done; \
	VBoxManage controlvm $(VBOX_VM) poweroff >/dev/null 2>&1; \
	if grep -q '=== 11 tests, 0 failures ===' $(VBOX_SERIAL); then \
	  echo "VBox: boot complete, 11/11 phase-1 kernel tests PASS"; \
	else \
	  echo "VBox: FAILED - see $(VBOX_SERIAL)"; exit 1; \
	fi

qemu: all
	$(E) "Booting NEWOS in QEMU (serial console) ..."
	$(Q)$(QEMU) -kernel $(KERNEL_BIN) -serial stdio -no-reboot -m 256M \
	  $(QEMU_DISPLAY)

qemu-debug: all
	$(E) "Booting NEWOS in QEMU with GDB server on port 1234 ..."
	$(Q)$(QEMU) -kernel $(KERNEL_BIN) -serial stdio -no-reboot -m 256M \
	  $(QEMU_DISPLAY) -s -S -d guest_errors

# `all` deliberately produces only the ISO, so the PVH suite must ask for
# its own kernel: without this dependency QEMU ran over a missing (or
# stale) ELF and the `exit 1 = PASS` convention reported a false green.
# Audio devices ride along like the CI runner does (probing the recorder
# backend name, "file" vs "wav" across QEMU builds); when no recorder
# exists the hda ktest still self-verifies its DMA round through LPIB.
# The WAV payload check on the host lives in scripts/ci/run_qemu_test.sh.
qemu-test: $(KERNEL_BIN)
	$(E) "Running automated test suite in QEMU ..."
	$(Q)adrv=none; \
	  for cand in file wav; do \
	    if $(QEMU) -audiodev help 2>/dev/null | grep -qw $$cand; then adrv=$$cand; break; fi; \
	  done; \
	  wava=$$(mktemp /tmp/newos-hda-XXXXXX.wav); \
	  if [ "$$adrv" != "none" ]; then \
	    astr="-audiodev driver=$$adrv,id=aud0,path=$$wava,out.frequency=48000,out.channels=2,out.format=s16"; \
	  else \
	    astr="-audiodev none,id=aud0"; \
	  fi; \
	  $(QEMU) -kernel $(KERNEL_BIN) -serial stdio -no-reboot -m 256M \
	  -display none -device isa-debug-exit,iobase=0xf4 \
	  -netdev user,id=net0 -device pcnet,netdev=net0 \
	  -netdev user,id=net1 -device e1000,netdev=net1 \
	  $$astr -device intel-hda -device hda-duplex,audiodev=aud0 \
	  -append "test_mode=1"; \
	  rc=$$?; \
	  rm -f $$wava; \
	  echo "QEMU exit status: $$rc"; \
	  if [ $$rc -ne 1 ]; then \
	    echo "qemu-test: FAIL (isa-debug-exit maps 1 to this status only when every test passed)"; \
	    exit 1; \
	  fi; \
	  echo "qemu-test: PASS"

# Non-interactive session: the image runs /etc/nsh.rc (built from
# NSH_RC_SRC) and the whole transcript lands in build/nsh.log. Driving the
# shell over serial instead is racy - QEMU only feeds the emulated UART as
# fast as the guest drains it, so scripted boot is how a session gets
# verified without dropping keystrokes.
qemu-rc: $(KERNEL_BIN)
	$(E) "Running scripted nsh session in QEMU ..."
	$(Q)rm -f $(BUILD_DIR)/nsh.log
	$(Q)status=0; timeout $(or $(RC_TIMEOUT),60) $(QEMU) -kernel $(KERNEL_BIN) \
	  -m 512M -display none -no-reboot \
	  -device isa-debug-exit,iobase=0xf4 \
	  -serial file:$(BUILD_DIR)/nsh.log \
	    >/dev/null 2>&1 || status=$$?; \
	cat $(BUILD_DIR)/nsh.log; \
	if grep -q 'USER EXCEPTION' $(BUILD_DIR)/nsh.log; then \
	  echo "qemu-rc: FAIL (userspace exception)"; exit 1; \
	fi; \
	if [ "$$status" -ne 0 ] && [ "$$status" -ne 124 ]; then \
	  echo "qemu-rc: FAIL (QEMU exit $$status)"; exit 1; \
	fi

# Drive a scripted nsh session over the serial console. CMDS is a file with
# one command per line ('#' comments); the harness waits for each prompt.
CMDS ?= user/rootfs/nsh.rc
MEM  ?= 512
qemu-shell: $(KERNEL_BIN)
	$(E) "Driving nsh from $(CMDS) over the serial console ..."
	$(Q)python3 scripts/qemu-shell.py $(KERNEL_BIN) $(CMDS) --mem $(MEM)

qemu-network: all
	$(E) "Booting NEWOS with user-mode networking ..."
	$(Q)$(QEMU) -kernel $(KERNEL_BIN) -serial stdio -no-reboot -m 256M \
	  $(QEMU_DISPLAY) -netdev user,id=net0 -device virtio-net-pci,netdev=net0

qemu-disk: $(DISK_IMG)
	$(E) "Booting NEWOS from disk image ..."
	$(Q)$(QEMU) -drive file=$(DISK_IMG),format=raw,if=ide -serial stdio -no-reboot \
	  -m 256M $(QEMU_DISPLAY)

# The disk image is a data blob: it needs no toolchain/kernel rebuild.
# Depending on `all` here pulls in the cross-GCC build (which needs host
# GMP/MPFR/MPC) and breaks `make qemu-disk` on machines without them.
$(DISK_IMG): | dirs
	$(Q)mkdir -p $(dir $@)
	$(E) "Creating FAT32 disk image (persistent /fat) ..."
	$(Q)dd if=/dev/zero of=$(DISK_IMG) bs=1M count=64 2>/dev/null
	$(Q)MKFS=$$(command -v mkfs.fat || command -v /sbin/mkfs.fat || \
	  command -v mkfs.vfat || command -v /sbin/mkfs.vfat); \
	  test -n "$$MKFS" || { echo "no mkfs.fat found" >&2; exit 1; }; \
	  $$MKFS -F 32 -s 1 $(DISK_IMG) > /dev/null 2>&1

clean:
	$(Q)rm -rf $(BUILD_DIR)
	$(E) "Cleaned."

-include $(OBJS:.o=.d)
