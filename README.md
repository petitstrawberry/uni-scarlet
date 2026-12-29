<p align="center">
  <img src="assets/logo.svg" alt="uni-scarlet" width="200">
</p>

# uni-scarlet

Linux apps from unmodified source, linked with only the
[Scarlet](https://github.com/petitstrawberry/Scarlet) kernel parts they use.

An application is built against musl and linked with the Scarlet kernel into
one bootable image. Its system calls are direct calls of the kernel's Linux
handlers, so the link leaves out every handler, and every kernel component,
the application does not reach. `cargo scarlet` reads what the image links
and adds the scheduler, files, the network and local sockets when the
application uses them.

Existing binaries are not loaded: an application is rebuilt from source.

## Projects

| Project | Application | Image |
| --- | --- | --- |
| [aarch64 hello (no libc)](projects/aarch64-qemu-virt-unikernel-hello-nolibc) | C calling the kernel entries directly | 396 KB |
| [riscv64 hello (no libc)](projects/riscv64-qemu-virt-unikernel-hello-nolibc) | the same on RISC-V | 293 KB |
| [aarch64 hello](projects/aarch64-qemu-virt-unikernel-hello) | C on musl, with optional checks of files, sockets and signals | 1.1 MB with files and sockets |
| [riscv64 hello](projects/riscv64-qemu-virt-unikernel-hello) | the same on RISC-V, with threads | 1.9 MB with files, sockets and threads |
| [aarch64 httpd](projects/aarch64-qemu-virt-unikernel-httpd) | an HTTP server on virtio-net, logging to an ext2 disk | 1.2 MB |
| [aarch64 SQLite](projects/aarch64-qemu-virt-unikernel-sqlite) | the SQLite amalgamation, built unmodified, on the file component | 1.6 MB |
| [aarch64 Redis](projects/aarch64-qemu-virt-unikernel-redis) | Redis 7 servers, built unmodified, on virtio-net | 3.1 MB |
| [aarch64 Lua](projects/aarch64-qemu-virt-unikernel-lua) | Lua 5.4, built unmodified, running a script from the initramfs | 1.0 MB |
| [aarch64 nginx](projects/aarch64-qemu-virt-unikernel-nginx) | nginx, built unmodified, single process on virtio-net | 1.6 MB |
| [aarch64 memcached](projects/aarch64-qemu-virt-unikernel-memcached) | memcached with libevent, built unmodified, on virtio-net | 1.6 MB |
| [aarch64 Dropbear](projects/aarch64-qemu-virt-unikernel-dropbear) | Dropbear SSH server, built unmodified, on virtio-net | 1.5 MB |

All run on QEMU's `virt` machine. Sizes are of the stripped release image.

## Build and run

```sh
nix develop
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-httpd --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-httpd --release
```

## Your own application

[`uk`](cli/README.md) makes an image from a C application without a project
here:

```sh
nix develop
uk new hello && cd hello
uk run
```

## License

[MIT](LICENSE)
