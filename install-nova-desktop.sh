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
[[ "$(dpkg --print-architecture)" == amd64 ]] || { echo "NOVA Desktop MVP está preparado para amd64." >&2; exit 12; }

ACTIVATE=0
for arg in "$@"; do
  case "$arg" in
    --activate) ACTIVATE=1 ;;
    --help)
      echo "Uso: sudo ./install-nova-desktop.sh [--activate]"
      echo "Instala NOVA Shell. --activate configura greetd como gestor de inicio predeterminado."
      exit 0 ;;
    *) echo "Opción desconocida: $arg" >&2; exit 2 ;;
  esac
done

required_source=(
  config/includes.chroot/usr/bin/nova-session
  config/includes.chroot/usr/bin/nova-shell
  config/includes.chroot/usr/bin/nova-launcher
  config/includes.chroot/usr/bin/nova-control-center
  config/includes.chroot/usr/lib/novaos/nova-shell.py
  config/includes.chroot/etc/xdg/labwc/rc.xml
  config/includes.chroot/etc/xdg/labwc/autostart
  config/includes.chroot/usr/share/wayland-sessions/nova.desktop
  config/includes.chroot/etc/greetd/config.toml
)
for path in "${required_source[@]}"; do
  [[ -s "$ROOT/$path" ]] || { echo "Falta fuente de NOVA Desktop: $path" >&2; exit 13; }
done

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
  labwc greetd tuigreet swaybg swayidle swaylock grim slurp wl-clipboard wlr-randr \
  mako-notifier foot xwayland thunar thunar-volman gvfs file-roller \
  python3 python3-gi gir1.2-gtk-3.0 gir1.2-gtklayershell-0.1 \
  network-manager network-manager-gnome pipewire-audio pipewire-pulse wireplumber \
  pavucontrol polkitd mate-polkit firefox-esr librsvg2-bin fonts-inter papirus-icon-theme

install -d -m 0755 /usr/lib/novaos /usr/share/wayland-sessions /etc/xdg/labwc \
  /etc/greetd /usr/share/applications /usr/share/backgrounds/nova

install -m 0755 "$ROOT/config/includes.chroot/usr/bin/nova-session" /usr/bin/nova-session
install -m 0755 "$ROOT/config/includes.chroot/usr/bin/nova-shell" /usr/bin/nova-shell
install -m 0755 "$ROOT/config/includes.chroot/usr/bin/nova-launcher" /usr/bin/nova-launcher
install -m 0755 "$ROOT/config/includes.chroot/usr/bin/nova-control-center" /usr/bin/nova-control-center
install -m 0644 "$ROOT/config/includes.chroot/usr/lib/novaos/nova-shell.py" /usr/lib/novaos/nova-shell.py
install -m 0644 "$ROOT/config/includes.chroot/etc/xdg/labwc/rc.xml" /etc/xdg/labwc/rc.xml
install -m 0755 "$ROOT/config/includes.chroot/etc/xdg/labwc/autostart" /etc/xdg/labwc/autostart
install -m 0644 "$ROOT/config/includes.chroot/usr/share/wayland-sessions/nova.desktop" /usr/share/wayland-sessions/nova.desktop
install -m 0644 "$ROOT/config/includes.chroot/usr/share/applications/nova-control-center.desktop" /usr/share/applications/nova-control-center.desktop
install -m 0644 "$ROOT/config/includes.chroot/usr/share/applications/nova-finder.desktop" /usr/share/applications/nova-finder.desktop

for wallpaper in "$ROOT"/config/includes.chroot/usr/share/backgrounds/nova/*; do
  [[ -f "$wallpaper" ]] && install -m 0644 "$wallpaper" /usr/share/backgrounds/nova/
done
if [[ -s /usr/share/backgrounds/nova/nova-wallpaper.svg ]] && command -v rsvg-convert >/dev/null; then
  rsvg-convert --format=png --output=/usr/share/backgrounds/nova/nova-wallpaper.png /usr/share/backgrounds/nova/nova-wallpaper.svg
fi

if [[ "$ACTIVATE" -eq 1 ]]; then
  if [[ -e /etc/greetd/config.toml ]]; then
    cp -a /etc/greetd/config.toml "/etc/greetd/config.toml.nova-backup.$(date +%s)"
  fi
  install -m 0644 "$ROOT/config/includes.chroot/etc/greetd/config.toml" /etc/greetd/config.toml
  systemctl disable lightdm.service sddm.service gdm3.service 2>/dev/null || true
  systemctl enable greetd.service
  systemctl set-default graphical.target
  echo "greetd quedó activado. La sesión NOVA aparecerá en el selector de sesiones."
else
  echo "NOVA Desktop está instalado, pero el gestor de inicio actual no se ha cambiado."
  echo "Para activarlo después: sudo ./install-nova-desktop.sh --activate"
fi

echo "NOVA Desktop instalado. Cierra sesión y selecciona 'NOVA Desktop' en el gestor de sesiones."
echo "La sesión requiere Wayland y labwc; conserva tu escritorio anterior como recuperación."
