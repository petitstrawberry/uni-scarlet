#!/bin/sh
# Build a static musl libc.a whose syscalls call the kernel's typed Linux
# entries by name, for a Scarlet unikernel image.
#
# Usage: build.sh <riscv64|aarch64> <output directory>
#
# Environment:
#   SCARLET_MUSL_TARBALL  musl-1.2.5.tar.gz (the dev shell sets it)
#   TARGET_CC             clang (default: clang)
#
# Output: <out>/lib/libc.a and <out>/include, and on AArch64 <out>/lib/libm.a.
set -eu

arch=${1:?architecture}
out=${2:?output directory}
here=$(cd "$(dirname "$0")" && pwd)
tarball=${SCARLET_MUSL_TARBALL:?set SCARLET_MUSL_TARBALL to musl-1.2.5.tar.gz}
cc=${TARGET_CC:-clang}

case $arch in
riscv64)
    flags="--target=riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -mcmodel=medany"
    ;;
aarch64)
    flags="--target=aarch64-unknown-none-elf"
    ;;
*)
    echo "build.sh: unsupported architecture $arch" >&2
    exit 1
    ;;
esac

# Building musl takes far longer than an application. Keep the last build while
# everything it was made from is unchanged.
stamp=$(echo "$cc $flags $tarball"; cat "$here/build.sh" "$here/unikernel.patch" \
    "$here/syscall_numbers.awk" "$here/syscall_arch.awk" "$here/stubs.c" \
    "$here/../c/scarlet_unikernel_linux.h")
if [ -f "$out/stamp" ] && [ "$stamp" = "$(cat "$out/stamp")" ]; then
    exit 0
fi

rm -rf "$out"
mkdir -p "$out/src"
tar -xzf "$tarball" -C "$out/src" --strip-components=1
cd "$out/src"

patch -p1 -s < "$here/unikernel.patch"

# These take the syscall number at run time (syscall(), the cancellation
# wrapper, setuid and friends). Without them the functions that need them
# fail to link instead of keeping a number-indexed path.
rm src/misc/syscall.c src/thread/__syscall_cp.c "src/thread/$arch/syscall_cp.s" \
    src/thread/pthread_cancel.c src/unistd/setxid.c

# The trapping clone and thread exit. pthread_create and __unmapself.c call the
# kernel's thread entries (see the patch); what else needs __clone, such as
# posix_spawn, fails to link.
rm src/thread/clone.c "src/thread/$arch/clone.s" "src/thread/$arch/__unmapself.s"

if [ "$arch" = aarch64 ]; then
    # Floating-point and NEON assembly; the generic C versions replace them.
    rm -r src/math/aarch64 src/fenv/aarch64 src/string/aarch64 arch/aarch64/fp_arch.h
fi

awk -f "$here/syscall_numbers.awk" "arch/$arch/bits/syscall.h.in" > syscall.h.in.new
mv syscall.h.in.new "arch/$arch/bits/syscall.h.in"
cp "$here/../c/scarlet_unikernel_linux.h" "arch/$arch/"
cp "$here/../c/scarlet_unikernel_linux.h" "arch/$arch/bits/"
awk -v pubout="arch/$arch/bits/scarlet_syscall.h" -f "$here/syscall_arch.awk" \
    "$here/../c/scarlet_unikernel_linux.h" \
    "arch/$arch/bits/syscall.h.in" > "arch/$arch/syscall_arch.h"

./configure --target="$arch" --disable-shared --prefix="$out" \
    CC="$cc $flags" CFLAGS="-O2" AR=llvm-ar RANLIB=llvm-ranlib > configure.log
make -j"$(getconf _NPROCESSORS_ONLN)" AR=llvm-ar RANLIB=llvm-ranlib \
    lib/libc.a > make.log
make install-headers > /dev/null
mkdir -p "$out/lib"
cp lib/libc.a "$out/lib/"
if [ "$arch" = aarch64 ]; then
    # The math functions again, for the link to take whole: Rust's
    # compiler_builtins defines many of them weakly with the soft-float ABI,
    # and a lazily searched libc.a would lose to those.
    llvm-ar rcs "$out/lib/libm.a" obj/src/math/*.o
fi
# Generic ENOSYS stubs for calls an image has no way to perform (fork and
# what uses __clone, pthread_cancel). They are toolchain compatibility, not
# per-application code; src/misc/syscall.c stays removed, so a constant
# syscall(SYS_*) call goes through the generated header macro instead.
"$cc" $flags -nostdinc -ffreestanding -fno-stack-protector -fno-pic \
    -isystem "$out/include" -c "$here/stubs.c" -o "$out/stubs.o"
llvm-ar rcs "$out/lib/libc.a" "$out/stubs.o"
printf '%s\n' "$stamp" > "$out/stamp"
