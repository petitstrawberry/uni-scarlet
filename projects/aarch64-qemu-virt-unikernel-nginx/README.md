# AArch64 nginx

nginx 1.28.0, built from the unmodified upstream tarball, serving static files.

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-nginx
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-nginx
```

To leave the server running on host port 8080:

```sh
SCARLET_NGINX_SERVE=1 cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-nginx
```
