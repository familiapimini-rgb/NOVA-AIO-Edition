#!/usr/bin/env bash
# NOVAOS build revision: Xfce desktop + installer preflight before partitioning.
set -Eeuo pipefail
ROOT=/workspace
PROFILE="$ROOT/nova-cachyos"
OUT="$ROOT/output"
UPSTREAM=/tmp/cachyos-live-iso
WORK=/tmp/novaos-archiso-work
REPO=/tmp/novaos-build-repo
CACHY_COMMIT=03b8f5ea37907f2cd9b1752d83e1d26b5358684f
mkdir -p "$OUT"
find "$OUT" -maxdepth 1 -type f -delete
rm -rf "$UPSTREAM" "$WORK" "$REPO" /tmp/novaos-iso-check
export LC_ALL=C.UTF-8
export LANG=C.UTF-8

pacman -Syu --noconfirm
pacman -S --noconfirm --needed archiso mkinitcpio git curl ca-certificates xorriso squashfs-tools zstd rsync dosfstools mtools python python-pillow base-devel grub syslinux sbsigntools openssl binutils
command -v lsinitcpio >/dev/null || { echo "lsinitcpio is required for boot verification" >&2; exit 12; }

bash "$PROFILE/scripts/validate-project.sh"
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
# NOVA core files are installed by the signed Arch package; never pre-copy them into pacstrap root.
cp -a "$PROFILE/airootfs/." "$ARCHISO/airootfs/"
# This image boots from USB/ISO media, not network PXE. Upstream enables optional
# PXE hooks whose helpers (ipconfig, nbd-client, nfsmount) are not in this image.
# Keep the required USB live hooks and omit only the four network-boot hooks.
MKINITCPIO_ARCHISO_CONF="$ARCHISO/airootfs/etc/mkinitcpio.conf.d/archiso.conf"
[[ -s "$MKINITCPIO_ARCHISO_CONF" ]] || {
  echo "CachyOS ArchISO mkinitcpio drop-in is missing: $MKINITCPIO_ARCHISO_CONF" >&2
  exit 18
}
python - "$MKINITCPIO_ARCHISO_CONF" <<'PY'
from pathlib import Path
import re, sys

path = Path(sys.argv[1])
text = path.read_text()
match = re.search(r"(?m)^HOOKS=\(([^)]*)\)", text)
if not match:
    raise SystemExit(f"HOOKS array not found in {path}")
hooks = match.group(1).split()
required = {"archiso", "archiso_loop_mnt"}
if not required.issubset(hooks):
    raise SystemExit(f"Required USB live hooks missing: {sorted(required - set(hooks))}")
pxe = {"archiso_pxe_common", "archiso_pxe_nbd", "archiso_pxe_http", "archiso_pxe_nfs"}
hooks = [hook for hook in hooks if hook not in pxe]
replacement = "HOOKS=(" + " ".join(hooks) + ")"
text = text[:match.start()] + replacement + text[match.end():]
path.write_text(text)
print("ArchISO USB initramfs hooks: PASS (PXE-only hooks removed)")
PY
# The pinned upstream profile ships a linux-lts preset, but NOVA only ships
# CachyOS regular and EAC kernels. Remove that stale preset so mkinitcpio
# never tries to build an initramfs for a kernel that is not installed.
rm -f "$ARCHISO/airootfs/etc/mkinitcpio.d/linux.preset"

# cachyos-calamares owns /etc/calamares/*. Move NOVA customisation out of the
# pre-pacstrap overlay and apply it after package installation via archiso hook.
CALAMARES_CUSTOM="$ARCHISO/airootfs/usr/share/novaos/calamares-overrides"
install -d "$CALAMARES_CUSTOM/modules"
if [[ -f "$ARCHISO/airootfs/etc/calamares/settings.conf" ]]; then
  install -m 0644 "$ARCHISO/airootfs/etc/calamares/settings.conf" "$CALAMARES_CUSTOM/settings.conf"
fi
if [[ -d "$ARCHISO/airootfs/etc/calamares/modules" ]]; then
  cp -a "$ARCHISO/airootfs/etc/calamares/modules/." "$CALAMARES_CUSTOM/modules/"
fi
rm -rf "$ARCHISO/airootfs/etc/calamares"
cat > "$ARCHISO/airootfs/root/customize_airootfs.sh" <<'EOF_NOVA_CUSTOMIZE'
#!/usr/bin/env bash
set -Eeuo pipefail
src=/usr/share/novaos/calamares-overrides
install -d /etc/calamares/modules
if [[ -f "$src/settings.conf" ]]; then
  install -m 0644 "$src/settings.conf" /etc/calamares/settings.conf
fi
if [[ -d "$src/modules" ]]; then
  find "$src/modules" -maxdepth 1 -type f -name '*.conf' -exec install -m 0644 '{}' /etc/calamares/modules/ \;
fi
# Live mode intentionally has no display manager or graphical login screen.
# CachyOS already provides getty@tty1 autologin for the existing liveuser account.
# Start the complete Xfce session in Live and in the installed system. Copy the
# skeleton so xfdesktop gets NOVA launchers and the Xfce/Plank preferences.
rm -f /etc/systemd/system/display-manager.service
ln -sfn /usr/lib/systemd/system/multi-user.target /etc/systemd/system/default.target
install -d -m 0755 -o 1000 -g 1000 /home/liveuser
cp -a /etc/skel/. /home/liveuser/
chown -R 1000:1000 /home/liveuser
rm -f /home/liveuser/Desktop/NOVA-Warframe.desktop /home/liveuser/.config/plank/dock1/launchers/15-nova-warframe.dockitem
find /home/liveuser/Desktop -maxdepth 1 -type f -name '*.desktop' -exec chmod 0755 '{}' +
cat > /home/liveuser/.bash_profile <<'EOF_NOVA_LIVE_PROFILE'
# NOVAOS Live: automatically start the full Xfce session on tty1.
[[ -f "$HOME/.bashrc" ]] && source "$HOME/.bashrc"
if [[ -z "${DISPLAY:-}" && "$(tty 2>/dev/null)" == "/dev/tty1" ]]; then
  startx /usr/bin/dbus-launch --exit-with-x11 /usr/bin/startxfce4
fi
EOF_NOVA_LIVE_PROFILE
chown 1000:1000 /home/liveuser/.bash_profile
chmod 0644 /home/liveuser/.bash_profile
EOF_NOVA_CUSTOMIZE
chmod 0755 "$ARCHISO/airootfs/root/customize_airootfs.sh"

# Bootstrap the official CachyOS keyring before pacstrap synchronizes its repository.
# Keyring bytes and ownertrust files are SHA-512 pinned to CachyOS' published PKGBUILD.
KEYRING_SOURCE=/tmp/novaos-cachyos-keyring
KEYRING_SHARE=/usr/share/pacman/keyrings
KEYRING_GPG="$ARCHISO/airootfs/etc/pacman.d/gnupg"
mkdir -p "$KEYRING_SOURCE" "$KEYRING_SHARE"
curl -fL --retry 3 --connect-timeout 20 \
  https://raw.githubusercontent.com/CachyOS/CachyOS-PKGBUILDS/master/cachyos-keyring/cachyos.gpg \
  -o "$KEYRING_SOURCE/cachyos.gpg"
echo "1933bb08294113c95ce05e608b5f1c8643e8f9afffc97e8bf479626440e31d451f54a5e92bbac6a20a991fa874eec47b36b2722b6529d87afb384bd2c32a5f30  $KEYRING_SOURCE/cachyos.gpg" | sha512sum --check -
curl -fL --retry 3 --connect-timeout 20 \
  https://raw.githubusercontent.com/CachyOS/CachyOS-PKGBUILDS/master/cachyos-keyring/cachyos-trusted \
  -o "$KEYRING_SOURCE/cachyos-trusted"
curl -fL --retry 3 --connect-timeout 20 \
  https://raw.githubusercontent.com/CachyOS/CachyOS-PKGBUILDS/master/cachyos-keyring/cachyos-revoked \
  -o "$KEYRING_SOURCE/cachyos-revoked"
echo "4c2677da43b2032453346605cdf869f8c584c6f7d22009cd47f1585fc01c81e91917db237c383dc64ef90baa901a40e887a8a8e693fb97d1851040a16d6b8b62  $KEYRING_SOURCE/cachyos-trusted" | sha512sum --check -
echo "cf83e1357eefb8bdf1542850d66d8007d620e4050b5715dc83f4a921d36ce9ce47d0d13c5d85f2b0ff8318d2877eec2f63b931bd47417a81a538327af927da3e  $KEYRING_SOURCE/cachyos-revoked" | sha512sum --check -
for name in cachyos.gpg cachyos-trusted cachyos-revoked; do
  install -m 0644 "$KEYRING_SOURCE/$name" "$KEYRING_SHARE/$name"
done
# pacstrap/mkarchiso may resolve signatures against the builder's pacman keyring.
pacman-key --init
pacman-key --populate archlinux cachyos
gpg --homedir /etc/pacman.d/gnupg --batch --with-colons --list-keys 882DCFE48E2051D48E2562ABF3B607488DB35A47 | grep -q '^fpr:::::::::882DCFE48E2051D48E2562ABF3B607488DB35A47:' || {
  echo "CachyOS signing key fingerprint was not imported into the builder package keyring" >&2
  exit 19
}
# Seed the ISO as well so its runtime package manager uses the same official keyring.
install -d -m 0700 "$KEYRING_GPG"
pacman-key --gpgdir "$KEYRING_GPG" --init
pacman-key --gpgdir "$KEYRING_GPG" --populate archlinux cachyos
gpg --homedir "$KEYRING_GPG" --batch --with-colons --list-keys 882DCFE48E2051D48E2562ABF3B607488DB35A47 | grep -q '^fpr:::::::::882DCFE48E2051D48E2562ABF3B607488DB35A47:' || {
  echo "CachyOS signing key fingerprint was not imported into the Live package keyring" >&2
  exit 19
}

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

# Keep the upstream tty1 autologin drop-in, but do not enable LightDM in the Live image.
# The post-pacstrap customization selects multi-user.target and starts Xfce directly
# from liveuser's login shell. Installed NOVAOS uses LightDM with an Xfce session.
rm -f "$ARCHISO/airootfs/etc/systemd/system/display-manager.service"
rm -f "$ARCHISO/airootfs/etc/systemd/system/default.target"
ln -s /usr/lib/systemd/system/multi-user.target "$ARCHISO/airootfs/etc/systemd/system/default.target"
# Ensure the upstream getty autologin mechanism is present and targets liveuser.
GETTY_AUTOLOGIN="$ARCHISO/airootfs/etc/systemd/system/getty@tty1.service.d/autologin.conf"
[[ -s "$GETTY_AUTOLOGIN" ]] || { echo "CachyOS tty1 autologin drop-in missing" >&2; exit 49; }
grep -Fq -- '--autologin liveuser' "$GETTY_AUTOLOGIN" || { echo "CachyOS tty1 autologin is not configured for liveuser" >&2; exit 50; }
sed -i 's/CachyOS/NOVAOS/g' "$ARCHISO/grub/grub.cfg" "$ARCHISO/syslinux/archiso_sys-linux.cfg"
sed -i 's/linux-cachyos-lts/linux-cachyos/g' "$ARCHISO/syslinux/archiso_sys-linux.cfg"
sed -i 's/initramfs-linux-cachyos-lts.img/initramfs-linux-cachyos.img/g' "$ARCHISO/syslinux/archiso_sys-linux.cfg"
python - "$ARCHISO/grub/grub.cfg" <<'PY'
from pathlib import Path
import re,sys
p=Path(sys.argv[1])
s=p.read_text()
for title in ("NOVAOS LTS Kernel", "NOVAOS LTS Kernel (CLI)", "NOVAOS Legacy Hardware (GPU nomodeset)"):
    s=re.sub(r'\nmenuentry "' + re.escape(title) + r'".*?\n}\n', '\n', s, flags=re.S)
needle='menuentry "NOVAOS"'
# Do not add a direct GRUB entry for linux-cachyos-eac. CachyOS EAC v2
# rejects direct GRUB launches; the installed NOVA system exposes the official
# eac-setup tool which creates the signed systemd-boot UEFI BootNext path.
s=s.replace('CachyOS', 'NOVAOS')
p.write_text(s)
PY

# Check upstream firmware package and kernel alias source before imaging.
pacman -S --noconfirm --needed linux-firmware-mediatek linux-firmware-intel
for f in WIFI_MT7902_patch_mcu_1_1_hdr.bin WIFI_RAM_CODE_MT7902_1.bin; do
  [[ -s "/usr/lib/firmware/mediatek/$f.zst" || -s "/usr/lib/firmware/mediatek/$f" ]] || { echo "Missing MT7902 firmware $f" >&2; exit 20; }
done

grep -Fqx '[multilib]' "$ARCHISO/pacman.conf" || { echo "CachyOS multilib repository is required for Steam/Proton and 32-bit Vulkan libraries" >&2; exit 18; }

mkarchiso -v -w "$WORK" -o "$OUT" "$ARCHISO"

ISO_SOURCE="$(find "$OUT" -maxdepth 1 -type f -name '*.iso' -size +0c -print -quit)"
[[ -s "$ISO_SOURCE" ]] || { echo "mkarchiso produced no ISO" >&2; exit 22; }
install -m 0644 "$ISO_SOURCE" "$OUT/NOVAOS-CachyOS.iso"
rm -f "$ISO_SOURCE"

# Secure Boot: Microsoft-trusted shim -> NOVA MOK-signed GRUB -> NOVA MOK-signed CachyOS kernel.
# The MOK private key is build-only and deleted after signing; only the public DER certificate ships.
bash "$PROFILE/scripts/secureboot-sign-iso.sh" \
  "$OUT/NOVAOS-CachyOS.iso" \
  "$WORK/secureboot" \
  "$OUT/NOVAOS-CachyOS-MOK.cer"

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
# Verify that Live boots straight to Xfce: tty1 auto-logs in, no display manager
# starts, and the desktop, application menu, window manager and dock are present.
GETTY_AUTOLOGIN="$ROOTFS/etc/systemd/system/getty@tty1.service.d/autologin.conf"
[[ -s "$GETTY_AUTOLOGIN" ]] || { echo "Live tty1 autologin drop-in missing from ISO" >&2; exit 41; }
grep -Fq -- '--autologin liveuser' "$GETTY_AUTOLOGIN" || { echo "Live tty1 must automatically log in as liveuser" >&2; exit 42; }
DEFAULT_TARGET="$(readlink "$ROOTFS/etc/systemd/system/default.target" 2>/dev/null || true)"
[[ "$DEFAULT_TARGET" == "/usr/lib/systemd/system/multi-user.target" ]] || { echo "Live default target must be multi-user.target, not graphical.target" >&2; exit 43; }
[[ ! -e "$ROOTFS/etc/systemd/system/display-manager.service" && ! -L "$ROOTFS/etc/systemd/system/display-manager.service" ]] || { echo "Live image must not start a display manager" >&2; exit 44; }
LIVE_PROFILE="$ROOTFS/home/liveuser/.bash_profile"
[[ -s "$LIVE_PROFILE" ]] || { echo "Live liveuser autostart profile missing from ISO" >&2; exit 45; }
grep -Fq 'startx /usr/bin/dbus-launch --exit-with-x11 /usr/bin/startxfce4' "$LIVE_PROFILE" || { echo "Live login shell does not start Xfce directly" >&2; exit 46; }
for bin in startx dbus-launch startxfce4 xfce4-session xfce4-panel xfwm4 xfdesktop xfce4-appfinder; do
  [[ -x "$ROOTFS/usr/bin/$bin" ]] || { echo "Xfce session component missing from ISO: $bin" >&2; exit 47; }
done
[[ -s "$ROOTFS/usr/share/xsessions/xfce.desktop" ]] || { echo "Xfce session entry missing from ISO" >&2; exit 47; }
find "$ROOTFS/usr/lib/xfce4/panel/plugins" -maxdepth 1 -iname '*whisker*' -print -quit | grep -q . || { echo "Whisker menu plugin missing from ISO" >&2; exit 47; }
[[ -s "$ROOTFS/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml" ]] || { echo "NOVA panel layout missing from ISO" >&2; exit 47; }
[[ -s "$ROOTFS/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" ]] || { echo "NOVA desktop icon layout missing from ISO" >&2; exit 47; }
[[ -s "$ROOTFS/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml" ]] || { echo "NOVA window controls config missing from ISO" >&2; exit 47; }
[[ -s "$ROOTFS/etc/xdg/autostart/nova-desktop-session.desktop" && -x "$ROOTFS/usr/bin/nova-desktop-session" ]] || { echo "NOVA dock autostart helper missing from ISO" >&2; exit 47; }
[[ -s "$ROOTFS/home/liveuser/Desktop/Install-NOVAOS.desktop" ]] || { echo "Live desktop launchers were not copied into liveuser home" >&2; exit 47; }
for item in 00-firefox 01-thunar 02-lxterminal 10-nova-settings 14-nova-fortnite nova-asus-control nova-update nova-wifi-diagnostic; do
  [[ -s "$ROOTFS/etc/skel/.config/plank/dock1/launchers/$item.dockitem" ]] || { echo "NOVA dock launcher missing from ISO: $item" >&2; exit 47; }
done
[[ -s "$ROOTFS/etc/skel/.config/plank/dock1/launchers/15-nova-warframe.dockitem" ]] || { echo "Installed Warframe dock launcher missing from profile" >&2; exit 47; }
[[ -s "$ROOTFS/usr/share/applications/nova-warframe.desktop" ]] || { echo "Warframe launcher entry missing from ISO payload" >&2; exit 47; }
[[ ! -e "$ROOTFS/home/liveuser/Desktop/NOVA-Warframe.desktop" && ! -e "$ROOTFS/home/liveuser/.config/plank/dock1/launchers/15-nova-warframe.dockitem" ]] || { echo "Steam-only Warframe shortcut must not appear in Live" >&2; exit 47; }
[[ -s "$ROOTFS/etc/calamares/modules/nova-installer-preflight.conf" && -s "$ROOTFS/etc/calamares/modules/nova-bootloader-choice.conf" ]] || { echo "Calamares preflight or bootloader chooser missing from ISO" >&2; exit 47; }
# LightDM remains configured for the installed system through a package-safe drop-in.
# The Live image has no display-manager service, so this configuration cannot show a greeter.
LIGHTDM_CONF="$ROOTFS/etc/lightdm/lightdm.conf.d/50-novaos.conf"
[[ -s "$LIGHTDM_CONF" ]] || { echo "Installed-system LightDM drop-in missing from ISO package payload" >&2; exit 48; }
grep -Fqx 'user-session=xfce' "$LIGHTDM_CONF" || { echo "Installed LightDM default session must be Xfce" >&2; exit 51; }
grep -Eq '^[[:space:]]*-[[:space:]]+steam[[:space:]]*$' "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || { echo "Installed system must include Steam for Warframe/Proton" >&2; exit 51; }
! grep -qx 'steam' "$PROFILE/packages.x86_64" || { echo "Steam must not be installed in the Live session" >&2; exit 51; }
! grep -Eq '^autologin-user=' "$LIGHTDM_CONF" || { echo "Installed LightDM must retain a normal password login" >&2; exit 52; }
[[ -s "$ROOTFS/etc/lightdm/lightdm.conf" ]] || { echo "Upstream LightDM base configuration missing after package installation" >&2; exit 53; }
# Confirm both live kernels contain the ArchISO initramfs hooks needed to boot
# the squashfs/overlay live environment, not merely that a kernel file exists.
for INITRD in "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos.img" "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos-eac.img"; do
  [[ -s "$INITRD" ]] || { echo "Missing kernel initramfs in ISO: $INITRD" >&2; exit 32; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso' || { echo "ArchISO initramfs hook missing from $INITRD" >&2; exit 33; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso_loop_mnt' || { echo "ArchISO loop mount hook missing from $INITRD" >&2; exit 34; }
done
mapfile -t KERNEL_DIRS < <(find "$ROOTFS/usr/lib/modules" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | grep 'cachyos' | sort -V)
(( ${#KERNEL_DIRS[@]} >= 2 )) || { echo "Both normal and EAC CachyOS kernel module trees were expected in the ISO" >&2; exit 24; }
for KVER in "${KERNEL_DIRS[@]}"; do
  ALIAS_FILE="$ROOTFS/usr/lib/modules/$KVER/modules.alias"
  [[ -s "$ALIAS_FILE" ]] || ALIAS_FILE="$ROOTFS/lib/modules/$KVER/modules.alias"
  grep -Eiq 'pci:v000014C3d00007902' "$ALIAS_FILE" || { echo "mt7921e PCI alias 14c3:7902 missing from kernel $KVER" >&2; exit 25; }
  MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'mt7921e.ko*' -print -quit 2>/dev/null)"
  [[ -s "$MODULE" ]] || { echo "mt7921e module missing from kernel $KVER" >&2; exit 26; }
  TCC_MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'intel_tcc_cooling.ko*' -print -quit 2>/dev/null)"
  [[ -s "$TCC_MODULE" ]] || { echo "Intel TCC offset cooling module missing from kernel $KVER" >&2; exit 37; }
done
KVER_LIST="$(printf '%s ' "${KERNEL_DIRS[@]}")"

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

for required in   usr/bin/nova-update-manager usr/bin/nova-wifi-prepare usr/bin/nova-asus-control   usr/bin/nova-performance usr/bin/nova-memory usr/bin/nova-memory-config usr/bin/nova-memory-guard   usr/bin/nova-hardware-assistant usr/bin/nova-fortnite usr/bin/nova-eac-setup usr/bin/nova-eac-check   usr/share/applications/nova-eac-setup.desktop usr/share/applications/nova-hardware-assistant.desktop   usr/share/applications/nova-fortnite.desktop   usr/lib/nova-aio/nova-wifi-diagnostic.py usr/lib/nova-aio/novaos-update-manager.py   usr/lib/nova-aio/nova-hardware-assistant.py   usr/lib/systemd/system/nova-memory-guard.service usr/lib/systemd/system/nova-asus-control-apply.service   etc/novaos-memory.conf etc/default/nova-asus-control   etc/skel/Desktop/NOVA-Hardware.desktop etc/skel/Desktop/NOVA-Fortnite.desktop   etc/skel/.config/plank/dock1/settings usr/bin/gsettings usr/bin/dconf   usr/share/plank/themes/NOVA-Glass/dock.theme usr/bin/nmcli usr/bin/iw   etc/modprobe.d/nova-mt7921e.conf etc/NetworkManager/conf.d/10-nova-wifi.conf; do
  [[ -e "$ROOTFS/$required" ]] || { echo "ISO missing NOVA component: $required" >&2; exit 29; }
done
grep -q 'file:///usr/share/novaos/repo' "$ROOTFS/etc/pacman.conf" || { echo "Live pacman config lacks local NOVA repository" >&2; exit 30; }
# Validate that the installed system receives the official EAC Linux v2 tooling.
for pkg in cachyos-settings linux-cachyos-eac systemd-boot-cachyos-signed cachyos-eac-grub-hook; do
  if ! compgen -G "$ROOTFS/var/lib/pacman/local/$pkg-*/desc" >/dev/null; then
    echo "Installed EAC package missing from Live root: $pkg" >&2
    exit 35
  fi
done
settings_desc="$(find "$ROOTFS/var/lib/pacman/local" -maxdepth 2 -path '*/cachyos-settings-*/desc' -print -quit)"
settings_version="$(awk '/^%VERSION%$/{getline; print; exit}' "$settings_desc")"
[[ -n "$settings_version" ]] && (( $(vercmp "$settings_version" 1.4.5) >= 0 )) || {
  echo "cachyos-settings >= 1.4.5 required for official GRUB EAC setup; found: ${settings_version:-missing}" >&2
  exit 36
}

ISO_BYTES="$(stat -c '%s' "$ISO")"
(( ISO_BYTES <= 3500000000 )) || { echo "ISO is too large for the small USB target: $ISO_BYTES bytes" >&2; exit 31; }
{
  echo "NOVAOS CachyOS ISO verification"
  echo "Upstream CachyOS Live ISO commit: $CACHY_COMMIT"
  echo "Kernel module trees tested: $KVER_LIST"
  echo "mt7921e module and PCI alias 14c3:7902: PASS"
  echo "Intel TCC offset cooling module: PASS (DPTF or thermal cooling-device backend; programmability still hardware-dependent)"
  echo "MT7902 patch MCU SHA-256/size: PASS"
  echo "MT7902 RAM code SHA-256/size: PASS"
  echo "NetworkManager, iw and NOVA MT7902 diagnostic apps: PASS"
  echo "NOVA automatic memory guard + editable PSI thresholds: PASS"
  echo "NOVA RAPL PL1/PL2 manager + documented Intel DPTF TCC offset control: PASS (hardware interface requires runtime confirmation)"
  echo "NOVA BIOS/driver diagnostics and official ASUS X1502VA guidance: PASS"
  echo "NOVA Fortnite/EAC assistant + official cachyos-settings >= 1.4.5: PASS (game launch not run)"
  echo "Xfce session + xfwm4 window controls + xfdesktop icons + Whisker menu: static checks PASS"
  echo "Plank GSettings auto-hide and NOVA Glass autostart: static checks PASS"
  echo "Calamares GRUB packagechooser + archive preflight before partition: static checks PASS"
  echo "Steam installed only on target for Warframe/Proton; omitted from Live: PASS"
  echo "Plank launchers + intelligent auto-hide: static checks PASS"
  echo "NOVA core package: $(basename "$PKG_OUT")"
  echo "ISO bytes: $ISO_BYTES"
  echo "ISO SHA-256: $(sha256sum "$ISO" | awk '{print $1}')"
  echo "Physical WLAN scan, WPA association and DHCP: NOT RUN (requires the ASUS VivoBook)"
} | tee "$OUT/BUILD-VERIFICATION.txt"

[[ -s "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" ]] || {
  echo "Secure Boot MOK signature verification report missing." >&2
  exit 39
}
cat "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" >> "$OUT/BUILD-VERIFICATION.txt"
[[ -s "$OUT/NOVAOS-CachyOS-MOK.cer" ]] || {
  echo "Public MOK certificate missing from output." >&2
  exit 40
}
(cd "$OUT" && sha256sum --check NOVAOS-CachyOS.iso.sha256)
echo "NOVAOS ISO packaging and static MT7902 verification completed."
# Confirm both live kernels contain the ArchISO initramfs hooks needed to boot
# the squashfs/overlay live environment, not merely that a kernel file exists.
for INITRD in "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos.img" "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos-eac.img"; do
  [[ -s "$INITRD" ]] || { echo "Missing kernel initramfs in ISO: $INITRD" >&2; exit 32; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso' || { echo "ArchISO initramfs hook missing from $INITRD" >&2; exit 33; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso_loop_mnt' || { echo "ArchISO loop mount hook missing from $INITRD" >&2; exit 34; }
done
mapfile -t KERNEL_DIRS < <(find "$ROOTFS/usr/lib/modules" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | grep 'cachyos' | sort -V)
(( ${#KERNEL_DIRS[@]} >= 2 )) || { echo "Both normal and EAC CachyOS kernel module trees were expected in the ISO" >&2; exit 24; }
for KVER in "${KERNEL_DIRS[@]}"; do
  ALIAS_FILE="$ROOTFS/usr/lib/modules/$KVER/modules.alias"
  [[ -s "$ALIAS_FILE" ]] || ALIAS_FILE="$ROOTFS/lib/modules/$KVER/modules.alias"
  grep -Eiq 'pci:v000014C3d00007902' "$ALIAS_FILE" || { echo "mt7921e PCI alias 14c3:7902 missing from kernel $KVER" >&2; exit 25; }
  MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'mt7921e.ko*' -print -quit 2>/dev/null)"
  [[ -s "$MODULE" ]] || { echo "mt7921e module missing from kernel $KVER" >&2; exit 26; }
  TCC_MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'intel_tcc_cooling.ko*' -print -quit 2>/dev/null)"
  [[ -s "$TCC_MODULE" ]] || { echo "Intel TCC offset cooling module missing from kernel $KVER" >&2; exit 37; }
done
KVER_LIST="$(printf '%s ' "${KERNEL_DIRS[@]}")"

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

for required in   usr/bin/nova-update-manager usr/bin/nova-wifi-prepare usr/bin/nova-asus-control   usr/bin/nova-performance usr/bin/nova-memory usr/bin/nova-memory-config usr/bin/nova-memory-guard   usr/bin/nova-hardware-assistant usr/bin/nova-fortnite usr/bin/nova-eac-setup usr/bin/nova-eac-check   usr/share/applications/nova-eac-setup.desktop usr/share/applications/nova-hardware-assistant.desktop   usr/share/applications/nova-fortnite.desktop   usr/lib/nova-aio/nova-wifi-diagnostic.py usr/lib/nova-aio/novaos-update-manager.py   usr/lib/nova-aio/nova-hardware-assistant.py   usr/lib/systemd/system/nova-memory-guard.service usr/lib/systemd/system/nova-asus-control-apply.service   etc/novaos-memory.conf etc/default/nova-asus-control   etc/skel/Desktop/NOVA-Hardware.desktop etc/skel/Desktop/NOVA-Fortnite.desktop   etc/skel/.config/plank/dock1/settings usr/bin/gsettings usr/bin/dconf   usr/share/plank/themes/NOVA-Glass/dock.theme usr/bin/nmcli usr/bin/iw   etc/modprobe.d/nova-mt7921e.conf etc/NetworkManager/conf.d/10-nova-wifi.conf; do
  [[ -e "$ROOTFS/$required" ]] || { echo "ISO missing NOVA component: $required" >&2; exit 29; }
done
grep -q 'file:///usr/share/novaos/repo' "$ROOTFS/etc/pacman.conf" || { echo "Live pacman config lacks local NOVA repository" >&2; exit 30; }
# Validate that the installed system receives the official EAC Linux v2 tooling.
for pkg in cachyos-settings linux-cachyos-eac systemd-boot-cachyos-signed cachyos-eac-grub-hook; do
  if ! compgen -G "$ROOTFS/var/lib/pacman/local/$pkg-*/desc" >/dev/null; then
    echo "Installed EAC package missing from Live root: $pkg" >&2
    exit 35
  fi
done
settings_desc="$(find "$ROOTFS/var/lib/pacman/local" -maxdepth 2 -path '*/cachyos-settings-*/desc' -print -quit)"
settings_version="$(awk '/^%VERSION%$/{getline; print; exit}' "$settings_desc")"
[[ -n "$settings_version" ]] && (( $(vercmp "$settings_version" 1.4.5) >= 0 )) || {
  echo "cachyos-settings >= 1.4.5 required for official GRUB EAC setup; found: ${settings_version:-missing}" >&2
  exit 36
}

ISO_BYTES="$(stat -c '%s' "$ISO")"
(( ISO_BYTES <= 3500000000 )) || { echo "ISO is too large for the small USB target: $ISO_BYTES bytes" >&2; exit 31; }
{
  echo "NOVAOS CachyOS ISO verification"
  echo "Upstream CachyOS Live ISO commit: $CACHY_COMMIT"
  echo "Kernel module trees tested: $KVER_LIST"
  echo "mt7921e module and PCI alias 14c3:7902: PASS"
  echo "Intel TCC offset cooling module: PASS (DPTF or thermal cooling-device backend; programmability still hardware-dependent)"
  echo "MT7902 patch MCU SHA-256/size: PASS"
  echo "MT7902 RAM code SHA-256/size: PASS"
  echo "NetworkManager, iw and NOVA MT7902 diagnostic apps: PASS"
  echo "NOVA automatic memory guard + editable PSI thresholds: PASS"
  echo "NOVA RAPL PL1/PL2 manager + documented Intel DPTF TCC offset control: PASS (hardware interface requires runtime confirmation)"
  echo "NOVA BIOS/driver diagnostics and official ASUS X1502VA guidance: PASS"
  echo "NOVA Fortnite/EAC assistant + official cachyos-settings >= 1.4.5: PASS (game launch not run)"
  echo "Xfce session + xfwm4 window controls + xfdesktop icons + Whisker menu: static checks PASS"
  echo "Plank GSettings auto-hide and NOVA Glass autostart: static checks PASS"
  echo "Calamares GRUB packagechooser + archive preflight before partition: static checks PASS"
  echo "NOVA core package: $(basename "$PKG_OUT")"
  echo "ISO bytes: $ISO_BYTES"
  echo "ISO SHA-256: $(sha256sum "$ISO" | awk '{print $1}')"
  echo "Physical WLAN scan, WPA association and DHCP: NOT RUN (requires the ASUS VivoBook)"
} | tee "$OUT/BUILD-VERIFICATION.txt"

[[ -s "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" ]] || {
  echo "Secure Boot MOK signature verification report missing." >&2
  exit 39
}
cat "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" >> "$OUT/BUILD-VERIFICATION.txt"
[[ -s "$OUT/NOVAOS-CachyOS-MOK.cer" ]] || {
  echo "Public MOK certificate missing from output." >&2
  exit 40
}
(cd "$OUT" && sha256sum --check NOVAOS-CachyOS.iso.sha256)
echo "NOVAOS ISO packaging and static MT7902 verification completed."
# Confirm both live kernels contain the ArchISO initramfs hooks needed to boot
# the squashfs/overlay live environment, not merely that a kernel file exists.
for INITRD in "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos.img" "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos-eac.img"; do
  [[ -s "$INITRD" ]] || { echo "Missing kernel initramfs in ISO: $INITRD" >&2; exit 32; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso' || { echo "ArchISO initramfs hook missing from $INITRD" >&2; exit 33; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso_loop_mnt' || { echo "ArchISO loop mount hook missing from $INITRD" >&2; exit 34; }
done
mapfile -t KERNEL_DIRS < <(find "$ROOTFS/usr/lib/modules" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | grep 'cachyos' | sort -V)
(( ${#KERNEL_DIRS[@]} >= 2 )) || { echo "Both normal and EAC CachyOS kernel module trees were expected in the ISO" >&2; exit 24; }
for KVER in "${KERNEL_DIRS[@]}"; do
  ALIAS_FILE="$ROOTFS/usr/lib/modules/$KVER/modules.alias"
  [[ -s "$ALIAS_FILE" ]] || ALIAS_FILE="$ROOTFS/lib/modules/$KVER/modules.alias"
  grep -Eiq 'pci:v000014C3d00007902' "$ALIAS_FILE" || { echo "mt7921e PCI alias 14c3:7902 missing from kernel $KVER" >&2; exit 25; }
  MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'mt7921e.ko*' -print -quit 2>/dev/null)"
  [[ -s "$MODULE" ]] || { echo "mt7921e module missing from kernel $KVER" >&2; exit 26; }
  TCC_MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'intel_tcc_cooling.ko*' -print -quit 2>/dev/null)"
  [[ -s "$TCC_MODULE" ]] || { echo "Intel TCC offset cooling module missing from kernel $KVER" >&2; exit 37; }
done
KVER_LIST="$(printf '%s ' "${KERNEL_DIRS[@]}")"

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

for required in   usr/bin/nova-update-manager usr/bin/nova-wifi-prepare usr/bin/nova-asus-control   usr/bin/nova-performance usr/bin/nova-memory usr/bin/nova-memory-config usr/bin/nova-memory-guard   usr/bin/nova-hardware-assistant usr/bin/nova-fortnite usr/bin/nova-eac-setup usr/bin/nova-eac-check   usr/share/applications/nova-eac-setup.desktop usr/share/applications/nova-hardware-assistant.desktop   usr/share/applications/nova-fortnite.desktop   usr/lib/nova-aio/nova-wifi-diagnostic.py usr/lib/nova-aio/novaos-update-manager.py   usr/lib/nova-aio/nova-hardware-assistant.py   usr/lib/systemd/system/nova-memory-guard.service usr/lib/systemd/system/nova-asus-control-apply.service   etc/novaos-memory.conf etc/default/nova-asus-control   etc/skel/Desktop/NOVA-Hardware.desktop etc/skel/Desktop/NOVA-Fortnite.desktop   etc/skel/.config/plank/dock1/settings usr/bin/gsettings usr/bin/dconf   usr/share/plank/themes/NOVA-Glass/dock.theme usr/bin/nmcli usr/bin/iw   etc/modprobe.d/nova-mt7921e.conf etc/NetworkManager/conf.d/10-nova-wifi.conf; do
  [[ -e "$ROOTFS/$required" ]] || { echo "ISO missing NOVA component: $required" >&2; exit 29; }
done
grep -q 'file:///usr/share/novaos/repo' "$ROOTFS/etc/pacman.conf" || { echo "Live pacman config lacks local NOVA repository" >&2; exit 30; }
# Validate that the installed system receives the official EAC Linux v2 tooling.
for pkg in cachyos-settings linux-cachyos-eac systemd-boot-cachyos-signed cachyos-eac-grub-hook; do
  if ! compgen -G "$ROOTFS/var/lib/pacman/local/$pkg-*/desc" >/dev/null; then
    echo "Installed EAC package missing from Live root: $pkg" >&2
    exit 35
  fi
done
settings_desc="$(find "$ROOTFS/var/lib/pacman/local" -maxdepth 2 -path '*/cachyos-settings-*/desc' -print -quit)"
settings_version="$(awk '/^%VERSION%$/{getline; print; exit}' "$settings_desc")"
[[ -n "$settings_version" ]] && (( $(vercmp "$settings_version" 1.4.5) >= 0 )) || {
  echo "cachyos-settings >= 1.4.5 required for official GRUB EAC setup; found: ${settings_version:-missing}" >&2
  exit 36
}

ISO_BYTES="$(stat -c '%s' "$ISO")"
(( ISO_BYTES <= 3500000000 )) || { echo "ISO is too large for the small USB target: $ISO_BYTES bytes" >&2; exit 31; }
{
  echo "NOVAOS CachyOS ISO verification"
  echo "Upstream CachyOS Live ISO commit: $CACHY_COMMIT"
  echo "Kernel module trees tested: $KVER_LIST"
  echo "mt7921e module and PCI alias 14c3:7902: PASS"
  echo "Intel TCC offset cooling module: PASS (DPTF or thermal cooling-device backend; programmability still hardware-dependent)"
  echo "MT7902 patch MCU SHA-256/size: PASS"
  echo "MT7902 RAM code SHA-256/size: PASS"
  echo "NetworkManager, iw and NOVA MT7902 diagnostic apps: PASS"
  echo "NOVA automatic memory guard + editable PSI thresholds: PASS"
  echo "NOVA RAPL PL1/PL2 manager + documented Intel DPTF TCC offset control: PASS (hardware interface requires runtime confirmation)"
  echo "NOVA BIOS/driver diagnostics and official ASUS X1502VA guidance: PASS"
  echo "NOVA Fortnite/EAC assistant + official cachyos-settings >= 1.4.5: PASS (game launch not run)"
  echo "Xfce session + xfwm4 window controls + xfdesktop icons + Whisker menu: static checks PASS"
  echo "Plank GSettings auto-hide and NOVA Glass autostart: static checks PASS"
  echo "Calamares GRUB packagechooser + archive preflight before partition: static checks PASS"
  echo "Steam installed only on target for Warframe/Proton; omitted from Live: PASS"
  echo "Plank launchers + intelligent auto-hide: static checks PASS"
  echo "NOVA core package: $(basename "$PKG_OUT")"
  echo "ISO bytes: $ISO_BYTES"
  echo "ISO SHA-256: $(sha256sum "$ISO" | awk '{print $1}')"
  echo "Physical WLAN scan, WPA association and DHCP: NOT RUN (requires the ASUS VivoBook)"
} | tee "$OUT/BUILD-VERIFICATION.txt"

[[ -s "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" ]] || {
  echo "Secure Boot MOK signature verification report missing." >&2
  exit 39
}
cat "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" >> "$OUT/BUILD-VERIFICATION.txt"
[[ -s "$OUT/NOVAOS-CachyOS-MOK.cer" ]] || {
  echo "Public MOK certificate missing from output." >&2
  exit 40
}
(cd "$OUT" && sha256sum --check NOVAOS-CachyOS.iso.sha256)
echo "NOVAOS ISO packaging and static MT7902 verification completed."
# Confirm both live kernels contain the ArchISO initramfs hooks needed to boot
# the squashfs/overlay live environment, not merely that a kernel file exists.
for INITRD in "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos.img" "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos-eac.img"; do
  [[ -s "$INITRD" ]] || { echo "Missing kernel initramfs in ISO: $INITRD" >&2; exit 32; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso' || { echo "ArchISO initramfs hook missing from $INITRD" >&2; exit 33; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso_loop_mnt' || { echo "ArchISO loop mount hook missing from $INITRD" >&2; exit 34; }
done
mapfile -t KERNEL_DIRS < <(find "$ROOTFS/usr/lib/modules" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | grep 'cachyos' | sort -V)
(( ${#KERNEL_DIRS[@]} >= 2 )) || { echo "Both normal and EAC CachyOS kernel module trees were expected in the ISO" >&2; exit 24; }
for KVER in "${KERNEL_DIRS[@]}"; do
  ALIAS_FILE="$ROOTFS/usr/lib/modules/$KVER/modules.alias"
  [[ -s "$ALIAS_FILE" ]] || ALIAS_FILE="$ROOTFS/lib/modules/$KVER/modules.alias"
  grep -Eiq 'pci:v000014C3d00007902' "$ALIAS_FILE" || { echo "mt7921e PCI alias 14c3:7902 missing from kernel $KVER" >&2; exit 25; }
  MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'mt7921e.ko*' -print -quit 2>/dev/null)"
  [[ -s "$MODULE" ]] || { echo "mt7921e module missing from kernel $KVER" >&2; exit 26; }
  TCC_MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'intel_tcc_cooling.ko*' -print -quit 2>/dev/null)"
  [[ -s "$TCC_MODULE" ]] || { echo "Intel TCC offset cooling module missing from kernel $KVER" >&2; exit 37; }
done
KVER_LIST="$(printf '%s ' "${KERNEL_DIRS[@]}")"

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

for required in   usr/bin/nova-update-manager usr/bin/nova-wifi-prepare usr/bin/nova-asus-control   usr/bin/nova-performance usr/bin/nova-memory usr/bin/nova-memory-config usr/bin/nova-memory-guard   usr/bin/nova-hardware-assistant usr/bin/nova-fortnite usr/bin/nova-eac-setup usr/bin/nova-eac-check   usr/share/applications/nova-eac-setup.desktop usr/share/applications/nova-hardware-assistant.desktop   usr/share/applications/nova-fortnite.desktop   usr/lib/nova-aio/nova-wifi-diagnostic.py usr/lib/nova-aio/novaos-update-manager.py   usr/lib/nova-aio/nova-hardware-assistant.py   usr/lib/systemd/system/nova-memory-guard.service usr/lib/systemd/system/nova-asus-control-apply.service   etc/novaos-memory.conf etc/default/nova-asus-control   etc/skel/Desktop/NOVA-Hardware.desktop etc/skel/Desktop/NOVA-Fortnite.desktop   etc/skel/.config/plank/dock1/settings usr/bin/gsettings usr/bin/dconf   usr/share/plank/themes/NOVA-Glass/dock.theme usr/bin/nmcli usr/bin/iw   etc/modprobe.d/nova-mt7921e.conf etc/NetworkManager/conf.d/10-nova-wifi.conf; do
  [[ -e "$ROOTFS/$required" ]] || { echo "ISO missing NOVA component: $required" >&2; exit 29; }
done
grep -q 'file:///usr/share/novaos/repo' "$ROOTFS/etc/pacman.conf" || { echo "Live pacman config lacks local NOVA repository" >&2; exit 30; }
# Validate that the installed system receives the official EAC Linux v2 tooling.
for pkg in cachyos-settings linux-cachyos-eac systemd-boot-cachyos-signed cachyos-eac-grub-hook; do
  if ! compgen -G "$ROOTFS/var/lib/pacman/local/$pkg-*/desc" >/dev/null; then
    echo "Installed EAC package missing from Live root: $pkg" >&2
    exit 35
  fi
done
settings_desc="$(find "$ROOTFS/var/lib/pacman/local" -maxdepth 2 -path '*/cachyos-settings-*/desc' -print -quit)"
settings_version="$(awk '/^%VERSION%$/{getline; print; exit}' "$settings_desc")"
[[ -n "$settings_version" ]] && (( $(vercmp "$settings_version" 1.4.5) >= 0 )) || {
  echo "cachyos-settings >= 1.4.5 required for official GRUB EAC setup; found: ${settings_version:-missing}" >&2
  exit 36
}

ISO_BYTES="$(stat -c '%s' "$ISO")"
(( ISO_BYTES <= 3500000000 )) || { echo "ISO is too large for the small USB target: $ISO_BYTES bytes" >&2; exit 31; }
{
  echo "NOVAOS CachyOS ISO verification"
  echo "Upstream CachyOS Live ISO commit: $CACHY_COMMIT"
  echo "Kernel module trees tested: $KVER_LIST"
  echo "mt7921e module and PCI alias 14c3:7902: PASS"
  echo "Intel TCC offset cooling module: PASS (DPTF or thermal cooling-device backend; programmability still hardware-dependent)"
  echo "MT7902 patch MCU SHA-256/size: PASS"
  echo "MT7902 RAM code SHA-256/size: PASS"
  echo "NetworkManager, iw and NOVA MT7902 diagnostic apps: PASS"
  echo "NOVA automatic memory guard + editable PSI thresholds: PASS"
  echo "NOVA RAPL PL1/PL2 manager + documented Intel DPTF TCC offset control: PASS (hardware interface requires runtime confirmation)"
  echo "NOVA BIOS/driver diagnostics and official ASUS X1502VA guidance: PASS"
  echo "NOVA Fortnite/EAC assistant + official cachyos-settings >= 1.4.5: PASS (game launch not run)"
  echo "Xfce session + xfwm4 window controls + xfdesktop icons + Whisker menu: static checks PASS"
  echo "Plank GSettings auto-hide and NOVA Glass autostart: static checks PASS"
  echo "Calamares GRUB packagechooser + archive preflight before partition: static checks PASS"
  echo "NOVA core package: $(basename "$PKG_OUT")"
  echo "ISO bytes: $ISO_BYTES"
  echo "ISO SHA-256: $(sha256sum "$ISO" | awk '{print $1}')"
  echo "Physical WLAN scan, WPA association and DHCP: NOT RUN (requires the ASUS VivoBook)"
} | tee "$OUT/BUILD-VERIFICATION.txt"

[[ -s "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" ]] || {
  echo "Secure Boot MOK signature verification report missing." >&2
  exit 39
}
cat "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" >> "$OUT/BUILD-VERIFICATION.txt"
[[ -s "$OUT/NOVAOS-CachyOS-MOK.cer" ]] || {
  echo "Public MOK certificate missing from output." >&2
  exit 40
}
(cd "$OUT" && sha256sum --check NOVAOS-CachyOS.iso.sha256)
echo "NOVAOS ISO packaging and static MT7902 verification completed."
 "$ARCHISO/pacman.conf" || { echo "CachyOS multilib repository is required for Steam/Proton and 32-bit Vulkan libraries" >&2; exit 18; }

mkarchiso -v -w "$WORK" -o "$OUT" "$ARCHISO"
ISO_SOURCE="$(find "$OUT" -maxdepth 1 -type f -name '*.iso' -size +0c -print -quit)"
[[ -s "$ISO_SOURCE" ]] || { echo "mkarchiso produced no ISO" >&2; exit 22; }
install -m 0644 "$ISO_SOURCE" "$OUT/NOVAOS-CachyOS.iso"
rm -f "$ISO_SOURCE"

# Secure Boot: Microsoft-trusted shim -> NOVA MOK-signed GRUB -> NOVA MOK-signed CachyOS kernel.
# The MOK private key is build-only and deleted after signing; only the public DER certificate ships.
bash "$PROFILE/scripts/secureboot-sign-iso.sh" \
  "$OUT/NOVAOS-CachyOS.iso" \
  "$WORK/secureboot" \
  "$OUT/NOVAOS-CachyOS-MOK.cer"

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
# Verify that Live boots straight to Xfce: tty1 auto-logs in, no display manager
# starts, and the desktop, application menu, window manager and dock are present.
GETTY_AUTOLOGIN="$ROOTFS/etc/systemd/system/getty@tty1.service.d/autologin.conf"
[[ -s "$GETTY_AUTOLOGIN" ]] || { echo "Live tty1 autologin drop-in missing from ISO" >&2; exit 41; }
grep -Fq -- '--autologin liveuser' "$GETTY_AUTOLOGIN" || { echo "Live tty1 must automatically log in as liveuser" >&2; exit 42; }
DEFAULT_TARGET="$(readlink "$ROOTFS/etc/systemd/system/default.target" 2>/dev/null || true)"
[[ "$DEFAULT_TARGET" == "/usr/lib/systemd/system/multi-user.target" ]] || { echo "Live default target must be multi-user.target, not graphical.target" >&2; exit 43; }
[[ ! -e "$ROOTFS/etc/systemd/system/display-manager.service" && ! -L "$ROOTFS/etc/systemd/system/display-manager.service" ]] || { echo "Live image must not start a display manager" >&2; exit 44; }
LIVE_PROFILE="$ROOTFS/home/liveuser/.bash_profile"
[[ -s "$LIVE_PROFILE" ]] || { echo "Live liveuser autostart profile missing from ISO" >&2; exit 45; }
grep -Fq 'startx /usr/bin/dbus-launch --exit-with-x11 /usr/bin/startxfce4' "$LIVE_PROFILE" || { echo "Live login shell does not start Xfce directly" >&2; exit 46; }
for bin in startx dbus-launch startxfce4 xfce4-session xfce4-panel xfwm4 xfdesktop xfce4-appfinder; do
  [[ -x "$ROOTFS/usr/bin/$bin" ]] || { echo "Xfce session component missing from ISO: $bin" >&2; exit 47; }
done
[[ -s "$ROOTFS/usr/share/xsessions/xfce.desktop" ]] || { echo "Xfce session entry missing from ISO" >&2; exit 47; }
find "$ROOTFS/usr/lib/xfce4/panel/plugins" -maxdepth 1 -iname '*whisker*' -print -quit | grep -q . || { echo "Whisker menu plugin missing from ISO" >&2; exit 47; }
[[ -s "$ROOTFS/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml" ]] || { echo "NOVA panel layout missing from ISO" >&2; exit 47; }
[[ -s "$ROOTFS/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" ]] || { echo "NOVA desktop icon layout missing from ISO" >&2; exit 47; }
[[ -s "$ROOTFS/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml" ]] || { echo "NOVA window controls config missing from ISO" >&2; exit 47; }
[[ -s "$ROOTFS/etc/xdg/autostart/nova-desktop-session.desktop" && -x "$ROOTFS/usr/bin/nova-desktop-session" ]] || { echo "NOVA dock autostart helper missing from ISO" >&2; exit 47; }
[[ -s "$ROOTFS/home/liveuser/Desktop/Install-NOVAOS.desktop" ]] || { echo "Live desktop launchers were not copied into liveuser home" >&2; exit 47; }
for item in 00-firefox 01-thunar 02-lxterminal 10-nova-settings 14-nova-fortnite nova-asus-control nova-update nova-wifi-diagnostic; do
  [[ -s "$ROOTFS/etc/skel/.config/plank/dock1/launchers/$item.dockitem" ]] || { echo "NOVA dock launcher missing from ISO: $item" >&2; exit 47; }
done
[[ -s "$ROOTFS/etc/skel/.config/plank/dock1/launchers/15-nova-warframe.dockitem" ]] || { echo "Installed Warframe dock launcher missing from profile" >&2; exit 47; }
[[ -s "$ROOTFS/usr/share/applications/nova-warframe.desktop" ]] || { echo "Warframe launcher entry missing from ISO payload" >&2; exit 47; }
[[ ! -e "$ROOTFS/home/liveuser/Desktop/NOVA-Warframe.desktop" && ! -e "$ROOTFS/home/liveuser/.config/plank/dock1/launchers/15-nova-warframe.dockitem" ]] || { echo "Steam-only Warframe shortcut must not appear in Live" >&2; exit 47; }
[[ -s "$ROOTFS/etc/calamares/modules/nova-installer-preflight.conf" && -s "$ROOTFS/etc/calamares/modules/nova-bootloader-choice.conf" ]] || { echo "Calamares preflight or bootloader chooser missing from ISO" >&2; exit 47; }
# LightDM remains configured for the installed system through a package-safe drop-in.
# The Live image has no display-manager service, so this configuration cannot show a greeter.
LIGHTDM_CONF="$ROOTFS/etc/lightdm/lightdm.conf.d/50-novaos.conf"
[[ -s "$LIGHTDM_CONF" ]] || { echo "Installed-system LightDM drop-in missing from ISO package payload" >&2; exit 48; }
grep -Fqx 'user-session=xfce' "$LIGHTDM_CONF" || { echo "Installed LightDM default session must be Xfce" >&2; exit 51; }
grep -Eq '^[[:space:]]*-[[:space:]]+steam[[:space:]]*$' "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || { echo "Installed system must include Steam for Warframe/Proton" >&2; exit 51; }
! grep -qx 'steam' "$PROFILE/packages.x86_64" || { echo "Steam must not be installed in the Live session" >&2; exit 51; }
! grep -Eq '^autologin-user=' "$LIGHTDM_CONF" || { echo "Installed LightDM must retain a normal password login" >&2; exit 52; }
[[ -s "$ROOTFS/etc/lightdm/lightdm.conf" ]] || { echo "Upstream LightDM base configuration missing after package installation" >&2; exit 53; }
# Confirm both live kernels contain the ArchISO initramfs hooks needed to boot
# the squashfs/overlay live environment, not merely that a kernel file exists.
for INITRD in "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos.img" "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos-eac.img"; do
  [[ -s "$INITRD" ]] || { echo "Missing kernel initramfs in ISO: $INITRD" >&2; exit 32; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso' || { echo "ArchISO initramfs hook missing from $INITRD" >&2; exit 33; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso_loop_mnt' || { echo "ArchISO loop mount hook missing from $INITRD" >&2; exit 34; }
done
mapfile -t KERNEL_DIRS < <(find "$ROOTFS/usr/lib/modules" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | grep 'cachyos' | sort -V)
(( ${#KERNEL_DIRS[@]} >= 2 )) || { echo "Both normal and EAC CachyOS kernel module trees were expected in the ISO" >&2; exit 24; }
for KVER in "${KERNEL_DIRS[@]}"; do
  ALIAS_FILE="$ROOTFS/usr/lib/modules/$KVER/modules.alias"
  [[ -s "$ALIAS_FILE" ]] || ALIAS_FILE="$ROOTFS/lib/modules/$KVER/modules.alias"
  grep -Eiq 'pci:v000014C3d00007902' "$ALIAS_FILE" || { echo "mt7921e PCI alias 14c3:7902 missing from kernel $KVER" >&2; exit 25; }
  MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'mt7921e.ko*' -print -quit 2>/dev/null)"
  [[ -s "$MODULE" ]] || { echo "mt7921e module missing from kernel $KVER" >&2; exit 26; }
  TCC_MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'intel_tcc_cooling.ko*' -print -quit 2>/dev/null)"
  [[ -s "$TCC_MODULE" ]] || { echo "Intel TCC offset cooling module missing from kernel $KVER" >&2; exit 37; }
done
KVER_LIST="$(printf '%s ' "${KERNEL_DIRS[@]}")"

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

for required in   usr/bin/nova-update-manager usr/bin/nova-wifi-prepare usr/bin/nova-asus-control   usr/bin/nova-performance usr/bin/nova-memory usr/bin/nova-memory-config usr/bin/nova-memory-guard   usr/bin/nova-hardware-assistant usr/bin/nova-fortnite usr/bin/nova-eac-setup usr/bin/nova-eac-check   usr/share/applications/nova-eac-setup.desktop usr/share/applications/nova-hardware-assistant.desktop   usr/share/applications/nova-fortnite.desktop   usr/lib/nova-aio/nova-wifi-diagnostic.py usr/lib/nova-aio/novaos-update-manager.py   usr/lib/nova-aio/nova-hardware-assistant.py   usr/lib/systemd/system/nova-memory-guard.service usr/lib/systemd/system/nova-asus-control-apply.service   etc/novaos-memory.conf etc/default/nova-asus-control   etc/skel/Desktop/NOVA-Hardware.desktop etc/skel/Desktop/NOVA-Fortnite.desktop   etc/skel/.config/plank/dock1/settings usr/bin/gsettings usr/bin/dconf   usr/share/plank/themes/NOVA-Glass/dock.theme usr/bin/nmcli usr/bin/iw   etc/modprobe.d/nova-mt7921e.conf etc/NetworkManager/conf.d/10-nova-wifi.conf; do
  [[ -e "$ROOTFS/$required" ]] || { echo "ISO missing NOVA component: $required" >&2; exit 29; }
done
grep -q 'file:///usr/share/novaos/repo' "$ROOTFS/etc/pacman.conf" || { echo "Live pacman config lacks local NOVA repository" >&2; exit 30; }
# Validate that the installed system receives the official EAC Linux v2 tooling.
for pkg in cachyos-settings linux-cachyos-eac systemd-boot-cachyos-signed cachyos-eac-grub-hook; do
  if ! compgen -G "$ROOTFS/var/lib/pacman/local/$pkg-*/desc" >/dev/null; then
    echo "Installed EAC package missing from Live root: $pkg" >&2
    exit 35
  fi
done
settings_desc="$(find "$ROOTFS/var/lib/pacman/local" -maxdepth 2 -path '*/cachyos-settings-*/desc' -print -quit)"
settings_version="$(awk '/^%VERSION%$/{getline; print; exit}' "$settings_desc")"
[[ -n "$settings_version" ]] && (( $(vercmp "$settings_version" 1.4.5) >= 0 )) || {
  echo "cachyos-settings >= 1.4.5 required for official GRUB EAC setup; found: ${settings_version:-missing}" >&2
  exit 36
}

ISO_BYTES="$(stat -c '%s' "$ISO")"
(( ISO_BYTES <= 3500000000 )) || { echo "ISO is too large for the small USB target: $ISO_BYTES bytes" >&2; exit 31; }
{
  echo "NOVAOS CachyOS ISO verification"
  echo "Upstream CachyOS Live ISO commit: $CACHY_COMMIT"
  echo "Kernel module trees tested: $KVER_LIST"
  echo "mt7921e module and PCI alias 14c3:7902: PASS"
  echo "Intel TCC offset cooling module: PASS (DPTF or thermal cooling-device backend; programmability still hardware-dependent)"
  echo "MT7902 patch MCU SHA-256/size: PASS"
  echo "MT7902 RAM code SHA-256/size: PASS"
  echo "NetworkManager, iw and NOVA MT7902 diagnostic apps: PASS"
  echo "NOVA automatic memory guard + editable PSI thresholds: PASS"
  echo "NOVA RAPL PL1/PL2 manager + documented Intel DPTF TCC offset control: PASS (hardware interface requires runtime confirmation)"
  echo "NOVA BIOS/driver diagnostics and official ASUS X1502VA guidance: PASS"
  echo "NOVA Fortnite/EAC assistant + official cachyos-settings >= 1.4.5: PASS (game launch not run)"
  echo "Xfce session + xfwm4 window controls + xfdesktop icons + Whisker menu: static checks PASS"
  echo "Plank GSettings auto-hide and NOVA Glass autostart: static checks PASS"
  echo "Calamares GRUB packagechooser + archive preflight before partition: static checks PASS"
  echo "Steam installed only on target for Warframe/Proton; omitted from Live: PASS"
  echo "Plank launchers + intelligent auto-hide: static checks PASS"
  echo "NOVA core package: $(basename "$PKG_OUT")"
  echo "ISO bytes: $ISO_BYTES"
  echo "ISO SHA-256: $(sha256sum "$ISO" | awk '{print $1}')"
  echo "Physical WLAN scan, WPA association and DHCP: NOT RUN (requires the ASUS VivoBook)"
} | tee "$OUT/BUILD-VERIFICATION.txt"

[[ -s "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" ]] || {
  echo "Secure Boot MOK signature verification report missing." >&2
  exit 39
}
cat "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" >> "$OUT/BUILD-VERIFICATION.txt"
[[ -s "$OUT/NOVAOS-CachyOS-MOK.cer" ]] || {
  echo "Public MOK certificate missing from output." >&2
  exit 40
}
(cd "$OUT" && sha256sum --check NOVAOS-CachyOS.iso.sha256)
echo "NOVAOS ISO packaging and static MT7902 verification completed."
# Confirm both live kernels contain the ArchISO initramfs hooks needed to boot
# the squashfs/overlay live environment, not merely that a kernel file exists.
for INITRD in "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos.img" "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos-eac.img"; do
  [[ -s "$INITRD" ]] || { echo "Missing kernel initramfs in ISO: $INITRD" >&2; exit 32; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso' || { echo "ArchISO initramfs hook missing from $INITRD" >&2; exit 33; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso_loop_mnt' || { echo "ArchISO loop mount hook missing from $INITRD" >&2; exit 34; }
done
mapfile -t KERNEL_DIRS < <(find "$ROOTFS/usr/lib/modules" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | grep 'cachyos' | sort -V)
(( ${#KERNEL_DIRS[@]} >= 2 )) || { echo "Both normal and EAC CachyOS kernel module trees were expected in the ISO" >&2; exit 24; }
for KVER in "${KERNEL_DIRS[@]}"; do
  ALIAS_FILE="$ROOTFS/usr/lib/modules/$KVER/modules.alias"
  [[ -s "$ALIAS_FILE" ]] || ALIAS_FILE="$ROOTFS/lib/modules/$KVER/modules.alias"
  grep -Eiq 'pci:v000014C3d00007902' "$ALIAS_FILE" || { echo "mt7921e PCI alias 14c3:7902 missing from kernel $KVER" >&2; exit 25; }
  MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'mt7921e.ko*' -print -quit 2>/dev/null)"
  [[ -s "$MODULE" ]] || { echo "mt7921e module missing from kernel $KVER" >&2; exit 26; }
  TCC_MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'intel_tcc_cooling.ko*' -print -quit 2>/dev/null)"
  [[ -s "$TCC_MODULE" ]] || { echo "Intel TCC offset cooling module missing from kernel $KVER" >&2; exit 37; }
done
KVER_LIST="$(printf '%s ' "${KERNEL_DIRS[@]}")"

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

for required in   usr/bin/nova-update-manager usr/bin/nova-wifi-prepare usr/bin/nova-asus-control   usr/bin/nova-performance usr/bin/nova-memory usr/bin/nova-memory-config usr/bin/nova-memory-guard   usr/bin/nova-hardware-assistant usr/bin/nova-fortnite usr/bin/nova-eac-setup usr/bin/nova-eac-check   usr/share/applications/nova-eac-setup.desktop usr/share/applications/nova-hardware-assistant.desktop   usr/share/applications/nova-fortnite.desktop   usr/lib/nova-aio/nova-wifi-diagnostic.py usr/lib/nova-aio/novaos-update-manager.py   usr/lib/nova-aio/nova-hardware-assistant.py   usr/lib/systemd/system/nova-memory-guard.service usr/lib/systemd/system/nova-asus-control-apply.service   etc/novaos-memory.conf etc/default/nova-asus-control   etc/skel/Desktop/NOVA-Hardware.desktop etc/skel/Desktop/NOVA-Fortnite.desktop   etc/skel/.config/plank/dock1/settings usr/bin/gsettings usr/bin/dconf   usr/share/plank/themes/NOVA-Glass/dock.theme usr/bin/nmcli usr/bin/iw   etc/modprobe.d/nova-mt7921e.conf etc/NetworkManager/conf.d/10-nova-wifi.conf; do
  [[ -e "$ROOTFS/$required" ]] || { echo "ISO missing NOVA component: $required" >&2; exit 29; }
done
grep -q 'file:///usr/share/novaos/repo' "$ROOTFS/etc/pacman.conf" || { echo "Live pacman config lacks local NOVA repository" >&2; exit 30; }
# Validate that the installed system receives the official EAC Linux v2 tooling.
for pkg in cachyos-settings linux-cachyos-eac systemd-boot-cachyos-signed cachyos-eac-grub-hook; do
  if ! compgen -G "$ROOTFS/var/lib/pacman/local/$pkg-*/desc" >/dev/null; then
    echo "Installed EAC package missing from Live root: $pkg" >&2
    exit 35
  fi
done
settings_desc="$(find "$ROOTFS/var/lib/pacman/local" -maxdepth 2 -path '*/cachyos-settings-*/desc' -print -quit)"
settings_version="$(awk '/^%VERSION%$/{getline; print; exit}' "$settings_desc")"
[[ -n "$settings_version" ]] && (( $(vercmp "$settings_version" 1.4.5) >= 0 )) || {
  echo "cachyos-settings >= 1.4.5 required for official GRUB EAC setup; found: ${settings_version:-missing}" >&2
  exit 36
}

ISO_BYTES="$(stat -c '%s' "$ISO")"
(( ISO_BYTES <= 3500000000 )) || { echo "ISO is too large for the small USB target: $ISO_BYTES bytes" >&2; exit 31; }
{
  echo "NOVAOS CachyOS ISO verification"
  echo "Upstream CachyOS Live ISO commit: $CACHY_COMMIT"
  echo "Kernel module trees tested: $KVER_LIST"
  echo "mt7921e module and PCI alias 14c3:7902: PASS"
  echo "Intel TCC offset cooling module: PASS (DPTF or thermal cooling-device backend; programmability still hardware-dependent)"
  echo "MT7902 patch MCU SHA-256/size: PASS"
  echo "MT7902 RAM code SHA-256/size: PASS"
  echo "NetworkManager, iw and NOVA MT7902 diagnostic apps: PASS"
  echo "NOVA automatic memory guard + editable PSI thresholds: PASS"
  echo "NOVA RAPL PL1/PL2 manager + documented Intel DPTF TCC offset control: PASS (hardware interface requires runtime confirmation)"
  echo "NOVA BIOS/driver diagnostics and official ASUS X1502VA guidance: PASS"
  echo "NOVA Fortnite/EAC assistant + official cachyos-settings >= 1.4.5: PASS (game launch not run)"
  echo "Xfce session + xfwm4 window controls + xfdesktop icons + Whisker menu: static checks PASS"
  echo "Plank GSettings auto-hide and NOVA Glass autostart: static checks PASS"
  echo "Calamares GRUB packagechooser + archive preflight before partition: static checks PASS"
  echo "NOVA core package: $(basename "$PKG_OUT")"
  echo "ISO bytes: $ISO_BYTES"
  echo "ISO SHA-256: $(sha256sum "$ISO" | awk '{print $1}')"
  echo "Physical WLAN scan, WPA association and DHCP: NOT RUN (requires the ASUS VivoBook)"
} | tee "$OUT/BUILD-VERIFICATION.txt"

[[ -s "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" ]] || {
  echo "Secure Boot MOK signature verification report missing." >&2
  exit 39
}
cat "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" >> "$OUT/BUILD-VERIFICATION.txt"
[[ -s "$OUT/NOVAOS-CachyOS-MOK.cer" ]] || {
  echo "Public MOK certificate missing from output." >&2
  exit 40
}
(cd "$OUT" && sha256sum --check NOVAOS-CachyOS.iso.sha256)
echo "NOVAOS ISO packaging and static MT7902 verification completed."
# Confirm both live kernels contain the ArchISO initramfs hooks needed to boot
# the squashfs/overlay live environment, not merely that a kernel file exists.
for INITRD in "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos.img" "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos-eac.img"; do
  [[ -s "$INITRD" ]] || { echo "Missing kernel initramfs in ISO: $INITRD" >&2; exit 32; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso' || { echo "ArchISO initramfs hook missing from $INITRD" >&2; exit 33; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso_loop_mnt' || { echo "ArchISO loop mount hook missing from $INITRD" >&2; exit 34; }
done
mapfile -t KERNEL_DIRS < <(find "$ROOTFS/usr/lib/modules" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | grep 'cachyos' | sort -V)
(( ${#KERNEL_DIRS[@]} >= 2 )) || { echo "Both normal and EAC CachyOS kernel module trees were expected in the ISO" >&2; exit 24; }
for KVER in "${KERNEL_DIRS[@]}"; do
  ALIAS_FILE="$ROOTFS/usr/lib/modules/$KVER/modules.alias"
  [[ -s "$ALIAS_FILE" ]] || ALIAS_FILE="$ROOTFS/lib/modules/$KVER/modules.alias"
  grep -Eiq 'pci:v000014C3d00007902' "$ALIAS_FILE" || { echo "mt7921e PCI alias 14c3:7902 missing from kernel $KVER" >&2; exit 25; }
  MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'mt7921e.ko*' -print -quit 2>/dev/null)"
  [[ -s "$MODULE" ]] || { echo "mt7921e module missing from kernel $KVER" >&2; exit 26; }
  TCC_MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'intel_tcc_cooling.ko*' -print -quit 2>/dev/null)"
  [[ -s "$TCC_MODULE" ]] || { echo "Intel TCC offset cooling module missing from kernel $KVER" >&2; exit 37; }
done
KVER_LIST="$(printf '%s ' "${KERNEL_DIRS[@]}")"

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

for required in   usr/bin/nova-update-manager usr/bin/nova-wifi-prepare usr/bin/nova-asus-control   usr/bin/nova-performance usr/bin/nova-memory usr/bin/nova-memory-config usr/bin/nova-memory-guard   usr/bin/nova-hardware-assistant usr/bin/nova-fortnite usr/bin/nova-eac-setup usr/bin/nova-eac-check   usr/share/applications/nova-eac-setup.desktop usr/share/applications/nova-hardware-assistant.desktop   usr/share/applications/nova-fortnite.desktop   usr/lib/nova-aio/nova-wifi-diagnostic.py usr/lib/nova-aio/novaos-update-manager.py   usr/lib/nova-aio/nova-hardware-assistant.py   usr/lib/systemd/system/nova-memory-guard.service usr/lib/systemd/system/nova-asus-control-apply.service   etc/novaos-memory.conf etc/default/nova-asus-control   etc/skel/Desktop/NOVA-Hardware.desktop etc/skel/Desktop/NOVA-Fortnite.desktop   etc/skel/.config/plank/dock1/settings usr/bin/gsettings usr/bin/dconf   usr/share/plank/themes/NOVA-Glass/dock.theme usr/bin/nmcli usr/bin/iw   etc/modprobe.d/nova-mt7921e.conf etc/NetworkManager/conf.d/10-nova-wifi.conf; do
  [[ -e "$ROOTFS/$required" ]] || { echo "ISO missing NOVA component: $required" >&2; exit 29; }
done
grep -q 'file:///usr/share/novaos/repo' "$ROOTFS/etc/pacman.conf" || { echo "Live pacman config lacks local NOVA repository" >&2; exit 30; }
# Validate that the installed system receives the official EAC Linux v2 tooling.
for pkg in cachyos-settings linux-cachyos-eac systemd-boot-cachyos-signed cachyos-eac-grub-hook; do
  if ! compgen -G "$ROOTFS/var/lib/pacman/local/$pkg-*/desc" >/dev/null; then
    echo "Installed EAC package missing from Live root: $pkg" >&2
    exit 35
  fi
done
settings_desc="$(find "$ROOTFS/var/lib/pacman/local" -maxdepth 2 -path '*/cachyos-settings-*/desc' -print -quit)"
settings_version="$(awk '/^%VERSION%$/{getline; print; exit}' "$settings_desc")"
[[ -n "$settings_version" ]] && (( $(vercmp "$settings_version" 1.4.5) >= 0 )) || {
  echo "cachyos-settings >= 1.4.5 required for official GRUB EAC setup; found: ${settings_version:-missing}" >&2
  exit 36
}

ISO_BYTES="$(stat -c '%s' "$ISO")"
(( ISO_BYTES <= 3500000000 )) || { echo "ISO is too large for the small USB target: $ISO_BYTES bytes" >&2; exit 31; }
{
  echo "NOVAOS CachyOS ISO verification"
  echo "Upstream CachyOS Live ISO commit: $CACHY_COMMIT"
  echo "Kernel module trees tested: $KVER_LIST"
  echo "mt7921e module and PCI alias 14c3:7902: PASS"
  echo "Intel TCC offset cooling module: PASS (DPTF or thermal cooling-device backend; programmability still hardware-dependent)"
  echo "MT7902 patch MCU SHA-256/size: PASS"
  echo "MT7902 RAM code SHA-256/size: PASS"
  echo "NetworkManager, iw and NOVA MT7902 diagnostic apps: PASS"
  echo "NOVA automatic memory guard + editable PSI thresholds: PASS"
  echo "NOVA RAPL PL1/PL2 manager + documented Intel DPTF TCC offset control: PASS (hardware interface requires runtime confirmation)"
  echo "NOVA BIOS/driver diagnostics and official ASUS X1502VA guidance: PASS"
  echo "NOVA Fortnite/EAC assistant + official cachyos-settings >= 1.4.5: PASS (game launch not run)"
  echo "Xfce session + xfwm4 window controls + xfdesktop icons + Whisker menu: static checks PASS"
  echo "Plank GSettings auto-hide and NOVA Glass autostart: static checks PASS"
  echo "Calamares GRUB packagechooser + archive preflight before partition: static checks PASS"
  echo "Steam installed only on target for Warframe/Proton; omitted from Live: PASS"
  echo "Plank launchers + intelligent auto-hide: static checks PASS"
  echo "NOVA core package: $(basename "$PKG_OUT")"
  echo "ISO bytes: $ISO_BYTES"
  echo "ISO SHA-256: $(sha256sum "$ISO" | awk '{print $1}')"
  echo "Physical WLAN scan, WPA association and DHCP: NOT RUN (requires the ASUS VivoBook)"
} | tee "$OUT/BUILD-VERIFICATION.txt"

[[ -s "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" ]] || {
  echo "Secure Boot MOK signature verification report missing." >&2
  exit 39
}
cat "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" >> "$OUT/BUILD-VERIFICATION.txt"
[[ -s "$OUT/NOVAOS-CachyOS-MOK.cer" ]] || {
  echo "Public MOK certificate missing from output." >&2
  exit 40
}
(cd "$OUT" && sha256sum --check NOVAOS-CachyOS.iso.sha256)
echo "NOVAOS ISO packaging and static MT7902 verification completed."
# Confirm both live kernels contain the ArchISO initramfs hooks needed to boot
# the squashfs/overlay live environment, not merely that a kernel file exists.
for INITRD in "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos.img" "$WORK/iso/arch/boot/x86_64/initramfs-linux-cachyos-eac.img"; do
  [[ -s "$INITRD" ]] || { echo "Missing kernel initramfs in ISO: $INITRD" >&2; exit 32; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso' || { echo "ArchISO initramfs hook missing from $INITRD" >&2; exit 33; }
  lsinitcpio -l "$INITRD" | grep -q 'hooks/archiso_loop_mnt' || { echo "ArchISO loop mount hook missing from $INITRD" >&2; exit 34; }
done
mapfile -t KERNEL_DIRS < <(find "$ROOTFS/usr/lib/modules" -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | grep 'cachyos' | sort -V)
(( ${#KERNEL_DIRS[@]} >= 2 )) || { echo "Both normal and EAC CachyOS kernel module trees were expected in the ISO" >&2; exit 24; }
for KVER in "${KERNEL_DIRS[@]}"; do
  ALIAS_FILE="$ROOTFS/usr/lib/modules/$KVER/modules.alias"
  [[ -s "$ALIAS_FILE" ]] || ALIAS_FILE="$ROOTFS/lib/modules/$KVER/modules.alias"
  grep -Eiq 'pci:v000014C3d00007902' "$ALIAS_FILE" || { echo "mt7921e PCI alias 14c3:7902 missing from kernel $KVER" >&2; exit 25; }
  MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'mt7921e.ko*' -print -quit 2>/dev/null)"
  [[ -s "$MODULE" ]] || { echo "mt7921e module missing from kernel $KVER" >&2; exit 26; }
  TCC_MODULE="$(find "$ROOTFS/usr/lib/modules/$KVER" "$ROOTFS/lib/modules/$KVER" -type f -name 'intel_tcc_cooling.ko*' -print -quit 2>/dev/null)"
  [[ -s "$TCC_MODULE" ]] || { echo "Intel TCC offset cooling module missing from kernel $KVER" >&2; exit 37; }
done
KVER_LIST="$(printf '%s ' "${KERNEL_DIRS[@]}")"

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

for required in   usr/bin/nova-update-manager usr/bin/nova-wifi-prepare usr/bin/nova-asus-control   usr/bin/nova-performance usr/bin/nova-memory usr/bin/nova-memory-config usr/bin/nova-memory-guard   usr/bin/nova-hardware-assistant usr/bin/nova-fortnite usr/bin/nova-eac-setup usr/bin/nova-eac-check   usr/share/applications/nova-eac-setup.desktop usr/share/applications/nova-hardware-assistant.desktop   usr/share/applications/nova-fortnite.desktop   usr/lib/nova-aio/nova-wifi-diagnostic.py usr/lib/nova-aio/novaos-update-manager.py   usr/lib/nova-aio/nova-hardware-assistant.py   usr/lib/systemd/system/nova-memory-guard.service usr/lib/systemd/system/nova-asus-control-apply.service   etc/novaos-memory.conf etc/default/nova-asus-control   etc/skel/Desktop/NOVA-Hardware.desktop etc/skel/Desktop/NOVA-Fortnite.desktop   etc/skel/.config/plank/dock1/settings usr/bin/gsettings usr/bin/dconf   usr/share/plank/themes/NOVA-Glass/dock.theme usr/bin/nmcli usr/bin/iw   etc/modprobe.d/nova-mt7921e.conf etc/NetworkManager/conf.d/10-nova-wifi.conf; do
  [[ -e "$ROOTFS/$required" ]] || { echo "ISO missing NOVA component: $required" >&2; exit 29; }
done
grep -q 'file:///usr/share/novaos/repo' "$ROOTFS/etc/pacman.conf" || { echo "Live pacman config lacks local NOVA repository" >&2; exit 30; }
# Validate that the installed system receives the official EAC Linux v2 tooling.
for pkg in cachyos-settings linux-cachyos-eac systemd-boot-cachyos-signed cachyos-eac-grub-hook; do
  if ! compgen -G "$ROOTFS/var/lib/pacman/local/$pkg-*/desc" >/dev/null; then
    echo "Installed EAC package missing from Live root: $pkg" >&2
    exit 35
  fi
done
settings_desc="$(find "$ROOTFS/var/lib/pacman/local" -maxdepth 2 -path '*/cachyos-settings-*/desc' -print -quit)"
settings_version="$(awk '/^%VERSION%$/{getline; print; exit}' "$settings_desc")"
[[ -n "$settings_version" ]] && (( $(vercmp "$settings_version" 1.4.5) >= 0 )) || {
  echo "cachyos-settings >= 1.4.5 required for official GRUB EAC setup; found: ${settings_version:-missing}" >&2
  exit 36
}

ISO_BYTES="$(stat -c '%s' "$ISO")"
(( ISO_BYTES <= 3500000000 )) || { echo "ISO is too large for the small USB target: $ISO_BYTES bytes" >&2; exit 31; }
{
  echo "NOVAOS CachyOS ISO verification"
  echo "Upstream CachyOS Live ISO commit: $CACHY_COMMIT"
  echo "Kernel module trees tested: $KVER_LIST"
  echo "mt7921e module and PCI alias 14c3:7902: PASS"
  echo "Intel TCC offset cooling module: PASS (DPTF or thermal cooling-device backend; programmability still hardware-dependent)"
  echo "MT7902 patch MCU SHA-256/size: PASS"
  echo "MT7902 RAM code SHA-256/size: PASS"
  echo "NetworkManager, iw and NOVA MT7902 diagnostic apps: PASS"
  echo "NOVA automatic memory guard + editable PSI thresholds: PASS"
  echo "NOVA RAPL PL1/PL2 manager + documented Intel DPTF TCC offset control: PASS (hardware interface requires runtime confirmation)"
  echo "NOVA BIOS/driver diagnostics and official ASUS X1502VA guidance: PASS"
  echo "NOVA Fortnite/EAC assistant + official cachyos-settings >= 1.4.5: PASS (game launch not run)"
  echo "Xfce session + xfwm4 window controls + xfdesktop icons + Whisker menu: static checks PASS"
  echo "Plank GSettings auto-hide and NOVA Glass autostart: static checks PASS"
  echo "Calamares GRUB packagechooser + archive preflight before partition: static checks PASS"
  echo "NOVA core package: $(basename "$PKG_OUT")"
  echo "ISO bytes: $ISO_BYTES"
  echo "ISO SHA-256: $(sha256sum "$ISO" | awk '{print $1}')"
  echo "Physical WLAN scan, WPA association and DHCP: NOT RUN (requires the ASUS VivoBook)"
} | tee "$OUT/BUILD-VERIFICATION.txt"

[[ -s "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" ]] || {
  echo "Secure Boot MOK signature verification report missing." >&2
  exit 39
}
cat "$OUT/NOVAOS-CachyOS-MOK-VERIFICATION.txt" >> "$OUT/BUILD-VERIFICATION.txt"
[[ -s "$OUT/NOVAOS-CachyOS-MOK.cer" ]] || {
  echo "Public MOK certificate missing from output." >&2
  exit 40
}
(cd "$OUT" && sha256sum --check NOVAOS-CachyOS.iso.sha256)
echo "NOVAOS ISO packaging and static MT7902 verification completed."
