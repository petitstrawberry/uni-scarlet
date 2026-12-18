# AArch64 Redis

Redis 7.4.2, built from the unmodified upstream tarball against musl and
linked with the Scarlet kernel into one bootable image for QEMU's AArch64
`virt` machine with a virtio network device. The stripped release image is
3.1 MB.

The server's configuration is [`app/redis.conf`](app/redis.conf), which the
run puts on the initramfs.

## Build and run

From the dev shell (`nix develop`):

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-redis --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-redis --release
```

## What a run does

The run boots the image in QEMU with Redis forwarded to `127.0.0.1:6379`,
and speaks the Redis protocol to it
([`tools/resp_check.py`](tools/resp_check.py)): `PING`, `SET`, `GET`,
`INCRBY`, `INCR`, `DEL`, an unknown command, and finally
`SHUTDOWN NOSAVE`, which ends the server.

The run exits with 0 if every reply was as expected and the server exited,
and with 1 otherwise.

## Serving

To leave the server running instead of checking it:

```sh
SCARLET_REDIS_SERVE=1 cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-redis --release
```

Then connect from the host, for example with `redis-cli -p 6379`. Ctrl-A X
stops QEMU.

## Options

- `SCARLET_REDIS_PORT` is the host port forwarded to Redis (default 6379).
- `SCARLET_REDIS_SERVE=1` leaves the server running, as above.
- `SCARLET_QEMU_ACCEL` (`hvf`, `kvm` or `tcg`) chooses the QEMU accelerator.
  By default the run uses HVF on an Apple Silicon Mac, KVM on an AArch64
  Linux host with access to `/dev/kvm`, and TCG elsewhere.

## Limits

The image is a single process, so nothing that forks works: background
saves (`BGSAVE`, `BGREWRITEAOF`) and `daemonize`. The shipped configuration
turns persistence off.
