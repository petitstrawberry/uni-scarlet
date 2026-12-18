# AArch64 httpd

A small HTTP server that serves files over virtio-net.

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-httpd --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-httpd --release
```

To leave the server running on host port 8080:

```sh
SCARLET_HTTPD_SERVE=1 cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-httpd --release
```
