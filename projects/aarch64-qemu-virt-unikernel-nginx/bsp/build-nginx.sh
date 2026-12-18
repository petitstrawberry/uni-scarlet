#!/bin/sh
# Compile nginx 1.28.0 from the unmodified upstream tarball for a Scarlet
# unikernel image, as a single process serving static files. The standalone
# executable link is skipped on purpose: the BSP image supplies _start, so
# this script leaves nginx's objects for the kernel link to pick up.
#
# nginx's configure compiles and links test programs and then runs some
# of them, which a bare-metal shim musl cannot do (no loader, no crt).
# It therefore runs once, with the shim compiler itself (clang for
# aarch64-unknown-none-elf against the Scarlet musl headers) and
# --crossbuild=Linux:6.1:aarch64, which pins the platform answers
# (Linux aarch64 features, epoll, sendfile, ...) instead of probing the
# build host. A compiler wrapper (build tooling for the configure tests
# only; nothing it produces is linked into the image) performs each test
# link for real -- with lld, entry at main, the musl archive and a
# test-only stub archive standing in for the kernel's
# scarlet_unikernel_linux_* entries, the same way the final image link
# resolves them -- and then replaces the test executable with a script
# that exits 0, so the run tests record the Linux aarch64 answer the
# crossbuild pin asks for without executing aarch64 code on the host.
# No cross compiler and no qemu-user emulator are involved. The shipped
# objects are then compiled with -c exactly as for Redis and Lua.
#
# Usage: build-nginx.sh <riscv64|aarch64> <musl output directory> <output directory>
#
# Environment:
#   SCARLET_NGINX_TARBALL        nginx-1.28.0.tar.gz (the dev shell sets it)
#   TARGET_CC                    clang (default: clang)
#   SCARLET_LIBGCC_A             libgcc.a whose __*_tf3 helpers the link
#                                extracts (see the Redis project).
#
# Output: <out>/nginx/*.o and <out>/quad/*.o.
set -eu

arch=${1:?architecture}
musl=${2:?musl output directory}
out=${3:?output directory}
here=$(cd "$(dirname "$0")" && pwd)
tarball=${SCARLET_NGINX_TARBALL:?set SCARLET_NGINX_TARBALL to nginx-1.28.0.tar.gz}
cc=${TARGET_CC:-clang}

case $arch in
riscv64)
    flags="--target=riscv64-unknown-none-elf -march=rv64imac -mabi=lp64 -mcmodel=medany"
    crossbuild="Linux:6.1:riscv64"
    ;;
aarch64)
    flags="--target=aarch64-unknown-none-elf"
    crossbuild="Linux:6.1:aarch64"
    ;;
*)
    echo "build-nginx.sh: unsupported architecture $arch" >&2
    exit 1
    ;;
esac

# The module pins are the points where nginx decides about the host it
# builds on. Only static file serving is needed, so everything optional
# is off: no PCRE (rewrite), no zlib (gzip), no OpenSSL, no proxy/fastcgi/
# scgi/uwsgi/grpc/memcached upstreams, no mail or stream. What remains
# is the core HTTP server with the access and autoindex modules.
modules="--without-http_charset_module --without-http_gzip_module \
    --without-http_ssi_module --without-http_userid_module \
    --without-http_auth_basic_module --without-http_mirror_module \
    --without-http_geo_module --without-http_map_module \
    --without-http_split_clients_module --without-http_referer_module \
    --without-http_rewrite_module --without-http_proxy_module \
    --without-http_fastcgi_module --without-http_uwsgi_module \
    --without-http_scgi_module --without-http_grpc_module \
    --without-http_memcached_module --without-http_limit_conn_module \
    --without-http_limit_req_module --without-http_empty_gif_module \
    --without-http_browser_module --without-http_upstream_hash_module \
    --without-http_upstream_ip_hash_module \
    --without-http_upstream_least_conn_module \
    --without-http_upstream_keepalive_module \
    --without-http_upstream_zone_module --without-pcre"

# -nostdinc also hides the compiler's own resource headers (the
# intrinsics headers such as <arm_neon.h> live there). The resource
# directory goes after the musl includes, so musl's headers still win.
# shellcheck disable=SC2086
resinc=$($cc -print-resource-dir 2>/dev/null || true)
res_flag=""
[ -n "$resinc" ] && [ -d "$resinc/include" ] && res_flag="-isystem $resinc/include"

# Compiling nginx takes far longer than an application. Keep the last
# build while everything it was made from is unchanged.
stamp=$(echo "$cc $flags $modules $tarball $musl ${SCARLET_LIBGCC_A:-}"; cat "$here/build-nginx.sh")
if [ -f "$out/stamp" ] && [ "$stamp" = "$(cat "$out/stamp")" ]; then
    exit 0
fi

rm -rf "$out"
mkdir -p "$out/src" "$out/nginx" "$out/quad" "$out/stublib"
tar -xzf "$tarball" -C "$out/src" --strip-components=1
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

# The configure-test wrapper (see the header). Test links produce a
# real binary beside the requested output and a script in its place
# that succeeds without running it (and prints the value a few tests
# read from running: the musl errno count, and the type sizes -- on
# this LP64 target every tested type is 8 bytes except int and
# sig_atomic_t, which are 4); compiles and shared links pass through
# unchanged. Paths with spaces are not supported.
cat > "$out/test-cc" <<EOS
#!/bin/sh
REAL="$shim_cc"
compile=0; shared=0; hasout=; src=
for a in "\$@"; do
  case \$a in
    -c) compile=1 ;;
    -shared) shared=1 ;;
    *.c) src=\$a ;;
  esac
done
prev=
for a in "\$@"; do
  if [ "\$prev" = "-o" ]; then hasout=\$a; fi
  prev=\$a
done
if [ \$compile = 1 ] || [ \$shared = 1 ] || [ -z "\$hasout" ]; then
  exec \$REAL "\$@"
fi
newargs=
skip=0
for a in "\$@"; do
  if [ \$skip = 1 ]; then newargs="\$newargs \$hasout.real"; skip=0; continue; fi
  if [ "\$a" = "-o" ]; then newargs="\$newargs \$a"; skip=1; continue; fi
  case \$a in
    *[[:space:]]*) newargs="\$newargs '\$a'" ;;
    *) newargs="\$newargs \$a" ;;
  esac
done
eval "\$REAL \$newargs" || exit \$?
{
  echo '#!/bin/sh'
  if [ -n "\$src" ] && grep -q 'sys_nerr' "\$src" 2>/dev/null; then
    echo 'echo 134'
  elif [ -n "\$src" ] && grep -q 'sizeof(int)' "\$src" 2>/dev/null; then
    echo 'echo 4'
  elif [ -n "\$src" ] && grep -q 'sizeof(sig_atomic_t)' "\$src" 2>/dev/null; then
    echo 'echo 4'
  elif [ -n "\$src" ] && grep -q 'sizeof(' "\$src" 2>/dev/null; then
    echo 'echo 8'
  fi
  echo 'exit 0'
} > "\$hasout"
chmod +x "\$hasout"
EOS
chmod +x "$out/test-cc"

# Configure for Linux aarch64 (see the header). The prefix is the image
# root, so every path nginx derives stays inside the unikernel rootfs.
# -Wno-error rides along with configure's own -Werror: musl's header
# types (ssize_t) trip sign-compare warnings -Werror would make fatal,
# on code glibc compiles cleanly. The objects are rebuilt with the
# shim compiler below either way.
# shellcheck disable=SC2086
./configure --with-cc="$out/test-cc" \
    --crossbuild="$crossbuild" \
    --with-cc-opt="-O2 -fno-pic -fno-stack-protector -Wno-error" \
    --prefix=/ --error-log-path=stderr $modules \
    > "$out/configure.log" 2>&1 || { cat "$out/configure.log" >&2; exit 1; }

# Configure probes the Scarlet musl directly now, but spell out the
# answers musl differs on from the Linux aarch64 crossbuild pin, in
# the generated header only (upstream sources stay unmodified):
# - NGX_HAVE_STRERRORDESC_NP: musl has no strerrordesc_np(); the
#   fallback builds its messages from strerror().
# - NGX_SYS_NERR: the fallback's error count; musl's errno runs to 133.
# - NGX_HAVE_CAPABILITIES: needs <linux/capability.h>, which musl does
#   not ship; the feature is only process-title/capability housekeeping.
# - NGX_HAVE_BPF: needs <linux/bpf.h> and the bpf syscall, which the
#   kernel has no entry for; BPF is only for QUIC socket reuse, which
#   this build does not have. ngx_bpf.o is also dropped from the
#   generated Makefile below.
# - NGX_HAVE_LEVEL1_DCACHE_LINESIZE: musl's unistd.h has no
#   _SC_LEVEL1_DCACHE_LINESIZE; NGX_CPU_CACHE_LINE is the fallback.
cfg=objs/ngx_auto_config.h
# Not `sed -i`: that is GNU-only, and the dev shell on macOS has BSD sed.
sed \
    -e 's|^#define NGX_HAVE_STRERRORDESC_NP.*|/* no strerrordesc_np() in musl; see build-nginx.sh */|' \
    -e 's|^#define NGX_HAVE_CAPABILITIES.*|/* no linux/capability.h in musl; see build-nginx.sh */|' \
    -e 's|^#define NGX_HAVE_BPF.*|/* no linux/bpf.h needed (no QUIC); see build-nginx.sh */|' \
    -e 's|^#define NGX_HAVE_LEVEL1_DCACHE_LINESIZE.*|/* no _SC_LEVEL1_DCACHE_LINESIZE in musl; see build-nginx.sh */|' \
    "$cfg" > "$cfg.tmp" && mv "$cfg.tmp" "$cfg"
grep -q '^#define NGX_SYS_NERR' "$cfg" || printf '#define NGX_SYS_NERR 134\n' >> "$cfg"
awk '/^objs\/src\/core\/ngx_bpf\.o:/{skip=1; next} skip && /^[^ \t]/ && length($0) > 0 {skip=0} !skip {print}' \
    objs/Makefile | grep -v 'objs/src/core/ngx_bpf.o' > objs/Makefile.tmp
mv objs/Makefile.tmp objs/Makefile
if grep -q 'ngx_bpf\.c' objs/Makefile; then
    echo "build-nginx.sh: ngx_bpf rule survived the Makefile surgery" >&2
    exit 1
fi

# Rebuild the objects against the shim musl. -Werror is dropped for the
# reason above. The executable link itself is not wanted (see the
# header) and fails; the objects are the product.
# shellcheck disable=SC2086
make -j"$(getconf _NPROCESSORS_ONLN)" \
    CC="$shim_cc" \
    CFLAGS="-O2 -fno-pic -fno-stack-protector" \
    > "$out/make.log" 2>&1 || true
if grep -E "error:" "$out/make.log" \
    | grep -vE "linker command failed|ld\.lld: error:" | grep -q .; then
    cat "$out/make.log" >&2
    exit 1
fi
if [ ! -f "$out/src/objs/src/core/nginx.o" ]; then
    echo "build-nginx.sh: nginx objects were not built" >&2
    cat "$out/make.log" >&2
    exit 1
fi
find "$out/src/objs" -name '*.o' \
    -exec cp {} "$out/nginx/" \;
if [ "$(find "$out/src/objs" -name '*.o' | wc -l)" != \
     "$(find "$out/nginx" -name '*.o' | wc -l)" ]; then
    echo "build-nginx.sh: object basenames collide; flattening lost files" >&2
    exit 1
fi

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
