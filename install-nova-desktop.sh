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
      echo "Instala el escritorio Cutefish integrado y personalizado como NOVAOS."
      echo "--activate cambia el gestor de acceso predeterminado a Cutefish DM."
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

install -d -m 0755 /usr/share/keyrings /etc/apt/sources.list.d /etc/skel/.config/cutefish
gpg --dearmor --yes --output /usr/share/keyrings/cutefish-nova.gpg "$KEY"
cat > /etc/apt/sources.list.d/cutefish-nova.list <<'EOF_REPO'
deb [signed-by=/usr/share/keyrings/cutefish-nova.gpg] https://download.cutefish.org/debian trixie-nightly main
EOF_REPO

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
  cutefish-desktop cutefish-installer chromium xwayland \
  network-manager wpasupplicant bluez blueman udisks2 upower \
  pipewire-audio pipewire-pulse wireplumber pavucontrol \
  mesa-vulkan-drivers mesa-va-drivers firmware-linux firmware-amd-graphics \
  firmware-iwlwifi firmware-realtek amd64-microcode intel-microcode \
  librsvg2-bin fonts-inter papirus-icon-theme

install -d -m 0755 /usr/share/backgrounds/nova /usr/share/backgrounds/cutefishos/novaos \
  /usr/share/applications /etc/skel/.config/cutefish /var/lib/cutefish-dm
for image in "$ROOT"/config/includes.chroot/usr/share/backgrounds/nova/*.svg; do
  [[ -s "$image" ]] || continue
  install -m 0644 "$image" /usr/share/backgrounds/nova/
  name="$(basename "${image%.svg}")"
  rsvg-convert --width=2560 --height=1440 --format=png \
    --output="/usr/share/backgrounds/cutefishos/novaos/$name.png" "$image"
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

cat > /usr/share/applications/nova-finder.desktop <<'EOF_FINDER'
[Desktop Entry]
Type=Application
Name=NOVA Finder
GenericName=File Manager
Comment=Explorar archivos y carpetas
Exec=cutefish-filemanager %U
Icon=system-file-manager
Terminal=false
Categories=System;FileManager;
EOF_FINDER
cat > /usr/share/applications/nova-browser.desktop <<'EOF_BROWSER'
[Desktop Entry]
Type=Application
Name=NOVA Browser
GenericName=Web Browser
Comment=Navegación web de NOVAOS
Exec=chromium --ozone-platform=wayland --force-dark-mode %U
Icon=chromium
Terminal=false
Categories=Network;WebBrowser;
StartupNotify=true
EOF_BROWSER
cat > /usr/share/applications/nova-settings.desktop <<'EOF_SETTINGS'
[Desktop Entry]
Type=Application
Name=NOVA Settings
Comment=Configuración de NOVAOS
Exec=cutefish-settings
Icon=preferences-system
Terminal=false
Categories=Settings;System;
EOF_SETTINGS
cat > /usr/share/applications/nova-terminal.desktop <<'EOF_TERMINAL'
[Desktop Entry]
Type=Application
Name=NOVA Terminal
Comment=Terminal del sistema NOVAOS
Exec=cutefish-terminal
Icon=utilities-terminal
Terminal=false
Categories=System;TerminalEmulator;
EOF_TERMINAL

# Seed the current invoking user's settings without overwriting their preferences.
if [[ -n "${SUDO_USER:-}" && "$SUDO_USER" != root ]]; then
  USER_HOME="$(getent passwd "$SUDO_USER" | cut -d: -f6)"
  if [[ -n "$USER_HOME" && -d "$USER_HOME" ]]; then
    install -d -o "$SUDO_USER" -g "$(id -gn "$SUDO_USER")" "$USER_HOME/.config/cutefish"
    for setting in shell.conf services.conf; do
      target="$USER_HOME/.config/cutefish/$setting"
      if [[ ! -e "$target" ]]; then
        install -o "$SUDO_USER" -g "$(id -gn "$SUDO_USER")" -m 0644 "/etc/skel/.config/cutefish/$setting" "$target"
      fi
    done
  fi
fi

if [[ "$ACTIVATE" -eq 1 ]]; then
  systemctl disable lightdm.service sddm.service gdm3.service greetd.service 2>/dev/null || true
  systemctl enable cutefish-dm.service
  systemctl enable systemd-timesyncd.service
  systemctl set-default graphical.target
  echo "Cutefish DM quedó como gestor de acceso. Conserva tu entorno previo como recuperación."
else
  echo "NOVA Desktop está instalado; tu gestor actual permanece activo."
  echo "Cuando hayas decidido activarlo: sudo ./install-nova-desktop.sh --activate"
fi

update-desktop-database /usr/share/applications 2>/dev/null || true
echo "NOVA Desktop instalado: Cutefish Wayland, dock glass, menú global, Finder y Browser."
echo "NOVA Browser usa Chromium; Safari de Apple no se distribuye para Linux."
