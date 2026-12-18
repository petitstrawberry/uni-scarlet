# AArch64 QEMU virt unikernel with nginx

nginx 1.28.0 built from the unmodified upstream tarball against the musl
built for Scarlet, linked with the kernel into one image for QEMU `virt`
with a virtio network device. It serves static files from `/www` in a
single process; the runner boots it, fetches the index page and a
missing path over HTTP ([`tools/http_check.py`](tools/http_check.py)),
and exits with the checker's status.

There is no fork and no loader, so nginx is configured
[`app/nginx.conf`](app/nginx.conf) with `daemon off` and
`master_process off`: no master process and no worker processes are ever
spawned, and the worker loop runs in the main process. Everything that
would spawn a helper (cache loaders, `fork()`-based modules, `nginx -s`
reloading itself) is not in this build. Signals only ever reach nginx
from itself in a unikernel, so the runner stops QEMU after the checks
instead of asking nginx to quit; `SIGTERM`/`SIGQUIT` sent to itself
would still take the normal graceful-exit path. Only IPv4 is served:
the kernel network has no IPv6.

nginx's configure compiles, links and runs test programs, which a
bare-metal shim musl cannot do, so [`build-nginx.sh`](bsp/build-nginx.sh)
configures once with the shim compiler itself and
`--crossbuild=Linux:6.1:aarch64`, which pins the platform answers
instead of probing the build host. A compiler wrapper that exists only
for those tests performs each test link for real (with a test-only stub
archive standing in for the kernel entries) and then replaces the test
binary with a script that succeeds without running it, so the run tests
record the Linux aarch64 answers without executing aarch64 code on the
host; no cross compiler and no qemu-user emulator are involved. The
handful of answers musl differs on are corrected in the generated
`ngx_auto_config.h` (`strerrordesc_np`, capabilities, BPF, cache-line
sysconf). Only static file serving is configured in: PCRE, zlib, OpenSSL,
the proxy and upstream modules, mail and stream are all off. The
standalone executable link is skipped because the BSP supplies the
entry point; nginx's objects and the handful of TF-mode (`long double`)
helpers from libgcc are linked by the kernel link instead. The
configuration is the whole of [`app/nginx.conf`](app/nginx.conf),
carried on the initramfs and passed with `-c` and `-p` after `--`.

The board setup, the linker script and the runner are those of
[aarch64-qemu-virt-unikernel-hello](../aarch64-qemu-virt-unikernel-hello/README.md).
The linker script reserves 1 MiB for the program's stack
(`.application_stack`). Nothing guards the stack, so a statement that
nests deeper than that would overwrite what lies below.

## Build and run

From the dev shell (`nix develop`), which provides the nginx source as
`SCARLET_NGINX_TARBALL` and the libgcc archive as `SCARLET_LIBGCC_A`:

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-nginx
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-nginx
```

Or through the runner, which also tests the server over HTTP:

```sh
sh projects/aarch64-qemu-virt-unikernel-nginx/tools/run.sh
```

`SCARLET_NGINX_PORT` changes the forwarded host port (default 8080) and
`SCARLET_NGINX_SERVE=1` leaves the server running instead of testing it.
