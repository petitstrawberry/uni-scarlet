#!/bin/sh
# Build memcached 1.6.39 with libevent 2.1.13-stable from the unmodified
# upstream tarballs for a Scarlet unikernel image, with `uk-cc` as the
# compiler.
#
# Usage: build-memcached.sh <sysroot> <output directory>
#
# Environment:
#   SCARLET_MEMCACHED_TARBALL   memcached-1.6.39.tar.gz (the dev shell sets it)
#   SCARLET_LIBEVENT_TARBALL    libevent-2.1.13-stable.tar.gz (ditto)
#
# Output: <out>/memcached, which the kernel image links.
set -eu

sysroot=${1:?sysroot}
out=${2:?output directory}
memcached_tarball=${SCARLET_MEMCACHED_TARBALL:?set SCARLET_MEMCACHED_TARBALL to memcached-1.6.39.tar.gz}
libevent_tarball=${SCARLET_LIBEVENT_TARBALL:?set SCARLET_LIBEVENT_TARBALL to libevent-2.1.13-stable.tar.gz}
jobs=$(getconf _NPROCESSORS_ONLN)

rm -rf "$out"
mkdir -p "$out/libevent-src" "$out/memcached-src"
tar --no-same-owner -xzf "$libevent_tarball" -C "$out/libevent-src" --strip-components=1
tar --no-same-owner -xzf "$memcached_tarball" -C "$out/memcached-src" --strip-components=1

# Runs a step quietly, and shows its output when it fails.
step() {
    log="$out/$1.log"
    shift
    "$@" > "$log" 2>&1 || { cat "$log" >&2; exit 1; }
}

# --host puts configure in cross mode, so it runs none of its tests. OpenSSL,
# the samples and the regress suite are off.
cd "$out/libevent-src"
step libevent-configure ./configure --host=aarch64-linux-gnu --prefix="$out/prefix" \
    CC="$sysroot/bin/uk-cc" AR=llvm-ar RANLIB=llvm-ranlib \
    --disable-shared --enable-static --disable-openssl \
    --disable-debug-mode --disable-samples --disable-libevent-regress
step libevent-make make -j"$jobs" install

# SASL, TLS, the proxy, seccomp, extstore, coverage and the documentation are
# off. The cache variables answer what cross mode cannot find out: aarch64 is
# little-endian with unaligned access.
#
# MEMCACHED_DEBUG: at startup memcached sets RLIMIT_NOFILE to -c and exits when
# setrlimit fails, unless built with it. The kernel reports its descriptor
# limit but refuses to change it. The macro otherwise only adds upstream's
# debug knobs (relaxed_privileges and the debugtime command).
cd "$out/memcached-src"
step memcached-configure ./configure --host=aarch64-linux-gnu \
    --with-libevent="$out/prefix" \
    CC="$sysroot/bin/uk-cc" CFLAGS="-O2 -DMEMCACHED_DEBUG" \
    --disable-sasl --disable-sasl-pwdb --disable-tls \
    --disable-extstore --disable-proxy --disable-proxy-uring \
    --disable-seccomp --disable-coverage --disable-docs \
    ac_cv_c_bigendian=no ac_cv_c_alignment=none
step memcached-make make -j"$jobs" memcached
cp memcached "$out/memcached"
