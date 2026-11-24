#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")" && pwd)"
FAIL=0

required=(
  build.sh install-nova-desktop.sh nova-debug.sh
  README_ES.md ESPECIFICACIONES.md BUILD-AND-TEST-STATUS.md
  config/package-lists/nova-aio.list.chroot
  config/hooks/live/0100-nova-branding.hook.chroot
  config/hooks/live/0200-nova-desktop.hook.chroot
  config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile
  config/includes.chroot/usr/lib/nova-aio/configure-statusbar
  config/includes.chroot/usr/lib/nova-aio/nova-launchpad.py
  config/includes.chroot/usr/lib/nova-aio/nova-compositor
  config/includes.chroot/usr/lib/nova-aio/disable-live-autologin
  config/includes.chroot/usr/lib/nova-aio/generate-assets.py
  config/includes.chroot/usr/lib/nova-aio/nova-about.py
  config/includes.chroot/usr/lib/nova-aio/panel-status
  config/includes.chroot/usr/lib/nova-aio/startup-chime
  config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py
  config/includes.chroot/usr/share/applications/nova-finder.desktop
  config/includes.chroot/usr/share/applications/nova-launchpad.desktop
  config/includes.chroot/usr/share/applications/nova-settings.desktop
  config/includes.chroot/usr/share/applications/nova-about.desktop
  config/includes.chroot/usr/share/applications/nova-update.desktop
  config/includes.chroot/etc/systemd/system/novaos-update-check.service
  config/includes.chroot/etc/systemd/system/novaos-update-check.timer
  config/includes.chroot/etc/systemd/system/nova-disable-live-autologin.service
  config/includes.chroot/etc/lightdm/lightdm.conf.d/60-nova-greeter.conf
  config/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf
  config/includes.chroot/etc/novaos-updater.conf
  config/includes.chroot/usr/share/plymouth/themes/novaos/novaos.plymouth
  config/includes.chroot/etc/plymouth/plymouthd.conf
  config/includes.chroot/etc/novaos-release
  config/includes.chroot/usr/share/backgrounds/nova/nova-wallpaper.svg
  config/includes.chroot/usr/share/nova-aio/gtk.css
  config/includes.chroot/usr/share/nova-aio/picom.conf
  config/includes.chroot/usr/share/nova-aio/picom-fallback.conf
  config/includes.chroot/usr/share/plank/themes/NOVA-Glass/dock.theme
  .github/workflows/build-iso.yml
  .github/workflows/validate.yml
)
for item in "${required[@]}"; do
  if [[ ! -e "$ROOT/$item" ]]; then
    echo "FALTA: $item"
    FAIL=1
  fi
done

for script in "$ROOT"/*.sh "$ROOT"/config/hooks/live/*.hook.chroot \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/configure-statusbar \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/panel-status \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/startup-chime \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/nova-compositor \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/disable-live-autologin; do
  [[ -f "$script" ]] || continue
  if bash -n "$script"; then
    echo "BASH OK: ${script#$ROOT/}"
  else
    FAIL=1
  fi
done

for script in "$ROOT"/config/includes.chroot/usr/lib/nova-aio/*.py; do
  [[ -f "$script" ]] || continue
  if python3 -m py_compile "$script"; then
    echo "PYTHON OK: ${script#$ROOT/}"
  else
    FAIL=1
  fi
done
find "$ROOT" -type d -name __pycache__ -prune -exec rm -rf {} +

# Run the real asset generator in an isolated temporary directory and verify
# the 101 progress frames, centered bar geometry and startup sound output.
ASSET_TMP="$(mktemp -d)"
NOVA_PLYMOUTH_DIR="$ASSET_TMP/plymouth" NOVA_SOUND_DIR="$ASSET_TMP/sounds" NOVA_CALAMARES_DIR="$ASSET_TMP/calamares" \
  python3 "$ROOT/config/includes.chroot/usr/lib/nova-aio/generate-assets.py"
python3 - "$ASSET_TMP/plymouth" "$ASSET_TMP/sounds" "$ASSET_TMP/calamares" <<'PY'
import glob
import sys
import wave
from pathlib import Path
from PIL import Image

theme = Path(sys.argv[1])
sound = Path(sys.argv[2])
frames = sorted(glob.glob(str(theme / "progress-*.png")))
assert len(frames) == 101, f"expected 101 frames, got {len(frames)}"
for index in (0, 50, 100):
    with Image.open(frames[index]) as frame:
        assert frame.size == (420, 8), (frames[index], frame.size)
assert (theme / "watermark.png").is_file()
brand = Path(sys.argv[3]) if len(sys.argv) > 3 else None
assert brand is not None and (brand / "nova-mark.png").is_file()
assert brand is not None and (brand / "welcome.png").is_file()
assert not list(theme.glob("throbber-*.png")), "old spinner would overlap progress bar"
with wave.open(str(sound / "startup-chime.wav"), "rb") as audio:
    duration = audio.getnframes() / audio.getframerate()
    assert 0.70 <= duration <= 0.74, duration
print("PLYMOUTH ASSETS OK: watermark, 101 progress frames, no spinner overlap, startup chime")
PY
rm -rf "$ASSET_TMP"

python3 - <<'PY'
import configparser
import xml.etree.ElementTree as ET
from pathlib import Path

root = Path(".")
for path in root.rglob("*.svg"):
    ET.parse(path)
    print("SVG OK:", path)

plymouth = root / "config/includes.chroot/usr/share/plymouth/themes/novaos/novaos.plymouth"
boot = configparser.RawConfigParser()
boot.read(plymouth)
assert boot.get("Plymouth Theme", "ModuleName") == "two-step"
assert boot.get("two-step", "ImageDir") == "/usr/share/plymouth/themes/novaos"
assert boot.getfloat("two-step", "HorizontalAlignment") == 0.5
assert boot.getfloat("two-step", "VerticalAlignment") == 0.76
assert boot.getfloat("two-step", "WatermarkHorizontalAlignment") == 0.5
assert boot.getfloat("two-step", "WatermarkVerticalAlignment") == 0.40
assert boot.getboolean("boot-up", "UseProgressBar")
assert boot.get("two-step", "ProgressFunction") == "linear"
# Runtime asset test above proves the required frames and the absence of spinner overlap.
print("PLYMOUTH CONFIG OK: centered logo and real frame-based progress bar")

greeter_path = root / "config/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf"
greeter = configparser.RawConfigParser()
greeter.read(greeter_path)
indicators = greeter.get("greeter", "indicators")
assert "~spacer;~clock;~spacer" in indicators
assert greeter.get("greeter", "position") == "50% 50%"
assert not greeter.getboolean("greeter", "hide-user-image")
assert greeter.getboolean("greeter", "round-user-image")

seat_path = root / "config/includes.chroot/etc/lightdm/lightdm.conf.d/60-nova-greeter.conf"
seat = configparser.RawConfigParser()
seat.read(seat_path)
assert seat.get("Seat:*", "greeter-session") == "lightdm-gtk-greeter"
assert seat.get("Seat:*", "greeter-hide-users") == "false"
assert seat.get("Seat:*", "allow-guest") == "false"
print("LIGHTDM CONFIG OK: centered clock and visible account selection")
PY

for pkg in firmware-amd-graphics calamares calamares-settings-debian cracklib-runtime wamerican nemo plank picom lightdm lightdm-gtk-greeter \
           accountsservice libglib2.0-bin python3-gi gir1.2-gtk-3.0 pipewire-pulse zram-tools \
           plymouth python3-tk python3-pil xfce4-appmenu-plugin \
           xfce4-genmon-plugin xfce4-battery-plugin appmenu-gtk3-module pipewire-bin fwupd firefox-esr; do
  if ! grep -qx "$pkg" "$ROOT/config/package-lists/nova-aio.list.chroot"; then
    echo "FALTA PAQUETE: $pkg"
    FAIL=1
  fi
done

if ! grep -Eq '^Exec=nemo([[:space:]]|$)' "$ROOT/config/includes.chroot/usr/share/applications/nova-finder.desktop" || ! grep -qx 'Icon=nova-finder' "$ROOT/config/includes.chroot/usr/share/applications/nova-finder.desktop"; then
  echo "ERROR: Finder no usa Nemo o no tiene su icono dedicado."
  FAIL=1
fi
if ! grep -q 'xdg-mime default nova-finder.desktop inode/directory' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile"; then
  echo "ERROR: Finder no está configurado como gestor de carpetas predeterminado."
  FAIL=1
fi
if ! grep -q 'window.fullscreen()' "$ROOT/config/includes.chroot/usr/lib/nova-aio/nova-launchpad.py"; then
  echo "ERROR: Launchpad no está configurado a pantalla completa."
  FAIL=1
fi
WHITE_HOOK="$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot"
if ! grep -q 'id -un' "$WHITE_HOOK" || ! grep -q 'false-test && rm' "$WHITE_HOOK" || \
   ! grep -Fq 'if [[ -f "${BIN_DIR}/gnome-theme-switcher" ]]' "$WHITE_HOOK" || \
   ! grep -Fq 'if [[ -f "${APP_DIR}/org.gnome.GTK4ThemeSwitcher.desktop" ]]' "$WHITE_HOOK" || \
   grep -Fq '\${BIN_DIR}' "$WHITE_HOOK" || grep -Fq '\${APP_DIR}' "$WHITE_HOOK"; then
  echo "ERROR: el parche de WhiteSur para chroot/errexit está incompleto o contiene escapes."
  FAIL=1
fi
if ! grep -Eq '^Name=Finder$' "$ROOT/config/includes.chroot/usr/share/applications/nova-finder.desktop"; then
  echo "ERROR: el gestor de archivos no usa la etiqueta Finder."
  FAIL=1
fi
if ! grep -Eq '^Exec=/usr/lib/nova-aio/nova-launchpad.py$' "$ROOT/config/includes.chroot/usr/share/applications/nova-launchpad.desktop"; then
  echo "ERROR: Launchpad no abre la cuadrícula de aplicaciones."
  FAIL=1
fi

STATUSBAR="$ROOT/config/includes.chroot/usr/lib/nova-aio/configure-statusbar"
if ! grep -q 'LEFT_SPACER' "$STATUSBAR" || ! grep -q 'CLOCK' "$STATUSBAR" || ! grep -q 'RIGHT_SPACER' "$STATUSBAR" || ! grep -q 'digital-format.*%H:%M' "$STATUSBAR"; then
  echo "ERROR: la hora superior no está centrada entre dos separadores."
  FAIL=1
fi
if ! grep -q 'NOVAOS Desktop v7 aplicado' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile"; then
  echo "ERROR: no está instalado el perfil de escritorio v6."
  FAIL=1
fi
if ! grep -q 'ERROR: WhiteSur GTK es obligatorio' "$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot" || ! grep -q -- '-m' "$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot"; then
  echo "ERROR: el build no está instalando WhiteSur en estilo Monterey."
  FAIL=1
fi
if ! grep -q 'theme-name=WhiteSur-Dark-blue' "$ROOT/config/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf"; then
  echo "ERROR: el greeter no está usando la variante WhiteSur azul instalada."
  FAIL=1
fi
if ! grep -q 'update-cracklib' "$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot" || ! grep -q 'cracklib_dict.pwd' "$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot"; then
  echo "ERROR: no se regenera/verifica la base de diccionario del instalador."
  FAIL=1
fi
if ! grep -q 'nova-launchpad.py' "$ROOT/install-nova-desktop.sh" || ! grep -q 'nova-compositor' "$ROOT/install-nova-desktop.sh"; then
  echo "ERROR: el instalador manual no copia todos los componentes gráficos."
  FAIL=1
fi
if ! grep -q 'NOVA_CALAMARES_DIR=/etc/calamares/branding/nova' "$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot" || ! grep -q 'branding: nova' "$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot"; then
  echo "ERROR: el instalador Calamares no aplica la marca NOVA."
  FAIL=1
fi
if ! grep -q 'productWallpaper: "installer-wallpaper.svg"' "$ROOT/config/includes.chroot/etc/calamares/branding/nova/branding.desc" || ! grep -q 'stylesheet.qss' "$ROOT/config/includes.chroot/etc/calamares/branding/nova/branding.desc"; then
  echo "ERROR: la marca de Calamares no incluye fondo y estilo propios."
  FAIL=1
fi
if ! grep -q 'nova-disable-live-autologin.service' "$ROOT/install-nova-desktop.sh"; then
  echo "ERROR: el instalador manual no incluye la política de inicio de sesión."
  FAIL=1
fi
if grep -q '50-nova-live.conf' "$ROOT/install-nova-desktop.sh"; then
  echo "ERROR: el instalador manual está copiando el autologin de la sesión Live."
  FAIL=1
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo "VALIDACIÓN FALLIDA."
  exit 1
fi
echo "ESTRUCTURA, SINTAXIS, SVG, PLYMOUTH, LOGIN, LAUNCHPAD Y PAQUETES: OK."
echo "Esta comprobación no sustituye el arranque ni la prueba de hardware físico."
