# AArch64 QEMU virt unikernel with SQLite

SQLite and a C program on musl, linked with the Scarlet kernel into one image
for QEMU `virt`. The program
([`app/demo.c`](bsp/app/demo.c)) builds
two tables in a database file and checks queries against them: an indexed
aggregate, a join with grouping, a recursive query, updates and a constraint.
It then closes and reopens the file to check the rows were written. Its exit
status is the number of failed checks.

SQLite is built ([`build-sqlite.sh`](bsp/build-sqlite.sh)) with its default
Unix operating system layer on the musl built for Scarlet, so the database is
a real file on the kernel's file component (`unikernel-fs`, on by the Nix
image). The root file system is a writable tmpfs, so the database lives for
the run only.

The board setup, the linker script and the runner are those of
[aarch64-qemu-virt-unikernel-hello](../aarch64-qemu-virt-unikernel-hello/README.md).
The release profile is built for size.

The linker script reserves 1 MiB for the program's stack (`.application_stack`).
Nothing guards the stack, so a statement that nests deeper than that would
overwrite what lies below.

## Build and run

From the dev shell (`nix develop`), which provides the SQLite source as
`SCARLET_SQLITE_TARBALL`:

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-sqlite --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-sqlite --release
```
