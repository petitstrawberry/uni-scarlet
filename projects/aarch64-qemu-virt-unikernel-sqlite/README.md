# AArch64 SQLite

SQLite 3.53.3, built from the unmodified upstream amalgamation against musl
and linked with the Scarlet kernel into one bootable image for QEMU's
AArch64 `virt` machine. The stripped release image is 1.6 MB.

The image runs a C program ([`bsp/app/demo.c`](bsp/app/demo.c)) that uses
SQLite on a database file, `/data.db`. The root file system is in memory, so
the database lasts for the run only.

## Build and run

From the dev shell (`nix develop`):

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-sqlite --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-sqlite --release
```

## What a run does

The run boots the image in QEMU. The program creates two tables, inserts
2000 rows, and checks queries against them: an aggregate over an index, a
join with grouping, a recursive query, string functions, an update and a
delete, a constraint, and an integrity check. It then closes and reopens the
file to check that the rows were written. It prints `ok` or `FAIL` for each
check.

The program exits with the number of failed checks, and the run exits with
that status. The run exits with 1 if the program did not exit within the
time limit.

## Options

- `SCARLET_QEMU_ACCEL` (`hvf`, `kvm` or `tcg`) chooses the QEMU accelerator.
  By default the run uses HVF on an Apple Silicon Mac, KVM on an AArch64
  Linux host with access to `/dev/kvm`, and TCG elsewhere.
- `SCARLET_UNIKERNEL_TIMEOUT` is the time limit in seconds (default 5).
