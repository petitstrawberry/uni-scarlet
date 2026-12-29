# uk

`uk` makes a unikernel from an application, without a project of its own in
this repository. It is in the dev shell (`nix develop`); in a checkout,
`cli/uk` is the same tool with the checkout's shim and boards.

```sh
uk new hello
cd hello
uk run -- one two
```

## Commands

- `uk new <directory>` starts a C project: `main.c` and `uk.toml`.
- `uk cc <arguments>` is the C compiler, also as `uk-cc` for a build system's
  `CC`. `UK_BOARD` chooses the board.
- `uk build [application]` links the application with the kernel into
  `<application>.elf`, or the file `-o` names.
- `uk run [application] [-- arguments]` builds the image in the same way, boots
  it on QEMU and exits with the application's status, or 125 if there is none.
  `--root` is a directory whose files the application finds at `/`,
  `--publish HOST:GUEST` forwards a TCP port, and `--env NAME=value` sets a
  variable. Ctrl-A X stops the image.

`build` and `run` take what `uk cc` linked, for example:

```sh
make -C lua-5.4.7/src lua CC=uk-cc AR="llvm-ar rcs" RANLIB=llvm-ranlib
uk run lua-5.4.7/src/lua -- -e 'print(_VERSION)'
```

The kernel components (files, the network, threads) are the ones the
application's system calls need. The default build is quick to repeat;
`--release` builds the kernel for size. `-v` shows cargo's output and the boot
messages.

## uk.toml

Without an application, `build` and `run` read `uk.toml` in the current
directory or one above it. Only `app` is needed.

```toml
app = "src/lua"                 # what `uk cc` links
# Run with uk-cc on the PATH, and CC and UK_SYSROOT set.
build = "make -C src lua CC=uk-cc AR='llvm-ar rcs' RANLIB=llvm-ranlib"
board = "aarch64-qemu-virt"     # or riscv64-qemu-virt
stack-size-kib = 1024           # the initial thread's stack
features = []                   # kernel features to add to those found

[run]
root = "root"
args = ["/hello.lua"]
env = { LUA_PATH = "/?.lua" }
publish = ["8080:80"]
memory-mib = 1024
```

## Limits

- Arguments and variables travel on the boot command line: no spaces, at most
  31 arguments, and 1023 bytes in all.
- The initramfs is the only file system `uk run` sets up. The projects show how
  to attach an ext2 disk.
- The initial thread's stack has no guard page: what overflows it overwrites
  the kernel's data without a message.
- The image's console has no end of input, so an application that reads piped
  input to its end waits forever.

## How it builds

An image is a [board](../boards) and one application. `uk` copies the board and
the shim to a cache (`UK_CACHE`, by default `~/.cache/uni-scarlet`), turns on
the kernel features there and runs `cargo scarlet build`. The applications of a
board share the kernel's build, so only the first image with a set of features
compiles the kernel. The cache can be deleted at any time.

`cli/test.sh [uk] [board]` tests the tool.
