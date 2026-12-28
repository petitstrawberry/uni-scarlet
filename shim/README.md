# C support for Scarlet unikernels

Unikernel images are built from source, and a C application connects to the
kernel through musl. A program can also call the kernel's entries without a C
library. Running unmodified binaries is a separate feature.

This directory is the toolchain: scripts and headers shared by every project.
Demo and example programs live with the project that runs them, under its
`bsp/app/`.

- [`musl/`](musl/README.md) builds musl so that its system calls become calls of
  `scarlet_unikernel_linux_*` by name, and starts a musl program.
- [`uk-cc`](uk-cc) compiles and links an application like any cross compiler.
  Its link step, [`uk-ld`](uk-ld), leaves one relocatable object for the kernel
  image to link, and fails when a function or a kernel entry is missing.
- [`sysroot.sh`](sysroot.sh) makes the sysroot `uk-cc` runs from.
- [`kernel-features.sh`](kernel-features.sh) lists the kernel features such an
  application needs. The Nix build and [`uk`](../cli/README.md) turn them on.
- [`c/`](c/README.md) has the C declarations of the kernel's entries.
- [`build-driver.rs`](build-driver.rs) is the shared build script every
  project's `bsp/build.rs` includes after declaring its config: it builds
  musl, runs the project's recipe scripts, compiles its C sources and links
  everything with the kernel. A project declares what it is; the driver is
  where the build lives, so the seven `build.rs` files do not drift apart.
