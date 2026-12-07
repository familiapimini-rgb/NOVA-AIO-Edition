#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")" && pwd)"
FAIL=0
fail() { echo "FAIL: $*"; FAIL=1; }
pass() { echo "PASS: $*"; }
required=(build.sh install-nova-desktop.sh README_ES.md ESPECIFICACIONES.md BUILD-AND-TEST-STATUS.md config/package-lists/nova-aio.list.chroot config/archives/cutefish.list.chroot config/archives/cutefish.key.chroot config/hooks/live/0100-nova-branding.hook.chroot config/hooks/live/0200-nova-desktop.hook.chroot config/includes.chroot/usr/lib/live/config/0086-cutefish-dm config/includes.chroot/usr/lib/nova-aio/generate-assets.py config/includes.chroot/usr/lib/nova-aio/nova-hardware-report config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py config/includes.chroot/usr/share/applications/nova-finder.desktop config/includes.chroot/usr/share/applications/nova-settings.desktop config/includes.chroot/usr/share/applications/nova-update.desktop config/includes.chroot/usr/share/applications/nova-hardware-report.desktop config/includes.chroot/usr/share/applications/nova-fortnite-launcher.desktop config/includes.chroot/usr/share/applications/nova-eac-check.desktop config/includes.chroot/usr/local/sbin/nova-eac-check config/includes.chroot/etc/default/grub.d/99-nova-fortnite-eac.cfg config/includes.chroot/etc/sysctl.d/99-nova-fortnite-eac.conf config/includes.chroot/etc/skel/Desktop/Instalar-NOVA.desktop config/includes.chroot/etc/novaos-release scripts/test-live-image.sh .github/workflows/novaos-pipeline.yml)
for item in "${required[@]}"; do [[ -s "$ROOT/$item" ]] || fail "Falta: $item"; done
(( FAIL == 0 )) && pass "Estructura del proyecto NOVAOS Cutefish"

PKG="$ROOT/config/package-lists/nova-aio.list.chroot"
for pkg in cutefish-desktop cutefish-installer xwayland live-boot live-config network-manager pipewire-audio pipewire-pulse wireplumber firmware-amd-graphics firmware-linux-nonfree amd64-microcode intel-microcode mesa-vulkan-drivers grub-efi-amd64-bin grub-efi-amd64-signed shim-signed mokutil tpm2-tools apparmor firmware-mediatek firmware-sof-signed alsa-ucm-conf alsa-topology-conf grub-pc-bin squashfs-tools zram-tools firefox-esr; do
  grep -Eq "^[[:space:]]*$pkg([[:space:]]|$)" "$PKG" || fail "Falta paquete obligatorio: $pkg"
done
for pkg in xfce4 xfce4-panel xfwm4 plank picom lightdm lightdm-gtk-greeter calamares nemo; do
  if grep -Eq "^[[:space:]]*$pkg([[:space:]]|$)" "$PKG"; then fail "Paquete antiguo presente: $pkg"; fi
done
(( FAIL == 0 )) && pass "Paquetes: Cutefish requerido; XFCE/Plank/Picom excluidos"

grep -Fq 'trixie-nightly main' "$ROOT/config/archives/cutefish.list.chroot" || fail "Repositorio Cutefish incorrecto."
fingerprint="$(gpg --show-keys --with-colons "$ROOT/config/archives/cutefish.key.chroot" 2>/dev/null | awk -F: '$1=="fpr" {print $10; exit}')"
[[ "$fingerprint" == 5F527F0CB9764BA0AF99BAE5F4A430BC9E1091A7 ]] || fail "Huella GPG Cutefish inesperada."
(( FAIL == 0 )) && pass "Repositorio firmado Cutefish verificado"

for script in "$ROOT/build.sh" "$ROOT/install-nova-desktop.sh" "$ROOT/config/hooks/live/"*.hook.chroot "$ROOT/config/includes.chroot/usr/lib/nova-aio/nova-hardware-report" "$ROOT/config/includes.chroot/usr/local/sbin/nova-eac-check"; do
  [[ -f "$script" ]] || continue
  bash -n "$script" || fail "Sintaxis Bash inválida en $script"
done
sh -n "$ROOT/config/includes.chroot/usr/lib/live/config/0086-cutefish-dm" || fail "Sintaxis POSIX inválida en hook Live"
python3 - "$ROOT" <<'PY' || FAIL=1
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
root = Path(sys.argv[1])
for source in (root / "config/includes.chroot/usr/lib/nova-aio").glob("*.py"):
    compile(source.read_text(encoding="utf-8"), str(source), "exec")
for icon in (root / "config/includes.chroot/usr/share/icons/hicolor/scalable/apps").glob("*.svg"):
    ET.parse(icon)
print("PASS: sintaxis Python y SVG válidos")
PY
(( FAIL == 0 )) && pass "Sintaxis scripts y gráficos"

while IFS= read -r -d '' desktop; do desktop-file-validate "$desktop" || fail "Desktop entry inválida: $desktop"; done < <(find "$ROOT/config" -type f -name '*.desktop' -print0)
grep -Fq 'systemctl enable cutefish-dm.service' "$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot" || fail "No se habilita Cutefish DM."
grep -Fq 'LIVE_CONFIG_NOAUTOLOGIN' "$ROOT/config/includes.chroot/usr/lib/live/config/0086-cutefish-dm" || fail "Falta política de autologin Live."
grep -Fq '/etc/cutefish-dm.conf' "$ROOT/config/includes.chroot/usr/lib/live/config/0086-cutefish-dm" || fail "Falta configuración temporal de Cutefish DM."
grep -Eq '^Exec=cutefish-installer$' "$ROOT/config/includes.chroot/etc/skel/Desktop/Instalar-NOVA.desktop" || fail "Instalar no abre Cutefish Installer."
grep -Eq '^Exec=cutefish-filemanager %U$' "$ROOT/config/includes.chroot/usr/share/applications/nova-finder.desktop" || fail "Finder no abre Cutefish File Manager."
grep -Eq '^Exec=cutefish-settings$' "$ROOT/config/includes.chroot/usr/share/applications/nova-settings.desktop" || fail "Configuración no abre Cutefish Settings."
grep -Eq '^Exec=cutefish-terminal -e ' "$ROOT/config/includes.chroot/usr/share/applications/nova-hardware-report.desktop" || fail "Informe no usa Cutefish Terminal."
grep -Fq 'nouveau.atomic=1' "$ROOT/build.sh" || fail "Falta modesetting atómico Nouveau."
grep -Fq 'Cutefish Desktop' "$ROOT/config/includes.chroot/etc/novaos-release" || fail "Identidad NOVAOS incorrecta."

for flag in intel_iommu=on iommu.passthrough=0 lockdown=integrity sysctl.kernel.kexec_load_disabled=1 apparmor=1 module.sig_enforce=1; do
  grep -Fq "$flag" "$ROOT/build.sh" || fail "Falta parámetro EAC en el arranque Live: $flag"
  grep -Fq "$flag" "$ROOT/config/includes.chroot/etc/default/grub.d/99-nova-fortnite-eac.cfg" || fail "Falta parámetro EAC en GRUB instalado: $flag"
done
grep -Fq 'lsm=landlock,lockdown,yama,integrity,apparmor,bpf' "$ROOT/build.sh" || fail "Falta BPF LSM en el arranque Live."
grep -Fq 'lsm=landlock,lockdown,yama,integrity,apparmor,bpf' "$ROOT/config/includes.chroot/etc/default/grub.d/99-nova-fortnite-eac.cfg" || fail "Falta BPF LSM en GRUB instalado."
grep -Fq 'kernel.kexec_load_disabled = 1' "$ROOT/config/includes.chroot/etc/sysctl.d/99-nova-fortnite-eac.conf" || fail "kexec no está deshabilitado de forma persistente."
grep -Fq 'systemctl enable apparmor.service' "$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot" || fail "AppArmor no se habilita en el arranque."
grep -Fq 'firmware-mediatek' "$PKG" || fail "Falta firmware para MediaTek MT7902."
grep -Fq 'firmware-sof-signed' "$PKG" || fail "Falta firmware Intel SOF."
grep -Fq 'shim-signed' "$PKG" || fail "Falta shim firmado para Secure Boot."
grep -Fq 'GRUB_PRELOAD_MODULES="tpm"' "$ROOT/config/includes.chroot/etc/default/grub.d/99-nova-fortnite-eac.cfg" || fail "Falta medición TPM desde GRUB."

(( FAIL == 0 )) && pass "Wayland, DM, autologin, firmware y requisitos EAC Linux v2 integrados"
[[ "$FAIL" -eq 0 ]] || { echo "VALIDACIÓN NOVAOS CUTefish FALLIDA."; exit 1; }
echo "NOVAOS Cutefish: estructura, paquetes, llave, sintaxis y hooks OK."
echo "El CI no sustituye las pruebas físicas."
