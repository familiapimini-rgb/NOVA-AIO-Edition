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
  config/includes.chroot/usr/lib/nova-aio/nova-launchpad.py
  config/includes.chroot/usr/lib/nova-aio/nova-compositor
  config/includes.chroot/usr/lib/nova-aio/disable-live-autologin
  config/includes.chroot/etc/systemd/system/nova-disable-live-autologin.service
  config/includes.chroot/etc/lightdm/lightdm.conf.d/60-nova-greeter.conf
  config/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf.d/99-nova-desktop.conf
  config/includes.chroot/usr/share/nova-aio/picom.conf
  config/includes.chroot/usr/share/nova-aio/picom-fallback.conf
  config/includes.chroot/usr/share/applications/nova-finder.desktop
  config/includes.chroot/usr/lib/nova-aio/configure-statusbar
  config/includes.chroot/usr/lib/nova-aio/generate-assets.py
  config/includes.chroot/usr/lib/nova-aio/nova-about.py
  config/includes.chroot/usr/lib/nova-aio/panel-status
  config/includes.chroot/usr/lib/nova-aio/startup-chime
  config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py
  config/includes.chroot/usr/share/applications/nova-update.desktop
  config/includes.chroot/etc/systemd/system/novaos-update-check.service
  config/includes.chroot/etc/systemd/system/novaos-update-check.timer
  config/includes.chroot/etc/novaos-updater.conf
  config/includes.chroot/usr/share/plymouth/themes/novaos/novaos.plymouth
  config/includes.chroot/etc/plymouth/plymouthd.conf
  config/includes.chroot/etc/novaos-release
  config/includes.chroot/usr/share/applications/nova-about.desktop
  config/includes.chroot/usr/share/applications/nova-launchpad.desktop
  config/includes.chroot/usr/share/applications/nova-settings.desktop
  config/includes.chroot/usr/share/backgrounds/nova/nova-wallpaper.svg
  config/includes.chroot/usr/share/nova-aio/gtk.css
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

python3 - <<'PY'
import configparser
import xml.etree.ElementTree as ET
from pathlib import Path
root = Path(".")
for path in root.rglob("*.svg"):
    ET.parse(path)
    print("SVG OK:", path)
plymouth = root / "config/includes.chroot/usr/share/plymouth/themes/novaos/novaos.plymouth"
config = configparser.ConfigParser()
config.read(plymouth)
assert config.get("Plymouth Theme", "ModuleName") == "two-step"
assert config.get("two-step", "ImageDir") == "/usr/share/plymouth/themes/novaos"
assert config.getint("two-step", "ThrobberFrameCount") == 24
assert config.getint("two-step", "ProgressBarWidth") >= 300
assert config.getint("two-step", "ProgressBarHeight") >= 3
assert config.getboolean("boot-up", "UseProgressBar")
assert config.getfloat("two-step", "ProgressBarHorizontalAlignment") == 0.5
assert config.getfloat("two-step", "WatermarkHorizontalAlignment") == 0.5
print("PLYMOUTH CONFIG OK: centered logo, orbit animation and boot progress bar")
PY

for pkg in firmware-amd-graphics calamares nemo plank picom lightdm lightdm-gtk-greeter accountsservice python3-gi gir1.2-gtk-3.0 pipewire-pulse zram-tools \
           plymouth python3-tk python3-pil xfce4-appmenu-plugin \
           xfce4-genmon-plugin xfce4-battery-plugin appmenu-gtk3-module pipewire-bin fwupd firefox-esr; do
  if ! grep -qx "$pkg" "$ROOT/config/package-lists/nova-aio.list.chroot"; then
    echo "FALTA PAQUETE: $pkg"
    FAIL=1
  fi
done

if ! grep -Eq '^Exec=nemo([[:space:]]|$)' "$ROOT/config/includes.chroot/usr/share/applications/nova-finder.desktop"; then
  echo "ERROR: NOVA Finder no está configurado para iniciar Nemo."
  FAIL=1
fi
if ! grep -Eq '^[[:space:]]+nemo([[:space:]]|$)' "$ROOT/install-nova-desktop.sh"; then
  echo "ERROR: el instalador del escritorio no instala Nemo."
  FAIL=1
fi

GREETER="$ROOT/config/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf.d/99-nova-desktop.conf"
SEAT="$ROOT/config/includes.chroot/etc/lightdm/lightdm.conf.d/60-nova-greeter.conf"
if ! grep -Eq 'indicators=.*~spacer;~clock;~spacer' "$GREETER"; then
  echo "ERROR: el reloj no está centrado en la barra de inicio de sesión."
  FAIL=1
fi
if ! grep -Eq '^position=50% 50%  echo "VALIDACIÓN FALLIDA."
  exit 1
fi
echo "ESTRUCTURA, SINTAXIS, SVG, PLYMOUTH, LOGIN, LAUNCHPAD Y PAQUETES: OK."
echo "Esta comprobación no sustituye el arranque ni la prueba de hardware físico."
 "$GREETER" || ! grep -qx 'hide-user-image=false' "$GREETER" || ! grep -qx 'round-user-image=true' "$GREETER"; then
  echo "ERROR: el selector visual de cuentas del inicio de sesión está incompleto."
  FAIL=1
fi
if ! grep -qx 'greeter-session=lightdm-gtk-greeter' "$SEAT" || ! grep -qx 'greeter-hide-users=false' "$SEAT" || ! grep -qx 'allow-guest=false' "$SEAT"; then
  echo "ERROR: LightDM no está configurado con selector de cuentas."
  FAIL=1
fi
if ! grep -Eq '^Exec=/usr/lib/nova-aio/nova-launchpad.py  echo "VALIDACIÓN FALLIDA."
  exit 1
fi
echo "ESTRUCTURA, SINTAXIS, SVG, PLYMOUTH Y PAQUETES: OK."
echo "Esta comprobación no sustituye el arranque ni la prueba de hardware físico."
 "$ROOT/config/includes.chroot/usr/share/applications/nova-launchpad.desktop"; then
  echo "ERROR: Launchpad no abre la cuadrícula de aplicaciones NOVA."
  FAIL=1
fi
STATUSBAR="$ROOT/config/includes.chroot/usr/lib/nova-aio/configure-statusbar"
if ! grep -q 'LEFT_SPACER' "$STATUSBAR" || ! grep -q 'CLOCK' "$STATUSBAR" || ! grep -q 'RIGHT_SPACER' "$STATUSBAR" || ! grep -q 'digital-format.*%H:%M' "$STATUSBAR"; then
  echo "ERROR: la hora superior no está centrada entre dos separadores."
  FAIL=1
fi
if ! grep -q 'NOVAOS Desktop v6 aplicado' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile"; then
  echo "ERROR: no está instalado el perfil de escritorio v6."
  FAIL=1
fi
if ! grep -q 'ERROR: WhiteSur GTK es obligatorio' "$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot"; then
  echo "ERROR: el build permitiría una ISO sin el tema visual requerido."
  FAIL=1
fi
if ! grep -q 'nova-launchpad.py' "$ROOT/install-nova-desktop.sh" || ! grep -q 'nova-compositor' "$ROOT/install-nova-desktop.sh"; then
  echo "ERROR: el instalador manual no copia todos los componentes gráficos."
  FAIL=1
fi
if ! grep -q 'nova-disable-live-autologin.service' "$ROOT/install-nova-desktop.sh"; then
  echo "ERROR: el instalador manual no configura el acceso con selección de cuentas."
  FAIL=1
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo "VALIDACIÓN FALLIDA."
  exit 1
fi
echo "ESTRUCTURA, SINTAXIS, SVG, PLYMOUTH Y PAQUETES: OK."
echo "Esta comprobación no sustituye el arranque ni la prueba de hardware físico."
