#!/usr/bin/env bash
# Add a Microsoft-trusted shim + NOVA MOK-signed GRUB/kernel to the CachyOS ISO.
# Secure Boot remains enabled. The owner enrolls MOK.cer once in MokManager.
set -Eeuo pipefail

ISO="${1:?Usage: secureboot-sign-iso.sh ISO WORKDIR MOK_CERT_OUTPUT}"
WORK="${2:?Missing work directory}"
MOK_OUTPUT="${3:?Missing MOK certificate output path}"
DEB_ROOT="$WORK/debian-shim"
PATCH="$WORK/secureboot-patch"
mkdir -p "$DEB_ROOT" "$PATCH" "$(dirname "$MOK_OUTPUT")"

for cmd in curl ar tar sha256sum openssl sbsign sbverify xorriso mcopy mmd grub-mkstandalone objdump find strings; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "Missing Secure Boot build tool: $cmd" >&2; exit 10; }
done
[[ -s "$ISO" ]] || { echo "Input ISO does not exist: $ISO" >&2; exit 11; }

# Pin the current Debian 13 signed EFI packages and their exact SHA-256 values.
# These are small signed boot components only; the OS, kernel and Wi-Fi remain CachyOS.
SHIM_FILENAME='shim-signed_1.51~1+deb13u1+16.1-2~deb13u1_amd64.deb'
SHIM_SHA256='3c802fa303c0e6bf126adee74028d1042e3120360d159c2c05181dc9b2f61005'
HELPERS_FILENAME='shim-helpers-amd64-signed_1+16.1+2~deb13u1_amd64.deb'
HELPERS_SHA256='7e950d75d5a40ecc0a99f727452ce35780b47a04d9a2cc3b1ff7c2bb316c033e'

SHIM_DEB="$WORK/$SHIM_FILENAME"
HELPERS_DEB="$WORK/$HELPERS_FILENAME"
curl -fL --retry 3 --connect-timeout 20 \
  "https://deb.debian.org/debian/pool/main/s/shim-signed/$SHIM_FILENAME" -o "$SHIM_DEB"
printf '%s  %s\n' "$SHIM_SHA256" "$SHIM_DEB" | sha256sum --check -
curl -fL --retry 3 --connect-timeout 20 \
  "https://deb.debian.org/debian/pool/main/s/shim-helpers-amd64-signed/$HELPERS_FILENAME" -o "$HELPERS_DEB"
printf '%s  %s\n' "$HELPERS_SHA256" "$HELPERS_DEB" | sha256sum --check -

mkdir -p "$DEB_ROOT/shim" "$DEB_ROOT/helpers"
ar p "$SHIM_DEB" data.tar.xz | tar -xJ -C "$DEB_ROOT/shim"
ar p "$HELPERS_DEB" data.tar.xz | tar -xJ -C "$DEB_ROOT/helpers"
SHIM="$DEB_ROOT/shim/usr/lib/shim/shimx64.efi.signed"
MOK_MANAGER="$DEB_ROOT/helpers/usr/lib/shim/mmx64.efi.signed"
[[ -s "$SHIM" && -s "$MOK_MANAGER" ]] || {
  echo "Debian signed shim or MokManager binary is missing." >&2
  exit 13
}
SHIM_SIGNATURES="$(sbverify --list "$SHIM" 2>&1)"
sbverify --list "$MOK_MANAGER" >/dev/null
# Late-2026 UEFI firmware may contain only the new 2023 third-party CA.
# Require a dual-signed Microsoft shim for both current and older firmware DBs.
grep -q 'UEFI CA 2023' <<<"$SHIM_SIGNATURES" || {
  echo "Microsoft UEFI CA 2023 signature missing from Debian shim; refusing outdated shim." >&2
  printf '%s\n' "$SHIM_SIGNATURES" >&2
  exit 14
}
grep -q 'UEFI CA 2011' <<<"$SHIM_SIGNATURES" || {
  echo "Microsoft UEFI CA 2011 signature missing; shim is not dual-signed for older firmware." >&2
  printf '%s\n' "$SHIM_SIGNATURES" >&2
  exit 14
}

echo "Extracting the ArchISO UEFI boot image, GRUB and CachyOS kernel."
xorriso -osirrox on -indev "$ISO" -extract_boot_images "$PATCH"
mapfile -t EFI_IMAGES < <(find "$PATCH" -maxdepth 1 -type f -iname 'eltorito_img*_uefi.img' -print | sort)
[[ "${#EFI_IMAGES[@]}" -eq 1 ]] || {
  printf 'Expected exactly one UEFI El Torito image; found %s.\n' "${#EFI_IMAGES[@]}" >&2
  find "$PATCH" -maxdepth 1 -type f -printf '%f\n' >&2
  exit 14
}
UEFI_IMG="${EFI_IMAGES[0]}"

# mkarchiso embeds its effective (placeholder-expanded) GRUB config in the ISO.
# This pinned ArchISO revision does not leave an intermediate grub-embed.cfg file.
# Extract the actual config from the freshly-built ISO instead of guessing a work path.
EMBED_CFG="$PATCH/grub-embed.cfg"
xorriso -osirrox on -indev "$ISO" \\
  -extract /boot/grub/grub.cfg "$EMBED_CFG" >/dev/null
[[ -s "$EMBED_CFG" ]] || {
  echo "The built ISO does not contain /boot/grub/grub.cfg." >&2
  exit 15
}
if grep -Eq '%(INSTALL_DIR|ARCH|ARCHISO_UUID)%' "$EMBED_CFG"; then
  echo "The extracted GRUB config still contains unresolved ArchISO placeholders." >&2
  exit 15
fi
grep -Eq 'linux[[:space:]]+/arch/boot/x86_64/vmlinuz-linux-cachyos([[:space:]]|$)' "$EMBED_CFG" || {
  echo "The extracted GRUB config does not point to the included CachyOS kernel." >&2
  exit 15
}
grep -Eq 'initrd[[:space:]]+/arch/boot/x86_64/initramfs-linux-cachyos.img' "$EMBED_CFG" || {
  echo "The extracted GRUB config does not point to the included CachyOS initramfs." >&2
  exit 15
}
xorriso -osirrox on -indev "$ISO" \
  -extract /arch/boot/x86_64/vmlinuz-linux-cachyos "$PATCH/vmlinuz-linux-cachyos-unsigned"
[[ -s "$PATCH/vmlinuz-linux-cachyos-unsigned" ]] || {
  echo "CachyOS kernel was not found at the expected ISO path." >&2
  exit 15
}
chmod u+w "$PATCH/vmlinuz-linux-cachyos-unsigned"

SBAT_CSV="/usr/share/grub/sbat.csv"
[[ -s "$SBAT_CSV" ]] || { echo "Arch GRUB package does not provide its SBAT metadata: $SBAT_CSV" >&2; exit 22; }
# GRUB's shim_lock verifier is linked into the EFI core image; it is not a
# standalone shim_lock.mod. Keep the default verifier enabled by NOT passing
# --disable-shim-lock and never list shim_lock as an external module.
LIVE_GRUB_MODULES="all_video at_keyboard boot btrfs cat chain configfile echo efifwsetup efinet exfat ext2 f2fs fat font gfxmenu gfxterm gzio halt hfsplus iso9660 jpeg keylayouts linux loadenv loopback lsefi lsefimmap minicmd normal ntfs ntfscomp part_apple part_gpt part_msdos png probe read reboot regexp search search_fs_file search_fs_uuid search_label serial sleep tpm udf usb usbserial_common usbserial_ftdi usbserial_pl2303 usbserial_usbdebug video xfs zstd"
grub-mkstandalone -O x86_64-efi \
  --modules="$LIVE_GRUB_MODULES" \
  --locales="en@quot" \
  --themes="" \
  --sbat "$SBAT_CSV" \
  -o "$PATCH/grub-live-unsigned.efi" \
  "boot/grub/grub.cfg=$EMBED_CFG" >/dev/null
objdump -j .sbat -s "$PATCH/grub-live-unsigned.efi" >/dev/null 2>&1 || {
  echo "Rebuilt Live GRUB lacks an SBAT section." >&2
  exit 23
}
strings "$PATCH/grub-live-unsigned.efi" | grep -q 'shim_lock' || {
  echo "Rebuilt Live GRUB lacks the built-in shim_lock verifier." >&2
  exit 25
}

echo "Creating an ephemeral build-only MOK key. Only the public certificate is shipped."
openssl req -new -x509 -newkey rsa:2048 -sha256 -nodes -days 3650 \
  -subj "/CN=NOVAOS CachyOS Secure Boot/" \
  -keyout "$PATCH/NOVAOS-MOK.key" -out "$PATCH/NOVAOS-MOK.crt" >/dev/null 2>&1
openssl x509 -in "$PATCH/NOVAOS-MOK.crt" -outform DER -out "$PATCH/MOK.cer"
chmod 0600 "$PATCH/NOVAOS-MOK.key"
chmod 0644 "$PATCH/MOK.cer"

sbsign --key "$PATCH/NOVAOS-MOK.key" --cert "$PATCH/NOVAOS-MOK.crt" \
  --output "$PATCH/grubx64.efi" "$PATCH/grub-live-unsigned.efi" >/dev/null
sbsign --key "$PATCH/NOVAOS-MOK.key" --cert "$PATCH/NOVAOS-MOK.crt" \
  --output "$PATCH/vmlinuz-linux-cachyos" "$PATCH/vmlinuz-linux-cachyos-unsigned" >/dev/null
sbverify --list "$PATCH/grubx64.efi" >/dev/null
sbverify --list "$PATCH/vmlinuz-linux-cachyos" >/dev/null

# A second standalone GRUB is embedded with a generic installed-system config.
# It searches for Calamares' grub.cfg without overwriting Windows' EFI fallback.
cat > "$PATCH/grub-installed.cfg" <<'EOF_INSTALLED_GRUB'
insmod part_gpt
insmod part_msdos
insmod fat
insmod ext2
insmod btrfs
insmod xfs
insmod ntfs
insmod search
insmod search_fs_file
insmod configfile
if search --no-floppy --file --set=root /grub/grub.cfg; then
  set prefix=($root)/grub
  configfile $prefix/grub.cfg
else
  search --no-floppy --file --set=root /boot/grub/grub.cfg
  set prefix=($root)/boot/grub
  configfile $prefix/grub.cfg
fi
echo "NOVAOS: no se encontró /boot/grub/grub.cfg."
sleep 8
reboot
EOF_INSTALLED_GRUB

GRUB_MODULES="all_video boot btrfs cat chain configfile echo efifwsetup ext2 fat font gettext gfxterm gfxterm_background gzio iso9660 linux loadenv loopback ls lsefi lsefimmap lsefisystab memdisk minicmd normal ntfs ntfscomp part_gpt part_msdos png probe reboot regexp search search_fs_file search_fs_uuid search_label sleep squash4 test true xfs"
grub-mkstandalone -O x86_64-efi \
  --modules="$GRUB_MODULES" \
  --sbat "$SBAT_CSV" \
  -o "$PATCH/grub-installed-unsigned.efi" \
  "boot/grub/grub.cfg=$PATCH/grub-installed.cfg" >/dev/null
strings "$PATCH/grub-installed-unsigned.efi" | grep -q 'shim_lock' || {
  echo "Installed GRUB lacks the built-in shim_lock verifier." >&2
  exit 25
}
sbsign --key "$PATCH/NOVAOS-MOK.key" --cert "$PATCH/NOVAOS-MOK.crt" \
  --output "$PATCH/grub-installed.efi" "$PATCH/grub-installed-unsigned.efi" >/dev/null
sbverify --list "$PATCH/grub-installed.efi" >/dev/null
objdump -j .sbat -s "$PATCH/grubx64.efi" >/dev/null 2>&1 || { echo "Live GRUB lacks required SBAT section." >&2; exit 23; }
objdump -j .sbat -s "$PATCH/grub-installed.efi" >/dev/null 2>&1 || { echo "Installed GRUB lacks required SBAT section." >&2; exit 24; }

echo "Patching the FAT UEFI image: Microsoft shim -> MOK-signed GRUB -> MOK-signed kernel."
mmd -i "$UEFI_IMG" ::/EFI 2>/dev/null || true
mmd -i "$UEFI_IMG" ::/EFI/BOOT 2>/dev/null || true
mcopy -D oO -i "$UEFI_IMG" "$SHIM" ::/EFI/BOOT/BOOTx64.EFI
mcopy -D oO -i "$UEFI_IMG" "$PATCH/grubx64.efi" ::/EFI/BOOT/grubx64.efi
mcopy -D oO -i "$UEFI_IMG" "$MOK_MANAGER" ::/EFI/BOOT/mmx64.efi
mcopy -D oO -i "$UEFI_IMG" "$PATCH/MOK.cer" ::/MOK.cer
mmd -i "$UEFI_IMG" ::/arch 2>/dev/null || true
mmd -i "$UEFI_IMG" ::/arch/boot 2>/dev/null || true
mmd -i "$UEFI_IMG" ::/arch/boot/x86_64 2>/dev/null || true
mcopy -D oO -i "$UEFI_IMG" "$PATCH/vmlinuz-linux-cachyos" ::/arch/boot/x86_64/

REPACK="$WORK/NOVAOS-CachyOS-SecureBoot.iso"
rm -f "$REPACK"
xorriso -indev "$ISO" -outdev "$REPACK" \
  -map "$SHIM" /EFI/BOOT/BOOTx64.EFI \
  -map "$SHIM" /EFI/BOOT/shimx64.efi \
  -map "$PATCH/grubx64.efi" /EFI/BOOT/grubx64.efi \
  -map "$MOK_MANAGER" /EFI/BOOT/mmx64.efi \
  -map "$PATCH/MOK.cer" /MOK.cer \
  -map "$PATCH/grub-installed.efi" /EFI/NOVAOS/grubx64.efi \
  -map "$PATCH/vmlinuz-linux-cachyos" /arch/boot/x86_64/vmlinuz-linux-cachyos \
  -boot_image any replay \
  -append_partition 2 0xef "$UEFI_IMG" >/dev/null
[[ -s "$REPACK" ]] || { echo "xorriso did not create the Secure Boot ISO." >&2; exit 16; }
mv -f "$REPACK" "$ISO"

echo "Verifying the signed EFI chain from the rebuilt ISO and its El Torito UEFI partition."
VERIFY="$WORK/verify"
mkdir -p "$VERIFY"
xorriso -osirrox on -indev "$ISO" \
  -extract /EFI/BOOT/BOOTx64.EFI "$VERIFY/shim.efi" \
  -extract /EFI/BOOT/grubx64.efi "$VERIFY/grub.efi" \
  -extract /EFI/BOOT/mmx64.efi "$VERIFY/mmx64.efi" \
  -extract /EFI/NOVAOS/grubx64.efi "$VERIFY/grub-installed.efi" \
  -extract /arch/boot/x86_64/vmlinuz-linux-cachyos "$VERIFY/kernel.efi"
for binary in shim.efi grub.efi mmx64.efi grub-installed.efi kernel.efi; do
  [[ -s "$VERIFY/$binary" ]] || { echo "Missing signed ISO file: $binary" >&2; exit 17; }
  sbverify --list "$VERIFY/$binary" >/dev/null || { echo "Invalid PE signature: $binary" >&2; exit 18; }
done
xorriso -osirrox on -indev "$ISO" -extract_boot_images "$VERIFY/boot-images"
mapfile -t VERIFY_EFI_IMAGES < <(find "$VERIFY/boot-images" -maxdepth 1 -type f -iname 'eltorito_img*_uefi.img' -print)
[[ "${#VERIFY_EFI_IMAGES[@]}" -eq 1 ]] || { echo "Could not re-extract the rebuilt UEFI boot image." >&2; exit 19; }
mcopy -i "${VERIFY_EFI_IMAGES[0]}" ::/EFI/BOOT/BOOTx64.EFI "$VERIFY/esp-shim.efi"
mcopy -i "${VERIFY_EFI_IMAGES[0]}" ::/EFI/BOOT/grubx64.efi "$VERIFY/esp-grub.efi"
mcopy -i "${VERIFY_EFI_IMAGES[0]}" ::/EFI/BOOT/mmx64.efi "$VERIFY/esp-mmx64.efi"
mcopy -i "${VERIFY_EFI_IMAGES[0]}" ::/MOK.cer "$VERIFY/esp-MOK.cer"
mcopy -i "${VERIFY_EFI_IMAGES[0]}" ::/arch/boot/x86_64/vmlinuz-linux-cachyos "$VERIFY/esp-kernel.efi"
for binary in esp-shim.efi esp-grub.efi esp-mmx64.efi esp-kernel.efi; do
  sbverify --list "$VERIFY/$binary" >/dev/null || { echo "Invalid signature in EFI partition: $binary" >&2; exit 20; }
done
cmp -s "$VERIFY/esp-MOK.cer" "$PATCH/MOK.cer" || { echo "MOK certificate in the UEFI partition does not match." >&2; exit 21; }
openssl x509 -inform DER -in "$PATCH/MOK.cer" -noout >/dev/null

install -m 0644 "$PATCH/MOK.cer" "$MOK_OUTPUT"
{
  echo "NOVAOS CachyOS Secure Boot — static verification"
  echo "Microsoft shim CA 2011 + CA 2023 dual signatures: PASS"
  echo "Debian-signed MokManager: PASS"
  echo "NOVA MOK-signed Live GRUB with shim_lock and SBAT: PASS"
  echo "NOVA MOK-signed CachyOS kernel: PASS"
  echo "NOVA MOK-signed installed-system GRUB with shim_lock and SBAT: PASS"
  echo "EFI FAT image shim/GRUB/MokManager/kernel signatures: PASS"
  echo "MOK.cer included in EFI FAT image and ISO: PASS"
  echo "Legacy BIOS Syslinux boot image preserved by xorriso replay: configured; physical BIOS test not run"
  echo "First UEFI boot: enroll MOK.cer in MokManager, then reboot with Secure Boot enabled"
  echo "Physical ASUS X1502VA test: NOT RUN"
  echo "Physical MT7902 Wi-Fi association/DHCP: NOT RUN"
  echo "Epic EAC certification: NOT CLAIMED"
  echo
  openssl x509 -inform DER -in "$PATCH/MOK.cer" -noout -subject -fingerprint -sha256
} > "${MOK_OUTPUT%.cer}-VERIFICATION.txt"

# Never publish the private key used to sign the ISO.
rm -f "$PATCH/NOVAOS-MOK.key" "$PATCH/NOVAOS-MOK.crt"
echo "Secure Boot shim/MOK repack completed."
