#!/bin/sh
# Boot the image on QEMU virt with a network device, talk RESP to the Redis
# inside, and exit with the status the application exited with, read from the
# console. QEMU passes the FDT in x0 only to a Linux arm64 Image, so the ELF
# is converted to one first.
#
# SCARLET_QEMU_ACCEL overrides the accelerator: hvf, kvm or tcg.
# SCARLET_REDIS_PORT is the host port forwarded to Redis (default 6379).
# SCARLET_REDIS_SERVE=1 leaves the server running instead of testing it.
set -eu
PROJECT="$(cd "$(dirname "$0")/.." && pwd)"
PROFILE=debug
[ "${SCARLET_RELEASE:-0}" = 1 ] && PROFILE=release
IMAGE="${1:-$PROJECT/bsp/target/aarch64-unknown-none-elf-linux-boot/$PROFILE/scarlet}"
PORT="${SCARLET_REDIS_PORT:-6379}"
WORK="$(mktemp -d)"
trap 'kill "${QEMU:-}" 2>/dev/null || true; rm -rf "$WORK"' EXIT
llvm-objcopy -O binary "$IMAGE" "$WORK/Image"
mkdir -p "$WORK/rootfs"
cp "$PROJECT/app/redis.conf" "$WORK/rootfs/redis.conf"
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
    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$PORT-:6379" \
    -device virtio-net-device,netdev=net0 -device virtio-rng-device \
    -kernel "$WORK/Image" -initrd "$WORK/initramfs" \
    -append "$ADDRESS -- /redis.conf"
}
if [ "${SCARLET_REDIS_SERVE:-0}" = 1 ]; then
  echo "serving on 127.0.0.1:$PORT (Ctrl-A X stops QEMU)" >&2
  qemu
  exit
fi

qemu </dev/null >"$WORK/log" 2>&1 &
QEMU=$!
status=1
if python3 "$PROJECT/tools/resp_check.py" "$PORT"; then
  status=0
fi
# SHUTDOWN ends the server; give QEMU a moment to report the exit status.
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if grep -q "Linux exit_group status" "$WORK/log" 2>/dev/null; then
    break
  fi
  sleep 1
done
kill "$QEMU" 2>/dev/null || true
cat "$WORK/log"
question="$(sed -n 's/^\[unikernel\] Linux exit_group status \([0-9]*\).*/\1/p' "$WORK/log" | tail -n 1)"
if [ -z "$question" ]; then
  echo "the application did not exit" >&2
  exit 1
fi
exit "$status"
