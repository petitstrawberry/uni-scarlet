# AArch64 Dropbear

The Dropbear 2024.84 SSH server, built from the unmodified upstream tarball
against musl and linked with the Scarlet kernel into one bootable image for
QEMU's AArch64 `virt` machine with a virtio network device. The stripped
release image is 1.5 MB.

The server generates its RSA host key when the first client connects.

## Build and run

From the dev shell (`nix develop`):

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-dropbear --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-dropbear --release
```

## What a run does

The run boots the image in QEMU with the SSH port forwarded to
`127.0.0.1:2222`, and performs an SSH handshake with the server
([`tools/ssh_check.py`](tools/ssh_check.py)). It checks that:

- the banner identifies Dropbear;
- the server offers `curve25519-sha256` and an RSA host key;
- a full curve25519 key exchange succeeds, and the server's RSA signature
  over it verifies.

The run exits with 0 if every check passed, and with 1 otherwise. It does
not log in.

## Serving

To leave the server running instead of checking it:

```sh
SCARLET_DROPBEAR_SERVE=1 cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-dropbear --release
```

The server listens on `127.0.0.1:2222`. Ctrl-A X stops QEMU.

## Options

- `SCARLET_DROPBEAR_PORT` is the host port forwarded to the server (default
  2222).
- `SCARLET_DROPBEAR_SERVE=1` leaves the server running, as above.
- `SCARLET_QEMU_ACCEL` (`hvf`, `kvm` or `tcg`) chooses the QEMU accelerator.
  By default the run uses HVF on an Apple Silicon Mac, KVM on an AArch64
  Linux host with access to `/dev/kvm`, and TCG elsewhere.

## Limits

The image is a single process and cannot fork, so the server handles one
connection and then exits, and it cannot start a shell or a command: the
key exchange works, but a session does not open.
