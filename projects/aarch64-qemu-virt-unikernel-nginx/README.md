# AArch64 nginx

nginx 1.28.0, built from the unmodified upstream tarball against musl and
linked with the Scarlet kernel into one bootable image for QEMU's AArch64
`virt` machine with a virtio network device. The stripped release image is
1.7 MB.

nginx runs as a single process and serves static files. The run puts its
configuration, [`app/nginx.conf`](app/nginx.conf), and the files under
[`app/www/`](app/www) on the initramfs.

## Build and run

From the dev shell (`nix develop`):

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-nginx --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-nginx --release
```

## What a run does

The run boots the image in QEMU with nginx forwarded to `127.0.0.1:8080`,
and makes HTTP requests to it ([`tools/http_check.py`](tools/http_check.py)):
`GET /` must return the index page with status 200, and a missing path must
return 404. The run then stops QEMU.

The run exits with 0 if every check passed, and with 1 otherwise.

## Serving

To leave the server running instead of checking it:

```sh
SCARLET_NGINX_SERVE=1 cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-nginx --release
```

Open <http://127.0.0.1:8080/>. Ctrl-A X stops QEMU.

## Options

- `SCARLET_NGINX_PORT` is the host port forwarded to nginx (default 8080).
- `SCARLET_NGINX_SERVE=1` leaves the server running, as above.
- `SCARLET_QEMU_ACCEL` (`hvf`, `kvm` or `tcg`) chooses the QEMU accelerator.
  By default the run uses HVF on an Apple Silicon Mac, KVM on an AArch64
  Linux host with access to `/dev/kvm`, and TCG elsewhere.

## Limits

Only static file serving over IPv4 is built in: there is no TLS, gzip,
rewriting or proxying. nginx runs without a master process and worker
processes, because the image is a single process.
