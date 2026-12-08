#!/usr/bin/env bash
set -Eeuo pipefail

PROJECT_DIR="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
OUTPUT_DIR="$PROJECT_DIR/output"
WORK_DIR="${NOVA_BUILD_DIR:-/var/tmp/nova-aio-livebuild}"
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

export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a

log() { printf '\n[%s] %s\n' "$(date -Is)" "$*" | tee -a "$LOG_FILE"; }

log 'Instalando herramientas del constructor desde los repositorios del sistema.'
apt-get update 2>&1 | tee -a "$LOG_FILE"
apt-get install -y --no-install-recommends \
    live-build debootstrap xorriso squashfs-tools zstd \
    grub-pc-bin grub-efi-amd64-bin grub2-common \
    isolinux syslinux-common mtools dosfstools rsync \
    ca-certificates curl gpg file 2>&1 | tee -a "$LOG_FILE"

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
    --uefi-secure-boot enable \
    --image-name nova-aio \
    --iso-application 'NOVA AIO Edition' \
    --iso-preparer 'NOVA AIO Builder' \
    --iso-publisher 'NOVA Project - unofficial Debian derivative' \
    --iso-volume NOVA_AIO \
    --bootappend-live 'boot=live components splash quiet locales=es_CO.UTF-8 keyboard-layouts=latam timezone=America/Bogota username=nova hostname=nova-aio intel_iommu=on amd_iommu=on iommu.passthrough=0 lockdown=integrity sysctl.kernel.kexec_load_disabled=1 lsm=capability,landlock,lockdown,yama,integrity,apparmor,bpf apparmor=1 module.sig_enforce=1' \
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

if (( ISO_BYTES > MAX_ISO_BYTES )); then
    echo "ERROR: la ISO ocupa $ISO_BYTES bytes y supera el límite de $MAX_ISO_BYTES." | tee -a "$LOG_FILE" >&2
    echo 'No se exportó una ISO que no cabe en el Kingston. Reduce paquetes y vuelve a compilar.' | tee -a "$LOG_FILE" >&2
    exit 21
fi

FINAL_ISO="$OUTPUT_DIR/NOVA-AIO-Edition.iso"
install -m 0644 "$SOURCE_ISO" "$FINAL_ISO"
(
    cd "$OUTPUT_DIR"
    sha256sum 'NOVA-AIO-Edition.iso' > 'NOVA-AIO-Edition.iso.sha256'
)

# Independently verify both the source SquashFS and the copy embedded in the final ISO.
log 'Validando integridad de SquashFS y contenido del medio Live.'
SQUASHFS_SOURCE="$WORK_DIR/binary/live/filesystem.squashfs"
if [[ ! -s "$SQUASHFS_SOURCE" ]]; then
    echo "ERROR: live-build no dejó binary/live/filesystem.squashfs." | tee -a "$LOG_FILE" >&2
    exit 22
fi
VERIFY_DIR="$WORK_DIR/nova-iso-verification"
mkdir -p "$VERIFY_DIR"
ISO_SQUASHFS="$VERIFY_DIR/filesystem.squashfs"
xorriso -osirrox on -indev "$SOURCE_ISO" \
    -extract /live/filesystem.squashfs "$ISO_SQUASHFS" 2>&1 | tee -a "$LOG_FILE"
if [[ ! -s "$ISO_SQUASHFS" ]] || ! cmp -s "$SQUASHFS_SOURCE" "$ISO_SQUASHFS"; then
    echo "ERROR: el SquashFS dentro de la ISO no coincide con el original." | tee -a "$LOG_FILE" >&2
    exit 23
fi

# Debian squashfs-tools 4.6.1 has no "unsquashfs -t" switch.
# A full extraction forces every compressed data block to be read and decompressed.
SOURCE_VERIFY_DIR="$VERIFY_DIR/source-root"
ISO_VERIFY_DIR="$VERIFY_DIR/iso-root"
mkdir -p "$SOURCE_VERIFY_DIR" "$ISO_VERIFY_DIR"
unsquashfs -no-progress -d "$SOURCE_VERIFY_DIR" "$SQUASHFS_SOURCE" 2>&1 | tee -a "$LOG_FILE"
unsquashfs -no-progress -d "$ISO_VERIFY_DIR" "$ISO_SQUASHFS" 2>&1 | tee -a "$LOG_FILE"
if ! diff -qr "$SOURCE_VERIFY_DIR" "$ISO_VERIFY_DIR" >> "$LOG_FILE" 2>&1; then
    echo "ERROR: el contenido extraído del SquashFS de la ISO difiere del original." | tee -a "$LOG_FILE" >&2
    exit 25
fi
rm -rf -- "$SOURCE_VERIFY_DIR" "$ISO_VERIFY_DIR"

# Confirm the live installer, network stack, EAC checker and MT7902 firmware survived packaging.
for required_path in \
    etc/calamares/settings.conf \
    etc/calamares/modules/bootloader.conf \
    etc/default/grub.d/99-nova-gaming.cfg \
    usr/bin/calamares \
    usr/bin/nova-eac-check \
    usr/bin/nmcli \
    usr/bin/nm-applet \
    usr/lib/firmware/mediatek/WIFI_MT7902_patch_mcu_1_1_hdr.bin \
    usr/lib/firmware/mediatek/WIFI_RAM_CODE_MT7902_1.bin; do
    if ! unsquashfs -cat "$ISO_SQUASHFS" "$required_path" >/dev/null 2>&1; then
        echo "ERROR: falta en SquashFS el archivo requerido: $required_path" | tee -a "$LOG_FILE" >&2
        exit 24
    fi
done

(
    cd "$OUTPUT_DIR"
    sha256sum --check 'NOVA-AIO-Edition.iso.sha256'
) 2>&1 | tee -a "$LOG_FILE"

log "LISTO: $FINAL_ISO"
log "Tamaño apto para el límite configurado: $ISO_BYTES / $MAX_ISO_BYTES bytes."
log 'SHA-256 creado en output/NOVA-AIO-Edition.iso.sha256.'

# Elimina los temporales solo después de una compilación y exportación exitosas.
rm -rf -- "$WORK_DIR"
log 'Árbol temporal de compilación eliminado para recuperar espacio.'
exit 0
