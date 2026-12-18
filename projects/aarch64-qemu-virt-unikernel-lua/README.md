# AArch64 Lua

The Lua 5.4.7 interpreter, built from the unmodified upstream tarball against
musl and linked with the Scarlet kernel into one bootable image for QEMU's
AArch64 `virt` machine. The stripped release image is 1.0 MB.

The image runs a Lua script from the initramfs:
[`app/hello.lua`](app/hello.lua). The script is not compiled into the image,
so you can edit it and run again without rebuilding.

## Build and run

From the dev shell (`nix develop`):

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-lua --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-lua --release
```

## What a run does

The run boots the image in QEMU, and the interpreter runs `hello.lua`. The
script computes a few values (a loop sum, arithmetic, `string.format`,
`table.concat`), prints them on a line that starts with
`lua unikernel hello`, and asserts each one. A failed assertion makes the
interpreter exit with a non-zero status.

The run exits with the interpreter's exit status (0 when every assertion
holds). It exits with 1 if that line is missing from the console or the
interpreter did not exit within the time limit.

## Options

- `SCARLET_QEMU_ACCEL` (`hvf`, `kvm` or `tcg`) chooses the QEMU accelerator.
  By default the run uses HVF on an Apple Silicon Mac, KVM on an AArch64
  Linux host with access to `/dev/kvm`, and TCG elsewhere.
- `SCARLET_UNIKERNEL_TIMEOUT` is the time limit in seconds (default 5).

## Limits

The image is a single process with no dynamic loader. Lua code runs as
usual, but `require` of a C module, `io.popen` and `os.execute` of a command
fail.
