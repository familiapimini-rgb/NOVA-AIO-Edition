#!/usr/bin/env bash
# NOVAOS owns the desktop and applications; CachyOS supplies the Arch base.
iso_name="novaos"
iso_label="NOVAOS_$(date +%Y%m)"
iso_publisher="NOVAOS Project - CachyOS/Arch base"
iso_application="NOVAOS Live and Installer"
iso_version="$(date +%Y.%m.%d)"
install_dir="arch"
bootmodes=('bios.syslinux' 'uefi.grub')
arch="x86_64"
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'xz' '-Xbcj' 'x86' '-b' '1M' '-Xdict-size' '1M')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/etc/gshadow"]="0:0:400"
  ["/root"]="0:0:750"
  ["/root/.automated_script.sh"]="0:0:755"
  ["/home/liveuser"]="1000:1000:755"
  ["/home/liveuser/.bash_profile"]="1000:1000:644"
)
