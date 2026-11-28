#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")" && pwd)"
FAIL=0

required=(
  build.sh install-nova-desktop.sh nova-debug.sh
  README_ES.md ESPECIFICACIONES.md BUILD-AND-TEST-STATUS.md NOVAOS-ULTIMATE.md
  config/package-lists/nova-aio.list.chroot
  config/archives/nova-backports.list.chroot
  config/archives/nova-backports.pref.chroot
  config/includes.chroot/usr/lib/nova-aio/nova-hardware-report
  config/includes.chroot/usr/share/applications/nova-hardware-report.desktop
  config/hooks/live/0100-nova-branding.hook.chroot
  config/hooks/live/0200-nova-desktop.hook.chroot
  config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile
  config/includes.chroot/usr/lib/nova-aio/apply-app-icons
  config/includes.chroot/usr/lib/nova-aio/configure-statusbar
  config/includes.chroot/usr/lib/nova-aio/nova-launchpad.py
  config/includes.chroot/usr/lib/nova-aio/nova-compositor
  config/includes.chroot/usr/lib/nova-aio/nova-effects-center.py
  config/includes.chroot/usr/lib/nova-aio/nova-wallpaper-chooser.py
  config/includes.chroot/usr/share/applications/nova-wallpaper-chooser.desktop
  config/includes.chroot/var/lib/lightdm/.config/gtk-3.0/gtk.css
  config/includes.chroot/usr/share/backgrounds/nova/nova-river.svg
  config/includes.chroot/usr/share/backgrounds/nova/nova-coast.svg
  config/includes.chroot/usr/share/backgrounds/nova/nova-waterfall.svg
  config/includes.chroot/usr/share/backgrounds/nova/nova-lake.svg
  config/includes.chroot/usr/share/backgrounds/nova/nova-dunes.svg
  scripts/install-nova-magic-lamp.sh
  scripts/nova-idle-snapshot.sh scripts/test-live-image.sh
  config/includes.chroot/usr/lib/nova-aio/disable-live-autologin
  config/includes.chroot/usr/lib/nova-aio/generate-assets.py
  config/includes.chroot/usr/lib/nova-aio/nova-about.py
  config/includes.chroot/usr/lib/nova-aio/panel-status
  config/includes.chroot/usr/lib/nova-aio/startup-chime
  config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py
  config/includes.chroot/usr/share/applications/nova-finder.desktop
  config/includes.chroot/usr/share/applications/nova-launchpad.desktop
  config/includes.chroot/usr/share/applications/nova-effects.desktop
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
  config/includes.chroot/usr/share/nova-aio/picom-glass.conf
  config/includes.chroot/usr/share/nova-aio/picom-fallback.conf
  config/includes.chroot/usr/share/plank/themes/NOVA-Glass/dock.theme
  .github/workflows/novaos-pipeline.yml
)
for item in "${required[@]}"; do
  if [[ ! -e "$ROOT/$item" ]]; then
    echo "FALTA: $item"
    FAIL=1
  fi
done

for script in "$ROOT"/*.sh "$ROOT"/scripts/*.sh "$ROOT"/config/hooks/live/*.hook.chroot \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/apply-app-icons \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/configure-statusbar \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/panel-status \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/startup-chime \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/nova-compositor \
              "$ROOT"/scripts/install-nova-magic-lamp.sh \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/disable-live-autologin \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/nova-hardware-report; do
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

# ShellCheck: gate fatal/parser errors; style-level warnings remain advisory.
if ! command -v shellcheck >/dev/null 2>&1; then
  echo "FALTA HERRAMIENTA: shellcheck"
  FAIL=1
else
  while IFS= read -r -d '' script; do
    if shellcheck --severity=error "$script"; then
      echo "SHELLCHECK OK: ${script#$ROOT/}"
    else
      FAIL=1
    fi
  done < <(find "$ROOT" -type f \( -name '*.sh' -o -name '*.hook.chroot' -o -name 'nova-compositor' \) -print0)
fi

# Validate launchers with the freedesktop desktop-entry parser.
if ! command -v desktop-file-validate >/dev/null 2>&1; then
  echo "FALTA HERRAMIENTA: desktop-file-validate"
  FAIL=1
else
  while IFS= read -r -d '' desktop; do
    if desktop-file-validate "$desktop"; then
      echo "DESKTOP OK: ${desktop#$ROOT/}"
    else
      FAIL=1
    fi
  done < <(find "$ROOT/config" -type f -name "*.desktop" -print0)
fi

# Duplicate package names are usually accidental and make the image harder to audit.
PKG_LIST="$ROOT/config/package-lists/nova-aio.list.chroot"
DUPLICATE_PACKAGES="$(awk 'NF && $1 !~ /^#/ {print $1}' "$PKG_LIST" | sort | uniq -d)"
if [[ -n "$DUPLICATE_PACKAGES" ]]; then
  echo "PAQUETES DUPLICADOS:"
  printf '%s\n' "$DUPLICATE_PACKAGES"
  FAIL=1
else
  echo "PACKAGE LIST OK: sin paquetes duplicados."
fi

# Keep build, Live inspection, and publication in one runner workspace.
# This avoids Actions artifact storage quotas while preserving strict gate order.
WORKFLOW="$ROOT/.github/workflows/novaos-pipeline.yml"
for job in "validate:" "build-and-verify:"; do
  if ! grep -Fq "  $job" "$WORKFLOW"; then
    echo "ERROR: falta la etapa CI $job"
    FAIL=1
  fi
done

BUILD_STEP="$(grep -nF 'name: Build Debian 13 ISO and verify build checksum' "$WORKFLOW" | head -n1 | cut -d: -f1)"
VERIFY_STEP="$(grep -nF 'name: Verify BIOS, UEFI, Live root, packages, Calamares, and desktop parity' "$WORKFLOW" | head -n1 | cut -d: -f1)"
PUBLISH_STEP="$(grep -nF 'name: Publish prerelease ISO after automated Live verification' "$WORKFLOW" | head -n1 | cut -d: -f1)"
if [[ -z "$BUILD_STEP" || -z "$VERIFY_STEP" || -z "$PUBLISH_STEP" ]] ||
   (( BUILD_STEP >= VERIFY_STEP || VERIFY_STEP >= PUBLISH_STEP )); then
  echo "ERROR: el pipeline debe compilar, verificar el Live y publicar en ese orden."
  FAIL=1
fi

if ! grep -q "NOVA_EXPECTED_COMMIT" "$WORKFLOW" ||
   ! grep -q "scripts/test-live-image.sh" "$WORKFLOW" ||
   ! grep -q "gh release create" "$WORKFLOW" ||
   ! grep -q "if: success()" "$WORKFLOW" ||
   ! grep -q -- "--prerelease" "$WORKFLOW"; then
  echo "ERROR: la publicación no está protegida por pruebas Live, commit fuente y éxito del trabajo."
  FAIL=1
fi

if grep -Eq "actions/(upload|download)-artifact@" "$WORKFLOW"; then
  echo "ERROR: el ISO no debe depender de Actions artifacts y su cuota de almacenamiento."
  FAIL=1
fi
if grep -Eqi "delete_workflow_run|delete.*workflow.*run|cleanup-history" "$WORKFLOW"; then
  echo "ERROR: el pipeline no debe borrar automáticamente ejecuciones de diagnóstico."
  FAIL=1
fi

# Run the real asset generator in an isolated temporary directory and verify
# the 101 progress frames, centered bar geometry and startup sound output.
ASSET_TMP="$(mktemp -d)"
NOVA_PLYMOUTH_DIR="$ASSET_TMP/plymouth" NOVA_SOUND_DIR="$ASSET_TMP/sounds" \
  python3 "$ROOT/config/includes.chroot/usr/lib/nova-aio/generate-assets.py"
python3 - "$ASSET_TMP/plymouth" "$ASSET_TMP/sounds" <<'PY'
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
assert greeter.get("greeter", "position") == "50% 78%"
assert greeter.get("greeter", "background") == "/usr/share/backgrounds/nova/nova-river.svg"
assert greeter.get("greeter", "clock-format") == "%H:%M"
assert not greeter.getboolean("greeter", "hide-user-image")
assert greeter.getboolean("greeter", "round-user-image")

seat_path = root / "config/includes.chroot/etc/lightdm/lightdm.conf.d/60-nova-greeter.conf"
seat = configparser.RawConfigParser()
seat.read(seat_path)
assert seat.get("Seat:*", "greeter-session") == "lightdm-gtk-greeter"
assert seat.get("Seat:*", "greeter-hide-users") == "false"
assert seat.get("Seat:*", "allow-guest") == "false"
print("LIGHTDM CONFIG OK: large centered clock, scenic background and lower login")
greeter_css = root / "config/includes.chroot/var/lib/lightdm/.config/gtk-3.0/gtk.css"
for selector in ("#panel_window", "#clock_menuitem", "#login_window", "#user_image_border", "#login_window .entry"):
    assert selector in greeter_css.read_text(), f"greeter CSS missing {selector}"
print("LIGHTDM GLASS CSS OK: transparent panel, large clock, circular avatar and password styling")
PY

for pkg in firmware-amd-graphics grub-common grub2-common grub-efi-amd64-bin grub-pc-bin efibootmgr os-prober util-linux util-linux-extra squashfs-tools calamares calamares-settings-debian cracklib-runtime wamerican nemo plank picom wmctrl lightdm lightdm-gtk-greeter \
           accountsservice libglib2.0-bin python3-gi gir1.2-gtk-3.0 pipewire-pulse zram-tools \
           plymouth python3-tk python3-pil librsvg2-common xfce4-appmenu-plugin \
           xfce4-genmon-plugin xfce4-battery-plugin appmenu-gtk3-module pipewire-bin fwupd firefox-esr; do
  if ! grep -qx "$pkg" "$ROOT/config/package-lists/nova-aio.list.chroot"; then
    echo "FALTA PAQUETE: $pkg"
    FAIL=1
  fi
done


# Hardware enablement: exigir el kernel backports, firmware multimarca,
# drivers gráficos de respaldo, audio y herramientas para identificar el chip real.
for pkg in firmware-linux-nonfree firmware-bnx2 firmware-bnx2x firmware-cavium \
           firmware-cirrus firmware-intel-graphics firmware-intel-misc firmware-intel-sound \
           firmware-ipw2x00 firmware-libertas firmware-mediatek firmware-misc-nonfree \
           firmware-myricom firmware-netronome firmware-netxen firmware-nvidia-graphics \
           firmware-qcom-media firmware-qcom-soc firmware-qlogic firmware-siano \
           firmware-ti-connectivity firmware-sof-signed intel-microcode amd64-microcode \
           xserver-xorg-video-all xserver-xorg-input-all mesa-vdpau-drivers vulkan-tools vainfo \
           bluez blueman modemmanager rfkill iw wireless-regdb wireless-tools ethtool \
           pciutils usbutils lshw inxi dmidecode lm-sensors acpi alsa-utils alsa-ucm-conf; do
  if ! grep -qx "$pkg" "$ROOT/config/package-lists/nova-aio.list.chroot"; then
    echo "FALTA PAQUETE DE COMPATIBILIDAD: $pkg"
    FAIL=1
  fi
done

if ! grep -q 'trixie-backports' "$ROOT/config/archives/nova-backports.list.chroot" || \
   ! grep -q 'Pin: release n=trixie-backports' "$ROOT/config/archives/nova-backports.pref.chroot" || \
   ! grep -q 'linux-image-amd64' "$ROOT/config/archives/nova-backports.pref.chroot"; then
  echo "ERROR: no está configurado el kernel Debian Trixie Backports."
  FAIL=1
fi

HW_REPORT="$ROOT/config/includes.chroot/usr/lib/nova-aio/nova-hardware-report"
if ! grep -q 'lspci -nnk' "$HW_REPORT" || ! grep -q 'lsusb' "$HW_REPORT" || \
   ! grep -q 'rfkill' "$HW_REPORT" || ! grep -q 'journalctl' "$HW_REPORT"; then
  echo "ERROR: el informe de hardware no recopila IDs PCI/USB, radio y errores de firmware."
  FAIL=1
fi
if ! grep -q '^Exec=xfce4-terminal' "$ROOT/config/includes.chroot/usr/share/applications/nova-hardware-report.desktop"; then
  echo "ERROR: falta el acceso gráfico al informe de hardware."
  FAIL=1
fi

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
if ! grep -Fq 'background-color: rgba(10, 17, 32, 0.48)' "$ROOT/config/includes.chroot/usr/lib/nova-aio/nova-launchpad.py"; then
  echo "ERROR: Launchpad perdió su superficie Glass translúcida."
  FAIL=1
fi
WHITE_HOOK="$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot"
if ! grep -q 'id -un' "$WHITE_HOOK" || ! grep -q 'GNOME-only GTK4 theme switcher' "$WHITE_HOOK" || \
   ! grep -q 'source.count(old) != 1' "$WHITE_HOOK" || \
   ! grep -q 'nova-whitesur-error-log.txt' "$WHITE_HOOK" || ! grep -q 'clear 2>/dev/null || true' "$WHITE_HOOK" || \
   ! grep -q 'NOVA: noninteractive-safe setterm' "$WHITE_HOOK" || \
   ! grep -q 'restoring a cursor must never fail' "$WHITE_HOOK" || \
   ! grep -q 'setterm -cursor on 2>/dev/null || true' "$WHITE_HOOK"; then
  echo "ERROR: la compatibilidad y el diagnóstico WhiteSur dentro del chroot están incompletos."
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
if ! grep -q 'NOVAOS Desktop v13 aplicado' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile"; then
  echo "ERROR: no está instalado el perfil de escritorio v13."
  FAIL=1
fi
if ! grep -q 'nova-river.svg' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || ! grep -q 'nova-coast.svg' "$ROOT/config/includes.chroot/usr/lib/nova-aio/nova-wallpaper-chooser.py"; then
  echo "ERROR: falta la persistencia de fondos seleccionables."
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
if ! grep -q 'nova-launchpad.py' "$ROOT/install-nova-desktop.sh" || ! grep -q 'nova-compositor' "$ROOT/install-nova-desktop.sh" || ! grep -q 'nova-effects-center.py' "$ROOT/install-nova-desktop.sh" || ! grep -q 'nova-wallpaper-chooser.py' "$ROOT/install-nova-desktop.sh"; then
  echo "ERROR: el instalador manual no copia todos los componentes gráficos."
  FAIL=1
fi
if ! grep -q 'wmctrl' "$ROOT/install-nova-desktop.sh"; then
  echo "ERROR: el instalador manual no incluye wmctrl para comprobar el gestor Compiz."
  FAIL=1
fi
if [[ ! -f "$ROOT/scripts/install-nova-magic-lamp.sh" ]] || ! grep -q 'compiz' "$ROOT/scripts/install-nova-magic-lamp.sh"; then
  echo "ERROR: no existe el instalador opcional de Magic Lamp/Compiz."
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


GTK_STYLE="$ROOT/config/includes.chroot/usr/share/nova-aio/gtk.css"
for selector in 'headerbar' 'progressbar progress' '#XfcePanelWindow' 'NemoWindow' 'notebook > header tab:checked'; do
  if ! grep -Fq "$selector" "$GTK_STYLE"; then
    echo "ERROR: falta el estilo visual GTK: $selector"
    FAIL=1
  fi
done
if ! grep -q 'backend = "glx"' "$ROOT/config/includes.chroot/usr/share/nova-aio/picom.conf" || ! grep -q 'backend = "xrender"' "$ROOT/config/includes.chroot/usr/share/nova-aio/picom-fallback.conf"; then
  echo "ERROR: faltan perfiles GLX/XRender para el compositor NOVA Glass."
  FAIL=1
fi
for compositor_config in "$ROOT/config/includes.chroot/usr/share/nova-aio/picom.conf" "$ROOT/config/includes.chroot/usr/share/nova-aio/picom-fallback.conf"; do
  if ! grep -q '^shadow = false;' "$compositor_config" || ! grep -q '^fading = false;' "$compositor_config" || \
     grep -Eq '^[[:space:]]*blur-' "$compositor_config" || grep -Eq '^[[:space:]]*shadow = true;' "$compositor_config"; then
    echo "ERROR: el compositor tiene sombras, blur o desvanecimiento global activado: $compositor_config"
    FAIL=1
  fi
done
if ! grep -q '/general/show_frame_shadow bool false' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -q '/general/show_popup_shadow bool false' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -q '/general/frame_opacity int 100' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -Fq 'set_gsettings_if_present "$gwd_schema" blur-type' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -Fq 'shadow_opacity "0.0"' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile"; then
  echo "ERROR: XFWM/Compiz puede dibujar sombras o marcos translúcidos."
  FAIL=1
fi
if ! grep -q 'FillStartColor=245;;250;;255;;168' "$ROOT/config/includes.chroot/usr/share/plank/themes/NOVA-Glass/dock.theme"; then
  echo "ERROR: el tema NOVA Glass Dock no contiene la superficie translúcida refinada."
  FAIL=1
fi


# NOVA icon artwork and actual desktop-entry bindings.
for icon in nova-browser nova-terminal nova-launchpad nova-settings nova-update nova-audio nova-editor nova-photos nova-archive; do
  if [[ ! -s "$ROOT/config/includes.chroot/usr/share/icons/hicolor/scalable/apps/$icon.svg" ]]; then
    echo "FALTA ICONO NOVA: $icon.svg"
    FAIL=1
  fi
done
for pair in "nova-launchpad.desktop:nova-launchpad" "nova-settings.desktop:nova-settings" "nova-update.desktop:nova-update"; do
  desktop="${pair%%:*}"; icon="${pair##*:}"
  if ! grep -qx "Icon=$icon" "$ROOT/config/includes.chroot/usr/share/applications/$desktop"; then
    echo "ERROR: $desktop no está vinculado a $icon."
    FAIL=1
  fi
done
if ! grep -q 'set_exec_icon firefox-esr nova-browser' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-app-icons" || \
   ! grep -q 'set_exec_icon xfce4-terminal nova-terminal' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-app-icons" || \
   ! grep -q 'set_exec_icon pavucontrol nova-audio' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-app-icons" || \
   ! grep -q 'apply-app-icons' "$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot" || \
   ! grep -q 'apply-app-icons' "$ROOT/install-nova-desktop.sh"; then
  echo "ERROR: los iconos de las aplicaciones no se aplican en ambos instaladores."
  FAIL=1
fi

# Ejecuta el aplicador real en un sandbox: detecta errores de expansión con set -u
# y comprueba los enlaces de icono sin modificar /usr/share del entorno de CI.
ICON_TEST_TMP="$(mktemp -d)"
mkdir -p "$ICON_TEST_TMP/icons" "$ICON_TEST_TMP/apps" "$ICON_TEST_TMP/bin"
for icon in nova-finder nova-about nova-menu nova-browser nova-terminal nova-launchpad nova-settings nova-update nova-audio nova-editor nova-photos nova-archive; do
  printf '<svg xmlns="http://www.w3.org/2000/svg"></svg>\n' > "$ICON_TEST_TMP/icons/$icon.svg"
done
make_icon_test_entry() {
  local name="$1" command="$2" icon="$3"
  printf '[Desktop Entry]\nType=Application\nName=%s\nExec=%s\nIcon=%s\n' \
    "$name" "$command" "$icon" > "$ICON_TEST_TMP/apps/$name.desktop"
}
make_icon_test_entry nova-finder nemo nova-finder
make_icon_test_entry nova-about nova-about nova-about
make_icon_test_entry nova-launchpad nova-launchpad nova-launchpad
make_icon_test_entry nova-settings nova-settings nova-settings
make_icon_test_entry nova-update nova-update nova-update
make_icon_test_entry firefox-esr 'firefox-esr %u' hicolor
make_icon_test_entry xfce4-terminal xfce4-terminal hicolor
make_icon_test_entry pavucontrol pavucontrol hicolor
make_icon_test_entry mousepad mousepad hicolor
make_icon_test_entry ristretto ristretto hicolor
make_icon_test_entry file-roller file-roller hicolor
for utility in gtk-update-icon-cache update-desktop-database; do
  printf '#!/bin/sh\nexit 0\n' > "$ICON_TEST_TMP/bin/$utility"
  chmod 0755 "$ICON_TEST_TMP/bin/$utility"
done
NOVA_ICON_DIR="$ICON_TEST_TMP/icons" NOVA_APP_DIR="$ICON_TEST_TMP/apps" \
  PATH="$ICON_TEST_TMP/bin:$PATH" \
  bash "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-app-icons"
for pair in "nova-finder.desktop:nova-finder" "nova-about.desktop:nova-about" \
            "nova-launchpad.desktop:nova-launchpad" "nova-settings.desktop:nova-settings" \
            "nova-update.desktop:nova-update" "firefox-esr.desktop:nova-browser" \
            "xfce4-terminal.desktop:nova-terminal" "pavucontrol.desktop:nova-audio" \
            "mousepad.desktop:nova-editor" "ristretto.desktop:nova-photos" \
            "file-roller.desktop:nova-archive"; do
  desktop="${pair%%:*}"
  icon="${pair##*:}"
  grep -qx "Icon=$icon" "$ICON_TEST_TMP/apps/$desktop" || {
    echo "ERROR: prueba de icono fallida: $desktop no usa $icon." >&2
    exit 1
  }
done
rm -rf "$ICON_TEST_TMP"
echo "NOVA APP ICONS RUNTIME TEST OK: strict mode and all desktop-entry mappings."

if ! grep -q "hide-mode='auto'" "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -q "icon-size=42" "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -q "animation:Magic Lamp" "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -q "s0_minimize_effects" "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -q "s0_open_effects" "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || ! grep -q "s0_unminimize_effects" "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile"; then
  echo "ERROR: NOVA Dock auto-ocultable o Magic Lamp no está configurado."
  FAIL=1
fi

if ! grep -q 'set_compiz_list_option "$COMPIZ_ANIMATION_SCHEMA" s0_minimize_effects' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -q 'set_compiz_list_option "$COMPIZ_ANIMATION_SCHEMA" s0_unminimize_effects' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -q 'set_compiz_list_option "$COMPIZ_ANIMATION_SCHEMA" s0_open_effects' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile"; then
  echo "ERROR: Compiz no está usando las claves reales del plugin Animation."
  FAIL=1
fi
if grep -q "class_g = 'Plank'" "$ROOT/config/includes.chroot/usr/share/nova-aio/picom.conf" || \
   grep -q "class_g = 'Plank'" "$ROOT/config/includes.chroot/usr/share/nova-aio/picom-fallback.conf"; then
  echo "ERROR: Picom está aplicando reglas de opacidad especiales al dock."
  FAIL=1
fi

if grep -q "class_g = 'Xfce4-panel'" "$ROOT/config/includes.chroot/usr/share/nova-aio/picom.conf" || \
   grep -q "class_g = 'Xfce4-panel'" "$ROOT/config/includes.chroot/usr/share/nova-aio/picom-fallback.conf" || \
   grep -q 'opacity = 0.96' "$ROOT/config/includes.chroot/usr/share/nova-aio/picom.conf" || \
   grep -q 'opacity = 0.97' "$ROOT/config/includes.chroot/usr/share/nova-aio/picom-fallback.conf" || \
   ! grep -q 'background-alpha" uint 100' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -q 'enter-opacity" uint 100' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" || \
   ! grep -q 'leave-opacity" uint 100' "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile"; then
  echo "ERROR: Picom no debe forzar opacidad independiente para el Dock o la barra Glass."
  FAIL=1
fi

if ! grep -Fq 'background-color: rgba(13,22,39,.56);' "$ROOT/config/includes.chroot/usr/share/nova-aio/gtk.css"; then
  echo "ERROR: falta la superficie Glass translúcida de la barra superior."
  FAIL=1
fi
if ! grep -q 'TopPadding=2' "$ROOT/config/includes.chroot/usr/share/plank/themes/NOVA-Glass/dock.theme" || \
   ! grep -q 'BottomPadding=2' "$ROOT/config/includes.chroot/usr/share/plank/themes/NOVA-Glass/dock.theme"; then
  echo "ERROR: NOVA Glass Dock no está usando perfil compacto."
  FAIL=1
fi

if ! grep -q 'def save_github_token' "$ROOT/config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py" || ! grep -q -- '--set-token' "$ROOT/config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py"; then
  echo "ERROR: NOVA Update no permite configurar acceso de solo lectura al repositorio privado."
  FAIL=1
fi


UPDATER="$ROOT/config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py"
if ! grep -q 'stream.write(value + chr(10))' "$UPDATER" || ! grep -q 'proc.stdin.write(stdin_data + chr(10))' "$UPDATER"; then
  echo "ERROR: el token GitHub no se transmite/escribe con terminación de línea segura."
  FAIL=1
fi

if ! grep -q 'self.check_btn.configure(state="normal")' "$ROOT/config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py" || ! grep -q 'self.github_btn.configure(state="normal")' "$ROOT/config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py"; then
  echo "ERROR: NOVA Update no reactiva los controles al finalizar una operación."
  FAIL=1
fi
SQUASHFS_HOOK="$ROOT/config/hooks/live/0100-nova-branding.hook.chroot"
if ! grep -q 'Actual round-trip smoke test' "$SQUASHFS_HOOK" || \
   ! grep -q 'mksquashfs.*-noappend' "$SQUASHFS_HOOK" || \
   ! grep -q 'unsquashfs -d' "$SQUASHFS_HOOK" || \
   ! grep -q 'cmp -s.*probe.txt' "$SQUASHFS_HOOK"; then
  echo "ERROR: el hook Live no contiene prueba real de creación/extracción SquashFS."
  FAIL=1
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo "VALIDACIÓN FALLIDA."
  exit 1
fi
echo "ESTRUCTURA, HARDWARE, FIRMWARE, KERNEL, SINTAXIS, SVG, PLYMOUTH, LOGIN Y LANZADOR: OK."
echo "Esta comprobación no sustituye el arranque ni la prueba de hardware físico."
