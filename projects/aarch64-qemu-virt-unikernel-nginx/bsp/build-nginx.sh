#!/bin/sh
# Build nginx 1.28.0 from the unmodified upstream tarball for a Scarlet
# unikernel image, as a single process serving static files, with `uk-cc` as
# the compiler.
#
# Usage: build-nginx.sh <arch> <sysroot> <output directory>
#
# Environment:
#   SCARLET_NGINX_TARBALL  nginx-1.28.0.tar.gz (the dev shell sets it)
#
# Output: <out>/nginx, which the kernel image links.
set -eu

arch=${1:?architecture}
sysroot=${2:?sysroot}
out=${3:?output directory}
tarball=${SCARLET_NGINX_TARBALL:?set SCARLET_NGINX_TARBALL to nginx-1.28.0.tar.gz}

# Only static file serving is needed, so everything optional is off. What
# remains is the core HTTP server with the access and autoindex modules.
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

rm -rf "$out"
mkdir -p "$out/src"
tar -xzf "$tarball" -C "$out/src" --strip-components=1
cd "$out/src"

# nginx's configure has no cross mode: it runs what it links. This compiler
# links each test for real and then leaves a script in its place that
# succeeds, and prints the value where a test reads one: musl's errno count,
# and the size of a type on this LP64 target.
cat > "$out/configure-cc" <<EOS
#!/bin/sh
"$sysroot/bin/uk-cc" "\$@" || exit
out= src= prev=
for arg in "\$@"; do
    [ "\$prev" = -o ] && out=\$arg
    case \$arg in
    -c) exit 0 ;;
    *.c) src=\$arg ;;
    esac
    prev=\$arg
done
[ -n "\$out" ] && [ -n "\$src" ] || exit 0
value=
if grep -q sys_nerr "\$src"; then
    value=134
elif grep -Eq 'sizeof\((int|sig_atomic_t)\)' "\$src"; then
    value=4
elif grep -q 'sizeof(' "\$src"; then
    value=8
fi
printf '#!/bin/sh\necho %s\n' "\$value" > "\$out"
EOS
chmod +x "$out/configure-cc"

# --crossbuild names the platform instead of the build host's. The prefix is
# the image's root.
# shellcheck disable=SC2086
./configure --with-cc="$out/configure-cc" --crossbuild="Linux:6.1:$arch" \
    --with-cc-opt="-O2 -Wno-error" \
    --prefix=/ --error-log-path=stderr $modules \
    > "$out/configure.log" 2>&1 || { cat "$out/configure.log" >&2; exit 1; }

make -j"$(getconf _NPROCESSORS_ONLN)" CC="$sysroot/bin/uk-cc" LINK="$sysroot/bin/uk-cc" \
    > "$out/make.log" 2>&1 || { cat "$out/make.log" >&2; exit 1; }
cp objs/nginx "$out/nginx"
