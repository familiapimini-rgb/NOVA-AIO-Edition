#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
if [[ "$EUID" -ne 0 ]]; then
  command -v sudo >/dev/null 2>&1 || { echo "Ejecuta con root o instala sudo." >&2; exit 10; }
  exec sudo -E bash "$0" "$@"
fi

. /etc/os-release
[[ "$ID" == debian && "${VERSION_CODENAME:-}" == trixie ]] || {
  echo "NOVA Desktop requiere Debian 13 Trixie." >&2; exit 11;
}
[[ "$(dpkg --print-architecture)" == amd64 ]] || { echo "NOVA Desktop está preparado para amd64." >&2; exit 12; }

ACTIVATE=0
for arg in "$@"; do
  case "$arg" in
    --activate) ACTIVATE=1 ;;
    --help)
      echo "Uso: sudo ./install-nova-desktop.sh [--activate]"
      echo "Instala NOVA Desktop basado en Cutefish y sus aplicaciones."
      echo "--activate establece Cutefish DM como gestor de acceso predeterminado."
      exit 0 ;;
    *) echo "Opción desconocida: $arg" >&2; exit 2 ;;
  esac
done

KEY="$ROOT/config/archives/cutefish.key.chroot"
[[ -s "$KEY" ]] || { echo "Falta la llave pública firmada del repositorio Cutefish." >&2; exit 13; }
FINGERPRINT="$(gpg --show-keys --with-colons "$KEY" 2>/dev/null | awk -F: '$1=="fpr" {print $10; exit}')"
[[ "$FINGERPRINT" == 5F527F0CB9764BA0AF99BAE5F4A430BC9E1091A7 ]] || {
  echo "La huella GPG del repositorio Cutefish no coincide; cancelado." >&2; exit 14;
}

install -d -m 0755 /usr/share/keyrings /etc/apt/sources.list.d
gpg --dearmor --yes --output /usr/share/keyrings/cutefish-nova.gpg "$KEY"
cat > /etc/apt/sources.list.d/cutefish-nova.list <<'EOF_REPO'
deb [signed-by=/usr/share/keyrings/cutefish-nova.gpg] https://download.cutefish.org/debian trixie-nightly main
EOF_REPO

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
  cutefish-desktop cutefish-compositor cutefish-core cutefish-dm \
  cutefish-filemanager cutefish-settings cutefish-terminal cutefish-installer \
  cutefish-wallpapers cutefish-icons chromium xwayland \
  network-manager network-manager-gnome wpasupplicant bluez blueman udisks2 upower \
  pipewire-audio pipewire-pulse wireplumber pavucontrol \
  mesa-vulkan-drivers mesa-va-drivers firmware-linux firmware-amd-graphics \
  firmware-iwlwifi firmware-realtek amd64-microcode intel-microcode \
  librsvg2-bin fonts-inter papirus-icon-theme \
  python3-gi gir1.2-gtk-3.0 python3-pil \
  inxi pciutils usbutils lshw dmidecode lm-sensors acpi \
  curl jq fwupd plymouth plymouth-themes zram-tools

install -d -m 0755 /usr/share/backgrounds/nova /usr/share/backgrounds/cutefishos/novaos \
  /usr/share/icons/hicolor/scalable/apps /usr/share/applications \
  /etc/skel/.config/cutefish /etc/skel/Desktop /etc/xdg/autostart \
  /usr/lib/novaos /usr/lib/nova-aio /usr/share/novaos /var/lib/cutefish-dm

for wallpaper in "$ROOT"/config/includes.chroot/usr/share/backgrounds/nova/*.svg; do
  [[ -s "$wallpaper" ]] || continue
  install -m 0644 "$wallpaper" /usr/share/backgrounds/nova/
  name="$(basename "${wallpaper%.svg}")"
  rsvg-convert --width=2560 --height=1440 --format=png \
    --output="/usr/share/backgrounds/cutefishos/novaos/$name.png" "$wallpaper"
done

for icon in "$ROOT"/config/includes.chroot/usr/share/icons/hicolor/scalable/apps/nova-*.svg; do
  [[ -s "$icon" ]] || continue
  install -m 0644 "$icon" /usr/share/icons/hicolor/scalable/apps/
done

cat > /etc/skel/.config/cutefish/shell.conf <<'EOF_SHELL'
[Dock]
IconSize=56
Direction=1
Visibility=2
Style=0
EdgeMargins=12
GlassTint=0.34
MinimizedArea=true
MagnifiedIconSize=96

[MenuBar]
ShowWiFi=true
ShowBattery=true
ShowSound=true
ShowBluetooth=true
EOF_SHELL
cat > /etc/skel/.config/cutefish/services.conf <<'EOF_APPEARANCE'
[Appearance]
Wallpaper=/usr/share/backgrounds/cutefishos/novaos/nova-river.png
Font=Inter
FixedFont=Noto Mono
FontSize=11
DarkMode=true
ContinuousCorners=true
ReduceTransparency=false
ColoredWindowControls=true
AccentColor=0
IconTheme=Cutefish
EOF_APPEARANCE
cat > /etc/cutefish-dm.conf <<'EOF_DM'
[Session]
Default=cutefish-wayland
[Greeter]
Vt=1
[Daemon]
StatePath=/var/lib/cutefish-dm/state.conf
EOF_DM

# Install NOVA utilities and original desktop assets.
for source in nova-about.py nova-hardware-report novaos-update-manager.py startup-chime generate-assets.py; do
  [[ -s "$ROOT/config/includes.chroot/usr/lib/nova-aio/$source" ]] && \
    install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/$source" /usr/lib/nova-aio/
done
for source in novaos-update-check.service novaos-update-check.timer; do
  [[ -s "$ROOT/config/includes.chroot/etc/systemd/system/$source" ]] && \
    install -m 0644 "$ROOT/config/includes.chroot/etc/systemd/system/$source" /etc/systemd/system/
done
for desktop in "$ROOT"/config/includes.chroot/usr/share/applications/nova-*.desktop; do
  [[ -s "$desktop" ]] && install -m 0644 "$desktop" /usr/share/applications/
done
if [[ -s "$ROOT/config/includes.chroot/etc/xdg/autostart/nova-startup-sound.desktop" ]]; then
  install -m 0644 "$ROOT/config/includes.chroot/etc/xdg/autostart/nova-startup-sound.desktop" /etc/xdg/autostart/
fi
if [[ -s "$ROOT/config/includes.chroot/etc/skel/Desktop/Instalar-NOVA.desktop" ]]; then
  install -m 0755 "$ROOT/config/includes.chroot/etc/skel/Desktop/Instalar-NOVA.desktop" /etc/skel/Desktop/
fi
install -m 0644 "$ROOT/config/includes.chroot/usr/share/icons/hicolor/scalable/apps/nova-menu.svg" \
  /usr/share/icons/hicolor/scalable/apps/nova-menu.svg
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh" \
  /usr/lib/novaos/build-nova-cutefish-compositor.sh

cat > /usr/share/novaos/release <<'EOF_RELEASE'
NOVAOS Debian 13 Trixie
Desktop: NOVA experience based on the open-source Cutefish compositor
Dock/MenuBar/Login: NOVA-customized Cutefish Wayland
EOF_RELEASE
cat > /etc/novaos-release <<'EOF_RELEASE'
NOVAOS 1.0 — Debian 13 Trixie
Desktop: NOVA-customized Cutefish Wayland
EOF_RELEASE

# Seed the invoking user's settings and desktop shortcut without overwriting
# existing preferences or deleting the previous desktop environment.
if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != root ]]; then
  USER_HOME="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
  USER_GROUP="$(id -gn "$SUDO_USER")"
  if [[ -n "$USER_HOME" && -d "$USER_HOME" ]]; then
    install -d -o "$SUDO_USER" -g "$USER_GROUP" "$USER_HOME/.config/cutefish" "$USER_HOME/Desktop"
    for setting in shell.conf services.conf; do
      target="$USER_HOME/.config/cutefish/$setting"
      if [[ ! -e "$target" ]]; then
        install -o "$SUDO_USER" -g "$USER_GROUP" -m 0644 "/etc/skel/.config/cutefish/$setting" "$target"
      fi
    done
    if [[ ! -e "$USER_HOME/Desktop/Instalar-NOVA.desktop" ]]; then
      install -o "$SUDO_USER" -g "$USER_GROUP" -m 0755 /etc/skel/Desktop/Instalar-NOVA.desktop "$USER_HOME/Desktop/"
    fi
  fi
fi

# Compile the pinned source patch before changing the active display manager.
chmod 0755 /usr/lib/novaos/build-nova-cutefish-compositor.sh
/usr/lib/novaos/build-nova-cutefish-compositor.sh

systemctl enable systemd-timesyncd.service
systemctl enable novaos-update-check.timer 2>/dev/null || true
if [[ "$ACTIVATE" -eq 1 ]]; then
  systemctl disable lightdm.service sddm.service gdm3.service greetd.service 2>/dev/null || true
  systemctl enable cutefish-dm.service
  systemctl set-default graphical.target
  echo "Cutefish DM quedó como gestor de acceso predeterminado. El escritorio previo se conserva como recuperación."
else
  echo "NOVA Desktop está instalado; el gestor de acceso actual permanece activo."
  echo "Para activarlo después: sudo ./install-nova-desktop.sh --activate"
fi

update-desktop-database /usr/share/applications 2>/dev/null || true
gtk-update-icon-cache -f /usr/share/icons/hicolor 2>/dev/null || true
echo "NOVA Desktop instalado: menú NOVA, barra glass, dock glass, launcher, login, NOVA Finder y NOVA Browser."
echo "NOVA Browser usa Chromium; Safari de Apple no se distribuye para Linux."
