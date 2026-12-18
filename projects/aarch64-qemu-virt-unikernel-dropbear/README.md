# AArch64 Dropbear

The Dropbear SSH server.

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-dropbear
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-dropbear
```

To leave the server running on host port 2222:

```sh
SCARLET_DROPBEAR_SERVE=1 cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-dropbear
```
