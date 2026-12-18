#!/bin/sh
# Compile Dropbear 2024.84 from the unmodified upstream tarball for a
# Scarlet unikernel image, with its bundled libtomcrypt and libtommath.
# The standalone executable link is skipped on purpose: the BSP image
# supplies _start, so this script leaves Dropbear's objects and the
# bundled crypto archives for the kernel link to pick up.
#
# A unikernel has no fork, and Dropbear forks per connection. Upstream
# provides DEBUG_NOFORK for exactly this situation (its own no-fork
# debugging mode): the pre-authentication session then runs in the
# server process itself and SSH key exchange and authentication are
# handled there; the server serves one connection and exits. A session
# channel still forks to run a shell or command, which fails with
# ENOSYS in the shim (see the project README). DEBUG_NOFORK is passed
# as a plain compile flag below; no upstream source is changed.
#
# configure is run once, with the shim compiler itself (clang for
# aarch64-unknown-none-elf against the Scarlet musl headers) and
# --host set to a Linux target, so autoconf is in cross mode and its
# few run tests are skipped rather than executed. Its compile/link
# tests link executables, which the shim musl cannot do unaided (no
# crt to start from, and musl members reference the kernel's
# scarlet_unikernel_linux_* entries). The test link therefore uses
# lld with the entry at main and links the musl archive together with
# a test-only stub archive (see below) that stands in for the kernel
# entries, the same way the final image link resolves them. That
# archive exists only for the configure tests in the build directory;
# nothing it produces is linked into the image, and the shipped
# objects are compiled with -c exactly as for Redis and Lua. No
# cross compiler and no qemu-user emulator are involved.
#
# Usage: build-dropbear.sh <riscv64|aarch64> <musl output directory> <output directory>
#
# Environment:
#   SCARLET_DROPBEAR_TARBALL      dropbear-2024.84.tar.bz2 (dev shell sets it)
#   TARGET_CC                     clang (default: clang)
#   SCARLET_LIBGCC_A              libgcc.a whose __*_tf3 helpers the link
#                                 extracts (see the Redis project).
#
# Output: <out>/dropbear/*.o, <out>/libtomcrypt.a, <out>/libtommath.a
# and <out>/quad/*.o.
set -eu

arch=${1:?architecture}
musl=${2:?musl output directory}
out=${3:?output directory}
here=$(cd "$(dirname "$0")" && pwd)
tarball=${SCARLET_DROPBEAR_TARBALL:?set SCARLET_DROPBEAR_TARBALL to dropbear-2024.84.tar.bz2}
cc=${TARGET_CC:-clang}

case $arch in
riscv64)
    flags="--target=riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -mcmodel=medany"
    host=riscv64-linux-gnu
    ;;
aarch64)
    flags="--target=aarch64-unknown-none-elf"
    host=aarch64-linux-gnu
    ;;
*)
    echo "build-dropbear.sh: unsupported architecture $arch" >&2
    exit 1
    ;;
esac

# The configure pins are the points where Dropbear decides about the
# host it builds on:
# - --enable-bundled-libtom: the bundled libtomcrypt/libtommath are
#   always used, never a system copy (there is none on the target).
# - --disable-zlib/--disable-pam: no zlib or PAM on the target.
# - --disable-openpty and the utmp/wtmp/lastlog switches: login
#   recording needs files and devices a unikernel does not have.
# - crypt is present in musl's libc.a; the cache variables state that
#   truth directly instead of depending on a -lcrypt to be found.
# - DEBUG_NOFORK=1 (the CFLAGS below): no fork; see the header.
configure_options="--host=$host --enable-bundled-libtom \
    --disable-zlib --disable-pam --disable-openpty \
    --disable-utmpx --disable-wtmp --disable-utmp --disable-wtmpx \
    --disable-lastlog"

# -nostdinc also hides the compiler's own resource headers (the
# intrinsics headers such as <arm_neon.h> live there). The resource
# directory goes after the musl includes, so musl's headers still win.
# shellcheck disable=SC2086
resinc=$($cc -print-resource-dir 2>/dev/null || true)
res_flag=""
[ -n "$resinc" ] && [ -d "$resinc/include" ] && res_flag="-isystem $resinc/include"

# Compiling Dropbear and its crypto libraries takes longer than an
# application. Keep the last build while everything it was made from
# is unchanged.
stamp=$(echo "$cc $flags $configure_options $tarball $musl ${SCARLET_LIBGCC_A:-}"; cat "$here/build-dropbear.sh")
if [ -f "$out/stamp" ] && [ "$stamp" = "$(cat "$out/stamp")" ]; then
    exit 0
fi

rm -rf "$out"
mkdir -p "$out/src" "$out/dropbear" "$out/quad" "$out/stublib"
tar -xjf "$tarball" -C "$out/src" --strip-components=1
cd "$out/src"

# The stub library directory answers configure's -lm/-ldl/-lpthread/
# -lrt/-lcrypt with the musl archive, as in the Redis project. The
# test-link stub archive (see the header) defines every
# scarlet_unikernel_linux_* entry that the generated musl syscall
# header declares, except the ones shim/musl/stubs.c already defines
# inside libc.a, plus the TF-mode and complex helpers musl references
# but does not provide (they come from libgcc/compiler-rt in the
# final link). Every stub just returns -ENOSYS: a configure test
# executable is never run, so only that the symbol resolves matters.
cp "$musl/lib/libc.a" "$out/stublib/libcrypt.a"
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

# Configure for the target, cross mode (see the header).
# shellcheck disable=SC2086
CC="$shim_cc" CFLAGS="" LDFLAGS="" \
    ac_cv_func_crypt=yes ac_cv_search_crypt=-lcrypt ac_cv_header_crypt_h=yes \
    ./configure $configure_options > "$out/configure.log" 2>&1 \
    || { cat "$out/configure.log" >&2; exit 1; }

# Spell out the answers musl differs on, in the generated config.h
# only (upstream sources stay unmodified), if a test recorded the
# glibc answer:
# - HAVE_LINUX_PKT_SCHED_H: musl ships no <linux/pkt_sched.h>.
# - HAVE_LOGIN/HAVE_LOGOUT/HAVE_LOGWTMP: musl's utmp.h declares none
#   of them (and login recording is configured off anyway).
# Not `sed -i`: that is GNU-only, and the dev shell on macOS has BSD sed.
sed \
    -e 's|^#define HAVE_LINUX_PKT_SCHED_H.*|/* musl has no linux/pkt_sched.h; see build-dropbear.sh */|' \
    -e 's|^#define HAVE_LOGIN .*|/* musl utmp.h has no login(); see build-dropbear.sh */|' \
    -e 's|^#define HAVE_LOGOUT .*|/* musl has no logout(); see build-dropbear.sh */|' \
    -e 's|^#define HAVE_LOGWTMP .*|/* musl has no logwtmp(); see build-dropbear.sh */|' \
    config.h > config.h.tmp && mv config.h.tmp config.h

# libtommath and libtomcrypt first, with configure's own flags intact
# (their Makefiles extend CFLAGS, which a command-line override would
# silently discard). The top-level build then finds both archives
# newer than its headers and does not re-enter them.
make default_options_guard.h CC="$shim_cc" > /dev/null
make -C libtommath CC="$shim_cc" AR=llvm-ar RANLIB=llvm-ranlib \
    > "$out/libtommath.log" 2>&1 \
    || { cat "$out/libtommath.log" >&2; exit 1; }
make -C libtomcrypt CC="$shim_cc" AR=llvm-ar RANLIB=llvm-ranlib \
    > "$out/libtomcrypt.log" 2>&1 \
    || { cat "$out/libtomcrypt.log" >&2; exit 1; }
# The server objects. The hardening flags configure put in CFLAGS
# (-fPIE, the stack protector) are dropped with it; DEBUG_NOFORK is
# the no-fork mode described in the header. The standalone link is
# not wanted (see the header) and fails; the objects are the product.
# shellcheck disable=SC2086
make -j"$(getconf _NPROCESSORS_ONLN)" dropbear \
    CC="$shim_cc" CFLAGS="-Os -Wno-pointer-sign -DDEBUG_NOFORK=1" \
    > "$out/make.log" 2>&1 || true
if grep -E "error:" "$out/make.log" \
    | grep -vE "linker command failed|unrecognised emulation|unrecognized emulation|ld\.lld: error:" | grep -q .; then
    cat "$out/make.log" >&2
    exit 1
fi
if [ ! -f "$out/src/obj/svr-main.o" ]; then
    echo "build-dropbear.sh: Dropbear objects were not built" >&2
    cat "$out/make.log" >&2
    exit 1
fi
cp "$out/src/obj/"*.o "$out/dropbear/"
cp "$out/src/libtomcrypt/libtomcrypt.a" "$out/"
cp "$out/src/libtommath/libtommath.a" "$out/"

# The TF-mode helpers long double needs, which Rust's compiler_builtins
# does not provide (see the Redis project's build-redis.sh).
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
