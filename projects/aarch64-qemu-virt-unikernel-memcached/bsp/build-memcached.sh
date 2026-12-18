#!/bin/sh
# Compile libevent 2.1.13-stable and memcached 1.6.39 from the unmodified
# upstream tarballs for a Scarlet unikernel image. The standalone
# executable links are skipped on purpose: the BSP image supplies _start,
# so this script leaves the server objects and the libevent archive for
# the kernel link to pick up.
#
# Both configure scripts are run once, with the shim compiler itself
# (clang for aarch64-unknown-none-elf against the Scarlet musl headers)
# and --host set to a Linux target, so autoconf is in cross mode and its
# few run tests are skipped rather than executed; the cache variables
# below pin the cross-mode fallbacks that would be wrong for the
# Scarlet musl. Their compile/link tests link executables, which the
# shim musl cannot do unaided (no crt to start from, and musl members
# reference the kernel's scarlet_unikernel_linux_* entries). The test
# link therefore uses lld with the entry at main and links the musl
# archive together with a test-only stub archive (see below) that
# stands in for the kernel entries, the same way the final image link
# resolves them. That archive exists only for the configure tests in
# the build directory; nothing it produces is linked into the image.
# Libevent is built and archived with the same shim compiler, its
# generated headers are kept for memcached's configure, and memcached's
# objects are built with -c exactly as for Redis and Lua. No cross
# compiler and no qemu-user emulator are involved.
#
# Usage: build-memcached.sh <arch> <musl output directory> <output directory>
#
# Environment:
#   SCARLET_MEMCACHED_TARBALL   memcached-1.6.39.tar.gz (the dev shell sets it)
#   SCARLET_LIBEVENT_TARBALL    libevent-2.1.13-stable.tar.gz (ditto)
#   TARGET_CC                   clang (default: clang)
#   SCARLET_LIBGCC_A            libgcc.a whose __*_tf3 helpers the link
#                               extracts, as for Redis.
#
# Output: <out>/memcached/*.o, <out>/libevent/libevent.a and <out>/quad/*.o.
set -eu

arch=${1:?architecture}
musl=${2:?musl output directory}
out=${3:?output directory}
here=$(cd "$(dirname "$0")" && pwd)
memcached_tarball=${SCARLET_MEMCACHED_TARBALL:?set SCARLET_MEMCACHED_TARBALL to memcached-1.6.39.tar.gz}
libevent_tarball=${SCARLET_LIBEVENT_TARBALL:?set SCARLET_LIBEVENT_TARBALL to libevent-2.1.13-stable.tar.gz}
cc=${TARGET_CC:-clang}

case $arch in
aarch64)
    flags="--target=aarch64-unknown-none-elf"
    ;;
*)
    # This project is aarch64-only (see scarlet.toml).
    echo "build-memcached.sh: unsupported architecture $arch" >&2
    exit 1
    ;;
esac

# -nostdinc also hides the compiler's own resource headers, where
# <arm_neon.h> lives and memcached's xxhash.h needs it. The resource
# directory goes after the musl includes, so musl's headers still win.
# shellcheck disable=SC2086
resinc=$($cc -print-resource-dir 2>/dev/null || true)
res_flag=""
[ -n "$resinc" ] && [ -d "$resinc/include" ] && res_flag="-isystem $resinc/include"

# Compiling memcached and libevent takes far longer than an application.
# Keep the last build while everything it was made from is unchanged.
stamp=$(echo "$cc $flags $memcached_tarball $libevent_tarball $musl ${SCARLET_LIBGCC_A:-}"; cat "$here/build-memcached.sh")
if [ -f "$out/stamp" ] && [ "$stamp" = "$(cat "$out/stamp")" ]; then
    exit 0
fi

rm -rf "$out"
mkdir -p "$out/libevent-src" "$out/memcached-src" "$out/prefix/lib" \
    "$out/prefix/include" "$out/libevent" "$out/memcached" "$out/quad" \
    "$out/stublib"
tar --no-same-owner -xzf "$libevent_tarball" -C "$out/libevent-src" --strip-components=1
tar --no-same-owner -xzf "$memcached_tarball" -C "$out/memcached-src" --strip-components=1
le="$out/libevent-src"
mc="$out/memcached-src"
jobs=$(getconf _NPROCESSORS_ONLN)

# The stub library directory answers configure's -lm/-ldl/-lpthread/-lrt
# with the musl archive, as in the Redis project. The test-link stub
# archive (see the header) defines every scarlet_unikernel_linux_*
# entry that the generated musl syscall header declares, except the
# ones shim/musl/stubs.c already defines inside libc.a, plus the
# TF-mode and complex helpers musl references but does not provide
# (they come from libgcc/compiler-rt in the final link). Every stub
# just returns -ENOSYS: a configure test executable is never run, so
# only that the symbol resolves matters.
for lib in m dl pthread rt; do
    cp "$musl/lib/libc.a" "$out/stublib/lib$lib.a"
done
grep -ho 'scarlet_unikernel_linux_[a-z0-9_]*' \
    "$musl/include/bits/scarlet_syscall.h" \
    "$musl/include/bits/scarlet_unikernel_linux.h" | sort -u \
  | grep -vxE 'scarlet_unikernel_linux_(clone|execve|rt_sigsuspend|sched_setaffinity|setgid|setgroups|setitimer|setpgid|setpriority|setrlimit|setsid|setuid|truncate|wait4)' \
  > "$out/stubnames.txt"
{
while read -r s; do
    echo "long $s(long a,long b,long c,long d,long e,long f){(void)a;(void)b;(void)c;(void)d;(void)e;(void)f;return -38;}"
done < "$out/stubnames.txt"
for s in __addtf3 __subtf3 __multf3 __divtf3 __fixtfdi __fixtfsi \
    __fixunstfsi __floatditf __floatsitf __floatunditf __floatunsitf \
    _floatundidf __extendsftf2 __extenddftf2 __eqtf2 __negtf2 __getf2 \
    __letf2 __gttf2 __lttf2 __netf2 __unordtf2 __trunctfdf2 \
    __trunctfsf2 __trunctfbf2 _powitf2 __muldc3 __mulsc3 __multc3 \
    __divdc3 __divsc3 __powidf2; do
    echo "long $s(long a,long b,long c,long d,long e,long f){(void)a;(void)b;(void)c;(void)d;(void)e;(void)f;return 0;}"
done
} > "$out/scarletstub.c"
# shellcheck disable=SC2086
"$cc" $flags -fno-stack-protector -fno-pic -c "$out/scarletstub.c" \
    -o "$out/scarletstub.o"
llvm-ar rcs "$out/stublib/libscarletstub.a" "$out/scarletstub.o"

# The shim compiler: the Redis/Lua form, plus the flags a configure
# test executable needs to link at all (lld, no crt, entry at main,
# the musl and stub archives). Compile-only invocations ignore the
# linking flags.
# shellcheck disable=SC2086
shim_cc="$cc $flags -nostdinc -isystem $musl/include $res_flag \
    -fno-stack-protector -fno-pic -Wno-unused-command-line-argument \
    -fuse-ld=lld -nostdlib -no-pie -Wl,-e,main \
    -L$out/stublib -L$musl/lib -lc -lscarletstub"

# ---------------------------------------------------------------------------
# libevent configure and build, for the Scarlet image.
#
# Cache pins, for detections whose answer the Scarlet musl or the
# kernel's entry table would contradict:
# - splice: musl has splice(), but it calls the kernel entry
#   scarlet_unikernel_linux_splice, which does not exist.
# - epoll_create1: the kernel has epoll_create1 but no epoll_create;
#   without this, libevent would build its syscall-based epoll_create.
# - sysctl: musl provides neither the header nor the function.
# arc4random is left to the probe: musl has neither, so libevent falls
# back to the copy bundled in the unmodified tarball. Thread support
# stays on: memcached drives libevent bases from several threads.
# OpenSSL, samples and the regress suite are off.
# ---------------------------------------------------------------------------
# shellcheck disable=SC2086
(cd "$le" && ./configure --host=aarch64-linux-gnu --prefix="$out/prefix" \
    CC="$shim_cc" AR=llvm-ar RANLIB=llvm-ranlib \
    CPPFLAGS="" LDFLAGS="" \
    CFLAGS="-O2 -fno-stack-protector" \
    --disable-shared --enable-static --disable-openssl \
    --disable-debug-mode --disable-samples --disable-libevent-regress \
    ac_cv_func_splice=no ac_cv_func_sysctl=no ac_cv_func_epoll_create1=yes \
    > "$out/libevent-configure.log" 2>&1) || {
    cat "$out/libevent-configure.log" >&2; exit 1; }
# shellcheck disable=SC2086
make -C "$le" include/event2/event-config.h >>"$out/libevent-configure.log" 2>&1
make -C "$le" -j"$jobs" libevent.la >"$out/libevent-make.log" 2>&1 || {
    cat "$out/libevent-make.log" >&2; exit 1; }
cp "$le/.libs/libevent.a" "$out/prefix/lib/"
cp "$le/include/"*.h "$out/prefix/include/"
cp -r "$le/include/event2" "$out/prefix/include/"
cp "$le/.libs/libevent.a" "$out/libevent/"

# ---------------------------------------------------------------------------
# memcached configure, against that libevent.
#
# Feature pins: SASL, TLS, the proxy (and its io_uring and TLS backends),
# seccomp privilege dropping, extstore, coverage instrumentation and the
# generated documentation all stay off. There is no --disable-threads
# upstream: configure requires pthread_create and thread.c is always
# built, so threads are a runtime choice (-t), not a build option; the
# Scarlet musl provides pthread_create through the kernel's thread entry.
# Cache pins: aarch64 is little-endian with unaligned access, which the
# cross-compile fallbacks cannot discover on their own, and
# gethugepagesizes (libhugetlbfs) must not be recorded as present. The
# libevent version run test's cross fallback records nothing, and
# nothing in the sources reads that macro.
# ---------------------------------------------------------------------------
# shellcheck disable=SC2086
(cd "$mc" && ./configure --host=aarch64-linux-gnu \
    --with-libevent="$out/prefix" \
    CC="$shim_cc" AR=llvm-ar RANLIB=llvm-ranlib \
    CPPFLAGS="" LDFLAGS="" \
    CFLAGS="-O2 -fno-stack-protector" \
    --disable-sasl --disable-sasl-pwdb --disable-tls \
    --disable-extstore --disable-proxy --disable-proxy-uring \
    --disable-seccomp --disable-coverage --disable-docs \
    ac_cv_c_bigendian=no ac_cv_c_alignment=none \
    ac_cv_search_gethugepagesizes=no \
    > "$out/memcached-configure.log" 2>&1) || {
    cat "$out/memcached-configure.log" >&2; exit 1; }

# ---------------------------------------------------------------------------
# memcached objects for the Scarlet image. The standalone link is not
# wanted (see the header) and fails; the objects are the product.
# A compile error, or missing objects, is a failure.
#
# MEMCACHED_DEBUG: at startup memcached sets RLIMIT_NOFILE to -c and
# exits when setrlimit fails, unless built with MEMCACHED_DEBUG. The
# kernel reports its descriptor limit but refuses to change it
# (prlimit64 with a new limit is EOPNOTSUPP), so without the macro the
# server exits with status 71 before it listens. The macro otherwise
# only adds upstream's debug knobs (the relaxed_privileges option and
# the debugtime command), so the sources stay unmodified.
# ---------------------------------------------------------------------------
# shellcheck disable=SC2086
make -C "$mc" -j"$jobs" memcached \
    CC="$shim_cc" \
    CPPFLAGS="-I$le/include" \
    CFLAGS="-O2 -fno-stack-protector -fno-pic -Wno-language-extension-token -DMEMCACHED_DEBUG" \
    >"$out/memcached-make.log" 2>&1 || true
if grep -E "error:" "$out/memcached-make.log" \
    | grep -vE "linker command failed|unrecognised emulation|unrecognized emulation|ld\.lld: error:" | grep -q .; then
    cat "$out/memcached-make.log" >&2
    exit 1
fi
if [ ! -f "$mc/memcached-memcached.o" ]; then
    cat "$out/memcached-make.log" >&2
    exit 1
fi
cp "$mc"/memcached-*.o "$out/memcached/"

# The TF-mode helpers long double needs, which Rust's compiler_builtins
# does not provide (as for Redis). Extracted from libgcc.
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
