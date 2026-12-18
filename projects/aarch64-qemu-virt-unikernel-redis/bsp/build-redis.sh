#!/bin/sh
# Compile Redis 7.4.2 from the unmodified upstream tarball for a Scarlet
# unikernel image. The standalone executable link is skipped on purpose: the
# BSP image supplies _start, so this script leaves the server objects and the
# dependency archives for the kernel link to pick up.
#
# Usage: build-redis.sh <riscv64|aarch64> <musl output directory> <output directory>
#
# Environment:
#   SCARLET_REDIS_TARBALL  redis-7.4.2.tar.gz (the dev shell sets it)
#   TARGET_CC              clang (default: clang)
#   SCARLET_LIBGCC_A       libgcc.a whose __*_tf3 helpers the link extracts.
#                          Redis uses long double (the TF mode on aarch64);
#                          Rust's compiler_builtins has no TF helpers, so
#                          they come from libgcc. The Nix build sets this.
#
# Output: <out>/redis/*.o, <out>/deps/*.a and <out>/quad/*.o.
set -eu

arch=${1:?architecture}
musl=${2:?musl output directory}
out=${3:?output directory}
here=$(cd "$(dirname "$0")" && pwd)
tarball=${SCARLET_REDIS_TARBALL:?set SCARLET_REDIS_TARBALL to redis-7.4.2.tar.gz}
cc=${TARGET_CC:-clang}

case $arch in
riscv64)
    flags="--target=riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -mcmodel=medany"
    ;;
aarch64)
    flags="--target=aarch64-unknown-none-elf"
    ;;
*)
    echo "build-redis.sh: unsupported architecture $arch" >&2
    exit 1
    ;;
esac

# The pins are the points where Redis decides about the host it builds on:
# - MALLOC=libc: jemalloc is left out (its configure runs and links host
#   binaries, and its raw syscalls need a runtime dispatch Redis lacks here).
# - BUILD_TLS=no, USE_SYSTEMD=no: no OpenSSL or libsystemd on the target.
# - OPTIMIZATION=-O2: -O3 would turn on LTO in Redis's Makefile.
# - PYTHON=: no interpreter is used to regenerate commands.c.
# REDIS_CFLAGS carries the cross flags; the stub library directory answers
# Redis's -lm/-ldl/-lpthread/-lrt with the musl archive. The link itself is
# not run (see the header), so -Bstatic never reaches a linker.
pins="MALLOC=libc BUILD_TLS=no USE_SYSTEMD=no OPTIMIZATION=-O2 PYTHON="

# Compiling Redis takes far longer than an application. Keep the last build
# while everything it was made from is unchanged.
stamp=$(echo "$cc $flags $pins $tarball $musl ${SCARLET_LIBGCC_A:-}"; cat "$here/build-redis.sh")
if [ -f "$out/stamp" ] && [ "$stamp" = "$(cat "$out/stamp")" ]; then
    exit 0
fi

rm -rf "$out"
mkdir -p "$out/src" "$out/redis" "$out/deps" "$out/quad" "$out/stublib"
tar -xzf "$tarball" -C "$out/src" --strip-components=1
cp "$musl/lib/libc.a" "$out/stublib/libc.a"
for lib in m dl pthread rt; do
    cp "$musl/lib/libc.a" "$out/stublib/lib$lib.a"
done

# shellcheck disable=SC2086
make -C "$out/src/src" redis-server -j"$(getconf _NPROCESSORS_ONLN)" \
    CC="$cc $flags -nostdinc -isystem $musl/include" \
    AR=llvm-ar RANLIB=llvm-ranlib \
    REDIS_CFLAGS="-fno-pic -fno-stack-protector" \
    REDIS_LDFLAGS="-L$out/stublib -L$musl/lib" \
    $pins > "$out/make.log" 2>&1 || true
# redis-server's own link is not wanted (see the header) and fails on
# -Bstatic; the objects are the product. A compile error, or missing
# objects, is a failure.
if grep -E "error:" "$out/make.log" \
    | grep -vE "linker command failed|unknown option" | grep -q .; then
    cat "$out/make.log" >&2
    exit 1
fi
if [ ! -f "$out/src/src/server.o" ]; then
    cat "$out/make.log" >&2
    exit 1
fi
# The dependency archives are the product too: if one is missing the
# build above failed in a way the log check did not name.
for archive in \
    "$out/src/deps/hiredis/libhiredis.a" \
    "$out/src/deps/lua/src/liblua.a" \
    "$out/src/deps/hdr_histogram/libhdrhistogram.a" \
    "$out/src/deps/fpconv/libfpconv.a"; do
    if [ ! -f "$archive" ]; then
        echo "build-redis.sh: dependency archive $archive was not built" >&2
        cat "$out/make.log" >&2
        exit 1
    fi
done
cp "$out/src/src/"*.o "$out/redis/"
cp "$out/src/deps/hiredis/libhiredis.a" "$out/deps/"
cp "$out/src/deps/lua/src/liblua.a" "$out/deps/"
cp "$out/src/deps/hdr_histogram/libhdrhistogram.a" "$out/deps/"
cp "$out/src/deps/fpconv/libfpconv.a" "$out/deps/"

# The TF-mode helpers long double needs, which Rust's compiler_builtins does
# not provide. Extracted from libgcc: generic C, no target code beyond the
# AAPCS argument passing the compiler already assumes.
if [ -n "${SCARLET_LIBGCC_A:-}" ]; then
    (cd "$out/quad" && ar x "$SCARLET_LIBGCC_A" \
        addtf3.o subtf3.o multf3.o divtf3.o \
        fixtfdi.o fixtfsi.o fixunstfsi.o \
        floatditf.o floatsitf.o floatunditf.o floatunsitf.o _floatundidf.o \
        extendsftf2.o extenddftf2.o \
        eqtf2.o negtf2.o getf2.o letf2.o unordtf2.o \
        truncdfbf2.o trunctfsf2.o trunctfbf2.o _powitf2.o sfp-exceptions.o)
fi

printf '%s\n' "$stamp" > "$out/stamp"
