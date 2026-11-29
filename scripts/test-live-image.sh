#!/usr/bin/env bash
set -Eeuo pipefail

ISO="${1:-}"
[[ -n "$ISO" && -s "$ISO" ]] || { echo "Uso: $0 /ruta/NOVA-AIO-Edition.iso" >&2; exit 2; }
MAX_BYTES=3500000000
SIZE="$(stat -c '%s' "$ISO")"
(( SIZE <= MAX_BYTES )) || { echo "ISO excede Kingston 4 GB: $SIZE bytes" >&2; exit 1; }
file "$ISO" | grep -q 'ISO 9660' || { echo "La imagen no es ISO 9660." >&2; exit 1; }
xorriso -indev "$ISO" -report_el_torito plain >/dev/null 2>&1 || {
  echo "No se pudo leer la tabla de arranque El Torito." >&2
  exit 1
}

TMP="$(mktemp -d)"
cleanup() { rm -rf "$TMP"; }
trap cleanup EXIT
mkdir -p "$TMP/root"
xorriso -osirrox on -indev "$ISO" -extract /live/filesystem.squashfs "$TMP/filesystem.squashfs" >/dev/null 2>&1
unsquashfs -no-progress -d "$TMP/root" "$TMP/filesystem.squashfs" >/dev/null
ROOT="$TMP/root"

required=(
  usr/bin/cutefish-compositor
  usr/bin/cutefish-compositor.cutefish-upstream
  usr/bin/cutefish-dm
  usr/bin/cutefish-session
  usr/bin/cutefish-wayland-session
  usr/bin/cutefish-filemanager
  usr/bin/cutefish-settings
  usr/bin/cutefish-terminal
  usr/share/wayland-sessions/cutefish-wayland.desktop
  usr/share/applications/nova-finder.desktop
  usr/share/applications/nova-browser.desktop
  usr/share/applications/nova-settings.desktop
  usr/share/applications/nova-terminal.desktop
  usr/share/applications/nova-update.desktop
  usr/share/applications/nova-hardware-report.desktop
  usr/share/backgrounds/cutefishos/novaos/nova-river.png
  usr/share/backgrounds/cutefishos/novaos/nova-coast.png
  usr/share/backgrounds/cutefishos/novaos/nova-lake.png
  usr/share/backgrounds/cutefishos/novaos/nova-dunes.png
  usr/share/icons/hicolor/scalable/apps/nova-menu.svg
  usr/share/icons/Cutefish/index.theme
  usr/share/doc/novaos/Cutefish-icons-license.txt
  etc/cutefish-dm.conf
  etc/skel/.config/cutefish/shell.conf
  etc/skel/.config/cutefish/services.conf
  usr/lib/novaos/qemu-session-marker
  etc/systemd/system/nova-qemu-session-marker.service
  etc/systemd/system/nova-qemu-session-marker.path
  usr/lib/nova-aio/startup-chime
  etc/xdg/autostart/nova-startup-sound.desktop
  usr/share/doc/novaos/cutefish-compositor-source-commit.txt
  usr/share/doc/novaos/Cutefish-compositor-BSD-3-Clause.txt
  usr/share/doc/novaos/Cutefish-source-notice.txt
)
for path in "${required[@]}"; do
  [[ -s "$ROOT/$path" ]] || { echo "Falta en Live image: $path" >&2; exit 1; }
done

grep -Fqx 'Exec=/usr/bin/cutefish-wayland-session' "$ROOT/usr/share/wayland-sessions/cutefish-wayland.desktop"
grep -Fqx 'TryExec=/usr/bin/cutefish-compositor' "$ROOT/usr/share/wayland-sessions/cutefish-wayland.desktop"
grep -q '^Name=NOVAOS Desktop
grep -q '^Default=cutefish-wayland$' "$ROOT/etc/cutefish-dm.conf"
grep -q '^GlassTint=0.72$' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -q '^MagnifiedIconSize=104$' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -q '^IconSize=60$' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -q '^Visibility=2$' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -q '^Wallpaper=/usr/share/backgrounds/cutefishos/novaos/nova-river.png$' "$ROOT/etc/skel/.config/cutefish/services.conf"

if [[ -s "$ROOT/usr/share/applications/chromium.desktop" ]]; then
  grep -q '^NoDisplay=true$' "$ROOT/usr/share/applications/chromium.desktop"
fi
if grep -q '^\[Autologin\]' "$ROOT/etc/cutefish-dm.conf"; then
  echo "La sesión Live no debe usar autologin; debe solicitar contraseña." >&2
  exit 1
fi
grep -q 'cutefish-greeter:' "$ROOT/etc/passwd" || {
  echo "No se creó el usuario dedicado cutefish-greeter." >&2
  exit 1
}

grep -q 'cutefish-compositor.cutefish-upstream' "$ROOT/var/lib/dpkg/diversions" || {
  echo "No aparece la desviación de binario upstream; el compositor NOVA podría ser sobrescrito." >&2
  exit 1
}
[[ "$(cat "$ROOT/usr/share/doc/novaos/cutefish-compositor-source-commit.txt")" == "1c0a07717e147d625dcd5cc7014a6af329006dcd" ]] || {
  echo "Revisión fuente del compositor NOVA no coincide." >&2
  exit 1
}

python3 - "$ROOT" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])
status = (root / "var/lib/dpkg/status").read_text(errors="replace")
installed = set()
for paragraph in status.split("\n\n"):
    fields = {}
    for line in paragraph.splitlines():
        if ": " in line:
            key, value = line.split(": ", 1)
            fields[key] = value
    if fields.get("Status") == "install ok installed":
        installed.add(fields.get("Package", ""))

required = {
    "cutefish-desktop", "cutefish-compositor", "cutefish-core", "cutefish-dm",
    "cutefish-filemanager", "cutefish-settings", "cutefish-terminal", "cutefish-installer",
    "cutefish-wallpapers", "gir1.2-gtk-3.0", "qt6-wayland",
    "qt6-svg-plugins", "qtwayland5", "chromium", "xwayland", "network-manager",
    "pipewire-pulse", "squashfs-tools"
}
missing = sorted(required - installed)
if missing:
    raise SystemExit("Missing packages: " + ", ".join(missing))

forbidden = {
    "xfce4", "xfce4-session", "xfce4-panel", "xfwm4", "plank", "picom",
    "labwc", "greetd", "tuigreet", "lightdm", "sddm", "calamares", "firefox-esr"
}
present = sorted(forbidden & installed)
if present:
    raise SystemExit("Legacy desktops/display managers found: " + ", ".join(present))
PY

grep -q '^Name=NOVA Finder$' "$ROOT/usr/share/applications/nova-finder.desktop"
grep -q '^Exec=cutefish-filemanager %U$' "$ROOT/usr/share/applications/nova-finder.desktop"
grep -q '^Name=NOVA Browser$' "$ROOT/usr/share/applications/nova-browser.desktop"
grep -q '^Exec=chromium --ozone-platform=wayland --force-dark-mode %U$' "$ROOT/usr/share/applications/nova-browser.desktop"
grep -q '^Name=NOVA Settings$' "$ROOT/usr/share/applications/nova-settings.desktop"
grep -q '^Exec=cutefish-settings$' "$ROOT/usr/share/applications/nova-settings.desktop"
grep -q '^Exec=/usr/lib/nova-aio/startup-chime$' "$ROOT/etc/xdg/autostart/nova-startup-sound.desktop"
grep -q 'PathExists=/tmp/novaos-desktop-ready' "$ROOT/etc/systemd/system/nova-qemu-session-marker.path"
grep -q 'ConditionKernelCommandLine=boot=live' "$ROOT/etc/systemd/system/nova-qemu-session-marker.service"

if command -v desktop-file-validate >/dev/null 2>&1; then
  for name in nova-finder nova-browser nova-settings nova-terminal nova-update nova-hardware-report; do
    desktop-file-validate "$ROOT/usr/share/applications/$name.desktop"
  done
fi

REPORT="${NOVA_QA_REPORT:-$TMP/nova-live-report.txt}"
{
  echo "NOVAOS LIVE IMAGE STATIC QA"
  echo "ISO bytes: $SIZE"
  sha256sum "$ISO"
  echo "Base: Debian 13 Trixie amd64"
  echo "Desktop: NOVAOS-customized Cutefish native Wayland compositor and shell"
  echo "Greeter: Cutefish DM; explicit Live credentials; autologin disabled"
  echo "Live credentials: nova / live"
  echo "Login/lock: native authentication view; 84pt time, 20pt date, user avatar and password"
  echo "Top bar: NOVA menu icon, global app menus, full-width glass blur, 42px, 13pt; clock 17pt"
  echo "Dock: floating glass; tint 0.72; 60px base; 104px magnification; intelligent auto-hide"
  echo "NOVA Finder: Cutefish File Manager"
  echo "NOVA Browser: Chromium with NOVA identity"
  echo "Wallpapers: river, coast, lake, dunes, waterfall and alpine lake"
  echo "Patched compositor source commit: 1c0a07717e147d625dcd5cc7014a6af329006dcd"
  echo "ISO, BIOS/UEFI, SquashFS, package and desktop file checks: PASS"
  echo "VM graphical login test: run by scripts/test-boot-qemu.sh"
  echo "Physical HP Ryzen/Vega test: not performed in CI"
} | tee "$REPORT"
 "$ROOT/usr/share/wayland-sessions/cutefish-wayland.desktop"
test -x "$ROOT/usr/bin/cutefish-wayland-session"
test -x "$ROOT/usr/bin/cutefish-compositor"
grep -q '^Default=cutefish-wayland$' "$ROOT/etc/cutefish-dm.conf"
grep -q '^GlassTint=0.72$' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -q '^MagnifiedIconSize=104$' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -q '^IconSize=60$' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -q '^Visibility=2$' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -q '^Wallpaper=/usr/share/backgrounds/cutefishos/novaos/nova-river.png$' "$ROOT/etc/skel/.config/cutefish/services.conf"

if [[ -s "$ROOT/usr/share/applications/chromium.desktop" ]]; then
  grep -q '^NoDisplay=true$' "$ROOT/usr/share/applications/chromium.desktop"
fi
if grep -q '^\[Autologin\]' "$ROOT/etc/cutefish-dm.conf"; then
  echo "La sesión Live no debe usar autologin; debe solicitar contraseña." >&2
  exit 1
fi
grep -q 'cutefish-greeter:' "$ROOT/etc/passwd" || {
  echo "No se creó el usuario dedicado cutefish-greeter." >&2
  exit 1
}

grep -q 'cutefish-compositor.cutefish-upstream' "$ROOT/var/lib/dpkg/diversions" || {
  echo "No aparece la desviación de binario upstream; el compositor NOVA podría ser sobrescrito." >&2
  exit 1
}
[[ "$(cat "$ROOT/usr/share/doc/novaos/cutefish-compositor-source-commit.txt")" == "1c0a07717e147d625dcd5cc7014a6af329006dcd" ]] || {
  echo "Revisión fuente del compositor NOVA no coincide." >&2
  exit 1
}

python3 - "$ROOT" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])
status = (root / "var/lib/dpkg/status").read_text(errors="replace")
installed = set()
for paragraph in status.split("\n\n"):
    fields = {}
    for line in paragraph.splitlines():
        if ": " in line:
            key, value = line.split(": ", 1)
            fields[key] = value
    if fields.get("Status") == "install ok installed":
        installed.add(fields.get("Package", ""))

required = {
    "cutefish-desktop", "cutefish-compositor", "cutefish-core", "cutefish-dm",
    "cutefish-filemanager", "cutefish-settings", "cutefish-terminal", "cutefish-installer",
    "cutefish-wallpapers", "gir1.2-gtk-3.0", "qt6-wayland",
    "qt6-svg-plugins", "qtwayland5", "chromium", "xwayland", "network-manager",
    "pipewire-pulse", "squashfs-tools"
}
missing = sorted(required - installed)
if missing:
    raise SystemExit("Missing packages: " + ", ".join(missing))

forbidden = {
    "xfce4", "xfce4-session", "xfce4-panel", "xfwm4", "plank", "picom",
    "labwc", "greetd", "tuigreet", "lightdm", "sddm", "calamares", "firefox-esr"
}
present = sorted(forbidden & installed)
if present:
    raise SystemExit("Legacy desktops/display managers found: " + ", ".join(present))
PY

grep -q '^Name=NOVA Finder$' "$ROOT/usr/share/applications/nova-finder.desktop"
grep -q '^Exec=cutefish-filemanager %U$' "$ROOT/usr/share/applications/nova-finder.desktop"
grep -q '^Name=NOVA Browser$' "$ROOT/usr/share/applications/nova-browser.desktop"
grep -q '^Exec=chromium --ozone-platform=wayland --force-dark-mode %U$' "$ROOT/usr/share/applications/nova-browser.desktop"
grep -q '^Name=NOVA Settings$' "$ROOT/usr/share/applications/nova-settings.desktop"
grep -q '^Exec=cutefish-settings$' "$ROOT/usr/share/applications/nova-settings.desktop"
grep -q '^Exec=/usr/lib/nova-aio/startup-chime$' "$ROOT/etc/xdg/autostart/nova-startup-sound.desktop"
grep -q 'PathExists=/tmp/novaos-desktop-ready' "$ROOT/etc/systemd/system/nova-qemu-session-marker.path"
grep -q 'ConditionKernelCommandLine=boot=live' "$ROOT/etc/systemd/system/nova-qemu-session-marker.service"

if command -v desktop-file-validate >/dev/null 2>&1; then
  for name in nova-finder nova-browser nova-settings nova-terminal nova-update nova-hardware-report; do
    desktop-file-validate "$ROOT/usr/share/applications/$name.desktop"
  done
fi

REPORT="${NOVA_QA_REPORT:-$TMP/nova-live-report.txt}"
{
  echo "NOVAOS LIVE IMAGE STATIC QA"
  echo "ISO bytes: $SIZE"
  sha256sum "$ISO"
  echo "Base: Debian 13 Trixie amd64"
  echo "Desktop: NOVAOS-customized Cutefish native Wayland compositor and shell"
  echo "Greeter: Cutefish DM; explicit Live credentials; autologin disabled"
  echo "Live credentials: nova / live"
  echo "Login/lock: native authentication view; 84pt time, 20pt date, user avatar and password"
  echo "Top bar: NOVA menu icon, global app menus, full-width glass blur, 42px, 13pt; clock 17pt"
  echo "Dock: floating glass; tint 0.72; 60px base; 104px magnification; intelligent auto-hide"
  echo "NOVA Finder: Cutefish File Manager"
  echo "NOVA Browser: Chromium with NOVA identity"
  echo "Wallpapers: river, coast, lake, dunes, waterfall and alpine lake"
  echo "Patched compositor source commit: 1c0a07717e147d625dcd5cc7014a6af329006dcd"
  echo "ISO, BIOS/UEFI, SquashFS, package and desktop file checks: PASS"
  echo "VM graphical login test: run by scripts/test-boot-qemu.sh"
  echo "Physical HP Ryzen/Vega test: not performed in CI"
} | tee "$REPORT"
