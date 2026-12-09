# glibc sysdeps port for NEWOS — engineering plan

**Status: investigation only.** There is no `sysdeps/newos/`, no
`x86_64-newos` target triplet, and no glibc build in this tree. Nothing here is
wired as the NEWOS libc. `userland/libc` remains the freestanding libc for
native `/bin` tools; all Linux-ABI ports (`busybox`, `nano`, `tcc`, `fastfetch`,
GNU coreutils) stay on static musl. Do not describe glibc as supported until
the gates below pass.

## Why glibc is not a drop-in

NEWOS is not a Linux userland with a different C library:

- The native loader accepts **static `ET_EXEC` only**. `ET_DYN`, PIE and images
  with `PT_INTERP` are rejected with an explicit reason
  (`docs/abi.md`, "ELF64 loader profile"; `kernel/process/elf_loader.c`).
  A default glibc build produces an `ET_DYN` interpreter plus `PT_INTERP`
  executables, so the first port must be **static-only**.
- `SYS_MMAP` are anonymous mappings from a per-process bump cursor;
  file-backed mappings are refused (`syscall/syscall_posix.c:396`). A dynamic
  loader cannot map shared objects until that exists.
- `fork`/`execve` are unsupported (`syscall/syscall_posix.c:1081-1085`);
  NEWOS has `spawn2`/`spawn3` instead. `clone` is not in the ABI at all.
- Signal setup calls (`SYS_RT_SIGACTION`, `SYS_RT_SIGPROCMASK`,
  `SYS_SIGALTSTACK`) return success against no handlers
  (`syscall/syscall_posix.c:1060-1065`); there is no delivery, no `futex`, no
  thread scheduler. glibc's pthread/NPTL layer cannot run on that.
- `ports/fastfetch/README.md` records the empirical result: static glibc
  binaries do not run correctly on NEWOS's syscall layer. This is a measured
  porting gap, not a packaging preference.

What *is* already favourable (verified in code, not assumed):

- SysV AMD64 psABI, `int $0x80` and the Linux-number `syscall` entry share one
  dispatcher (`docs/abi.md`).
- The initial stack carries a real auxiliary vector — `AT_PHDR`, `AT_PHENT`,
  `AT_PHNUM`, `AT_PAGESZ`, `AT_BASE`, `AT_FLAGS`, `AT_ENTRY`, uid/gid,
  `AT_SECURE` and `AT_RANDOM` (`kernel/process/proc_process.c:126-142,261-276`).
  That is enough for glibc's static startup, which uses `AT_PHDR` for TLS
  layout and `AT_RANDOM` for the stack guard.
- `SYS_ARCH_PRCTL` implements `ARCH_SET_FS`/`ARCH_GET_FS`
  (`syscall/syscall_posix.c:598-631`), which is how a static glibc would set
  its TCB base, the same mechanism static musl uses today.
- `struct nsh_stat` is byte-compatible with the glibc x86_64 layout and is
  statically asserted (`include/abi/syscall_abi.h:328-350,394-409`).

Missing auxv entries glibc may use for IFUNC selection (`AT_HWCAP`,
`AT_EXECFN`, `AT_SYSINFO_EHDR`) must either be added truthfully or handled by
building glibc with IFUNC/CPU-specific tuned paths disabled. Do not invent
values.

## Staged plan

Each stage has an executable gate. A stage is done only when its gate passes;
no stage may be declared complete because a configure probe succeeded.

### Stage 0 — target triplet and source provenance

**Progress (2026-11-28): done.** The `toolchain` submodule was initialized at
its pinned `cbca77ec`; `ports/glibc-newos/` now carries the pinned glibc 2.44
tarball, its four upstream licence texts, `SHA256SUMS` and a provenance
README. The tarball's upstream PGP signature was verified with the GNU
keyring; the signer key is flagged expired but the signature over these bytes
is good. The chosen triplet is `x86_64-newos` with the host-side
`x86_64-elf-gcc` from `toolchain/out`, static-only for the first build.
No `sysdeps/newos/` or build script was added: there is nothing real to build
yet, and the repo forbids placeholder directories.

Original plan for this stage:
- Add an `x86_64-newos` triplet to binutils/GCC configure (initial config can
  derive from `x86_64-elf`: same psABI, own OS name). Build host-side only;
  NEWOS never builds glibc on board.
- Gate: `x86_64-newos-gcc` compiles a freestanding `ET_EXEC` linked at
  `0x400000` and the existing `make fast` + `make qemu-test` stay green.

### Stage 1 — static glibc sysdeps skeleton

**Progress (2026-11-28):** a `sysdeps/newos/` layer now exists in the pinned
fork: `Implies` reuses `unix/sysv/linux` + `unix/sysv/linux/x86_64` (the
latter is required so machine-specific headers such as `sys/user.h` and
`bits/procfs.h` win over the generic ones), and `preconfigure` sets
`libc_config_ok=yes` plus `base_os=unix/sysv/linux`. `config.sub` accepts
`newos*`, and `abi-tags` has a NEWOS entry. All four changes are in
`ports/glibc-newos/patches/0001-newos-sysdeps-base.patch`; the host build
recipe is `ports/scripts/build-glibc.sh`.
`./configure --host=x86_64-newos ... --disable-default-pie` succeeds.
Note: glibc 2.44 cannot build with `--disable-shared` even on native Linux
(`libc-modules.h` is never generated); the recipe therefore builds shared
objects for the host but installs/uses only the static artefacts. NEWOS
consumers still get static `ET_EXEC`.

**ISA baseline:** NEWOS enables x87/SSE/SSE2 but does not enable AVX/XSAVE
(no XCR0 setup). glibc must be built with `-march=x86-64` (or another
non-AVX baseline); host-default builds emitted POPCNT/AVX and #UD'd on NEWOS.

**Build result (2026-11-28):** `make` and `make install` both exit 0 for
`--host=x86_64-newos`; `libc.a` (23.5 MB), `crt1.o` and the installed headers
exist. `ports/glibc-newos/tests/hello.c` links statically into an `ET_EXEC`
with four `PT_LOAD` segments, no `PT_INTERP`, no `PT_DYNAMIC` and entry
`0x402c00`; `tests/check-elf.sh` passes all five checks. That is a built
glibc for the NEWOS target — not yet a program proven to boot on NEWOS.

Original plan for this stage:

- Add `sysdeps/newos/` to the pinned fork: `bits/` headers (`wordsize.h`,
  `types.h`, `syscall.h`, `stat.h`, `fcntl.h`, `mman.h`, `sigaction.h`,
  `pthreadtypes.h`, `termios.h`, ...), `syscalls.list`, startup files, and the
  static `__libc_setup_tls` path calling `SYS_ARCH_PRCTL(ARCH_SET_FS)`.
- Build configuration: `--disable-shared`, no `ld.so`, no `PT_INTERP`, no
  NPTL until Stage 2 provides real primitives. Disable IFUNC tuning if the
  auxv cannot supply `AT_HWCAP` honestly.
- Gate: `libc.a` and a static `hello` build. **Building is not running** —
  execution is the Stage 3 gate.

### Stage 2 — kernel primitives glibc actually needs

Drive this from a trace of the Stage 1 binary, not from a guessed list. The
known missing pieces are:

- `clone`/`fork`/`execve`: map to the existing `spawn3` contract or add a real
  child-creation syscall. No success stubs.
- Signal delivery: at minimum terminate-on-signal with correct wait status;
  glibc startup installs handlers, so silent no-ops must be replaced or the
  build configured for a no-signal model.
- `futex`: either implement kernel wait queues, or ship a single-thread
  glibc configuration and document that pthreads are unsupported.
- `openat`/`statx`/`rseq`/`prlimit64` and friends: only add what the traced
  binary asks for, with kernel tests, in the ABI header and both dispatchers.
- File-backed `mmap` is **not** required for a static-only port; defer it to
  the dynamic-loader stage.

Every new syscall lands with a phase-1/phase-2 ktest and an `docs/abi.md`
update, per `docs/development/layering.md` and the ROADMAP ground rules.

### Stage 3 — run it

**Blocked in this sandbox:** `qemu-system-x86_64` is not installed here, so
execution on NEWOS could not be attempted. Do not treat the successful static
link as a runtime pass.

Syscall inventory extracted from the linked hello (`objdump` over every
`syscall` site), cross-checked against `include/abi/syscall_abi.h`:

- Already dispatched: `read`, `write`, `close`, `fstat`, `lseek`, `mmap`,
  `mprotect`, `munmap`, `brk`, `rt_sigaction`/`rt_sigprocmask` (no-op),
  `madvise`, `getpid`, `fcntl`, `getcwd`, `newfstatat`, `getdents64`,
  `set_tid_address`, `clock_gettime`, `getrandom`, `exit_group`.
- Present in the static binary but **not dispatched** by NEWOS: `pread64(17)`,
  `mremap(25)`, `sched_*` (143-147), `prctl(157)`, `gettid(186)`,
  `futex(202)`, `openat(257)`, `readlinkat(267)`, `tgkill(234)`.

Some of those are linked wrappers that the hello never calls; a traced run
is required before deciding which ones Stage 2 must implement. `openat` and
`readlinkat` are the first real gaps for any program that opens files;
`futex`/`clone` decide whether pthreads can ever be enabled.

Static-startup path checked directly in the glibc source (this is why the
hello is expected to boot even though a QEMU run is not available here):

- `_dl_phdr`/`_dl_phnum` come from the NEWOS auxv (`proc_process.c`), so
  `__libc_setup_tls` can locate `PT_TLS` on its own; the kernel's "warn,
  don't allocate" handling of `PT_TLS` is sufficient.
- `_dl_early_allocate` is `__sbrk` (`elf/dl-early_allocate.c`), which reaches
  `SYS_BRK` — implemented.
- `INSTALL_DTV`/`call_tls_init_tp` in `sysdeps/x86_64/nptl/tls.h` use inline
  `arch_prctl(ARCH_SET_FS)` (158) — implemented, and the same mechanism
  static musl already uses on NEWOS.
- `set_tid_address` returns the pid; `rt_sigaction`/`rt_sigprocmask` return
  success; `write`/`exit_group` are implemented. The hello never opens a
  file, so the missing `openat` path is not reached.

- Boot the static glibc hello in QEMU and require the serial banner, correct
  argv/envp/auxv handling and a clean exit status.
- Then try a small coreutils subset. Keep the existing static-musl `/bin`
  toolbox; glibc is an additional port, never a replacement.
- Gate: `make qemu-test` remains at zero failures (27/27 in the current
  changelog) and no `syscall_posix: unknown syscall` spam from the glibc
  binary.

### Stage 4 — dynamic loader (far, optional)

Only after Stage 3: `PT_INTERP`/`ET_DYN` acceptance in `elf_loader.c`,
file-backed `mmap`, and a real `ld.so`. This is a separate milestone with its
own tests; it must not be folded into Stage 1 as a shortcut.

## Non-goals for this port

- Replacing `userland/libc` or changing the native `/bin` build flags.
- Claiming POSIX/Linux compatibility beyond the calls actually implemented
  and tested (`ROADMAP.md` non-goals still apply).
- Shipping glibc headers/binaries without their LGPL/GPL notices and source
  offer; third-party licences stay with their ports.
- Faking unsupported calls as success. A feature is implemented only when the
  code is integrated and its test passes (`ports/openrc-newos/PORTING-NEWOS.md`
  sets the same bar).

## Scope assessment

This is a multi-month port, not a single patch: Stage 0-1 is a toolchain and
sysdeps integration task; Stage 2 is kernel work in process, signals and
memory; Stage 4 is a second loader project. The repository's own notes
(`docs/porting-roadmap.md`) already reject a native toolchain port as
"not planned" — starting this work is a deliberate roadmap change and should
be proposed as an RFC issue before large changes land (`ROADMAP.md`, Process).
