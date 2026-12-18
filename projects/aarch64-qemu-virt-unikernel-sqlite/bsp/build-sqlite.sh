#!/bin/sh
# Compile the SQLite amalgamation for a Scarlet unikernel image, with its
# default Unix operating system layer on top of the musl built for Scarlet.
#
# Usage: build-sqlite.sh <riscv64|aarch64> <musl output directory> <output directory>
#
# Environment:
#   SCARLET_SQLITE_TARBALL  sqlite-autoconf-*.tar.gz (the dev shell sets it)
#   TARGET_CC               clang (default: clang)
#
# Output: <out>/sqlite3.o and <out>/include/sqlite3.h.
set -eu

arch=${1:?architecture}
musl=${2:?musl output directory}
out=${3:?output directory}
here=$(cd "$(dirname "$0")" && pwd)
tarball=${SCARLET_SQLITE_TARBALL:?set SCARLET_SQLITE_TARBALL to sqlite-autoconf-*.tar.gz}
cc=${TARGET_CC:-clang}

case $arch in
riscv64)
    flags="--target=riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -mcmodel=medany"
    ;;
aarch64)
    flags="--target=aarch64-unknown-none-elf"
    ;;
*)
    echo "build-sqlite.sh: unsupported architecture $arch" >&2
    exit 1
    ;;
esac

# What the image has no use for, or cannot provide:
# - SQLITE_OMIT_WAL, SQLITE_OMIT_SHARED_CACHE, SQLITE_OMIT_LOAD_EXTENSION:
#   features of files, of several connections and of a dynamic loader.
# - SQLITE_OMIT_LOCALTIME: musl's localtime reads the time zone database.
# - SQLITE_MAX_MMAP_SIZE=0: memory-mapped databases stay off; the default
#   (read/write through pread/pwrite) is what the kernel entries support.
# - HAVE_PREAD/HAVE_PWRITE: musl only sets them under __linux__, which a
#   none-elf target does not define; the entries exist, so say so.
# The default Unix VFS is kept: it needs openat/pread64/pwrite64/ftruncate/
# fsync/fcntl/stat/getrandom and friends, which the kernel's file component
# provides. THREADSAFE stays on (pthread mutexes are in musl).
options="-DSQLITE_THREADSAFE=1 -DSQLITE_OMIT_WAL -DSQLITE_OMIT_SHARED_CACHE \
    -DSQLITE_OMIT_LOAD_EXTENSION -DSQLITE_OMIT_LOCALTIME \
    -DSQLITE_OMIT_DEPRECATED -DSQLITE_DEFAULT_MEMSTATUS=0 \
    -DSQLITE_MAX_MMAP_SIZE=0 -DHAVE_PREAD=1 -DHAVE_PWRITE=1"

# Compiling the amalgamation takes far longer than an application. Keep the
# last build while everything it was made from is unchanged.
stamp=$(echo "$cc $flags $options $tarball $musl"; cat "$here/build-sqlite.sh")
if [ -f "$out/stamp" ] && [ "$stamp" = "$(cat "$out/stamp")" ]; then
    exit 0
fi

rm -rf "$out"
mkdir -p "$out/src" "$out/include"
tar -xzf "$tarball" -C "$out/src" --strip-components=1
cp "$out/src/sqlite3.h" "$out/include/"

# Each function in its own section, so the link keeps only what the
# application reaches.
# shellcheck disable=SC2086
"$cc" $flags $options -nostdinc -ffreestanding -fno-stack-protector -fno-pic \
    -Os -ffunction-sections -fdata-sections -w \
    -isystem "$musl/include" -c "$out/src/sqlite3.c" -o "$out/sqlite3.o"
printf '%s\n' "$stamp" > "$out/stamp"
