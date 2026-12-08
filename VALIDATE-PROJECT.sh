#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")" && pwd)"
FAIL=0

required=(
  build.sh install-nova-desktop.sh nova-debug.sh
  README_ES.md ESPECIFICACIONES.md BUILD-AND-TEST-STATUS.md
  config/package-lists/nova-aio.list.chroot
  config/includes.chroot/etc/calamares/modules/bootloader.conf
  config/includes.chroot/etc/default/grub.d/99-nova-gaming.cfg
  config/includes.chroot/etc/sysctl.d/90-nova-eac.conf
  config/hooks/live/0100-nova-branding.hook.chroot
  config/hooks/live/0200-nova-desktop.hook.chroot
  config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile
  config/includes.chroot/usr/lib/nova-aio/configure-statusbar
  config/includes.chroot/usr/lib/nova-aio/generate-assets.py
  config/includes.chroot/usr/lib/nova-aio/nova-about.py
  config/includes.chroot/usr/lib/nova-aio/panel-status
  config/includes.chroot/usr/lib/nova-aio/startup-chime
  config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py
  config/includes.chroot/usr/bin/nova-eac-check
  config/includes.chroot/usr/bin/nova-epic-setup
  config/includes.chroot/usr/bin/nova-asus-control
  config/includes.chroot/usr/lib/nova-aio/nova-asus-control.py
  config/includes.chroot/usr/share/applications/nova-asus-control.desktop
  config/includes.chroot/etc/default/nova-asus-control
  config/includes.chroot/etc/systemd/system/nova-asus-control.service
  NOVA-ASUS-GAMING.md
  config/includes.chroot/usr/share/applications/nova-eac-check.desktop
  config/includes.chroot/usr/share/applications/nova-epic-setup.desktop
  config/hooks/live/0300-nova-gaming-security.hook.chroot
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
              "$ROOT"/config/includes.chroot/usr/bin/nova-eac-check \
              "$ROOT"/config/includes.chroot/usr/bin/nova-epic-setup \
              "$ROOT"/config/includes.chroot/usr/bin/nova-asus-control \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/configure-statusbar \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/panel-status \
              "$ROOT"/config/includes.chroot/usr/lib/nova-aio/startup-chime; do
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
print("PLYMOUTH CONFIG OK")
PY

for pkg in firmware-amd-graphics calamares plank pipewire-pulse zram-tools \
           plymouth python3-tk python3-pil xfce4-appmenu-plugin \
           xfce4-genmon-plugin xfce4-battery-plugin appmenu-gtk3-module pipewire-bin fwupd firefox-esr; do
  if ! grep -qx "$pkg" "$ROOT/config/package-lists/nova-aio.list.chroot"; then
    echo "FALTA PAQUETE: $pkg"
    FAIL=1
  fi
done

# Gaming profile requirements and explicit no-bloat guard.
for pkg in firmware-intel-graphics firmware-intel-sound firmware-sof-signed firmware-mediatek firmware-misc-nonfree intel-microcode amd64-microcode mokutil tpm2-tools sbsigntool apparmor bpftool kexec-tools pciutils usbutils rfkill iw alsa-utils steam-devices grub-efi-amd64 grub-efi-amd64-signed shim-signed efibootmgr; do
  if ! grep -qx "$pkg" "$ROOT/config/package-lists/nova-aio.list.chroot"; then
    echo "FALTA PAQUETE GAMING: $pkg"
    FAIL=1
  fi
done
if grep -Eiq '^[[:space:]]*(cutefish|lordos)([-[:alnum:]]*)?([[:space:]]|$)' "$ROOT/config/package-lists/nova-aio.list.chroot"; then
  echo "ERROR: el perfil básico no debe instalar Cutefish ni LordOS."
  FAIL=1
fi
for pkg in power-profiles-daemon thermald gamemode mangohud lm-sensors; do
  if ! grep -qx "$pkg" "$ROOT/config/package-lists/nova-aio.list.chroot"; then
    echo "FALTA PAQUETE ASUS/GAMING: $pkg"
    FAIL=1
  fi
done
if ! grep -Fq 'MT7902' "$ROOT/config/hooks/live/0300-nova-gaming-security.hook.chroot" || \
   ! grep -Fq 'CONFIG_MT7921E' "$ROOT/config/hooks/live/0300-nova-gaming-security.hook.chroot"; then
  echo "FALTA VALIDACIÓN DEL DRIVER/FIRMWARE MT7902."
  FAIL=1
fi
if ! grep -Fq 'PL1_W=18' "$ROOT/config/includes.chroot/etc/default/nova-asus-control" || \
   ! grep -Fq 'PL2_W=30' "$ROOT/config/includes.chroot/etc/default/nova-asus-control"; then
  echo "FALTAN LOS LÍMITES RAPL NOVA 18/30 W."
  FAIL=1
fi
if ! grep -Fq 'steam-installer' "$ROOT/config/hooks/live/0300-nova-gaming-security.hook.chroot"; then
  echo "FALTA: instalación Steam/Proton en el hook Gaming."
  FAIL=1
fi
if ! grep -Fq 'intel_iommu=on' "$ROOT/build.sh" || ! grep -Fq 'amd_iommu=on' "$ROOT/build.sh" || \
   ! grep -Fq 'iommu.passthrough=0' "$ROOT/build.sh" || \
   ! grep -Fq 'module.sig_enforce=1' "$ROOT/build.sh" || \
   ! grep -Fq 'lockdown=integrity' "$ROOT/build.sh" || \
   ! grep -Fq 'lsm=capability,landlock,lockdown,yama,integrity,apparmor,bpf' "$ROOT/build.sh"; then
  echo "FALTAN parámetros de seguridad del perfil Gaming."
  FAIL=1
fi
if ! grep -Fq -- '--uefi-secure-boot enable' "$ROOT/build.sh"; then
  echo "ERROR: Secure Boot debe ser obligatorio, no opcional, para el perfil EAC."
  FAIL=1
fi
if ! grep -Fq "CONFIG_BPF_LSM=y" "$ROOT/config/hooks/live/0300-nova-gaming-security.hook.chroot" || \
   ! grep -Fq "sbverify --list" "$ROOT/config/hooks/live/0300-nova-gaming-security.hook.chroot"; then
  echo "FALTAN controles de BPF LSM o firma PE del kernel en el hook Gaming."
  FAIL=1
fi

# Secure Boot and EAC must persist after Calamares installs NOVA to disk.
if ! grep -Fq 'efiBootloaderId: "debian"' "$ROOT/config/includes.chroot/etc/calamares/modules/bootloader.conf" || \
   ! grep -Fq 'kernelParams:' "$ROOT/config/includes.chroot/etc/calamares/modules/bootloader.conf" || \
   ! grep -Fq 'module.sig_enforce=1' "$ROOT/config/includes.chroot/etc/calamares/modules/bootloader.conf"; then
  echo "FALTAN parámetros persistentes de arranque en Calamares."
  FAIL=1
fi
if ! grep -Fq 'lsm=capability,landlock,lockdown,yama,integrity,apparmor,bpf' "$ROOT/config/includes.chroot/etc/default/grub.d/99-nova-gaming.cfg" || \
   ! grep -Fq 'intel_iommu=on' "$ROOT/config/includes.chroot/etc/default/grub.d/99-nova-gaming.cfg" || \
   ! grep -Fq 'module.sig_enforce=1' "$ROOT/config/includes.chroot/etc/default/grub.d/99-nova-gaming.cfg"; then
  echo "FALTAN parámetros EAC en GRUB del sistema instalado."
  FAIL=1
fi
if ! grep -Fqx 'kernel.kexec_load_disabled=1' "$ROOT/config/includes.chroot/etc/sysctl.d/90-nova-eac.conf"; then
  echo "FALTA kexec_load_disabled persistente en sysctl.d."
  FAIL=1
fi

if ! grep -Fq 'Pin: release n=trixie-backports' "$ROOT/config/includes.chroot/etc/apt/preferences.d/nova-trixie-backports.pref" || \
   ! grep -Fq 'Pin-Priority: 501' "$ROOT/config/includes.chroot/etc/apt/preferences.d/nova-trixie-backports.pref"; then
  echo "FALTA mantener kernel/firmware actualizados desde Trixie Backports."
  FAIL=1
fi

if [[ "$FAIL" -ne 0 ]]; then
  echo "VALIDACIÓN FALLIDA."
  exit 1
fi
echo "ESTRUCTURA, SINTAXIS, SVG, PLYMOUTH Y PAQUETES: OK."
echo "Esta comprobación no sustituye el arranque ni la prueba de hardware físico."
