# RISC-V 64 hello

A C program on musl, linked with the Scarlet kernel into one bootable image
for QEMU's RISC-V 64 `virt` machine. By default the program
([`bsp/app/hello.c`](bsp/app/hello.c)) prints one line. The build can link a
set of checks of the C library and the kernel instead.

With the file, socket and thread checks linked in, the stripped release image is 1.9 MB.

## Build and run

From the dev shell (`nix develop`):

```sh
cargo scarlet build --project projects/riscv64-qemu-virt-unikernel-hello --release
cargo scarlet run --project projects/riscv64-qemu-virt-unikernel-hello --release
```

## What a run does

The run boots the image in QEMU on OpenSBI. The program prints
`Hello from musl on Scarlet` and exits with status 0. The run exits with the
program's status, or with 1 if the program did not exit within the time
limit.

## Optional checks

Set these variables in the environment of both `cargo scarlet` commands.
Each one replaces the hello program with a program that runs checks and
exits with the number that failed.

| Variable | Checks |
| --- | --- |
| `HELLO_CHECKS=1` | the C library (memory, formatting, math, signals, time) and the kernel's entries called directly |
| `HELLO_THREADS=1` | the above, and threads: mutexes, condition variables, thread-local data |
| `HELLO_FILES=1` | the above, and files: reading, writing, directories, links, `mmap`, mounting |
| `HELLO_SOCKETS=1` | the above, and sockets: TCP and UDP over loopback, a socket pair |

The variables combine. Threads, files and sockets each add the kernel
component they need to the image, so the image grows with each one.

```sh
export HELLO_FILES=1 HELLO_SOCKETS=1
cargo scarlet build --project projects/riscv64-qemu-virt-unikernel-hello --release
cargo scarlet run --project projects/riscv64-qemu-virt-unikernel-hello --release
```

## Options

- `SCARLET_UNIKERNEL_CMDLINE` is the boot command line. It gives the program
  its environment and, after `--`, its arguments.
- `SCARLET_UNIKERNEL_TIMEOUT` is the time limit in seconds (default 5).
