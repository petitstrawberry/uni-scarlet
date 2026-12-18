# AArch64 Redis

Redis 7.4.2, built from the unmodified upstream tarball.

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-redis
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-redis
```

To leave the server running on host port 6379:

```sh
SCARLET_REDIS_SERVE=1 cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-redis
```
