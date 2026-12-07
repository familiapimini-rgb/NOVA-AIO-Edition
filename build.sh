#!/usr/bin/env bash
set -Eeuo pipefail
PROJECT_DIR="$(cd -- "$(dirname -- "$0")" && pwd)"
OUTPUT_DIR="$PROJECT_DIR/output"
WORK_DIR=/var/tmp/novaos-cutefish-livebuild
MAX_ISO_BYTES=3500000000
LOG_FILE="$OUTPUT_DIR/build.log"
mkdir -p "$OUTPUT_DIR"
: > "$LOG_FILE"
if [[ "$EUID" -ne 0 ]]; then
    command -v sudo >/dev/null 2>&1 || { echo 'ERROR: ejecuta como root o instala sudo.' >&2; exit 10; }
    exec sudo -E bash "$0" "$@"
fi
command -v apt-get >/dev/null || { echo 'ERROR: se requiere apt.' >&2; exit 11; }
ARCH="$(dpkg --print-architecture 2>/dev/null || true)"
[[ "$ARCH" == amd64 ]] || { echo "ERROR: NOVAOS ISO requiere amd64; se detectó $ARCH." >&2; exit 13; }
AVAILABLE_KB="$(df -Pk "$PROJECT_DIR" | awk 'NR==2 {print $4}')"
[[ "$AVAILABLE_KB" =~ ^[0-9]+$ ]] && (( AVAILABLE_KB >= 10485760 )) || {
    echo "ERROR: se necesitan al menos 10 GiB libres." >&2
    exit 14
}
export DEBIAN_FRONTEND=noninteractive NEEDRESTART_MODE=a
log() { printf '\n[%s] %s\n' "$(date -Is)" "$*" | tee -a "$LOG_FILE"; }
on_exit() {
    status=$?
    if (( status != 0 )); then
        printf '\n[%s] ERROR: compilación detenida con código %s.\n' "$(date -Is)" "$status" | tee -a "$LOG_FILE" >&2
        [[ ! -d "$WORK_DIR" ]] || echo "Directorio de diagnóstico conservado: $WORK_DIR" | tee -a "$LOG_FILE" >&2
    fi
}
trap on_exit EXIT
log 'Instalando herramientas de construcción ISO.'
apt-get update 2>&1 | tee -a "$LOG_FILE"
apt-get install -y --no-install-recommends live-build debootstrap xorriso squashfs-tools \
    grub-pc-bin grub-efi-amd64-bin grub2-common isolinux syslinux-common mtools dosfstools \
    rsync ca-certificates curl gpg file 2>&1 | tee -a "$LOG_FILE"
for tool in lb xorriso mksquashfs unsquashfs grub-mkstandalone; do
    command -v "$tool" >/dev/null 2>&1 || { echo "ERROR: falta $tool." >&2; exit 15; }
done
if [[ -e "$WORK_DIR" ]]; then
    [[ -f "$WORK_DIR/.novaos-cutefish-workdir" ]] || {
        echo "ERROR: $WORK_DIR existe y no pertenece a NOVAOS; no se borrará." >&2
        exit 12
    }
    rm -rf -- "$WORK_DIR"
fi
mkdir -p "$WORK_DIR"
touch "$WORK_DIR/.novaos-cutefish-workdir"
cp -a "$PROJECT_DIR/config" "$WORK_DIR/config"
BUILD_COMMIT="$(printenv NOVA_BUILD_COMMIT 2>/dev/null || true)"
if [[ -z "$BUILD_COMMIT" ]] && command -v git >/dev/null 2>&1; then
    BUILD_COMMIT="$(git -C "$PROJECT_DIR" rev-parse HEAD 2>/dev/null || true)"
fi
[[ -n "$BUILD_COMMIT" ]] || BUILD_COMMIT=unknown
printf '%s\n' "$BUILD_COMMIT" > "$WORK_DIR/config/includes.chroot/etc/novaos-build-commit"
find "$WORK_DIR/config/hooks" -type f -name '*.hook.chroot' -exec chmod 0755 {} + 2>/dev/null || true
chmod 0755 "$WORK_DIR/config/includes.chroot/usr/lib/live/config/0086-cutefish-dm"
cd "$WORK_DIR"
log 'Configurando Debian 13 Trixie amd64 con Cutefish Wayland, BIOS y UEFI.'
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
    --iso-application 'NOVAOS — Cutefish Desktop' \
    --iso-preparer 'NOVAOS Builder' \
    --iso-publisher 'NOVAOS Project — Debian derivative' \
    --iso-volume NOVAOS \
    --bootappend-live 'boot=live components splash quiet locales=es_CO.UTF-8 keyboard-layouts=latam timezone=America/Bogota username=nova hostname=novaos nouveau.atomic=1 intel_iommu=on iommu.passthrough=0 lockdown=integrity sysctl.kernel.kexec_load_disabled=1 lsm=landlock,lockdown,yama,integrity,apparmor,bpf apparmor=1 module.sig_enforce=1' \
    2>&1 | tee -a "$LOG_FILE"
log 'Construyendo el bootstrap limpio de Debian 13.'
lb bootstrap 2>&1 | tee -a "$LOG_FILE"

# El bootstrap mínimo de Debian no trae siempre el almacén de CA. Instalarlo
# desde el mirror HTTP oficial de Debian antes de habilitar el APT HTTPS de
# Cutefish; APT sigue verificando la firma GPG del repositorio externo.
log 'Instalando certificados CA dentro del chroot antes de consultar Cutefish.'
chroot "$WORK_DIR/chroot" apt-get update 2>&1 | tee -a "$LOG_FILE"
chroot "$WORK_DIR/chroot" apt-get install -y --no-install-recommends ca-certificates 2>&1 | tee -a "$LOG_FILE"

log 'Instalando el escritorio Cutefish nativo y configurando el sistema Live.'
lb chroot 2>&1 | tee -a "$LOG_FILE"
log 'Construyendo la imagen ISO híbrida.'
lb binary 2>&1 | tee -a "$LOG_FILE"
ISO_COUNT="$(find "$WORK_DIR" -maxdepth 1 -type f -name '*.iso' -size +0c | wc -l)"
[[ "$ISO_COUNT" -eq 1 ]] || { echo "ERROR: se esperaba una ISO." >&2; exit 20; }
SOURCE_ISO="$(find "$WORK_DIR" -maxdepth 1 -type f -name '*.iso' -size +0c | head -n1)"
ISO_BYTES="$(stat -c '%s' "$SOURCE_ISO")"
log "ISO creada: $SOURCE_ISO ($ISO_BYTES bytes)."
file "$SOURCE_ISO" | grep -q 'ISO 9660' || { echo "ERROR: ISO 9660 inválida." >&2; exit 22; }
xorriso -indev "$SOURCE_ISO" -toc >/dev/null 2>>"$LOG_FILE" || { echo "ERROR: ISO ilegible." >&2; exit 23; }
if (( ISO_BYTES > MAX_ISO_BYTES )); then
    echo "ERROR: la ISO ocupa $ISO_BYTES bytes y supera $MAX_ISO_BYTES." | tee -a "$LOG_FILE" >&2
    exit 21
fi
FINAL_ISO="$OUTPUT_DIR/NOVA-AIO-Edition.iso"
install -m 0644 "$SOURCE_ISO" "$FINAL_ISO.tmp"
mv -f "$FINAL_ISO.tmp" "$FINAL_ISO"
(cd "$OUTPUT_DIR" && sha256sum NOVA-AIO-Edition.iso > NOVA-AIO-Edition.iso.sha256 && sha256sum --check NOVA-AIO-Edition.iso.sha256)
log "LISTO: $FINAL_ISO; apto para USB Kingston de 4 GB."
rm -rf -- "$WORK_DIR"
log 'Directorio temporal retirado después de verificar la ISO.'
