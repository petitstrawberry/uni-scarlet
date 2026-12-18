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
| [aarch64 SQLite](projects/aarch64-qemu-virt-unikernel-sqlite) | the SQLite amalgamation, built unmodified, on the file component | 1.1 MB |
| [aarch64 Redis](projects/aarch64-qemu-virt-unikernel-redis) | Redis 7 servers, built unmodified, on virtio-net | 3.1 MB |
| [aarch64 Lua](projects/aarch64-qemu-virt-unikernel-lua) | Lua 5.4, built unmodified, running a script from the initramfs | 1.0 MB |
| [aarch64 nginx](projects/aarch64-qemu-virt-unikernel-nginx) | nginx, built unmodified, single process on virtio-net | 1.7 MB |
| [aarch64 memcached](projects/aarch64-qemu-virt-unikernel-memcached) | memcached with libevent, built unmodified, on virtio-net | 1.6 MB |
| [aarch64 Dropbear](projects/aarch64-qemu-virt-unikernel-dropbear) | Dropbear SSH server, built unmodified, on virtio-net | 1.5 MB |

All run on QEMU's `virt` machine. Sizes are of the stripped release image.

## Build and run

The dev shell has the toolchain, `cargo scarlet`, QEMU, and the musl and
SQLite sources:

```sh
nix develop
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-httpd --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-httpd --release
```

The run exits with the application's exit status. Each project's README says
what it does and which environment variables change it.

### With Nix only

Each project also builds as a Nix package, so its build tree stays in the Nix
sandbox and the image in the store, shared by every checkout, instead of in
the project's `.scarlet/` and `bsp/target/`:

```sh
nix build .#aarch64-qemu-virt-unikernel-httpd   # result/kernel.elf
nix run .#aarch64-qemu-virt-unikernel-httpd
```

The packages are named after the projects. `aarch64-qemu-virt-unikernel-hello-checks`
and `riscv64-qemu-virt-unikernel-hello-checks` are the hello images with every
check on. The kernel is the Scarlet revision `scarlet.toml` pins, and the
crates come from `bsp/Cargo.lock`, so neither needs a hash in Nix.

`cargo scarlet build` adds the kernel features an image links by itself; the
Nix build only reports one that is missing, and `nix/images.nix` names them
for each package.

## The kernel

Each project's `scarlet.toml` pins the Scarlet revision it is built with:

```toml
[bsp.kernel]
source = { git = "https://github.com/petitstrawberry/Scarlet", rev = "..." }
```

To work on the kernel at the same time, point `source` at a checkout instead,
for example `source = { path = "../../../Scarlet/kernel" }`, and do not commit
that change. The kernel's side, its components and the boot command line, is
described in Scarlet's
[`docs/kernel/unikernel.md`](https://github.com/petitstrawberry/Scarlet/blob/dev/docs/kernel/unikernel.md).

CI builds and runs every project with the pinned kernel, and every day with
Scarlet's `dev` branch, so a kernel change that breaks a project shows before
the pin moves. To move the pin, change `rev` in each `scarlet.toml`, rebuild,
and commit the updated `scarlet.lock` and `bsp/Cargo.lock` files.

## Layout

- `projects/`: one directory per image: its board support (`bsp/`), runner
  (`tools/run.sh`) and files.
- `shim/`: what the applications are built with: the kernel entries for C
  (`c/`), musl turned to call them (`musl/`) and the build driver their
  `build.rs` files include (`build-driver.rs`). Each application's own build
  recipe and sources live with the project.
- `targets/`: the Rust target specifications of the kernel's boot targets.

## License

[MIT](LICENSE)
