#!/usr/bin/env bash
set -Eeuo pipefail

ISO="${1:-}"
[[ -n "$ISO" && -s "$ISO" ]] || { echo "Uso: $0 /ruta/NOVAOS.iso" >&2; exit 2; }
MAX_BYTES=3500000000
SIZE="$(stat -c '%s' "$ISO")"
(( SIZE <= MAX_BYTES )) || { echo "ISO excede el tamaño de la USB de 4 GB: $SIZE bytes" >&2; exit 1; }
file "$ISO" | grep -q 'ISO 9660' || { echo "La imagen no es ISO 9660." >&2; exit 1; }
xorriso -indev "$ISO" -report_el_torito plain >/dev/null 2>&1 || { echo "No se pudo leer la tabla de arranque de la ISO." >&2; exit 1; }

TMP="$(mktemp -d)"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT
mkdir -p "$TMP/root"
xorriso -osirrox on -indev "$ISO" -extract /live/filesystem.squashfs "$TMP/filesystem.squashfs" >/dev/null 2>&1
unsquashfs -no-progress -d "$TMP/root" "$TMP/filesystem.squashfs" >/dev/null

ROOT="$TMP/root"
test -x "$ROOT/usr/bin/nova-session"
test -x "$ROOT/usr/bin/nova-shell"
test -x "$ROOT/usr/bin/nova-launcher"
test -x "$ROOT/usr/bin/nova-control-center"
test -s "$ROOT/usr/lib/novaos/nova-shell.py"
test -s "$ROOT/etc/greetd/config.toml"
test -s "$ROOT/etc/xdg/labwc/rc.xml"
test -x "$ROOT/etc/xdg/labwc/autostart"
test -s "$ROOT/usr/share/wayland-sessions/nova.desktop"
grep -q 'nova-session' "$ROOT/usr/share/wayland-sessions/nova.desktop"
grep -q 'tuigreet' "$ROOT/etc/greetd/config.toml"
grep -q 'nova-shell' "$ROOT/etc/xdg/labwc/autostart"

python3 -m py_compile "$ROOT/usr/lib/novaos/nova-shell.py" "$ROOT/usr/bin/nova-control-center"
bash -n "$ROOT/usr/bin/nova-session"
sh -n "$ROOT/usr/bin/nova-shell" "$ROOT/usr/bin/nova-launcher" "$ROOT/etc/xdg/labwc/autostart"
python3 - "$ROOT" <<'PY'
from pathlib import Path
from xml.etree import ElementTree
import sys
root = Path(sys.argv[1])
ElementTree.parse(root / "etc/xdg/labwc/rc.xml")
status = (root / "var/lib/dpkg/status").read_text(errors="replace")
paragraphs = status.split("\n\n")
installed = set()
for paragraph in paragraphs:
    fields = {}
    for line in paragraph.splitlines():
        if ": " in line:
            key, value = line.split(": ", 1)
            fields[key] = value
    if fields.get("Status") == "install ok installed":
        installed.add(fields.get("Package", ""))
required = {
    "labwc", "greetd", "tuigreet", "swaybg", "swaylock",
    "gir1.2-gtklayershell-0.1", "python3-gi", "network-manager",
    "pipewire-pulse", "thunar", "firefox-esr"
}
missing = sorted(required - installed)
if missing:
    raise SystemExit("Missing NOVA runtime packages: " + ", ".join(missing))
forbidden = {
    "xfce4", "xfce4-session", "xfce4-panel", "xfwm4", "plank",
    "picom", "cutefish-desktop", "cutefish-dm", "lightdm", "calamares"
}
present = sorted(forbidden & installed)
if present:
    raise SystemExit("Legacy desktop packages found: " + ", ".join(present))
PY

# Validate the packaged GTK Layer Shell GI namespace from inside the extracted
# Debian root; this catches missing typelib/native library dependencies.
chroot "$ROOT" /usr/bin/python3 -c 'import gi; gi.require_version("Gtk", "3.0"); gi.require_version("GtkLayerShell", "0.1"); from gi.repository import Gtk, GtkLayerShell; print("GTK Layer Shell GI binding OK")'

REPORT="${NOVA_QA_REPORT:-$TMP/nova-live-report.txt}"
{
  echo "NOVAOS NATIVE LIVE IMAGE STATIC QA"
  echo "ISO bytes: $SIZE"
  sha256sum "$ISO"
  echo "Session: NOVA Desktop / nova-session"
  echo "Shell: NOVA Shell (GTK 3 + GtkLayerShell)"
  echo "Compositor: labwc"
  echo "Greeter: greetd + tuigreet"
  echo "Package policy: legacy XFCE/Cutefish/Plank/Picom stack absent"
  echo "Syntax, XML, SquashFS, ISO and GI binding checks: PASS"
  echo "VM login test: NOT RUN by this static image inspection"
  echo "Physical hardware test: NOT RUN"
} | tee "$REPORT"
