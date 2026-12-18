#!/bin/sh
# Boot the image on QEMU virt with a network device, perform an SSH key
# exchange with the Dropbear inside, and exit with the checker's status.
# Dropbear is built DEBUG_NOFORK (a unikernel has no fork), so it serves
# one connection in its own process and exits when that session ends;
# the runner then reads the application's exit status from the console
# when it appears, and otherwise stops QEMU. QEMU passes the FDT in x0
# only to a Linux arm64 Image, so the ELF is converted to one first.
#
# SCARLET_QEMU_ACCEL overrides the accelerator: hvf, kvm or tcg.
# SCARLET_DROPBEAR_PORT is the host port forwarded to Dropbear (default 2222).
# SCARLET_DROPBEAR_SERVE=1 leaves the server running instead of testing it.
set -eu
PROJECT="$(cd "$(dirname "$0")/.." && pwd)"
PROFILE=debug
[ "${SCARLET_RELEASE:-0}" = 1 ] && PROFILE=release
IMAGE="${1:-$PROJECT/bsp/target/aarch64-unknown-none-elf-linux-boot/$PROFILE/scarlet}"
PORT="${SCARLET_DROPBEAR_PORT:-2222}"
WORK="$(mktemp -d)"
trap 'kill "${QEMU:-}" 2>/dev/null || true; rm -rf "$WORK"' EXIT
llvm-objcopy -O binary "$IMAGE" "$WORK/Image"
mkdir -p "$WORK/rootfs/etc/dropbear"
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
# Dropbear runs in the foreground (-F; daemonizing forks), logs to the
# console (-E), listens on IPv4 only, and generates its RSA host key on
# first use (-R) into the writable rootfs.
ADDRESS="ip=10.0.2.15 mask=255.255.255.0 gw=10.0.2.2"
HOSTKEY=/etc/dropbear/dropbear_rsa_host_key
qemu() {
  qemu-system-aarch64 \
    -machine virt,gic-version=3 -accel "$ACCEL" -cpu "$CPU" -m 1G -smp 1 -nographic \
    -global virtio-mmio.force-legacy=false \
    -netdev "user,id=net0,hostfwd=tcp:127.0.0.1:$PORT-:22" \
    -device virtio-net-device,netdev=net0 -device virtio-rng-device \
    -kernel "$WORK/Image" -initrd "$WORK/initramfs" \
    -append "$ADDRESS -- -F -E -p 0.0.0.0:22 -r $HOSTKEY -R"
}
if [ "${SCARLET_DROPBEAR_SERVE:-0}" = 1 ]; then
  echo "serving on 127.0.0.1:$PORT (Ctrl-A X stops QEMU)" >&2
  qemu
  exit
fi

qemu </dev/null >"$WORK/log" 2>&1 &
QEMU=$!
status=1
if python3 "$PROJECT/tools/ssh_check.py" "$PORT"; then
  status=0
fi
# The no-fork server exits when its one session ends; give QEMU a
# moment to report the exit status, then stop it either way.
for _ in 1 2 3 4 5 6 7 8 9 10; do
  if grep -q "Linux exit_group status" "$WORK/log" 2>/dev/null; then
    break
  fi
  sleep 1
done
kill "$QEMU" 2>/dev/null || true
cat "$WORK/log"
exit "$status"
