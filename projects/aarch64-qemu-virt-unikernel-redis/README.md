# AArch64 QEMU virt unikernel with Redis

Redis 7.4.2 built from the unmodified upstream tarball against the musl built
for Scarlet, linked with the kernel into one image for QEMU `virt` with a
virtio network device. The runner boots it, speaks RESP to it
([`tools/resp_check.py`](tools/resp_check.py): PING, SET, GET, INCRBY, INCR,
DEL, an unknown command, SHUTDOWN), and exits with the application's exit
status.

Redis is compiled by its own Makefile ([`build-redis.sh`](bsp/build-redis.sh))
with the cross flags and pins the host decisions need (`MALLOC=libc`,
`BUILD_TLS=no`, `USE_SYSTEMD=no`, `PYTHON=`); the standalone executable link
is skipped because the BSP supplies the entry point, and the objects, the
dependency archives and the handful of TF-mode (`long double`) helpers from
libgcc are linked by the kernel link instead. The configuration is the whole
of [`app/redis.conf`](app/redis.conf), carried on the initramfs and passed as
the argument after `--`.

There is no fork and no loader, so everything that forks is off by
construction and fails with `ENOSYS` where Redis reaches it: `daemonize`,
`BGSAVE`/`BGREWRITEAOF`, replication's forked child, `DEBUG RESTART` and
`save`/`appendonly` persistence (both set off in the shipped configuration).
`setrlimit` is likewise stubbed; Redis tolerates that and reduces
`maxclients` to what the 1024 descriptor limit allows. Synchronous `SAVE`
works through the file component.

The board setup, the linker script and the runner are those of
[aarch64-qemu-virt-unikernel-hello](../aarch64-qemu-virt-unikernel-hello/README.md).
The linker script reserves 1 MiB for the program's stack
(`.application_stack`). Nothing guards the stack, so a statement that nests
deeper than that would overwrite what lies below.

## Build and run

From the dev shell (`nix develop`), which provides the Redis source as
`SCARLET_REDIS_TARBALL` and the libgcc archive as `SCARLET_LIBGCC_A`:

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-redis
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-redis
```

Or through the runner, which also tests the server over RESP:

```sh
sh projects/aarch64-qemu-virt-unikernel-redis/tools/run.sh
```

`SCARLET_REDIS_PORT` changes the forwarded host port (default 6379) and
`SCARLET_REDIS_SERVE=1` leaves the server running instead of testing it.
