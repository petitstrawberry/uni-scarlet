# AArch64 hello (no libc)

A C program with no C library, linked with the Scarlet kernel into one
bootable image for QEMU's AArch64 `virt` machine. The program
([`bsp/app/hello.c`](bsp/app/hello.c)) calls two kernel entries, `write` and
`exit_group`, and nothing else, so the image shows what the kernel alone
needs: the stripped release image is 396 KB.

## Build and run

From the dev shell (`nix develop`):

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-hello-nolibc --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-hello-nolibc --release
```

## What a run does

The run boots the image in QEMU. The program prints
`Hello from C on Scarlet` and exits with status 0. The run exits with the
program's status, or with 1 if the program did not exit within the time
limit.

## Options

- `SCARLET_QEMU_ACCEL` (`hvf`, `kvm` or `tcg`) chooses the QEMU accelerator.
  By default the run uses HVF on an Apple Silicon Mac, KVM on an AArch64
  Linux host with access to `/dev/kvm`, and TCG elsewhere.
- `SCARLET_UNIKERNEL_TIMEOUT` is the time limit in seconds (default 5).
