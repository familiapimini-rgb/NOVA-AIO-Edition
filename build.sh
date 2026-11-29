#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="$PROJECT_DIR/output"
WORK_DIR="${NOVA_BUILD_DIR:-/var/tmp/novaos-native-livebuild}"
MAX_ISO_BYTES="${NOVA_MAX_ISO_BYTES:-3500000000}"
LOG_FILE="$OUTPUT_DIR/build.log"

mkdir -p "$OUTPUT_DIR"
: > "$LOG_FILE"

if [[ "${EUID}" -ne 0 ]]; then
    if ! command -v sudo >/dev/null 2>&1; then
        echo 'ERROR: ejecuta como root o instala sudo.' >&2
        exit 10
    fi
    exec sudo -E bash "$0" "$@"
fi

command -v apt-get >/dev/null || { echo 'ERROR: este script requiere Debian/Ubuntu con apt.' >&2; exit 11; }

ARCH="$(dpkg --print-architecture 2>/dev/null || true)"
if [[ "$ARCH" != "amd64" ]]; then
    echo "ERROR: esta compilación está preparada para amd64; arquitectura detectada: ${ARCH:-desconocida}." | tee -a "$LOG_FILE" >&2
    exit 13
fi

AVAILABLE_KB="$(df -Pk "$PROJECT_DIR" | awk 'NR==2 {print $4}')"
if [[ ! "$AVAILABLE_KB" =~ ^[0-9]+$ ]] || (( AVAILABLE_KB < 10485760 )); then
    echo "ERROR: se necesitan al menos 10 GiB libres para compilar NOVAOS." | tee -a "$LOG_FILE" >&2
    exit 14
fi

export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a

log() { printf '\n[%s] %s\n' "$(date -Is)" "$*" | tee -a "$LOG_FILE"; }

on_exit() {
    local status=$?
    if (( status != 0 )); then
        printf "\n[%s] ERROR: build detenido con código %s.\n" "$(date -Is)" "$status" | tee -a "$LOG_FILE" >&2
        if [[ -d "$WORK_DIR" && -f "$WORK_DIR/.novaos-native-workdir" ]]; then
            echo "El directorio temporal se conserva para diagnóstico: $WORK_DIR" | tee -a "$LOG_FILE" >&2
        fi
    fi
}
trap on_exit EXIT

log 'Instalando herramientas del constructor desde los repositorios del sistema.'
apt-get update 2>&1 | tee -a "$LOG_FILE"
apt-get install -y --no-install-recommends \
    live-build debootstrap xorriso squashfs-tools \
    grub-pc-bin grub-efi-amd64-bin grub2-common \
    isolinux syslinux-common mtools dosfstools rsync \
    ca-certificates curl gpg file 2>&1 | tee -a "$LOG_FILE"

for tool in lb xorriso mksquashfs unsquashfs grub-mkstandalone; do
    if ! command -v "$tool" >/dev/null 2>&1; then
        echo "ERROR: falta la herramienta requerida para generar la ISO híbrida: $tool." | tee -a "$LOG_FILE" >&2
        exit 15
    fi
done

if [[ -e "$WORK_DIR" ]]; then
    if [[ ! -f "$WORK_DIR/.nova-aio-workdir" ]]; then
        echo "ERROR: $WORK_DIR existe pero no tiene la marca de NOVA; no lo borraré." >&2
        exit 12
    fi
    rm -rf -- "$WORK_DIR"
fi
mkdir -p "$WORK_DIR"
touch "$WORK_DIR/.nova-aio-workdir"
cp -a "$PROJECT_DIR/config" "$WORK_DIR/config"
BUILD_COMMIT="${NOVA_BUILD_COMMIT:-}"
if [[ -z "$BUILD_COMMIT" ]] && command -v git >/dev/null 2>&1; then
    BUILD_COMMIT="$(git -C "$PROJECT_DIR" rev-parse HEAD 2>/dev/null || true)"
fi
[[ "$BUILD_COMMIT" =~ ^[0-9a-f]{40}$ ]] || BUILD_COMMIT="unknown"
printf '%s\n' "$BUILD_COMMIT" > "$WORK_DIR/config/includes.chroot/etc/novaos-build-commit"
find "$WORK_DIR/config/hooks" -type f -name '*.hook.chroot' -exec chmod 0755 {} + 2>/dev/null || true

cd "$WORK_DIR"
log 'Configurando Debian 13 Trixie amd64, Live híbrido BIOS + UEFI.'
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
    --iso-application 'NOVAOS — Native Desktop' \
    --iso-preparer 'NOVAOS Builder' \
    --iso-publisher 'NOVAOS Project' \
    --iso-volume NOVAOS \
    --bootappend-live 'boot=live components splash quiet locales=es_CO.UTF-8 keyboard-layouts=latam timezone=America/Bogota username=nova hostname=novaos live-config.username=nova' \
    2>&1 | tee -a "$LOG_FILE"

log 'Construyendo la ISO. Se necesita Internet y espacio temporal suficiente.'
lb build 2>&1 | tee -a "$LOG_FILE"

mapfile -t ISO_FILES < <(find "$WORK_DIR" -maxdepth 1 -type f -name '*.iso' -size +0c -print)
if [[ "${#ISO_FILES[@]}" -ne 1 ]]; then
    printf 'ERROR: esperaba una ISO y encontré %s. Revisa %s\n' "${#ISO_FILES[@]}" "$LOG_FILE" >&2
    exit 20
fi

SOURCE_ISO="${ISO_FILES[0]}"
ISO_BYTES="$(stat -c '%s' "$SOURCE_ISO")"
ISO_GB="$(awk -v n="$ISO_BYTES" 'BEGIN { printf "%.2f", n/1000000000 }')"
log "ISO creada: $SOURCE_ISO ($ISO_BYTES bytes; ${ISO_GB} GB decimales)."

# Asegura que la imagen sea legible por las herramientas ISO, no solo un archivo con extension .iso.
if ! file "$SOURCE_ISO" | grep -q "ISO 9660"; then
    echo "ERROR: el resultado no se reconoce como una imagen ISO 9660 válida." | tee -a "$LOG_FILE" >&2
    exit 22
fi
if ! xorriso -indev "$SOURCE_ISO" -toc >/dev/null 2>>"$LOG_FILE"; then
    echo "ERROR: xorriso no puede leer la tabla de contenido de la ISO generada." | tee -a "$LOG_FILE" >&2
    exit 23
fi

if (( ISO_BYTES > MAX_ISO_BYTES )); then
    echo "ERROR: la ISO ocupa $ISO_BYTES bytes y supera el límite de $MAX_ISO_BYTES." | tee -a "$LOG_FILE" >&2
    echo 'No se exportó una ISO que no cabe en el Kingston. Reduce paquetes y vuelve a compilar.' | tee -a "$LOG_FILE" >&2
    exit 21
fi

FINAL_ISO="$OUTPUT_DIR/NOVA-AIO-Edition.iso"
install -m 0644 "$SOURCE_ISO" "${FINAL_ISO}.tmp"
mv -f -- "${FINAL_ISO}.tmp" "$FINAL_ISO"
(
    cd "$OUTPUT_DIR"
    sha256sum 'NOVA-AIO-Edition.iso' > 'NOVA-AIO-Edition.iso.sha256'
    sha256sum --check 'NOVA-AIO-Edition.iso.sha256'
)

log "LISTO: $FINAL_ISO"
log "Tamaño apto para el límite configurado: $ISO_BYTES / $MAX_ISO_BYTES bytes."
log 'SHA-256 creado en output/NOVA-AIO-Edition.iso.sha256.'

# Elimina los temporales solo después de una compilación y exportación exitosas.
rm -rf -- "$WORK_DIR"
log 'Árbol temporal de compilación eliminado para recuperar espacio.'
exit 0
