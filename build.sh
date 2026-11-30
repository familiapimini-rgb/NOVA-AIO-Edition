#!/usr/bin/env bash
# NOVAOS CI: the ISO is publishable after successful build and static Live-image QA; graphical testing is performed manually on target hardware.
set -Eeuo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="$PROJECT_DIR/output"
WORK_DIR="${NOVA_BUILD_DIR:-/var/tmp/novaos-native-livebuild}"
MAX_ISO_BYTES="${NOVA_MAX_ISO_BYTES:-3500000000}"
LOG_FILE="$OUTPUT_DIR/build.log"
MARKER="$WORK_DIR/.novaos-native-workdir"

mkdir -p "$OUTPUT_DIR"
: > "$LOG_FILE"

if [[ "$EUID" -ne 0 ]]; then
  command -v sudo >/dev/null 2>&1 || { echo "ERROR: ejecuta como root o instala sudo." >&2; exit 10; }
  exec sudo -E bash "$0" "$@"
fi
command -v apt-get >/dev/null 2>&1 || { echo "ERROR: se requiere apt." >&2; exit 11; }
[[ "$(dpkg --print-architecture 2>/dev/null || true)" == amd64 ]] || {
  echo "ERROR: la ISO NOVAOS es amd64." >&2; exit 13;
}

AVAILABLE_KB="$(df -Pk "$PROJECT_DIR" | awk 'NR==2 {print $4}')"
[[ "$AVAILABLE_KB" =~ ^[0-9]+$ ]] && (( AVAILABLE_KB >= 10485760 )) || {
  echo "ERROR: se necesitan al menos 10 GiB libres." >&2; exit 14;
}
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a

log() { printf '\n[%s] %s\n' "$(date -Is)" "$*" | tee -a "$LOG_FILE"; }
on_exit() {
  local status=$?
  if (( status != 0 )); then
    printf '\n[%s] ERROR: build detenido con código %s.\n' "$(date -Is)" "$status" | tee -a "$LOG_FILE" >&2
    [[ ! -d "$WORK_DIR" ]] || echo "Diagnóstico conservado: $WORK_DIR" | tee -a "$LOG_FILE" >&2
  fi
}
trap on_exit EXIT

log "Instalando herramientas live-build."
apt-get update 2>&1 | tee -a "$LOG_FILE"
apt-get install -y --no-install-recommends \
  live-build debootstrap xorriso squashfs-tools \
  grub-pc-bin grub-efi-amd64-bin grub2-common isolinux syslinux-common \
  mtools dosfstools rsync ca-certificates curl gpg file 2>&1 | tee -a "$LOG_FILE"
for tool in lb xorriso mksquashfs unsquashfs grub-mkstandalone; do
  command -v "$tool" >/dev/null 2>&1 || { echo "ERROR: falta $tool." >&2; exit 15; }
done

if [[ -e "$WORK_DIR" ]]; then
  [[ -f "$MARKER" ]] || {
    echo "ERROR: $WORK_DIR existe pero no pertenece a NOVAOS; no se borrará." >&2
    exit 12
  }
  rm -rf -- "$WORK_DIR"
fi
mkdir -p "$WORK_DIR"
touch "$MARKER"
cp -a "$PROJECT_DIR/config" "$WORK_DIR/config"

BUILD_COMMIT="${NOVA_BUILD_COMMIT:-}"
if [[ -z "$BUILD_COMMIT" ]] && command -v git >/dev/null 2>&1; then
  BUILD_COMMIT="$(git -C "$PROJECT_DIR" rev-parse HEAD 2>/dev/null || true)"
fi
[[ "$BUILD_COMMIT" =~ ^[0-9a-f]{40}$ ]] || BUILD_COMMIT=unknown
install -d -m 0755 "$WORK_DIR/config/includes.chroot/etc"
printf '%s\n' "$BUILD_COMMIT" > "$WORK_DIR/config/includes.chroot/etc/novaos-build-commit"
find "$WORK_DIR/config/hooks" -type f -name '*.hook.chroot' -exec chmod 0755 {} + 2>/dev/null || true

cd "$WORK_DIR"
log "Configurando Debian 13 Trixie amd64, BIOS + UEFI, repositorio Cutefish firmado."
lb config \
  --mode debian \
  --distribution trixie \
  --architectures amd64 \
  --binary-image iso-hybrid \
  --bootloaders 'syslinux grub-efi' \
  --archive-areas 'main contrib non-free non-free-firmware' \
  --apt-recommends false \
  --apt-indices false \
  --apt-options '--yes' \
  --checksums sha256 \
  --cache false \
  --chroot-squashfs-compression-type xz \
  --firmware-binary true \
  --firmware-chroot true \
  --debian-installer none \
  --memtest none \
  --uefi-secure-boot auto \
  --image-name novaos \
  --iso-application 'NOVAOS — macOS-inspired Cutefish Desktop' \
  --iso-preparer 'NOVAOS Builder' \
  --iso-publisher 'NOVAOS Project' \
  --iso-volume NOVAOS \
  --bootappend-live 'boot=live components splash quiet locales=es_CO.UTF-8 keyboard-layouts=latam timezone=America/Bogota username=nova user-fullname=NOVAOS user-password=live hostname=novaos live-config.noautologin' \
  2>&1 | tee -a "$LOG_FILE"

log "Construyendo el bootstrap limpio de Debian 13."
lb bootstrap 2>&1 | tee -a "$LOG_FILE"

# The minimal bootstrap may not contain CA certificates. Install them from
# Debian mirrors before APT downloads the separately signed Cutefish repo.
log "Instalando certificados CA en el chroot antes de acceder a Cutefish HTTPS."
chroot "$WORK_DIR/chroot" apt-get update 2>&1 | tee -a "$LOG_FILE"
chroot "$WORK_DIR/chroot" apt-get install -y --no-install-recommends ca-certificates 2>&1 | tee -a "$LOG_FILE"

log "Instalando Debian base, Cutefish desktop, firmware y aplicaciones NOVA."
lb chroot 2>&1 | tee -a "$LOG_FILE"
log "Construyendo ISO híbrida."
lb binary 2>&1 | tee -a "$LOG_FILE"

mapfile -t ISO_FILES < <(find "$WORK_DIR" -maxdepth 1 -type f -name '*.iso' -size +0c -print)
[[ "${#ISO_FILES[@]}" -eq 1 ]] || {
  echo "ERROR: se esperaba exactamente una ISO y se encontraron ${#ISO_FILES[@]}." >&2; exit 20;
}
SOURCE_ISO="${ISO_FILES[0]}"
ISO_BYTES="$(stat -c '%s' "$SOURCE_ISO")"
log "ISO creada: $SOURCE_ISO ($ISO_BYTES bytes)."
file "$SOURCE_ISO" | grep -q 'ISO 9660' || { echo "ERROR: ISO 9660 inválida." >&2; exit 22; }
xorriso -indev "$SOURCE_ISO" -toc >/dev/null 2>>"$LOG_FILE" || {
  echo "ERROR: xorriso no puede leer la ISO." >&2; exit 23;
}
if (( ISO_BYTES > MAX_ISO_BYTES )); then
  echo "ERROR: ISO de $ISO_BYTES bytes supera el límite de $MAX_ISO_BYTES." | tee -a "$LOG_FILE" >&2
  exit 21
fi

FINAL_ISO="$OUTPUT_DIR/NOVA-AIO-Edition.iso"
install -m 0644 "$SOURCE_ISO" "$FINAL_ISO.tmp"
mv -f "$FINAL_ISO.tmp" "$FINAL_ISO"
(
  cd "$OUTPUT_DIR"
  sha256sum NOVA-AIO-Edition.iso > NOVA-AIO-Edition.iso.sha256
  sha256sum --check NOVA-AIO-Edition.iso.sha256
)
log "LISTO: $FINAL_ISO; apto para USB Kingston de 4 GB."
rm -rf -- "$WORK_DIR"
log "Directorio temporal de construcción retirado."
