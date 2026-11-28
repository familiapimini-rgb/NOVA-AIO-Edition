#!/usr/bin/env bash
# Verify the built ISO and prove that the Live root filesystem contains the
# same NOVA desktop assets that Calamares will unpack into an installation.
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "$0")/.." && pwd)"
ISO=""
if (( $# > 0 )); then ISO="$1"; fi
if [[ -z "$ISO" ]]; then ISO="$ROOT/output/NOVA-AIO-Edition.iso"; fi
if [[ -v NOVA_LIVE_REPORT ]]; then REPORT="$NOVA_LIVE_REPORT"; else REPORT="$ROOT/output/live-parity-report.txt"; fi
TMP_BASE=/tmp
if [[ -v TMPDIR && -n "$TMPDIR" ]]; then TMP_BASE="$TMPDIR"; fi
TMP="$(mktemp -d "$TMP_BASE/nova-live-test.XXXXXX")"
ROOTFS="$TMP/rootfs"
SQUASHFS_SUDO=0
mkdir -p "$(dirname "$REPORT")"
: > "$REPORT"
exec > >(tee -a "$REPORT") 2>&1
cleanup() {
  if [[ -d "$TMP" ]]; then
    if (( SQUASHFS_SUDO )); then
      sudo -n rm -rf -- "$TMP" || echo "WARN: no se pudo limpiar el directorio temporal con sudo: $TMP" >&2
    else
      rm -rf -- "$TMP"
    fi
  fi
}
trap cleanup EXIT

fail() { echo "FAIL: $*" >&2; exit 1; }
pass() { echo "PASS: $*"; }
need() { command -v "$1" >/dev/null 2>&1 || fail "Falta la herramienta: $1"; }

echo "NOVAOS LIVE ISO ACCEPTANCE"
echo "Fecha: $(date -Is)"
echo "ISO: $ISO"
[[ -s "$ISO" ]] || fail "No existe una ISO no vacía: $ISO"

for tool in file xorriso unsquashfs sha256sum python3; do need "$tool"; done
file "$ISO" > "$TMP/fileinfo.txt"
cat "$TMP/fileinfo.txt" | tee -a "$REPORT"
grep -q 'ISO 9660' "$TMP/fileinfo.txt" || fail "El archivo no es una ISO 9660."
pass "Imagen ISO 9660 reconocida"

CHECKSUM="$ISO.sha256"
if [[ -f "$CHECKSUM" ]]; then
  (cd "$(dirname "$ISO")" && sha256sum --check "$(basename "$CHECKSUM")")
  pass "SHA-256 coincide"
else
  echo "WARN: no se encontró checksum junto a la ISO; se calculará uno local."
  sha256sum "$ISO"
fi

TOC="$TMP/eltorito.txt"
xorriso -indev "$ISO" -report_el_torito plain >"$TOC" 2>&1 || {
  cat "$TOC"
  fail "No se pudo leer la tabla El Torito."
}
cat "$TOC"
grep -Eqi 'BIOS|0x00' "$TOC" || fail "No se detectó entrada de arranque BIOS."
grep -Eqi 'UEFI|0xef' "$TOC" || fail "No se detectó entrada de arranque UEFI."
pass "Entradas de arranque BIOS y UEFI detectadas"

SQUASHFS="$TMP/filesystem.squashfs"
xorriso -osirrox on -indev "$ISO" -extract /live/filesystem.squashfs "$SQUASHFS" >/dev/null 2>&1 \
  || fail "No se encontró /live/filesystem.squashfs dentro de la ISO."
[[ -s "$SQUASHFS" ]] || fail "El filesystem.squashfs está vacío."
unsquashfs -s "$SQUASHFS" | tee "$TMP/squashfs-info.txt"
pass "Sistema de archivos Live SquashFS legible"

mkdir -p "$ROOTFS"
# The Live root contains character/block devices under /dev. SquashFS must
# extract those entries as root; a normal runner user makes unsquashfs exit 2.
if (( EUID == 0 )); then
  unsquashfs -no-progress -d "$ROOTFS" "$SQUASHFS" >/dev/null
elif command -v sudo >/dev/null 2>&1 && sudo -n true >/dev/null 2>&1; then
  SQUASHFS_SUDO=1
  sudo -n unsquashfs -no-progress -d "$ROOTFS" "$SQUASHFS" >/dev/null
else
  fail "La extracción completa de SquashFS requiere root o sudo no interactivo para crear /dev/*."
fi
[[ -s "$ROOTFS/var/lib/dpkg/status" ]] || fail "La raíz Live no contiene la base dpkg."
pass "Raíz Debian extraída"

# The extracted Live root contains root-only LightDM state (0600 files and
# 0700 parent directories). Inspect it as root rather than weakening permissions.
PYTHON=(python3)
if (( EUID != 0 )); then
  command -v sudo >/dev/null 2>&1 || fail "La inspección de permisos del filesystem Live requiere sudo."
  sudo -n true >/dev/null 2>&1 || fail "Se requiere sudo no interactivo para inspeccionar el filesystem Live."
  PYTHON=(sudo -n python3)
fi
"${PYTHON[@]}" - "$ROOT" "$ROOTFS" "${NOVA_EXPECTED_COMMIT:-}" <<'PY'
from pathlib import Path
import hashlib
import sys

repo = Path(sys.argv[1])
rootfs = Path(sys.argv[2])
failures = []

def fail(message):
    failures.append(message)
    print("FAIL:", message)

def passed(message):
    print("PASS:", message)

package_list = repo / "config/package-lists/nova-aio.list.chroot"
expected = []
for line in package_list.read_text().splitlines():
    line = line.strip()
    if not line or line.startswith("#"):
        continue
    expected.append(line.split()[0])

installed = set()
status_path = rootfs / "var/lib/dpkg/status"
for paragraph in status_path.read_text(errors="replace").split("\n\n"):
    fields = {}
    for line in paragraph.splitlines():
        if line and not line[0].isspace() and ": " in line:
            key, value = line.split(": ", 1)
            fields[key] = value
    if fields.get("Status") == "install ok installed" and fields.get("Package"):
        installed.add(fields["Package"])

# Theme compilation and Plymouth artwork generation happen during live-build.
# These tools must not remain in the shipped Live/installed system.
build_only_packages = {"sassc", "libglib2.0-dev-bin", "libxml2-utils", "python3-pil"}
runtime_expected = set(expected) - build_only_packages
missing_packages = sorted(runtime_expected - installed)
if missing_packages:
    fail("Paquetes de ejecución declarados pero no instalados: " + ", ".join(missing_packages))
else:
    passed("Los " + str(len(runtime_expected)) + " paquetes de ejecución declarados están instalados")
leftover_build_tools = sorted(build_only_packages & installed)
if leftover_build_tools:
    fail("Quedaron herramientas exclusivas de compilación en la imagen: " + ", ".join(leftover_build_tools))
else:
    passed("Herramientas de compilación retiradas de la imagen Live")

required_packages = {
    "live-boot", "live-config", "xfce4", "xfwm4", "plank", "picom",
    "lightdm", "lightdm-gtk-greeter", "network-manager", "pipewire-pulse",
    "nemo", "firefox-esr", "calamares", "calamares-settings-debian",
    "squashfs-tools", "grub-pc-bin", "grub-efi-amd64-bin",
    "cracklib-runtime", "zram-tools", "librsvg2-common",
}
missing_required = sorted(required_packages - installed)
if missing_required:
    fail("Faltan componentes críticos Live/instalador: " + ", ".join(missing_required))
else:
    passed("Live, escritorio, conectividad y paquetes del instalador están instalados")

# These files are included directly by live-build. Calamares' unpackfs deploys
# this same SquashFS root, so matching hashes prove desktop parity at source.
parity_files = [
    "usr/lib/nova-aio/apply-desktop-profile",
    "usr/lib/nova-aio/apply-app-icons",
    "usr/lib/nova-aio/configure-statusbar",
    "usr/lib/nova-aio/nova-compositor",
    "usr/lib/nova-aio/nova-effects-center.py",
    "usr/lib/nova-aio/nova-launchpad.py",
    "usr/lib/nova-aio/nova-wallpaper-chooser.py",
    "usr/lib/nova-aio/nova-about.py",
    "usr/lib/nova-aio/nova-hardware-report",
    "usr/share/nova-aio/gtk.css",
    "usr/share/nova-aio/picom-glass.conf",
    "usr/share/nova-aio/picom.conf",
    "usr/share/nova-aio/picom-fallback.conf",
    "usr/share/plank/themes/NOVA-Glass/dock.theme",
    "usr/share/backgrounds/nova/nova-wallpaper.svg",
    "usr/share/applications/nova-finder.desktop",
    "usr/share/applications/nova-launchpad.desktop",
    "usr/share/applications/nova-effects.desktop",
    "usr/share/applications/nova-settings.desktop",
    "usr/share/applications/nova-about.desktop",
    "usr/share/applications/nova-update.desktop",
    "etc/lightdm/lightdm.conf.d/50-nova-live.conf",
    "etc/lightdm/lightdm.conf.d/60-nova-greeter.conf",
    "etc/lightdm/lightdm-gtk-greeter.conf",
    "var/lib/lightdm/.config/gtk-3.0/gtk.css",
    "usr/share/applications/nova-wallpaper-chooser.desktop",
    "usr/share/backgrounds/nova/nova-river.svg",
    "usr/share/backgrounds/nova/nova-coast.svg",
    "usr/share/backgrounds/nova/nova-waterfall.svg",
    "usr/share/backgrounds/nova/nova-lake.svg",
    "usr/share/backgrounds/nova/nova-dunes.svg",
    "etc/systemd/system/nova-disable-live-autologin.service",
    "etc/xdg/autostart/nova-desktop-first-run.desktop",
    "etc/skel/Desktop/Instalar-NOVA.desktop",
]
for rel in parity_files:
    source = repo / "config/includes.chroot" / rel
    built = rootfs / rel
    if not source.is_file():
        fail("Falta el archivo fuente de paridad: " + str(source))
        continue
    if not built.is_file():
        fail("Falta el archivo en el filesystem Live: /" + rel)
        continue
    source_hash = hashlib.sha256(source.read_bytes()).hexdigest()
    built_hash = hashlib.sha256(built.read_bytes()).hexdigest()
    if source_hash != built_hash:
        fail("El archivo Live difiere del fuente: /" + rel)
    else:
        passed("Paridad SHA-256: /" + rel)

# Check all NOVA SVG icons are present in the actual Live root.
source_icons = repo / "config/includes.chroot/usr/share/icons/hicolor/scalable/apps"
built_icons = rootfs / "usr/share/icons/hicolor/scalable/apps"
icons = sorted(source_icons.glob("nova-*.svg"))
for icon in icons:
    target = built_icons / icon.name
    if not target.is_file():
        fail("Falta icono en Live: " + icon.name)
    elif hashlib.sha256(icon.read_bytes()).digest() != hashlib.sha256(target.read_bytes()).digest():
        fail("Icono diferente en Live: " + icon.name)
if icons and all((built_icons / icon.name).is_file() for icon in icons):
    passed("Iconos NOVA encontrados: " + str(len(icons)))

# Calamares must unpack this exact Live SquashFS into the installed root.
settings = rootfs / "etc/calamares/settings.conf"
unpackfs = rootfs / "etc/calamares/modules/unpackfs.conf"
packages = rootfs / "etc/calamares/modules/packages.conf"
if not settings.is_file():
    fail("Falta /etc/calamares/settings.conf.")
elif not unpackfs.is_file():
    fail("Falta /etc/calamares/modules/unpackfs.conf.")
elif not packages.is_file():
    fail("Falta /etc/calamares/modules/packages.conf.")
else:
    settings_lines = [
        line.split("#", 1)[0].strip()
        for line in settings.read_text(errors="replace").splitlines()
    ]
    settings_enabled = any(line == "- unpackfs" for line in settings_lines)
    packages_enabled = any(line == "- packages" for line in settings_lines)
    unpack_text = unpackfs.read_text(errors="replace")
    source_ok = 'source: "/run/live/medium/live/filesystem.squashfs"' in unpack_text
    type_ok = 'sourcefs: "squashfs"' in unpack_text
    destination_ok = 'destination: ""' in unpack_text
    packages_text = packages.read_text(errors="replace")
    cleanup_ok = all(token in packages_text for token in ("live-boot", "live-config", "calamares-settings-debian"))
    if not settings_enabled or not packages_enabled:
        fail("Calamares no programa los módulos unpackfs y packages.")
    elif not source_ok or not type_ok or not destination_ok:
        fail("Calamares unpackfs no instala el filesystem.squashfs Live completo en la raíz destino.")
    elif not cleanup_ok:
        fail("Calamares no contiene la limpieza de paquetes específicos de la sesión Live.")
    else:
        passed("Calamares despliega la misma raíz Live con unpackfs y retira componentes exclusivos de Live")

helper = rootfs / "usr/share/calamares/helpers/calamares-bootloader-config"
if not helper.is_file() or not helper.stat().st_mode & 0o111:
    fail("Falta el helper ejecutable calamares-bootloader-config.")
else:
    passed("Helper de GRUB de Calamares presente y ejecutable")

# Live autologin is allowed only on the medium. Installed systems carry a
# oneshot service that removes the Live-only setting before LightDM starts.
live_autologin = rootfs / "etc/lightdm/lightdm.conf.d/50-nova-live.conf"
policy = rootfs / "etc/systemd/system/nova-disable-live-autologin.service"
policy_enabled = rootfs / "etc/systemd/system/multi-user.target.wants/nova-disable-live-autologin.service"
disable_script = rootfs / "usr/lib/nova-aio/disable-live-autologin"
if not live_autologin.is_file():
    fail("Falta autologin exclusivo de la sesión Live.")
elif not policy.is_file() or not disable_script.is_file():
    fail("Falta la política que elimina autologin después de instalar.")
elif not policy_enabled.exists():
    fail("La política para retirar autologin no está habilitada.")
else:
    unit = policy.read_text(errors="replace")
    disable = disable_script.read_text(errors="replace")
    if "Before=lightdm.service" not in unit or "findmnt" not in disable or 'rm -f "$LIVE_CONF"' not in disable:
        fail("La política de retirada del autologin no se ejecutará antes de LightDM o no borra la configuración Live.")
    else:
        passed("Autologin Live separado; instalación normal lo elimina antes de LightDM")

# The ISO must carry the exact source SHA whose workflow run is checking it.
expected_commit = (sys.argv[3] if len(sys.argv) > 3 else "").strip()
commit_file = rootfs / "etc/novaos-build-commit"
if not commit_file.is_file():
    fail("La ISO no registra /etc/novaos-build-commit.")
else:
    actual_commit = commit_file.read_text(errors="replace").strip()
    if expected_commit and actual_commit != expected_commit:
        fail("La ISO fue creada desde otro commit: " + actual_commit)
    elif not actual_commit:
        fail("El identificador de commit incluido en la ISO está vacío.")
    else:
        passed("La ISO registra el commit fuente: " + actual_commit)

if failures:
    print("\nLIVE PARITY FAILED: " + str(len(failures)) + " problema(s).")
    raise SystemExit(1)

print("\nLIVE PARITY PASSED: el escritorio de la ISO coincide con los archivos NOVA fuente.")
print("Calamares está configurado para desplegar la raíz Live; las diferencias de sesión se limitan a configuración específica Live.")
PY

echo "Informe de aceptación guardado: $REPORT"
echo "NOVAOS LIVE ISO ACCEPTANCE PASSED"
