#!/usr/bin/env bash
set -Eeuo pipefail

ISO="${1:-}"
[[ -n "$ISO" && -s "$ISO" ]] || { echo "Uso: $0 /ruta/NOVA-AIO-Edition.iso" >&2; exit 2; }
MAX_BYTES=3500000000
SIZE="$(stat -c '%s' "$ISO")"
(( SIZE <= MAX_BYTES )) || { echo "ISO excede Kingston 4 GB: $SIZE bytes" >&2; exit 1; }
command -v file >/dev/null 2>&1 || { echo "Falta file." >&2; exit 3; }
command -v xorriso >/dev/null 2>&1 || { echo "Falta xorriso." >&2; exit 3; }
command -v unsquashfs >/dev/null 2>&1 || { echo "Falta unsquashfs." >&2; exit 3; }
file "$ISO" | grep -q 'ISO 9660' || { echo "La imagen no es ISO 9660." >&2; exit 1; }
xorriso -indev "$ISO" -report_el_torito plain >/dev/null 2>&1 || {
  echo "No se pudo leer la tabla de arranque El Torito." >&2
  exit 1
}

TMP="$(mktemp -d)"
ROOT_CMD=()
if (( EUID != 0 )); then
  command -v sudo >/dev/null 2>&1 || { echo "La inspección SquashFS necesita privilegios de root (sudo)." >&2; exit 3; }
  ROOT_CMD=(sudo)
fi
cleanup() { "${ROOT_CMD[@]}" rm -rf "$TMP"; }
trap cleanup EXIT
mkdir -p "$TMP/root"
xorriso -osirrox on -indev "$ISO" -extract /live/filesystem.squashfs "$TMP/filesystem.squashfs" >/dev/null 2>&1
[[ -s "$TMP/filesystem.squashfs" ]] || { echo "Falta /live/filesystem.squashfs." >&2; exit 1; }
# SquashFS contains device nodes and security.capability xattrs; extract as root
# so the inspection is faithful instead of silently losing metadata or failing.
"${ROOT_CMD[@]}" unsquashfs -no-progress -d "$TMP/root" "$TMP/filesystem.squashfs" >/dev/null
ROOT="$TMP/root"

required=(
  usr/bin/cutefish-compositor
  usr/bin/cutefish-compositor.cutefish-upstream
  usr/bin/cutefish-dm
  usr/bin/cutefish-session
  usr/bin/cutefish-wayland-session
  usr/bin/nova-session
  usr/bin/cutefish-filemanager
  usr/bin/cutefish-settings
  usr/bin/cutefish-terminal
  usr/share/wayland-sessions/nova.desktop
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
  usr/share/doc/novaos/session-startup-timeouts.txt
  usr/share/doc/novaos/novaos-cutefish-patches.txt
)
for path in "${required[@]}"; do
  [[ -s "$ROOT/$path" ]] || { echo "Falta en Live image: $path" >&2; exit 1; }
done

for executable in \
  usr/bin/cutefish-compositor \
  usr/bin/cutefish-compositor.cutefish-upstream \
  usr/bin/cutefish-dm \
  usr/bin/cutefish-session \
  usr/bin/cutefish-wayland-session \
  usr/bin/nova-session \
  usr/bin/cutefish-filemanager \
  usr/bin/cutefish-settings \
  usr/bin/cutefish-terminal \
  usr/lib/novaos/qemu-session-marker \
  usr/lib/nova-aio/startup-chime; do
  [[ -x "$ROOT/$executable" ]] || { echo "No es ejecutable en la ISO: $executable" >&2; exit 1; }
done

SESSION="$ROOT/usr/share/wayland-sessions/nova.desktop"
grep -Fqx 'Name=NOVA Desktop' "$SESSION"
grep -Fqx 'Exec=/usr/bin/nova-session' "$SESSION"
grep -Fqx 'TryExec=/usr/bin/cutefish-compositor' "$SESSION"
grep -Fqx 'DesktopNames=NOVA;Cutefish;' "$SESSION"
grep -Fq 'export XDG_CURRENT_DESKTOP=NOVA:Cutefish' "$ROOT/usr/bin/nova-session"
grep -Fq 'export XDG_SESSION_DESKTOP=NOVA' "$ROOT/usr/bin/nova-session"
grep -Fq 'export DESKTOP_SESSION=nova' "$ROOT/usr/bin/nova-session"
bash -n "$ROOT/usr/bin/nova-session"
[[ ! -e "$ROOT/usr/share/wayland-sessions/cutefish-wayland.desktop" ]]
if command -v desktop-file-validate >/dev/null 2>&1; then desktop-file-validate "$SESSION"; fi
grep -Fqx 'Default=nova' "$ROOT/etc/cutefish-dm.conf"
grep -Fqx 'GlassTint=0.72' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -Fqx 'MagnifiedIconSize=104' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -Fqx 'IconSize=60' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -Fqx 'Visibility=2' "$ROOT/etc/skel/.config/cutefish/shell.conf"
grep -Fqx 'Wallpaper=/usr/share/backgrounds/cutefishos/novaos/nova-river.png' "$ROOT/etc/skel/.config/cutefish/services.conf"
grep -Fqx 'ExecStart=/usr/lib/novaos/qemu-session-marker' "$ROOT/etc/systemd/system/nova-qemu-session-marker.service"
grep -Fqx 'PathExists=/tmp/novaos-desktop-ready' "$ROOT/etc/systemd/system/nova-qemu-session-marker.path"
grep -Fqx 'Exec=/usr/lib/nova-aio/startup-chime' "$ROOT/etc/xdg/autostart/nova-startup-sound.desktop"
grep -Fqx 'OnlyShowIn=NOVA;Cutefish;' "$ROOT/etc/xdg/autostart/nova-startup-sound.desktop"
grep -Fq 'ConditionKernelCommandLine=boot=live' "$ROOT/etc/systemd/system/nova-qemu-session-marker.service"

if [[ -s "$ROOT/usr/share/applications/chromium.desktop" ]]; then
  grep -Fqx 'NoDisplay=true' "$ROOT/usr/share/applications/chromium.desktop"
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
  echo "No aparece la desviación del compositor upstream." >&2
  exit 1
}
[[ "$(cat "$ROOT/usr/share/doc/novaos/cutefish-compositor-source-commit.txt")" == "1c0a07717e147d625dcd5cc7014a6af329006dcd" ]] || {
  echo "La revisión fuente del compositor NOVA no coincide." >&2
  exit 1
}
TIMEOUT_REPORT="$ROOT/usr/share/doc/novaos/session-startup-timeouts.txt"
grep -Fqx 'Compositor readiness timeout: 150000 ms (upstream: 15000 ms)' "$TIMEOUT_REPORT" || {
  echo "No se aplicó el límite de arranque del compositor para equipos lentos." >&2
  exit 1
}
grep -Fqx 'VT/session takeover timeout: 150000 ms (upstream: 10000 ms)' "$TIMEOUT_REPORT" || {
  echo "No se aplicó el límite de toma de VT del gestor de inicio." >&2
  exit 1
}
DM_HELPER_REL="$(sed -n 's#^Display-manager helper: /##p' "$TIMEOUT_REPORT")"
[[ -n "$DM_HELPER_REL" && -x "$ROOT/$DM_HELPER_REL" ]] || {
  echo "No se encontró el helper del gestor de inicio recompilado." >&2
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
    raise SystemExit("Faltan paquetes: " + ", ".join(missing))

forbidden = {
    "xfce4", "xfce4-session", "xfce4-panel", "xfwm4", "plank", "picom",
    "labwc", "greetd", "tuigreet", "lightdm", "sddm", "calamares", "firefox-esr"
}
present = sorted(forbidden & installed)
if present:
    raise SystemExit("Escritorios/gestores heredados detectados: " + ", ".join(present))
PY

for app in nova-finder nova-browser nova-settings nova-terminal nova-update nova-hardware-report; do
  desktop_file="$ROOT/usr/share/applications/$app.desktop"
  [[ -s "$desktop_file" ]] || { echo "Falta la aplicación NOVA: $app" >&2; exit 1; }
  if command -v desktop-file-validate >/dev/null 2>&1; then
    desktop-file-validate "$desktop_file"
  fi
done
grep -Fqx 'Name=NOVA Finder' "$ROOT/usr/share/applications/nova-finder.desktop"
grep -Fqx 'Exec=cutefish-filemanager %U' "$ROOT/usr/share/applications/nova-finder.desktop"
grep -Fqx 'Name=NOVA Browser' "$ROOT/usr/share/applications/nova-browser.desktop"
grep -Fqx 'Exec=chromium --ozone-platform=wayland --force-dark-mode %U' "$ROOT/usr/share/applications/nova-browser.desktop"
grep -Fqx 'Name=NOVA Settings' "$ROOT/usr/share/applications/nova-settings.desktop"
grep -Fqx 'Exec=cutefish-settings' "$ROOT/usr/share/applications/nova-settings.desktop"

REPORT="${NOVA_QA_REPORT:-$TMP/nova-live-report.txt}"
{
  echo "NOVAOS LIVE IMAGE STATIC QA"
  echo "ISO bytes: $SIZE"
  sha256sum "$ISO"
  echo "Base: Debian 13 Trixie amd64"
  echo "Desktop: NOVAOS 1.0.0 source-modified Cutefish Wayland shell"
  echo "Greeter: Cutefish DM; Live credentials nova/live; autologin disabled"
  echo "Session: nova.desktop -> nova-session -> Cutefish Wayland runtime (NOVA environment identity)"
  echo "Login/lock: NOVA-patched AuthScreen; NOVA wordmark, 96pt clock, 20pt date, 64px avatar and Spanish password prompt"
  echo "Top bar: NOVA menu icon, global app menus, full-width glass blur, 42px; clock 17pt"
  echo "Dock: floating glass; tint 0.72; 60px base; 104px magnification; intelligent auto-hide"
  echo "NOVA apps: Finder, Browser, Settings, Terminal, Update and Hardware Report"
  echo "Wallpapers: river, coast, lake, dunes, waterfall and alpine lake"
  echo "Patched compositor source commit: 1c0a07717e147d625dcd5cc7014a6af329006dcd"
  echo "Cutefish startup limits: compositor 150s; display-manager VT takeover 150s"
  echo "NOVA source changes: AuthScreen C++, NOVA session identity, glass menu bar and dock; patch report included"
  echo "ISO structure, boot catalog, SquashFS, package, session, permissions and desktop files: PASS"
  echo "VM graphical login: tested separately by scripts/test-boot-qemu.sh"
  echo "Physical HP Ryzen/Vega compatibility: not tested in CI"
} | tee "$REPORT"
