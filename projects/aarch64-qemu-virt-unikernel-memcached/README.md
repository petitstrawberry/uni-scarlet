# AArch64 QEMU virt unikernel with memcached

memcached 1.6.39 built from the unmodified upstream tarball against the
musl built for Scarlet, with libevent 2.1.13-stable built the same way,
linked with the kernel into one image for QEMU `virt` with a virtio
network device. The runner boots it, speaks the text protocol to it
([`tools/memcached_check.py`](tools/memcached_check.py): VERSION, SET,
GET, INCR, DECR, DELETE, an unknown command), and exits with the
checker's status; memcached has no shutdown command, so the runner
kills QEMU when the checks are done.

Neither configure script can probe the Scarlet musl directly (its tests
link executables, and there is no crt/`_start` outside the final image),
so [`build-memcached.sh`](bsp/build-memcached.sh) configures both trees
once with the shim compiler itself, in cross mode (`--host` set to a
Linux target), so the few run tests are skipped rather than executed.
The test links use lld with a test-only stub archive standing in for
the kernel entries, the same way the final image link resolves them;
that archive is build tooling for the tests and is never linked into
the image. Libevent is then built with the same shim compiler, keeping
its generated headers for memcached's configure. No cross compiler and
no qemu-user emulator are involved. The standalone executable links are
skipped because the BSP supplies the entry point. libevent's `epoll`
backend is the one its configure selects (`HAVE_EPOLL`); `poll` and
`select` are linked too but unused. Cache variables pin the detections
whose cross-mode fallbacks the musl or the kernel's entry table would
contradict (`splice`, `epoll_create1`, endianness, alignment), and
`arc4random`, which musl does not have, falls back to libevent's
bundled copy.

There is no fork and no loader, so `-d` daemonizing is not used (it
forks) and the server runs in the foreground from command-line flags;
upstream has no memcached config file, so the flags after `--` are the
configuration. Threads cannot be configured out: 1.6.39 has no
`--disable-threads` and `thread.c` is always built. `pthread_create`
works through the kernel's thread entry (the scheduler component is
selected by what the image links), so the runner asks for one worker
with `-t 1` and leaves the background threads (maintenance, crawler,
slab mover) to upstream's defaults. Storage is the slab allocator over
the musl `malloc` (this configure has no allocator choice); SASL, TLS,
the proxy and its io_uring backend, seccomp privilege dropping and
extstore are all disabled at configure time. The listener is IPv4 only
(`-l 0.0.0.0`): the kernel's network component has no IPv6.

memcached refuses to run as uid 0 — the unikernel's uid — unless
`-u <user>` names a user, and switching to that user calls
`setgroups`/`setgid`/`setuid`. The kernel has no entries for that
family, so the shim's generic ENOSYS stubs answer them (musl's
`__setxid` likewise) and the calls fail with `ENOSYS`: with `-u root`
memcached therefore stops at the identity switch for now, until the
kernel provides those entries. The runner passes `-u root` and the
initramfs carries [`app/passwd`](app/passwd) for the lookup it does
first.

The board setup, the linker script and the runner are those of
[aarch64-qemu-virt-unikernel-hello](../aarch64-qemu-virt-unikernel-hello/README.md).
The linker script reserves 1 MiB for the program's stack
(`.application_stack`). Nothing guards the stack, so a statement that
nests deeper than that would overwrite what lies below.

## Build and run

From the dev shell (`nix develop`), which provides the memcached and
libevent sources as `SCARLET_MEMCACHED_TARBALL` and
`SCARLET_LIBEVENT_TARBALL`, and the libgcc archive as `SCARLET_LIBGCC_A`:

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-memcached
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-memcached
```

Or through the runner, which also tests the server over the text
protocol:

```sh
sh projects/aarch64-qemu-virt-unikernel-memcached/tools/run.sh
```

`SCARLET_MEMCACHED_PORT` changes the forwarded host port (default
11211) and `SCARLET_MEMCACHED_SERVE=1` leaves the server running
instead of testing it.
