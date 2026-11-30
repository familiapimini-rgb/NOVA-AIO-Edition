#!/usr/bin/env bash
# End-to-end graphical smoke test: boot the actual Live ISO, authenticate as
# the documented Live user, and require the Cutefish/NOVA session autostart marker.
set -Eeuo pipefail

ISO="${1:-}"
[[ -n "$ISO" && -s "$ISO" ]] || { echo "Usage: $0 output/NOVA-AIO-Edition.iso" >&2; exit 2; }
command -v qemu-system-x86_64 >/dev/null 2>&1 || { echo "Missing qemu-system-x86_64" >&2; exit 3; }

REPORT_DIR="${NOVA_QEMU_REPORT_DIR:-$PWD/nova-qemu-report}"
mkdir -p "$REPORT_DIR"
rm -f "$REPORT_DIR"/*
TMP="$(mktemp -d)"
QMP="$TMP/qmp.sock"
QEMU_LOG="$REPORT_DIR/qemu.log"
SERIAL_LOG="$REPORT_DIR/serial.log"
PID=""

cleanup() {
  if [[ -n "$PID" ]] && kill -0 "$PID" 2>/dev/null; then
    kill "$PID" 2>/dev/null || true
    wait "$PID" 2>/dev/null || true
  fi
  rm -rf "$TMP"
}
trap cleanup EXIT INT TERM

ISO_BYTES="$(stat -c '%s' "$ISO")"
(( ISO_BYTES <= 3500000000 )) || { echo "ISO exceeds the 4 GB Kingston limit." >&2; exit 4; }

echo "Starting Debian Live QEMU boot test (4 GiB RAM, virtio GPU, TCG/KVM fallback)."
qemu-system-x86_64 \
  -machine q35,accel=kvm:tcg \
  -cpu max -m 4096 -smp 4 \
  -device virtio-vga \
  -device virtio-keyboard-pci -device virtio-mouse-pci \
  -cdrom "$ISO" -boot order=d \
  -display vnc=127.0.0.1:1 \
  -serial "file:$SERIAL_LOG" \
  -qmp "unix:$QMP,server=on,wait=off" \
  -no-reboot \
  >"$QEMU_LOG" 2>&1 &
PID=$!

for _ in {1..60}; do
  [[ -S "$QMP" ]] && break
  kill -0 "$PID" 2>/dev/null || { cat "$QEMU_LOG"; exit 5; }
  sleep 1
done
[[ -S "$QMP" ]] || { echo "QEMU did not create its QMP socket."; exit 6; }

python3 - "$QMP" "$REPORT_DIR" "$SERIAL_LOG" <<'PY'
import json
import os
import socket
import sys
import time
from pathlib import Path

qmp_path, report_dir, serial_path = sys.argv[1:4]
report = Path(report_dir)
sock = socket.socket(socket.AF_UNIX, socket.SOCK_STREAM)
sock.settimeout(10)
for _ in range(30):
    try:
        sock.connect(qmp_path)
        break
    except (FileNotFoundError, ConnectionRefusedError):
        time.sleep(1)
else:
    raise SystemExit("Could not connect to QEMU monitor.")

stream = sock.makefile("rwb", buffering=0)
greeting = json.loads(stream.readline())
if "QMP" not in greeting:
    raise SystemExit(f"Unexpected QMP greeting: {greeting}")

def qmp(command, arguments=None):
    payload = {"execute": command}
    if arguments is not None:
        payload["arguments"] = arguments
    stream.write((json.dumps(payload) + "\r\n").encode())
    while True:
        line = stream.readline()
        if not line:
            raise RuntimeError("QEMU monitor closed")
        response = json.loads(line)
        if "return" in response:
            return response["return"]
        if "error" in response:
            raise RuntimeError(response["error"])

def hmp(command):
    return qmp("human-monitor-command", {"command-line": command})

qmp("qmp_capabilities")
# Let systemd, the live overlay and the native graphical greeter become ready.
boot_wait = int(os.environ.get("NOVA_QEMU_BOOT_WAIT", "120"))
time.sleep(boot_wait)
hmp(f"screendump {report / '01-login.ppm'}")
print("Captured native Cutefish/NOVA login screen.")

# Cutefish DM selects the single regular Live user and focuses the password field.
# The image build explicitly sets username=nova and user-password=live.
for key in ("l", "i", "v", "e"):
    hmp(f"sendkey {key}")
    time.sleep(0.18)
hmp("sendkey ret")
print("Submitted the documented Live password to the graphical greeter.")

marker = "NOVAOS_DESKTOP_SESSION_READY"
serial = Path(serial_path)
session_ready = False
for _ in range(int(os.environ.get("NOVA_QEMU_SESSION_WAIT", "150"))):
    try:
        data = serial.read_text(encoding="utf-8", errors="replace")
    except FileNotFoundError:
        data = ""
    if marker in data:
        session_ready = True
        break
    time.sleep(1)

# Capture whether the session reached the desktop even on failure.
try:
    hmp(f"screendump {report / '02-after-login.ppm'}")
except Exception as exc:
    print(f"Could not capture post-login display: {exc}")

if not session_ready:
    Path(report / "FAILURE.txt").write_text(
        "The Live ISO did not emit NOVAOS_DESKTOP_SESSION_READY after the "
        "password was submitted. The native graphical session/autostart did "
        "not reach its ready point. Inspect 01-login.ppm, 02-after-login.ppm, "
        "serial.log and qemu.log.\n",
        encoding="utf-8",
    )
    print(serial.read_text(encoding="utf-8", errors="replace") if serial.exists() else "No serial log.")
    raise SystemExit("FAIL: graphical Live login did not reach the desktop.")

Path(report / "PASS.txt").write_text(
    "PASS: Cutefish DM authenticated Live user nova and the NOVAOS desktop "
    "autostart ran inside the real Live VM.\n",
    encoding="utf-8",
)
print("PASS: graphical authentication completed and desktop autostart was reached.")
sock.close()
PY

# Convert QEMU's PPM screenshots to PNG so they can be reviewed in the Actions artifact.
python3 - "$REPORT_DIR" <<'PY'
from pathlib import Path
from PIL import Image
import sys
root = Path(sys.argv[1])
for source in root.glob("*.ppm"):
    target = source.with_suffix(".png")
    Image.open(source).save(target, optimize=True)
    print(f"Screenshot: {target}")
PY

cat "$REPORT_DIR/PASS.txt"
