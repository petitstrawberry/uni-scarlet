<p align="center">
  <img src="assets/logo.svg" alt="uni-scarlet" width="200">
</p>

# uni-scarlet

Linux apps from unmodified source, linked with only the
[Scarlet](https://github.com/petitstrawberry/Scarlet) kernel parts they use.

## Projects

| Project | Application |
| --- | --- |
| [aarch64 hello (no libc)](projects/aarch64-qemu-virt-unikernel-hello-nolibc) | C without a C library |
| [riscv64 hello (no libc)](projects/riscv64-qemu-virt-unikernel-hello-nolibc) | C without a C library |
| [aarch64 hello](projects/aarch64-qemu-virt-unikernel-hello) | C on musl |
| [riscv64 hello](projects/riscv64-qemu-virt-unikernel-hello) | C on musl |
| [aarch64 httpd](projects/aarch64-qemu-virt-unikernel-httpd) | HTTP server |
| [aarch64 SQLite](projects/aarch64-qemu-virt-unikernel-sqlite) | SQLite |
| [aarch64 Redis](projects/aarch64-qemu-virt-unikernel-redis) | Redis |
| [aarch64 Lua](projects/aarch64-qemu-virt-unikernel-lua) | Lua |
| [aarch64 nginx](projects/aarch64-qemu-virt-unikernel-nginx) | nginx |
| [aarch64 memcached](projects/aarch64-qemu-virt-unikernel-memcached) | memcached |
| [aarch64 Dropbear](projects/aarch64-qemu-virt-unikernel-dropbear) | Dropbear SSH server |

All run on QEMU's `virt` machine.

## Build and run

```sh
nix develop
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-httpd --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-httpd --release
```

## License

[MIT](LICENSE)
