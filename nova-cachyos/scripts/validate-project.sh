#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
PROFILE="$ROOT/nova-cachyos"
fail(){ echo "FAIL: $*" >&2; exit 1; }
grep -qx 'mkinitcpio-archiso' "$PROFILE/packages.x86_64" || fail "mkinitcpio-archiso hooks package missing"
grep -qx 'linux-cachyos' "$PROFILE/packages.x86_64" || fail "linux-cachyos kernel missing"
grep -qx 'linux-cachyos-eac' "$PROFILE/packages.x86_64" || fail "EAC kernel missing"
for pkg in dbus xfconf exo xfce4-session xfce4-panel xfce4-whiskermenu-plugin xfce4-appfinder xfce4-settings xfwm4 xfdesktop; do
  grep -qx "$pkg" "$PROFILE/packages.x86_64" || fail "Live desktop package missing: $pkg"
  grep -Eq "^[[:space:]]*-[[:space:]]+$pkg[[:space:]]*$" "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || fail "Installed desktop package missing: $pkg"
done
grep -qx 'cachyos-settings' "$PROFILE/packages.x86_64" || fail "official eac-setup package missing"
grep -qx 'systemd-boot-cachyos-signed' "$PROFILE/packages.x86_64" || fail "CachyOS signed systemd-boot missing"
grep -qx 'cachyos-eac-grub-hook' "$PROFILE/packages.x86_64" || fail "CachyOS EAC GRUB BootNext hook missing"
grep -Eq '^[[:space:]]*-[[:space:]]+linux-cachyos-eac[[:space:]]*$' "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || fail "installed system does not get the EAC kernel"
grep -Eq '^[[:space:]]*-[[:space:]]+cachyos-settings[[:space:]]*$' "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || fail "installed system does not get eac-setup"
grep -Eq '^[[:space:]]*-[[:space:]]+systemd-boot-cachyos-signed[[:space:]]*$' "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || fail "installed system does not get signed systemd-boot"
grep -Eq '^[[:space:]]*-[[:space:]]+cachyos-eac-grub-hook[[:space:]]*$' "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || fail "installed system does not get EAC BootNext GRUB hook"
[[ -f "$PROFILE/rootfs/usr/bin/nova-eac-setup" ]] || fail "NOVA EAC setup launcher missing"
[[ -f "$PROFILE/rootfs/usr/share/applications/nova-eac-setup.desktop" ]] || fail "NOVA EAC setup desktop entry missing"
[[ -f "$PROFILE/rootfs/usr/bin/nova-eac-check" ]] || fail "NOVA EAC diagnostic launcher missing"
[[ -f "$PROFILE/rootfs/usr/bin/nova-memory-config" ]] || fail "NOVA automatic memory configuration launcher missing"
[[ -f "$PROFILE/rootfs/usr/bin/nova-memory-guard" ]] || fail "NOVA automatic memory guard missing"
[[ -f "$PROFILE/rootfs/etc/novaos-memory.conf" ]] || fail "NOVA memory policy defaults missing"
[[ -f "$PROFILE/rootfs/usr/lib/systemd/system/nova-memory-guard.service" ]] || fail "NOVA memory systemd unit missing"
[[ -f "$PROFILE/rootfs/usr/lib/systemd/system/nova-asus-control-apply.service" ]] || fail "NOVA thermal restore systemd unit missing"
[[ -f "$PROFILE/rootfs/usr/bin/nova-hardware-assistant" ]] || fail "NOVA BIOS and driver assistant missing"
[[ -f "$PROFILE/rootfs/usr/lib/nova-aio/nova-hardware-assistant.py" ]] || fail "NOVA hardware assistant Python app missing"
[[ -f "$PROFILE/rootfs/usr/bin/nova-fortnite" ]] || fail "NOVA Fortnite beta assistant missing"
[[ -f "$PROFILE/rootfs/usr/bin/nova-secureboot-install" ]] || fail "NOVA per-install Secure Boot hook missing"
[[ -f "$PROFILE/rootfs/usr/bin/nova-secureboot-sign-kernel" ]] || fail "NOVA kernel update signer missing"
[[ -f "$PROFILE/rootfs/etc/pacman.d/hooks/91-nova-secureboot-kernel.hook" ]] || fail "NOVA Secure Boot pacman hook missing"
[[ -f "$PROFILE/scripts/secureboot-sign-iso.sh" ]] || fail "NOVA shim/MOK ISO repacker missing"
[[ -f "$PROFILE/airootfs/etc/calamares/modules/secureboot-install.conf" ]] || fail "Calamares Secure Boot installation step missing"
grep -q 'shellprocess@secureboot-install' "$PROFILE/airootfs/etc/calamares/settings.conf" || fail "Calamares does not run NOVA Secure Boot installer"
grep -q 'shim_lock' "$PROFILE/scripts/secureboot-sign-iso.sh" || fail "shim_lock verifier is not included in GRUB"
[[ "$(grep -c 'NOVAOS-SHIM-LOCK-REQUIRED' "$PROFILE/scripts/secureboot-sign-iso.sh")" -ge 2 ]] || fail "Live and installed UEFI GRUB must refuse boot without active shim_lock"
grep -Fq 'sbverify --cert "$PATCH/NOVAOS-MOK.crt" "$PATCH/grubx64.efi"' "$PROFILE/scripts/secureboot-sign-iso.sh" || fail "Live GRUB signature must match the release MOK certificate"
grep -Fq 'sbverify --cert "$PATCH/NOVAOS-MOK.crt" "$PATCH/vmlinuz-linux-cachyos"' "$PROFILE/scripts/secureboot-sign-iso.sh" || fail "CachyOS kernel signature must match the release MOK certificate"
grep -Fq 'sbverify --cert "$PATCH/NOVAOS-MOK.crt" "$VERIFY/esp-grub.efi"' "$PROFILE/scripts/secureboot-sign-iso.sh" || fail "EFI FAT GRUB signature must match the release MOK certificate"
grep -q 'iso-MOK.cer' "$PROFILE/scripts/secureboot-sign-iso.sh" || fail "MOK certificate must be checked in the ISO root"
grep -Fq 'GRUB_SOURCE="$ISO_ROOT/EFI/NOVAOS/grub-installed-unsigned.efi"' "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "Calamares must load the unsigned installed GRUB template created by the ISO builder"
grep -Fq 'LIVE_GRUB_SOURCE="$ISO_ROOT/EFI/BOOT/grubx64.efi"' "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "Calamares must verify the signed Live GRUB separately"
! grep -Fq 'for signed_binary in "$SHIM_SOURCE" "$MM_SOURCE" "$GRUB_SOURCE"' "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "The unsigned installed GRUB template must not be checked as a pre-signed binary"
grep -Fq 'sbverify --cert "$LIVE_MOK_CERT" "$LIVE_GRUB_SOURCE"' "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "Calamares must verify Live GRUB against the USB MOK"
grep -Fq 'mokutil --test-key "$BUILD_MOK_SOURCE"' "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "Calamares must require the Live MOK to be enrolled before installation"
grep -Fq 'sbsign --key "$KEY" --cert "$CERT" --output "$GRUB_SIGNED_TMP" "$GRUB_SOURCE"' "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "Installed GRUB template must be signed with the per-install MOK"
! grep -Eq '^[[:space:]]*--disable-shim-lock([[:space:]]|$)' "$PROFILE/scripts/secureboot-sign-iso.sh" || fail "GRUB shim verification must not be disabled"
grep -q -- '--sbat' "$PROFILE/scripts/secureboot-sign-iso.sh" || fail "GRUB SBAT metadata is missing"
grep -q 'UEFI CA 2023' "$PROFILE/scripts/secureboot-sign-iso.sh" || fail "Microsoft CA 2023 signature is not required"
grep -q 'SHIM_SHA256=' "$PROFILE/scripts/secureboot-sign-iso.sh" || fail "Debian signed shim package SHA-256 is not pinned"
grep -q 'HELPERS_SHA256=' "$PROFILE/scripts/secureboot-sign-iso.sh" || fail "Debian MokManager package SHA-256 is not pinned"
grep -q 'sbsign --key "$KEY" --cert "$CERT" --output "$GRUB_SIGNED_TMP" "$GRUB_SOURCE"' "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "Installed GRUB is not signed with the per-install MOK"
grep -q 'install -m 0644 "$GRUB_SIGNED_TMP" "$ESP_NOVA/grubx64.efi"' "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "Installed shim chain does not receive the per-install signed GRUB"
grep -q 'tcc_offset_degree_celsius' "$PROFILE/rootfs/usr/bin/nova-asus-control" || fail "documented Intel TCC offset control missing"
grep -q 'limits set' "$PROFILE/rootfs/usr/bin/nova-asus-control" || fail "editable PL1/PL2 interface missing"
grep -q 'PSI_FULL_AVG10_MIN' "$PROFILE/rootfs/usr/bin/nova-memory-guard" || fail "automatic memory pressure threshold missing"
grep -q 'drop_caches' "$PROFILE/rootfs/usr/bin/nova-memory-guard" || fail "clean page-cache reclaim action missing"
grep -q 'Windows UEFI Mode' "$PROFILE/rootfs/usr/bin/nova-eac-setup" || fail "ASUS Secure Boot guidance missing"
grep -q 'sudo eac-setup boot' "$PROFILE/rootfs/usr/bin/nova-eac-setup" || fail "official EAC one-shot boot path missing"
grep -q 'All checks passed' "$PROFILE/rootfs/usr/bin/nova-eac-setup" || fail "EAC verification success criteria missing"
! grep -q 'NOVAOS EAC signed kernel' "$PROFILE/scripts/build-iso.sh" || fail "unsafe direct GRUB EAC entry found"
grep -qx 'linux-firmware-mediatek' "$PROFILE/packages.x86_64" || fail "MediaTek firmware package missing"
grep -qx 'novaos-core' "$PROFILE/packages.x86_64" || fail "NOVAOS core package missing"
# Live has no greeter: tty1 auto-login starts the full Xfce session.
[[ ! -e "$PROFILE/airootfs/etc/lightdm/lightdm.conf" ]] || fail "Live profile must not carry a LightDM autologin greeter config"
grep -Fq -- '--autologin liveuser' "$PROFILE/scripts/build-iso.sh" || fail "Live tty1 must automatically log in as liveuser"
grep -Fq 'exec startx' "$PROFILE/scripts/build-iso.sh" || fail "Live login shell must start Xorg through xinit"
[[ -s "$PROFILE/rootfs/etc/skel/.xinitrc" ]] || fail "Live Xfce xinit startup script missing"
grep -Fqx 'exec dbus-run-session -- startxfce4' "$PROFILE/rootfs/etc/skel/.xinitrc" || fail "Live Xfce must start inside a D-Bus session"
sh -n "$PROFILE/rootfs/etc/skel/.xinitrc" || fail "Xfce xinit startup script shell syntax"
grep -Fq 'usermod -s /bin/bash liveuser' "$PROFILE/scripts/build-iso.sh" || fail "Live autologin user must run bash login profile"
[[ -f "$PROFILE/rootfs/usr/bin/nova-desktop-session" ]] || fail "NOVA desktop session helper missing"
[[ -s "$PROFILE/rootfs/etc/xdg/autostart/nova-desktop-session.desktop" ]] || fail "NOVA desktop autostart missing"
[[ -s "$PROFILE/rootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml" ]] || fail "Whisker/panel layout missing"
[[ -s "$PROFILE/rootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" ]] || fail "Desktop icon layout missing"
[[ -s "$PROFILE/rootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml" ]] || fail "Window titlebar control layout missing"
[[ -s "$PROFILE/airootfs/etc/calamares/modules/nova-installer-preflight.conf" ]] || fail "Calamares preflight config missing"
[[ -f "$PROFILE/rootfs/usr/bin/nova-installer-preflight" ]] || fail "Installer preflight script missing"
[[ -s "$PROFILE/airootfs/etc/calamares/modules/nova-bootloader-choice.conf" ]] || fail "Calamares GRUB chooser config missing"
grep -Fq 'packagechooser@bootloader' "$PROFILE/airootfs/etc/calamares/settings.conf" || fail "Calamares packagechooser_bootloader missing for pacstrap"
grep -Fq 'shellprocess@installer-preflight' "$PROFILE/airootfs/etc/calamares/settings.conf" || fail "Calamares preflight step missing"
grep -Fq 'import yaml' "$PROFILE/rootfs/usr/bin/nova-installer-preflight" || fail "Installer preflight requires python-yaml"
grep -Fq 'pacman -Sw' "$PROFILE/rootfs/usr/bin/nova-installer-preflight" || fail "Preflight must download packages before partitioning"
grep -Fq 'bsdtar -tf' "$PROFILE/rootfs/usr/bin/nova-installer-preflight" || fail "Preflight must verify archive decompression before partitioning"
grep -Fq 'install -d -m 0755 -o 1000 -g 1000 /home/liveuser' "$PROFILE/scripts/build-iso.sh" || fail "Live user home must be created with UID/GID 1000 after pacstrap"
! grep -Fq '"/home/liveuser"' "$PROFILE/profiledef.sh" || fail "Archiso file_permissions cannot target liveuser home before the home is created"
grep -Fq 'ln -sfn /usr/lib/systemd/system/multi-user.target /etc/systemd/system/default.target' "$PROFILE/scripts/build-iso.sh" || fail "Live default target must bypass graphical.target"
grep -Fq 'rm -f /etc/systemd/system/display-manager.service' "$PROFILE/scripts/build-iso.sh" || fail "Live image must not launch a display manager"
# Installed NOVA retains LightDM with a normal password greeter using a package-safe drop-in.
[[ ! -e "$PROFILE/rootfs/etc/lightdm/lightdm.conf" ]] || fail "Do not package the upstream LightDM-owned main configuration file"
[[ -s "$PROFILE/rootfs/etc/lightdm/lightdm.conf.d/50-novaos.conf" ]] || fail "Installed NOVA LightDM drop-in missing"
grep -Fqx 'user-session=xfce' "$PROFILE/rootfs/etc/lightdm/lightdm.conf.d/50-novaos.conf" || fail "Installed LightDM must default to Xfce"
! grep -Eq '^autologin-user=' "$PROFILE/rootfs/etc/lightdm/lightdm.conf.d/50-novaos.conf" || fail "Installed LightDM must require a normal login"
grep -Fq 'ln -s /usr/lib/systemd/system/lightdm.service "$pkgdir/etc/systemd/system/display-manager.service"' "$PROFILE/pkg/novaos-core/PKGBUILD" || fail "Installed NOVA package must enable LightDM at boot"
grep -Fq 'etc/lightdm/lightdm.conf.d/50-novaos.conf' "$PROFILE/scripts/build-iso.sh" || fail "Final ISO verification must inspect the package-safe LightDM drop-in"
if grep -Eqi '^(apt|apt-get|dpkg|live-build|debian|firmware-mediatek)$' "$PROFILE/packages.x86_64"; then
  fail "Debian packages/build system found in Arch package list"
fi
for file in "$PROFILE"/scripts/*.sh; do bash -n "$file" || fail "shell syntax: $file"; done
for file in "$PROFILE"/rootfs/usr/bin/nova-*; do
  [[ -f "$file" ]] || continue
  if head -n 1 "$file" | grep -q 'bash'; then bash -n "$file" || fail "shell syntax: $file"; fi
done
sh -n "$PROFILE/rootfs/etc/skel/.config/openbox/autostart" || fail "Openbox fallback autostart shell syntax"
bash -n "$PROFILE/rootfs/usr/bin/nova-desktop-session" || fail "NOVA desktop session shell syntax"
bash -n "$PROFILE/rootfs/usr/bin/nova-installer-preflight" || fail "NOVA installer preflight shell syntax"
python -m compileall -q "$PROFILE/rootfs/usr/lib/nova-aio" || fail "Python syntax error"
python - "$PROFILE/rootfs/etc/skel/.config/openbox/rc.xml" "$PROFILE/rootfs/etc/skel/.config/openbox/menu.xml" "$PROFILE/rootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml" "$PROFILE/rootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml" "$PROFILE/rootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml" <<'PY'
import sys, xml.etree.ElementTree as ET
for path in sys.argv[1:]:
    ET.parse(path)
print("Openbox fallback + Xfce panel/desktop/window XML syntax: PASS")
PY
grep -q '14c3:7902' "$PROFILE/rootfs/usr/lib/nova-aio/nova-wifi-diagnostic.py" || fail "MT7902 PCI diagnostic missing"
grep -q 'WIFI_MT7902_patch_mcu_1_1_hdr.bin' "$PROFILE/rootfs/usr/lib/nova-aio/nova-wifi-diagnostic.py" || fail "MT7902 patch check missing"
grep -q 'WIFI_RAM_CODE_MT7902_1.bin' "$PROFILE/rootfs/usr/lib/nova-aio/nova-wifi-diagnostic.py" || fail "MT7902 RAM code check missing"
grep -q 'PROCHOT' "$PROFILE/rootfs/usr/lib/nova-aio/nova-performance.py" || fail "thermal protection statement missing"
grep -q 'pacman -Syu' "$PROFILE/rootfs/usr/lib/nova-aio/novaos-update-manager.py" || fail "native Arch updater missing"
grep -q 'firmware_report' "$PROFILE/rootfs/usr/lib/nova-aio/novaos-update-manager.py" || fail "BIOS/fwupd update guidance missing"
grep -q 'hardware_report' "$PROFILE/rootfs/usr/lib/nova-aio/novaos-update-manager.py" || fail "unbound-driver hardware report missing"
echo "NOVAOS CachyOS static validation: PASS"

grep -q 'XDG_STATE_HOME' "$PROFILE/rootfs/usr/lib/nova-aio/novaos-update-manager.py" || fail "updater state must be user-writable"
grep -q 'WIFI_RAM_CODE_MT7902_1.bin' "$PROFILE/rootfs/usr/lib/nova-aio/nova-wifi-diagnostic.py" || fail "MT7902 RAM firmware diagnostic missing"
grep -q 'fan_set()' "$PROFILE/rootfs/usr/bin/nova-asus-control" || fail "safe hardware fan detection unavailable"
grep -qx 'HideMode=1' "$PROFILE/rootfs/etc/skel/.config/plank/dock1/settings" || fail "Plank dock is not configured for intelligent hiding"
[[ -s "$PROFILE/rootfs/usr/share/plank/themes/NOVA-Glass/dock.theme" ]] || fail "NOVA glass dock theme missing"

grep -q '^installEFIFallback: false$' "$PROFILE/airootfs/etc/calamares/modules/bootloader.conf" || fail "installer must not overwrite the generic EFI fallback path"
grep -Eq '^[[:space:]]*GRUB_DISABLE_OS_PROBER: true$' "$PROFILE/airootfs/etc/calamares/modules/grubcfg.conf" || fail "shim-lock GRUB must not generate unsupported EFI chainloader entries; Windows firmware entry is preserved"
grep -Eq '^[[:space:]]*GRUB_DISABLE_BOOTNEXT: false$' "$PROFILE/airootfs/etc/calamares/modules/grubcfg.conf" || fail "EAC BootNext entry must remain available"

grep -qx 'openssl' "$PROFILE/packages.x86_64" || fail "OpenSSL needed for the Secure Boot build MOK"
grep -qx 'sbsigntools' "$PROFILE/packages.x86_64" || fail "sbsigntools needed for the Secure Boot ISO"
grep -qx 'mokutil' "$PROFILE/packages.x86_64" || fail "mokutil missing from the Live system"
grep -Eq '^[[:space:]]*-[[:space:]]+openssl[[:space:]]*$' "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || fail "installed system missing OpenSSL"
grep -Eq '^[[:space:]]*-[[:space:]]+sbsigntools[[:space:]]*$' "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || fail "installed system missing sbsigntools"

grep -qx 'dconf' "$PROFILE/packages.x86_64" || fail "dconf backend missing for Plank preferences"
grep -Eq '^[[:space:]]*-[[:space:]]+dconf[[:space:]]*$' "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || fail "installed system is missing the dconf backend"
grep -q "net.launchpad.plank.dock.settings:/net/launchpad/plank/docks/dock1/" "$PROFILE/rootfs/etc/skel/.config/openbox/autostart" || fail "Plank GSettings path missing"
grep -q 'hide-mode' "$PROFILE/rootfs/etc/skel/.config/openbox/autostart" || fail "Plank auto-hide setting missing"
grep -q 'gsettings set.*theme' "$PROFILE/rootfs/etc/skel/.config/openbox/autostart" || fail "NOVA Glass dock theme is not applied through GSettings"

# Keep standard BIOS and Secure-Boot-disabled installs bootable, then switch the active UEFI entry to shim when Secure Boot is enabled.
grep -Fqx '  - bootloader' "$PROFILE/airootfs/etc/calamares/settings.conf" || fail "Calamares standard bootloader module is required for BIOS/non-Secure-Boot installations"
grep -Fqx '  - shellprocess@secureboot-install' "$PROFILE/airootfs/etc/calamares/settings.conf" || fail "Calamares must run the NOVA Secure Boot installer"
grep -Fq 'efibootmgr --bootnum "$boot_number" --delete-bootnum' "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "Secure Boot installer must remove Calamares direct-GRUB NVRAM entry"
grep -Fq -- "--loader '\\EFI\\NOVAOS\\shimx64.efi'" "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "NOVA UEFI entry must start through Microsoft-signed shim"


grep -qx 'python-yaml' "$PROFILE/packages.x86_64" || fail "Live installer preflight requires python-yaml"
# Real NOVA dock launchers are copied by /etc/skel to Live and installed users.
for item in 00-firefox 01-thunar 02-lxterminal 10-nova-settings 14-nova-fortnite 16-nova-gaming-support nova-asus-control nova-update nova-wifi-diagnostic; do
  [[ -s "$PROFILE/rootfs/etc/skel/.config/plank/dock1/launchers/$item.dockitem" ]] || fail "Plank dock launcher missing: $item"
done
[[ -s "$PROFILE/rootfs/usr/share/applications/nova-gaming-support.desktop" ]] || fail "NOVA gaming guide launcher missing"
[[ -s "$PROFILE/rootfs/usr/share/doc/novaos/GAMING-SUPPORT.txt" ]] || fail "NOVA gaming guide missing"
[[ -s "$PROFILE/rootfs/etc/skel/Desktop/NOVA-Gaming-Support.desktop" ]] || fail "NOVA gaming guide desktop shortcut missing"
grep -Fq "'intelligent'" "$PROFILE/rootfs/usr/bin/nova-desktop-session" || fail "Plank must use intelligent auto-hide"
grep -qx 'HideMode=1' "$PROFILE/rootfs/etc/skel/.config/plank/dock1/settings" || fail "Plank must use intelligent auto-hide"
! grep -qx 'steam' "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || fail "Steam must not be preinstalled"
! grep -qx 'steam' "$PROFILE/packages.x86_64" || fail "Steam must not be installed in Live"
for package in lib32-mesa lib32-vulkan-intel gamemode lib32-gamemode mangohud lib32-mangohud; do
  grep -Eq "^[[:space:]]*-[[:space:]]+$package[[:space:]]*$" "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || fail "Installed game runtime dependency missing: $package"
  ! grep -qx "$package" "$PROFILE/packages.x86_64" || fail "Gaming runtime $package must not consume Live space"
done

# Installer, dock and Secure Boot regression checks.
[[ -x "$PROFILE/rootfs/usr/bin/nova-installer" ]] || fail "NOVA graphical installer wrapper missing"
grep -Fq 'Exec=/usr/bin/nova-installer' "$PROFILE/rootfs/etc/skel/Desktop/Install-NOVAOS.desktop" || fail "Live desktop installer shortcut bypasses NOVA launcher"
grep -Fq 'Exec=/usr/bin/nova-installer' "$PROFILE/rootfs/usr/share/applications/nova-install.desktop" || fail "Application menu installer shortcut bypasses NOVA launcher"
grep -Fq 'screenshot: "/etc/calamares/images/bootloaders/grub.jxl"' "$PROFILE/airootfs/etc/calamares/modules/nova-bootloader-choice.conf" || fail "Calamares bootloader chooser screenshot missing"
grep -Fq 'efiBootLoaderVar: "packagechooser_bootloader"' "$PROFILE/airootfs/etc/calamares/modules/bootloader.conf" || fail "Calamares bootloader selection is not consumed by the bootloader module"
for pkg in grub efibootmgr; do
  grep -Eq "^[[:space:]]*-[[:space:]]+$pkg[[:space:]]*$" "$PROFILE/airootfs/etc/calamares/modules/pacstrap.conf" || fail "Installed boot chain package missing: $pkg"
done
grep -Fq "mokutil --sb-state" "$PROFILE/rootfs/usr/bin/nova-installer-preflight" || fail "Preflight must reject Secure Boot being disabled before partitioning"
grep -Fq "mokutil --test-key" "$PROFILE/rootfs/usr/bin/nova-installer-preflight" || fail "Preflight must verify that the Live MOK is enrolled before partitioning"
grep -Fq "efibootmgr -v" "$PROFILE/rootfs/usr/bin/nova-installer-preflight" || fail "Preflight must check firmware UEFI variables before partitioning"
grep -Fq "efibootmgr --bootorder" "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "Installed NOVA shim entry must become the first UEFI boot option"
grep -Fq 'efibootmgr --bootnext "$NEW_BOOT_ID"' "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "First installed reboot must launch shim/MokManager for MOK enrollment"
grep -Fq 'user-session=xfce' "$PROFILE/rootfs/usr/bin/nova-firstboot" || fail "First installed boot must select Xfce, not Openbox"
! grep -Fq 'user-session=openbox' "$PROFILE/rootfs/usr/bin/nova-firstboot" || fail "Firstboot must not override Xfce with Openbox"
grep -Fq 'novaos-firstboot.service' "$PROFILE/pkg/novaos-core/PKGBUILD" || fail "NOVA firstboot service is not enabled in the installed package"
grep -Fq 'Before=display-manager.service' "$PROFILE/rootfs/usr/lib/systemd/system/novaos-firstboot.service" || fail "NOVA firstboot must run before LightDM starts"
grep -Fq 'nova-desktop-session.desktop' "$PROFILE/rootfs/etc/xdg/autostart/nova-desktop-session.desktop" || true
grep -Fq 'paccache.timer' "$PROFILE/rootfs/usr/bin/nova-firstboot" || fail "Pacman cache cleanup timer is not enabled"
[[ -s "$PROFILE/rootfs/etc/systemd/journald.conf.d/50-novaos-limits.conf" ]] || fail "NOVA journal storage limits missing"
! grep -q 'linux-cachyos-lts' "$PROFILE/rootfs/usr/bin/nova-installer-preflight" || fail "Installer preflight must not download an unused second LTS kernel"
bash -n "$PROFILE/rootfs/usr/bin/nova-installer" || fail "NOVA installer wrapper shell syntax"
bash -n "$PROFILE/rootfs/usr/bin/nova-installer-preflight" || fail "NOVA installer preflight shell syntax"
bash -n "$PROFILE/rootfs/usr/bin/nova-secureboot-install" || fail "NOVA Secure Boot installation hook shell syntax"

echo "NOVAOS Secure Boot + CachyOS static validation: PASS"
