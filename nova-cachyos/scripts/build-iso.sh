#!/usr/bin/env bash
set -Eeuo pipefail
ROOT=/workspace
PROFILE="$ROOT/nova-cachyos"
OUT="$ROOT/output"
UPSTREAM=/tmp/cachyos-live-iso
WORK=/tmp/novaos-archiso-work
REPO=/tmp/novaos-build-repo
CACHY_COMMIT=03b8f5ea37907f2cd9b1752d83e1d26b5358684f
mkdir -p "$OUT"
rm -rf "$UPSTREAM" "$WORK" "$REPO" /tmp/novaos-iso-check
export LC_ALL=C.UTF-8
export LANG=C.UTF-8

pacman -Syu --noconfirm
pacman -S --noconfirm --needed archiso git curl ca-certificates xorriso squashfs-tools zstd rsync dosfstools mtools python python-pillow base-devel grub syslinux

"$PROFILE/scripts/validate-project.sh"
python "$PROFILE/scripts/generate-assets.py"

git clone --filter=blob:none https://github.com/CachyOS/CachyOS-Live-ISO.git "$UPSTREAM"
git -C "$UPSTREAM" fetch --depth 1 origin "$CACHY_COMMIT"
git -C "$UPSTREAM" checkout --detach FETCH_HEAD
[[ "$(git -C "$UPSTREAM" rev-parse HEAD)" == "$CACHY_COMMIT" ]] || { echo "CachyOS source pin mismatch" >&2; exit 11; }

# Build the NOVA payload as a native Arch package, not as files layered on top of a CachyOS install.
PKGDIR="$PROFILE/pkg/novaos-core"
tar --zstd -cf "$PKGDIR/novaos-rootfs.tar.zst" -C "$PROFILE/rootfs" .
useradd --create-home --shell /bin/bash nova-builder 2>/dev/null || true
chown -R nova-builder:nova-builder "$PKGDIR"
runuser -u nova-builder -- env NOVA_PKGREL="${NOVA_PKGREL:-1}" bash -lc "cd '$PKGDIR' && makepkg --nodeps --noconfirm --cleanbuild"
PKG="$(find "$PKGDIR" -maxdepth 1 -type f -name 'novaos-core-*.pkg.tar.zst' -print -quit)"
[[ -s "$PKG" ]] || { echo "novaos-core Arch package was not created" >&2; exit 21; }
install -m 0644 "$PKG" "$OUT/"
PKG_OUT="$OUT/$(basename "$PKG")"
sha256sum "$PKG_OUT" > "$PKG_OUT.sha256"

mkdir -p "$REPO"
cp "$PKG_OUT" "$REPO/"
repo-add "$REPO/novaos.db.tar.gz" "$REPO/$(basename "$PKG_OUT")"

ARCHISO="$UPSTREAM/archiso"
cp "$PROFILE/profiledef.sh" "$ARCHISO/profiledef.sh"
cp "$PROFILE/packages.x86_64" "$ARCHISO/packages.x86_64"
cp -a "$PROFILE/rootfs/." "$ARCHISO/airootfs/"
cp -a "$PROFILE/airootfs/." "$ARCHISO/airootfs/"

# The Live system needs a local package repository so Calamares can install the exact NOVA core.
install -d "$ARCHISO/airootfs/usr/share/novaos/repo"
cp "$REPO/"* "$ARCHISO/airootfs/usr/share/novaos/repo/"
cat >> "$ARCHISO/airootfs/etc/pacman.conf" <<'EOF_LIVE_REPO'

[novaos]
SigLevel = Optional TrustAll
Server = file:///usr/share/novaos/repo
EOF_LIVE_REPO
cat >> "$ARCHISO/pacman.conf" <<'EOF_BUILD_REPO'

[novaos]
SigLevel = Optional TrustAll
Server = file:///tmp/novaos-build-repo
EOF_BUILD_REPO
# REPO already is /tmp/novaos-build-repo and is used directly by the temporary profile pacman.conf.

# NOVA uses LightDM + Openbox; remove upstream Plasma login manager.
rm -f "$ARCHISO/airootfs/etc/systemd/system/display-manager.service"
ln -s /usr/lib/systemd/system/lightdm.service "$ARCHISO/airootfs/etc/systemd/system/display-manager.service"
sed -i 's/CachyOS/NOVAOS/g' "$ARCHISO/grub/grub.cfg" "$ARCHISO/syslinux/archiso_sys-linux.cfg"
sed -i 's/linux-cachyos-lts/linux-cachyos/g' "$ARCHISO/syslinux/archiso_sys-linux.cfg"
sed -i 's/initramfs-linux-cachyos-lts.img/initramfs-linux-cachyos.img/g' "$ARCHISO/syslinux/archiso_sys-linux.cfg"
python - "$ARCHISO/grub/grub.cfg" <<'PY'
from pathlib import Path
import re,sys
p=Path(sys.argv[1])
s=p.read_text()
s=re.sub(r'\nmenuentry "CachyOS LTS Kernel".*?\n}\n', '\n', s, flags=re.S)
needle='menuentry "CachyOS"'
entry='''menuentry "NOVAOS EAC signed kernel" --class arch --class gnu-linux --class os --id 'novaos-eac' {
    set gfxpayload=keep
    linux /%INSTALL_DIR%/boot/%ARCH%/vmlinuz-linux-cachyos-eac archisobasedir=%INSTALL_DIR% archisosearchuuid=%ARCHISO_UUID% cow_spacesize=6G copytoram=auto i915.modeset=1 amdgpu.modeset=1 nvme_load=yes
    initrd /%INSTALL_DIR%/boot/%ARCH%/initramfs-linux-cachyos-eac.img
}

'''
s=s.replace(needle, entry + needle, 1)
s=s.replace('CachyOS', 'NOVAOS')
p.write_text(s)
PY

# Check upstream firmware package and kernel alias source before imaging.
pacman -S --noconfirm --needed linux-firmware-mediatek linux-firmware-intel
for f in WIFI_MT7902_patch_mcu_1_1_hdr.bin WIFI_RAM_CODE_MT7902_1.bin; do
  [[ -s "/usr/lib/firmware/mediatek/$f.zst" || -s "/usr/lib/firmware/mediatek/$f" ]] || { echo "Missing MT7902 firmware $f" >&2; exit 20; }
done

mkarchiso -v -w "$WORK" -o "$OUT" "$ARCHISO"
ISO_SOURCE="$(find "$OUT" -maxdepth 1 -type f -name '*.iso' -size +0c -print -quit)"
[[ -s "$ISO_SOURCE" ]] || { echo "mkarchiso produced no ISO" >&2; exit 22; }
install -m 0644 "$ISO_SOURCE" "$OUT/NOVAOS-CachyOS.iso"
rm -f "$ISO_SOURCE"
(
  cd "$OUT"
  sha256sum NOVAOS-CachyOS.iso > NOVAOS-CachyOS.iso.sha256
)

# Verify the actual files inside the actual ISO.
ISO="$OUT/NOVAOS-CachyOS.iso"
mkdir -p /tmp/novaos-iso-check
xorriso -osirrox on -indev "$ISO" -extract /arch/x86_64/airootfs.sfs /tmp/novaos-iso-check/airootfs.sfs
[[ -s /tmp/novaos-iso-check/airootfs.sfs ]] || { echo "airootfs.sfs missing inside ISO" >&2; exit 23; }
unsquashfs -no-progress -d /tmp/novaos-iso-check/rootfs /tmp/novaos-iso-check/airootfs.sfs
ROOTFS=/tmp/novaos-iso-check/rootfs
KVER="$(find "$ROOTFS/usr/lib/modules" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | grep 'cachyos' | sort -V | tail -n 1)"
[[ -n "$KVER" ]] || { echo "No CachyOS kernel modules found inside ISO" >&2; exit 24; }
ALIAS_FILE="$ROOTFS/usr/lib/modules/$KVER/modules.alias"
[[ -s "$ALIAS_FILE" ]] || ALIAS_FILE="$ROOTFS/lib/modules/$KVER/modules.alias"
grep -Eiq 'pci:v000014C3d00007902' "$ALIAS_FILE" || { echo "mt7921e PCI alias 14c3:7902 missing from ISO" >&2; exit 25; }
MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'mt7921e.ko*' -print -quit 2>/dev/null)"
[[ -s "$MODULE" ]] || { echo "mt7921e module missing from ISO" >&2; exit 26; }

for f in WIFI_MT7902_patch_mcu_1_1_hdr.bin WIFI_RAM_CODE_MT7902_1.bin; do
  path="$ROOTFS/usr/lib/firmware/mediatek/$f.zst"
  [[ -s "$path" ]] || path="$ROOTFS/usr/lib/firmware/mediatek/$f"
  [[ -s "$path" ]] || { echo "ISO missing MT7902 firmware $f" >&2; exit 27; }
  if [[ "$path" == *.zst ]]; then actual="$(zstd -dc "$path" | sha256sum | awk '{print $1}')"; size="$(zstd -dc "$path" | wc -c)"; else actual="$(sha256sum "$path" | awk '{print $1}')"; size="$(stat -c '%s' "$path")"; fi
  case "$f" in
    WIFI_MT7902_patch_mcu_1_1_hdr.bin) expected="d73ba9e982f781221a2b9f10c42031f20a9dce046929fc0d55c791a417efe30a"; expected_size=119328 ;;
    WIFI_RAM_CODE_MT7902_1.bin) expected="b5958ac72c71fb8405e080f52d378d02b484812b9f1010c8843727056bbfc998"; expected_size=716944 ;;
  esac
  [[ "$actual" == "$expected" && "$size" == "$expected_size" ]] || { echo "MT7902 firmware hash/size mismatch: $f" >&2; exit 28; }
done

for required in   usr/bin/nova-update-manager usr/bin/nova-wifi-prepare usr/bin/nova-asus-control   usr/bin/nova-performance usr/bin/nova-memory usr/lib/nova-aio/nova-wifi-diagnostic.py   usr/lib/nova-aio/novaos-update-manager.py usr/bin/nmcli usr/bin/iw   etc/modprobe.d/nova-mt7921e.conf etc/NetworkManager/conf.d/10-nova-wifi.conf; do
  [[ -e "$ROOTFS/$required" ]] || { echo "ISO missing NOVA component: $required" >&2; exit 29; }
done
grep -q 'file:///usr/share/novaos/repo' "$ROOTFS/etc/pacman.conf" || { echo "Live pacman config lacks local NOVA repository" >&2; exit 30; }

ISO_BYTES="$(stat -c '%s' "$ISO")"
(( ISO_BYTES <= 3500000000 )) || { echo "ISO is too large for the small USB target: $ISO_BYTES bytes" >&2; exit 31; }
{
  echo "NOVAOS CachyOS ISO verification"
  echo "Upstream CachyOS Live ISO commit: $CACHY_COMMIT"
  echo "Kernel module tree tested: $KVER"
  echo "mt7921e module and PCI alias 14c3:7902: PASS"
  echo "MT7902 patch MCU SHA-256/size: PASS"
  echo "MT7902 RAM code SHA-256/size: PASS"
  echo "NetworkManager, iw and NOVA diagnostic apps: PASS"
  echo "NOVA core package: $(basename "$PKG_OUT")"
  echo "ISO bytes: $ISO_BYTES"
  echo "ISO SHA-256: $(sha256sum "$ISO" | awk '{print $1}')"
  echo "Physical WLAN scan, WPA association and DHCP: NOT RUN (requires the ASUS VivoBook)"
} | tee "$OUT/BUILD-VERIFICATION.txt"
sha256sum --check "$OUT/NOVAOS-CachyOS.iso.sha256"
echo "NOVAOS ISO packaging and static MT7902 verification completed."
