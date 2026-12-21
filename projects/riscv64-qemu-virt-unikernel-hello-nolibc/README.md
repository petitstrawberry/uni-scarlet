# RISC-V 64 hello (no libc)

A C program with no C library, linked with the Scarlet kernel into one
bootable image for QEMU's RISC-V 64 `virt` machine. The program
([`bsp/app/hello.c`](bsp/app/hello.c)) calls two kernel entries, `write` and
`exit_group`, and nothing else, so the image shows what the kernel alone
needs: the stripped release image is 293 KB.

## Build and run

From the dev shell (`nix develop`):

```sh
cargo scarlet build --project projects/riscv64-qemu-virt-unikernel-hello-nolibc --release
cargo scarlet run --project projects/riscv64-qemu-virt-unikernel-hello-nolibc --release
```

## What a run does

The run boots the image in QEMU on OpenSBI. The program prints
`Hello from C on Scarlet` and exits with status 0. The run exits with the
program's status, or with 1 if the program did not exit within the time
limit.

## Options

- `SCARLET_UNIKERNEL_TIMEOUT` is the time limit in seconds (default 5).
