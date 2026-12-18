# AArch64 memcached

memcached 1.6.39 with libevent 2.1.13-stable, both built from the unmodified
upstream tarballs against musl and linked with the Scarlet kernel into one
bootable image for QEMU's AArch64 `virt` machine with a virtio network
device. The stripped release image is 1.6 MB.

The server runs with 64 MB of cache memory, up to 256 connections and one
worker thread.

## Build and run

From the dev shell (`nix develop`):

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-memcached --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-memcached --release
```

## What a run does

The run boots the image in QEMU with memcached forwarded to
`127.0.0.1:11211`, and speaks the text protocol to it
([`tools/memcached_check.py`](tools/memcached_check.py)): `version`, `set`,
`get`, `incr`, `decr`, `delete` and an unknown command. The run then stops
QEMU.

The run exits with 0 if every reply was as expected, and with 1 otherwise.

## Serving

To leave the server running instead of checking it:

```sh
SCARLET_MEMCACHED_SERVE=1 cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-memcached --release
```

Then connect from the host to `127.0.0.1:11211`, for example with
`nc 127.0.0.1 11211`. Ctrl-A X stops QEMU.

## Options

- `SCARLET_MEMCACHED_PORT` is the host port forwarded to memcached (default
  11211).
- `SCARLET_MEMCACHED_SERVE=1` leaves the server running, as above.
- `SCARLET_QEMU_ACCEL` (`hvf`, `kvm` or `tcg`) chooses the QEMU accelerator.
  By default the run uses HVF on an Apple Silicon Mac, KVM on an AArch64
  Linux host with access to `/dev/kvm`, and TCG elsewhere.

## Limits

The server listens on IPv4 only. SASL, TLS, the proxy and extstore are not
built in.
