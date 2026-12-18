# RISC-V 64 hello (no libc)

A C program that prints one line through the kernel entries, without a C library.

```sh
cargo scarlet build --project projects/riscv64-qemu-virt-unikernel-hello-nolibc --release
cargo scarlet run --project projects/riscv64-qemu-virt-unikernel-hello-nolibc --release
```
