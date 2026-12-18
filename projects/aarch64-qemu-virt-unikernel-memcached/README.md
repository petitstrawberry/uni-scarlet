# AArch64 memcached

memcached 1.6.39 with libevent 2.1.13-stable, both built from the unmodified upstream tarballs.

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-memcached
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-memcached
```

To leave the server running on host port 11211:

```sh
SCARLET_MEMCACHED_SERVE=1 cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-memcached
```
