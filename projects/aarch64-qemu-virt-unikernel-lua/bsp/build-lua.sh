#!/bin/sh
# Compile Lua 5.4.7 from the unmodified upstream tarball for a Scarlet
# unikernel image, on the generic platform. The standalone interpreter
# link is skipped on purpose: the BSP image supplies _start, so this
# script leaves liblua.a and lua.o (which carries main) for the kernel
# link to pick up.
#
# Usage: build-lua.sh <riscv64|aarch64> <musl output directory> <output directory>
#
# Environment:
#   SCARLET_LUA_TARBALL  lua-5.4.7.tar.gz (the dev shell sets it)
#   TARGET_CC            clang (default: clang)
#   SCARLET_LIBGCC_A       libgcc.a whose __*_tf3 helpers the link extracts.
#                          Lua's printf/scanf paths in musl use long double
#                          (the TF mode on aarch64); Rust's compiler_builtins
#                          has no TF helpers, so they come from libgcc, as
#                          in the Redis project. The Nix build sets this.
#
# Output: <out>/liblua.a, <out>/lua.o and <out>/quad/*.o.
set -eu

arch=${1:?architecture}
musl=${2:?musl output directory}
out=${3:?output directory}
here=$(cd "$(dirname "$0")" && pwd)
tarball=${SCARLET_LUA_TARBALL:?set SCARLET_LUA_TARBALL to lua-5.4.7.tar.gz}
cc=${TARGET_CC:-clang}

case $arch in
riscv64)
    flags="--target=riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -mcmodel=medany"
    ;;
aarch64)
    flags="--target=aarch64-unknown-none-elf"
    ;;
*)
    echo "build-lua.sh: unsupported architecture $arch" >&2
    exit 1
    ;;
esac

# The generic platform is the pin where Lua decides about the host it
# builds on: no LUA_USE_LINUX, LUA_USE_POSIX, LUA_USE_DLOPEN or
# LUA_USE_READLINE is defined. In the upstream sources that means:
# - loadlib.c takes its fallback branch: package.loadlib and require of
#   a C module fail with "dynamic libraries not enabled" (no dlopen).
# - liolib.c's l_popen is the ISO C stub: io.popen raises the Lua error
#   'popen' not supported (no popen).
# - lua.c's interactive prompt is plain fputs/fgets, no readline.
# os.execute is not stubbed by the generic build: loslib.c's l_system
# defaults to system(cmd), which on this musl goes through posix_spawn
# and its __clone, the shim's ENOSYS stub, so no command ever runs.
# MYCFLAGS carries the cross flags that must not reach a host binary.
mycflags="-fno-pic -fno-stack-protector"

# Compiling Lua takes longer than an application. Keep the last build
# while everything it was made from is unchanged.
stamp=$(echo "$cc $flags $mycflags $tarball $musl ${SCARLET_LIBGCC_A:-}"; cat "$here/build-lua.sh")
if [ -f "$out/stamp" ] && [ "$stamp" = "$(cat "$out/stamp")" ]; then
    exit 0
fi

rm -rf "$out"
mkdir -p "$out/src" "$out/quad"
tar -xzf "$tarball" -C "$out/src" --strip-components=1

# Only liblua.a and lua.o are wanted: the `generic` platform goal would
# also link the standalone lua binary and build luac, neither of which
# belongs in the image (the BSP supplies the entry point). The upstream
# Makefile's AR already carries its operation (`ar rcu`), so the
# replacement must too: `llvm-ar rcs` for `ar rcu`.
# shellcheck disable=SC2086
make -C "$out/src/src" liblua.a lua.o -j"$(getconf _NPROCESSORS_ONLN)" \
    CC="$cc $flags -nostdinc -isystem $musl/include" \
    MYCFLAGS="$mycflags" \
    AR="llvm-ar rcs" RANLIB=llvm-ranlib > "$out/make.log" 2>&1 || true
# No standalone link is attempted, so a compile error, or missing
# products, is a failure.
if grep -E "error:" "$out/make.log" | grep -q .; then
    cat "$out/make.log" >&2
    exit 1
fi
for product in "$out/src/src/liblua.a" "$out/src/src/lua.o"; do
    if [ ! -f "$product" ]; then
        echo "build-lua.sh: $product was not built" >&2
        cat "$out/make.log" >&2
        exit 1
    fi
done
cp "$out/src/src/liblua.a" "$out/"
cp "$out/src/src/lua.o" "$out/"

# The TF-mode helpers long double needs, which Rust's compiler_builtins
# does not provide (see the Redis project's build-redis.sh).
if [ -n "${SCARLET_LIBGCC_A:-}" ]; then
    (cd "$out/quad" && ar x "$SCARLET_LIBGCC_A" \
        addtf3.o subtf3.o multf3.o divtf3.o \
        fixtfdi.o fixtfsi.o fixunstfsi.o \
        floatditf.o floatsitf.o floatunditf.o floatunsitf.o _floatundidf.o \
        extendsftf2.o extenddftf2.o \
        eqtf2.o negtf2.o getf2.o letf2.o unordtf2.o \
        truncdfbf2.o trunctfsf2.o trunctfdf2.o trunctfbf2.o _powitf2.o sfp-exceptions.o)
fi

printf '%s\n' "$stamp" > "$out/stamp"
