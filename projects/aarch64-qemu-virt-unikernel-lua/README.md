# AArch64 QEMU virt unikernel with Lua

Lua 5.4.7, built from the unmodified upstream tarball and linked with the
Scarlet kernel into one image for QEMU `virt`. The runner boots it, runs
[`app/hello.lua`](app/hello.lua) from the initramfs, checks the console for
the script's `lua unikernel hello` marker line, and exits with the
application's exit status.

The script computes a loop sum, integer arithmetic, `string.upper` and
`string.format` values and a `table.concat` result, prints them on the
marker line, and asserts each one. A failed assertion makes the interpreter
exit non-zero; a passing run exits 0.

Lua is compiled by its own Makefile ([`build-lua.sh`](bsp/build-lua.sh)) for
the upstream `generic` platform, with the cross flags
(`-nostdinc -isystem <musl>/include`, `-fno-pic -fno-stack-protector`) and
only the `liblua.a` and `lua.o` targets: the standalone interpreter link and
`luac` are skipped because the BSP supplies the entry point, and `liblua.a`
is linked wholesale so every standard library the interpreter registers at
startup is in the image. The script is carried on the initramfs and passed
as the argument after `--`. Lua scripts themselves are read as ordinary
files, so `dofile` of a path on the root file system works, as the main
script demonstrates.

There is no fork and no loader, and the generic platform is chosen so that
nothing in Lua pretends otherwise: no `LUA_USE_LINUX`, `LUA_USE_POSIX`,
`LUA_USE_DLOPEN` or `LUA_USE_READLINE` is defined. The consequences, exactly
as the upstream sources branch on those macros:

- **Dynamic loading is off.** `loadlib.c` takes its fallback branch, so
  `package.loadlib` and `require` of a C module fail cleanly with
  `dynamic libraries not enabled; check your Lua installation` (and
  `package.loadlib`'s failure tag `absent`) instead of calling `dlopen`.
  There is no dynamic loader for a shared object to load into.
- **`io.popen` raises an error.** `liolib.c`'s `l_popen` is the ISO C stub,
  so `io.popen` calls `luaL_error` with `'popen' not supported` — a catchable
  Lua error, not a spawned process. No `popen` symbol is referenced.
- **`os.execute` cannot run a command.** The generic build does not stub
  this one out: `loslib.c`'s `l_system` defaults to `system(cmd)`, and this
  musl's `system` goes through `posix_spawn("/bin/sh", ...)`, whose
  `__clone` is the shim's `ENOSYS` stub, so no process is ever spawned and
  `os.execute` reports failure rather than running the command. The one
  case that spawns nothing is `os.execute()` with no argument: musl's
  `system(NULL)` returns 1 without trying, so it reports `true` — which
  must not be read as a shell being available.

The board setup, the linker script and the runner are those of
[aarch64-qemu-virt-unikernel-hello](../aarch64-qemu-virt-unikernel-hello/README.md).
The release profile is built for size.

The linker script reserves 1 MiB for the program's stack
(`.application_stack`). Nothing guards the stack, so a statement that
recurses deeper than that (deeply nested Lua calls included) would
overwrite what lies below.

## Build and run

From the dev shell (`nix develop`), which provides the Lua source as
`SCARLET_LUA_TARBALL`:

```sh
cargo scarlet build --project projects/aarch64-qemu-virt-unikernel-lua --release
cargo scarlet run --project projects/aarch64-qemu-virt-unikernel-lua --release
```

Or through the runner, which also checks the console for the marker line:

```sh
sh projects/aarch64-qemu-virt-unikernel-lua/tools/run.sh
```
