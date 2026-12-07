#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
ISO="$ROOT/output/NOVA-AIO-Edition.iso"
[[ "$#" -eq 0 ]] || ISO="$1"
REPORT="$ROOT/output/live-parity-report.txt"
NOVA_LIVE_REPORT="$(printenv NOVA_LIVE_REPORT 2>/dev/null || true)"
[[ -z "$NOVA_LIVE_REPORT" ]] || REPORT="$NOVA_LIVE_REPORT"
TMP="$(mktemp -d /tmp/novaos-cutefish-live-test.XXXXXX)"
ROOTFS="$TMP/rootfs"
SQUASHFS_SUDO=0
mkdir -p "$(dirname "$REPORT")"
: > "$REPORT"
exec > >(tee -a "$REPORT") 2>&1
cleanup() {
  if [[ -d "$TMP" ]]; then
    if (( SQUASHFS_SUDO )); then sudo -n rm -rf -- "$TMP" || true; else rm -rf -- "$TMP"; fi
  fi
}
trap cleanup EXIT
fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "PASS: $*"; }
need() { command -v "$1" >/dev/null 2>&1 || fail "Falta la herramienta: $1"; }

echo "NOVAOS CUTefish LIVE ISO ACCEPTANCE"
echo "Fecha: $(date -Is)"
echo "ISO: $ISO"
[[ -s "$ISO" ]] || fail "No existe una ISO no vacía."
for tool in file xorriso unsquashfs sha256sum python3; do need "$tool"; done
file "$ISO" | tee "$TMP/fileinfo.txt"
grep -q 'ISO 9660' "$TMP/fileinfo.txt" || fail "No es ISO 9660."
CHECKSUM="$ISO.sha256"
if [[ -f "$CHECKSUM" ]]; then
  (cd "$(dirname "$ISO")" && sha256sum --check "$(basename "$CHECKSUM")")
else
  echo "WARN: falta checksum lateral; se calcula uno local."
  sha256sum "$ISO"
fi
pass "Imagen ISO reconocida y checksum revisado"

TOC="$TMP/eltorito.txt"
xorriso -indev "$ISO" -report_el_torito plain >"$TOC" 2>&1 || { cat "$TOC"; fail "No se pudo leer El Torito."; }
cat "$TOC"
grep -Eqi 'BIOS|0x00' "$TOC" || fail "No hay entrada BIOS."
grep -Eqi 'UEFI|0xef' "$TOC" || fail "No hay entrada UEFI."
pass "Arranque híbrido BIOS + UEFI detectado"

SQUASHFS="$TMP/filesystem.squashfs"
xorriso -osirrox on -indev "$ISO" -extract /live/filesystem.squashfs "$SQUASHFS" >/dev/null 2>&1 || fail "Falta /live/filesystem.squashfs."
[[ -s "$SQUASHFS" ]] || fail "SquashFS vacío."
unsquashfs -s "$SQUASHFS" | tee "$TMP/squashfs-info.txt"
pass "SquashFS legible"

mkdir -p "$ROOTFS"
if (( EUID == 0 )); then
  unsquashfs -no-progress -d "$ROOTFS" "$SQUASHFS" >/dev/null
elif command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
  SQUASHFS_SUDO=1
  sudo -n unsquashfs -no-progress -d "$ROOTFS" "$SQUASHFS" >/dev/null
else
  fail "Extraer la raíz Live requiere root o sudo no interactivo."
fi
[[ -s "$ROOTFS/var/lib/dpkg/status" ]] || fail "No hay base dpkg en la raíz Live."
pass "Raíz Live extraída"

PYTHON=(python3)
if (( EUID != 0 )); then
  command -v sudo >/dev/null 2>&1 || fail "La inspección requiere sudo."
  sudo -n true >/dev/null 2>&1 || fail "Se requiere sudo no interactivo."
  PYTHON=(sudo -n python3)
fi
EXPECTED_COMMIT="$(printenv NOVA_EXPECTED_COMMIT 2>/dev/null || true)"
"${PYTHON[@]}" - "$ROOT" "$ROOTFS" "$EXPECTED_COMMIT" <<'PY'
from pathlib import Path
import os
import sys

repo = Path(sys.argv[1])
rootfs = Path(sys.argv[2])
expected_commit = (sys.argv[3] if len(sys.argv) > 3 else "").strip()
failures = []

def fail(message):
    failures.append(message)
    print("FAIL:", message)

def passed(message):
    print("PASS:", message)

package_list = repo / "config/package-lists/nova-aio.list.chroot"
expected = {
    line.strip().split()[0]
    for line in package_list.read_text().splitlines()
    if line.strip() and not line.lstrip().startswith("#")
}
installed = set()
for paragraph in (rootfs / "var/lib/dpkg/status").read_text(errors="replace").split("\n\n"):
    fields = {}
    for line in paragraph.splitlines():
        if line and not line[0].isspace() and ": " in line:
            key, value = line.split(": ", 1)
            fields[key] = value
    if fields.get("Status") == "install ok installed" and fields.get("Package"):
        installed.add(fields["Package"])

missing = sorted(expected - installed)
if missing:
    fail("Paquetes declarados ausentes: " + ", ".join(missing))
else:
    passed("Todos los paquetes declarados están instalados")

required = {
    "live-boot", "live-config", "cutefish-desktop", "cutefish-compositor",
    "cutefish-dm", "cutefish-filemanager", "cutefish-settings",
    "cutefish-terminal", "cutefish-installer", "xwayland",
    "network-manager", "pipewire-pulse", "wireplumber", "apparmor", "shim-signed",
    "grub-efi-amd64-signed", "mokutil", "tpm2-tools", "firmware-mediatek",
    "firmware-sof-signed", "alsa-ucm-conf", "alsa-topology-conf",
    "mesa-vulkan-drivers", "firmware-amd-graphics",
    "grub-pc-bin", "grub-efi-amd64-bin", "squashfs-tools",
}
missing_required = sorted(required - installed)
if missing_required:
    fail("Faltan componentes críticos Cutefish/Live/hardware: " + ", ".join(missing_required))
else:
    passed("Cutefish Wayland, login, instalador, red, audio, Mesa y GRUB presentes")

forbidden = {
    "xfce4", "xfce4-panel", "xfwm4", "plank", "picom",
    "lightdm", "lightdm-gtk-greeter", "calamares", "nemo",
}
legacy = sorted(forbidden & installed)
if legacy:
    fail("La ISO contiene el escritorio o instalador anterior: " + ", ".join(legacy))
else:
    passed("Sin XFCE, Plank, Picom, LightDM, Calamares ni Nemo")

parity_files = [
    "usr/lib/live/config/0086-cutefish-dm",
    "usr/lib/nova-aio/nova-hardware-report",
    "usr/lib/nova-aio/novaos-update-manager.py",
    "usr/lib/nova-aio/nova-about.py",
    "usr/share/applications/nova-finder.desktop",
    "usr/share/applications/nova-settings.desktop",
    "usr/share/applications/nova-update.desktop",
    "usr/share/applications/nova-hardware-report.desktop",
    "usr/share/applications/nova-fortnite-launcher.desktop",
    "usr/share/applications/nova-eac-check.desktop",
    "usr/local/sbin/nova-eac-check",
    "etc/default/grub.d/99-nova-fortnite-eac.cfg",
    "etc/sysctl.d/99-nova-fortnite-eac.conf",
    "usr/share/backgrounds/nova/nova-river.svg",
    "usr/share/backgrounds/nova/nova-coast.svg",
    "usr/share/backgrounds/nova/nova-waterfall.svg",
    "usr/share/backgrounds/nova/nova-lake.svg",
    "usr/share/backgrounds/nova/nova-dunes.svg",
    "usr/share/plymouth/themes/novaos/novaos.plymouth",
    "etc/skel/Desktop/Instalar-NOVA.desktop",
    "etc/novaos-release",
]
for rel in parity_files:
    source = repo / "config/includes.chroot" / rel
    built = rootfs / rel
    if not source.is_file():
        fail("Falta fuente de paridad: " + rel)
    elif not built.is_file():
        fail("Falta archivo en Live: /" + rel)
    elif source.read_bytes() != built.read_bytes():
        fail("El archivo Live difiere del repositorio: /" + rel)
    else:
        passed("Paridad exacta: /" + rel)

service = rootfs / "usr/lib/systemd/system/cutefish-dm.service"
if not service.exists():
    service = rootfs / "lib/systemd/system/cutefish-dm.service"
if not service.is_file():
    fail("No está instalado cutefish-dm.service.")
else:
    passed("Servicio nativo cutefish-dm instalado")

display_alias = rootfs / "etc/systemd/system/display-manager.service"
if not display_alias.is_symlink():
    fail("No se habilitó display-manager.service para Cutefish.")
elif "cutefish-dm" not in os.readlink(display_alias):
    fail("display-manager.service no apunta a Cutefish.")
else:
    passed("Cutefish es el display manager predeterminado")

live_hook = rootfs / "usr/lib/live/config/0086-cutefish-dm"
if not live_hook.is_file() or not live_hook.stat().st_mode & 0o111:
    fail("El hook de autologin Live no es ejecutable.")
elif "LIVE_CONFIG_NOAUTOLOGIN" not in live_hook.read_text(errors="replace") or "/etc/cutefish-dm.conf" not in live_hook.read_text(errors="replace"):
    fail("La lógica de autologin Live no coincide.")
else:
    passed("Autologin Cutefish limitado al overlay temporal de Live")

installer = rootfs / "usr/bin/cutefish-installer"
if not installer.is_file() or not installer.stat().st_mode & 0o111:
    fail("No está instalado Cutefish Installer.")
else:
    passed("Cutefish Installer disponible")

for obsolete in ("etc/lightdm", "etc/calamares"):
    if (rootfs / obsolete).exists():
        fail("Persisten archivos del instalador anterior: /" + obsolete)
    else:
        passed("Sin configuración obsoleta: /" + obsolete)

nova_release = rootfs / "usr/share/nova-aio/release"
if not nova_release.is_file() or "Cutefish native Wayland shell" not in nova_release.read_text(errors="replace"):
    fail("La identidad incluida en el Live no declara Cutefish nativo.")
else:
    passed("Identidad NOVAOS declara Cutefish nativo")

commit_file = rootfs / "etc/novaos-build-commit"
if not commit_file.is_file():
    fail("Falta /etc/novaos-build-commit.")
else:
    actual = commit_file.read_text(errors="replace").strip()
    if not actual or (expected_commit and actual != expected_commit):
        fail("El commit de origen de la ISO no coincide: " + actual)
    else:
        passed("ISO ligada al commit exacto: " + actual)

eac_grub = rootfs / "etc/default/grub.d/99-nova-fortnite-eac.cfg"
eac_sysctl = rootfs / "etc/sysctl.d/99-nova-fortnite-eac.conf"
if eac_grub.is_file() and eac_sysctl.is_file():
    grub_text = eac_grub.read_text(errors="replace")
    for flag in ("intel_iommu=on", "iommu.passthrough=0", "lockdown=integrity",
                 "sysctl.kernel.kexec_load_disabled=1", "module.sig_enforce=1",
                 "lsm=landlock,lockdown,yama,integrity,apparmor,bpf"):
        if flag not in grub_text:
            fail("Falta ajuste EAC de GRUB: " + flag)
    if 'GRUB_PRELOAD_MODULES="tpm"' not in grub_text:
        fail("Falta módulo TPM en GRUB para measured boot.")
    if "kernel.kexec_load_disabled = 1" not in eac_sysctl.read_text(errors="replace"):
        fail("kexec no está bloqueado en sysctl persistente.")
    else:
        passed("EAC Linux v2: IOMMU, lockdown, kexec, BPF LSM, firmas y TPM configurados")
else:
    fail("Faltan los archivos de configuración EAC Linux v2.")

kernel_configs = sorted((rootfs / "boot").glob("config-*"))
if not kernel_configs:
    fail("No se encontró la configuración del kernel instalado.")
else:
    config_text = "\\n".join(p.read_text(errors="replace") for p in kernel_configs)
    required_kernel_options = ("CONFIG_BPF_LSM=y", "CONFIG_SECURITY_LOCKDOWN_LSM=y",
                                "CONFIG_SECURITY_APPARMOR=y", "CONFIG_TCG_TPM=y",
                                "CONFIG_INTEL_IOMMU=y")
    missing_kernel_options = [option for option in required_kernel_options if option not in config_text]
    if missing_kernel_options:
        fail("Opciones del kernel ausentes para EAC: " + ", ".join(missing_kernel_options))
    else:
        passed("Kernel Debian incluye BPF LSM, lockdown, AppArmor, TPM e Intel IOMMU")

eac_checker = rootfs / "usr/local/sbin/nova-eac-check"
if eac_checker.is_file() and eac_checker.stat().st_mode & 0o111:
    passed("NOVA Fortnite EAC readiness checker está instalado")
else:
    fail("Falta el comprobador ejecutable de Fortnite EAC.")

if failures:
    print(f"\nCUTefish LIVE PARITY FAILED: {len(failures)} problema(s).")
    raise SystemExit(1)
print("\nCUTefish LIVE PARITY PASSED: NOVAOS contiene el escritorio nativo Cutefish.")
print("El CI no sustituye el arranque físico, periféricos ni pruebas de rendimiento.")
PY
echo "Informe de aceptación: $REPORT"
echo "NOVAOS CUTefish LIVE ACCEPTANCE PASSED"
