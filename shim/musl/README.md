# musl for Scarlet unikernels

Builds musl 1.2.5 so that each libc function calls the kernel entries it needs
by name. An image then contains only the system call handlers behind the libc
functions the application links.

- `build.sh <riscv64|aarch64> <out>` unpacks `SCARLET_MUSL_TARBALL` (set by the
  dev shell), applies the changes below and leaves `<out>/lib/libc.a` and
  `<out>/include`.
- `syscall_arch.awk` generates musl's `syscall_arch.h` from
  `../c/scarlet_unikernel_linux.h`. musl writes `__syscall(SYS_write, ...)`; the
  generated macros turn that into a call of `scarlet_unikernel_linux_write`.
  `syscall_numbers.awk` first makes every number a single token. The same
  generator writes the public `bits/scarlet_syscall.h` (installed with the
  headers, included by `<sys/syscall.h>`): a per-number direct-call wrapper
  plus a `syscall()` macro with the same semantics as musl's own, so an
  application's constant `syscall(SYS_*, ...)` calls the kernel entry
  directly, with errno conversion, and unused wrappers leave no code behind.
- `stubs.c` holds the generic stubs for calls no image can perform
  (`pthread_cancel`, `__clone`, and the `scarlet_unikernel_linux_*` entries
  the kernel has no direct entry for: `clone`, `execve`, `setitimer`,
  `setrlimit`, `setsid`, `truncate`, `wait4`), folded into `libc.a` by
  `build.sh`. Each returns `-ENOSYS`, so musl turns the call into
  `errno = ENOSYS` and a `-1` return, and a caller that checks the result
  degrades instead of the image failing to link.
- `unikernel.patch` makes cancellation points ordinary calls and drops the
  startup check meant for set-user-ID programs.
- `start.c` enters `__libc_start_main` with the arguments, auxiliary vector and
  thread-local template that an ELF loader would have provided. The arguments
  and environment come from the boot command line: `NAME=value` words before
  `--` are the environment, the words after it are `argv[1..]`.
The demo programs (`hello.c`, `checks.c`, `threads.c`, `files.c`, `sockets.c`)
live in the hello projects' `bsp/app/`, not here: this directory is the
toolchain, they are applications.

Numbers exist only while musl is compiled. A call whose number is not a
constant does not compile, so nothing in the image looks a handler up by
number.

## What an application cannot use

These fail to link:

- The `setuid()` family, which pass the number at run time. Their sources are
  removed.
- Any function that needs a call the kernel has no entry for and that
  `stubs.c` does not cover. The undefined symbol
  `scarlet_unikernel_linux_<name>` says which; `alarm`, for example, needs
  `setitimer`, which the stub fails with `ENOSYS`. Adding a real entry to
  the kernel's table and to `scarlet_unikernel_linux.h` replaces the stub
  with the handler.

The `syscall()` function is a macro (see above), so it only works as a call
with a constant number: `syscall(SYS_write, ...)`. A run-time number, a
parenthesised `(SYS_write)`, and taking the address of `syscall` do not
compile. Applications that need a computed number have no way to perform it.

`pthread_cancel()` returns `ENOSYS` (from `stubs.c`) rather than failing to
link. `clone()` and what uses it cannot be performed: `__clone` returns
twice, which a function call cannot do, so `stubs.c` fails it with `ENOSYS`
instead of letting it link.

musl's `vfork` and signal return are assembly with a trapping instruction. A
system call exception panics. Signal handlers do not use the signal return:
the kernel calls the handler of a signal the program sends itself as a
function (see [Signals](../../https://github.com/petitstrawberry/Scarlet/blob/dev/docs/kernel/unikernel.md#signals)).

## Files and sockets

The calls that take a path and the socket calls have entries, but their
handlers need a kernel [component](../../https://github.com/petitstrawberry/Scarlet/blob/dev/docs/kernel/unikernel.md).
`cargo scarlet` selects the file component for an image that links `openat`
the network component for one that links `socket` and AF_UNIX sockets for one
that links `socketpair`; without the component the call fails with `ENOSYS`.

## Threads

`pthread_create` calls `scarlet_unikernel_linux_clone_thread`, which starts a
function on a new thread instead of returning twice. A detached thread ends in
`scarlet_unikernel_linux_exit_unmap`, which releases the stack the thread is
running on. `cargo scarlet` selects the kernel's `unikernel-scheduler` component
for an image that links the first of these.

The kernel's handlers run on the calling thread's stack, and the kernel backs
the whole stack with memory when the thread starts. A stack smaller than 68 KiB
is enlarged to that; one the application supplies itself must have at least
64 KiB below the thread's start arguments, or `pthread_create` returns `EAGAIN`.

## Floating point

The kernel's AAPCS64 ABI passes floating point in FP registers, so musl is
built hard-float too on AArch64, and the applications with it: the float
helpers in compiler-rt and libgcc read their arguments from `d0`/`v0`, and a
soft-float build would leave them in general registers instead. On AArch64
the build removes the floating-point and NEON assembly in favour of the
generic C versions; `setjmp` still saves `d8`-`d15`. RISC-V stays soft-float:
`-march=rv64imac` has no F extension, so FP values travel in general-purpose
registers there, which every side agrees on.

## Linker script

The BSP's linker script provides `__TLS_START`, `__TLS_DATA_END`, `__TLS_END`,
the constructor and destructor arrays, and a `.got` section inside the kernel
image range. musl reaches weak symbols through the GOT, and a GOT placed after
`__KERNEL_SPACE_END` is not mapped.
