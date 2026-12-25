#!/bin/sh
# Build the Lua 5.4.7 interpreter from the unmodified upstream tarball for a
# Scarlet unikernel image, with `uk-cc` as the compiler.
#
# Usage: build-lua.sh <sysroot> <output directory>
#
# Environment:
#   SCARLET_LUA_TARBALL  lua-5.4.7.tar.gz (the dev shell sets it)
#
# Output: <out>/lua, which the kernel image links.
set -eu

sysroot=${1:?sysroot}
out=${2:?output directory}
tarball=${SCARLET_LUA_TARBALL:?set SCARLET_LUA_TARBALL to lua-5.4.7.tar.gz}

rm -rf "$out"
mkdir -p "$out/src"
tar -xzf "$tarball" -C "$out/src" --strip-components=1

# No platform is selected (no LUA_USE_LINUX, LUA_USE_POSIX, LUA_USE_DLOPEN or
# LUA_USE_READLINE), so in the upstream sources:
# - loadlib.c: package.loadlib and require of a C module fail with "dynamic
#   libraries not enabled".
# - liolib.c: io.popen raises "'popen' not supported".
# - lua.c: the prompt is plain fputs/fgets, no readline.
# os.execute reaches musl's system(), whose __clone fails with ENOSYS, so no
# command ever runs.
make -C "$out/src/src" lua -j"$(getconf _NPROCESSORS_ONLN)" \
    CC="$sysroot/bin/uk-cc" AR="llvm-ar rcs" RANLIB=llvm-ranlib
cp "$out/src/src/lua" "$out/lua"
