#!/bin/sh
# Test `uk`: start a project, build it, boot it on QEMU and check what comes
# out, for one board.
#
# Usage: test.sh [uk] [board]
#
# UK_TEST_PORT is the host port forwarded to the image (default 8007).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
uk=${1:-uk}
case $uk in */*) uk=$(cd "$(dirname "$uk")" && pwd)/$(basename "$uk") ;; esac
board=${2:-aarch64-qemu-virt}
port=${UK_TEST_PORT:-8007}
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"

fail() {
    echo "FAIL $1" >&2
    [ ! -f out ] || cat out >&2
    exit 1
}
# expect <what> <status> <text of the output, or ""> <command>...
expect() {
    what=$1 status=$2 text=$3
    shift 3
    actual=0
    "$@" > "$work/out" 2>&1 || actual=$?
    [ "$actual" = "$status" ] || fail "$what: status $actual, not $status"
    grep -qF -- "$text" "$work/out" || fail "$what: no \"$text\" in the output"
    echo "ok   $what"
}

expect "new" 0 "created hello" "$uk" new hello --board "$board"
expect "new keeps what exists" 1 "not empty" "$uk" new hello
cd hello
expect "run the new project" 0 "argument 2: two" "$uk" run --timeout 120 -- one two
! grep -q "Scarlet Kernel" "$work/out" || fail "boot messages are shown"
expect "build" 0 "hello.elf: " "$uk" build
[ -s hello.elf ] || fail "no image"

mkdir -p ../app/root/etc
cd ../app
cp "$here/test/app.c" .
echo "hello from the initramfs" > root/etc/greeting
cat > uk.toml <<EOS
app = "app"
build = "uk-cc -O2 -Wall app.c -o app"
board = "$board"
stack-size-kib = 2048

[run]
root = "root"
env = { STATUS = "42" }
publish = ["$port:7"]
EOS
expect "build with files and sockets" 0 "app.elf: " "$uk" build
# Connects until the image answers.
python3 - "$port" > echo 2>&1 <<'EOS' &
import socket, sys, time
for _ in range(600):
    try:
        with socket.create_connection(("127.0.0.1", int(sys.argv[1])), timeout=5) as peer:
            peer.sendall(b"ping")
            if peer.recv(4) == b"ping":
                print("answered")
                break
    except OSError:
        pass
    time.sleep(0.2)
EOS
client=$!
expect "files, sockets and the exit status" 42 "listening> " "$uk" run --timeout 120
grep -q "greeting: hello from the initramfs" "$work/out" || fail "no greeting"
grep -q "number: 3.750 1.875 3" "$work/out" || fail "wrong number"
wait "$client"
grep -q answered echo || fail "no answer from the socket"

expect "a crash is reported" 125 "crashed" "$uk" run --timeout 120 -- crash
expect "an argument with a space" 125 "must have no space" "$uk" run -- "a b"
expect "a timeout" 125 "stopped after 3 seconds" "$uk" run --timeout 3
cp app.c text
expect "not an application" 1 "not an application" "$uk" build text
echo 'oops = 1' > uk.toml
expect "an unknown setting" 1 "unknown setting oops" "$uk" build
echo "all checks passed"
