# AArch64 httpd

A small HTTP server in C on musl ([`bsp/app/httpd.c`](bsp/app/httpd.c)),
linked with the Scarlet kernel into one bootable image for QEMU's AArch64
`virt` machine. It serves files over virtio-net and keeps its request log on
an ext2 disk. The stripped release image is 1.2 MB.

The server sends the files under `/www`:

- [`rootfs/`](rootfs) is packed into the initramfs and becomes the root file
  system, so `rootfs/www/index.html` is the index page.
- [`disk/`](disk) is packed into an ext2 disk image, mounted at `/www/disk`.
- `GET /log` sends the request log, and `GET /quit` stops the server.

## Build and run

From the dev shell (`nix develop`):

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-httpd --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-httpd --release
```

## What a run does

The run boots the image in QEMU with the server forwarded to
`127.0.0.1:8080`, and checks it with `curl`: a file from the initramfs, the
index page, a 404 for a missing file, the log, and a file from the disk. It
then asks the server to quit and reads the log back from the disk image.

The run exits with the server's exit status (0), or with 1 if a check failed
or the server did not answer.

## Serving

To leave the server running instead of checking it:

```sh
SCARLET_HTTPD_SERVE=1 cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-httpd --release
```

Open <http://127.0.0.1:8080/>. Ctrl-A X stops QEMU.

## Options

- `SCARLET_HTTPD_PORT` is the host port forwarded to the server (default
  8080).
- `SCARLET_HTTPD_SERVE=1` leaves the server running, as above.
- `SCARLET_HTTPD_DHCP=1` makes the kernel get its address from QEMU's DHCP
  server instead of using a fixed one.
- `SCARLET_QEMU_ACCEL` (`hvf`, `kvm` or `tcg`) chooses the QEMU accelerator.
  By default the run uses HVF on an Apple Silicon Mac, KVM on an AArch64
  Linux host with access to `/dev/kvm`, and TCG elsewhere.
