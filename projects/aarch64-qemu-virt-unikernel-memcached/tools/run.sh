#!/bin/sh
# Boot the image on QEMU virt with a network device, talk the memcached
# text protocol to the server inside, and exit with the checker's status.
# memcached has no shutdown command, so QEMU is killed when the checks
# are done instead of reading an exit status from the console. QEMU
# passes the FDT in x0 only to a Linux arm64 Image, so the ELF is
# converted to one first.
#
# memcached takes its whole configuration from command-line flags, so
# the flags after -- are the configuration (there is no config file
# upstream to put on the initramfs). Two flags carry the unikernel
# caveats: no -d, because daemonizing forks and there is no fork; and
# -u root, because memcached refuses to run as uid 0 (the unikernel's
# uid) without naming a user, and looks that user up in /etc/passwd,
# which app/passwd provides on the initramfs. -t 1 keeps a single
# worker thread; the background threads are upstream's own and run on
# the kernel's thread entry like any other pthread.
#
# SCARLET_QEMU_ACCEL overrides the accelerator: hvf, kvm or tcg.
# SCARLET_MEMCACHED_PORT is the host port forwarded to memcached
# (default 11211).
# SCARLET_MEMCACHED_SERVE=1 leaves the server running instead of testing it.
set -eu
PROJECT="$(cd "$(dirname "$0")/.." && pwd)"
PROFILE=debug
[ "${SCARLET_RELEASE:-0}" = 1 ] && PROFILE=release
IMAGE="${1:-$PROJECT/bsp/target/aarch64-unknown-none-elf-linux-boot/$PROFILE/scarlet}"
PORT="${SCARLET_MEMCACHED_PORT:-11211}"
WORK="$(mktemp -d)"
trap 'kill "${QEMU:-}" 2>/dev/null || true; rm -rf "$WORK"' EXIT
llvm-objcopy -O binary "$IMAGE" "$WORK/Image"
mkdir -p "$WORK/rootfs/etc"
cp "$PROJECT/app/passwd" "$WORK/rootfs/etc/passwd"
(cd "$WORK/rootfs" && find . | LC_ALL=C sort | cpio -o -H newc --quiet) > "$WORK/initramfs"

# Run on the host's CPU where that is possible: the host must be AArch64 and
# allow virtual machines, and QEMU must support its interface.
default_accel() {
  case "$(uname -s)/$(uname -m)" in
    Darwin/arm64) [ "$(sysctl -n kern.hv_support 2>/dev/null)" = 1 ] && candidate=hvf ;;
    Linux/aarch64) [ -r /dev/kvm ] && [ -w /dev/kvm ] && candidate=kvm ;;
  esac
  if [ -n "${candidate:-}" ] && qemu-system-aarch64 -accel help | grep -qx "$candidate"; then
    echo "$candidate"
  else
    echo tcg
  fi
}
ACCEL="${SCARLET_QEMU_ACCEL:-$(default_accel)}"
case "$ACCEL" in
  hvf* | kvm*) CPU=host ;;
  *) CPU=max ;;
esac
echo "running with $ACCEL" >&2

# QEMU's user network: the guest is 10.0.2.15 behind the gateway 10.0.2.2.
ADDRESS="ip=10.0.2.15 mask=255.255.255.0 gw=10.0.2.2"
qemu() {
  qemu-system-aarch64 \
    -machine virt,gic-version=3 -accel "$ACCEL" -cpu "$CPU" -m 1G -smp 1 -nographic \
    -global virtio-mmio.force-legacy=false \
    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$PORT-:11211" \
    -device virtio-net-device,netdev=net0 -device virtio-rng-device \
    -kernel "$WORK/Image" -initrd "$WORK/initramfs" \
    -append "$ADDRESS -- -l 0.0.0.0 -p 11211 -m 64 -c 256 -t 1 -u root"
}
if [ "${SCARLET_MEMCACHED_SERVE:-0}" = 1 ]; then
  echo "serving on 127.0.0.1:$PORT (Ctrl-A X stops QEMU)" >&2
  qemu
  exit
fi

qemu </dev/null >"$WORK/log" 2>&1 &
QEMU=$!
status=1
if python3 "$PROJECT/tools/memcached_check.py" "$PORT"; then
  status=0
fi
kill "$QEMU" 2>/dev/null || true
cat "$WORK/log"
exit "$status"
