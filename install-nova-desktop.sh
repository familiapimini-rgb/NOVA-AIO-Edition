#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
REPO="https://codeload.github.com/vinceliuice"
TMP="$(mktemp -d /tmp/nova-desktop.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT

if [[ "$EUID" -ne 0 ]]; then
    command -v sudo >/dev/null 2>&1 || { echo 'Necesitas sudo o root.' >&2; exit 10; }
    exec sudo -E bash "$0" "$@"
fi

if ! command -v apt-get >/dev/null 2>&1 || ! grep -qi debian /etc/os-release; then
    echo 'Este instalador está preparado para Debian y sus derivados con APT.' >&2
    exit 11
fi

TARGET_USER="${SUDO_USER:-}"
if [[ -z "$TARGET_USER" || "$TARGET_USER" == root ]]; then
    echo 'Ejecuta este script desde tu sesión normal con: sudo ./install-nova-desktop.sh' >&2
    exit 12
fi
USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
USER_ID="$(id -u "$TARGET_USER")"
[[ -n "$USER_HOME" && -d "$USER_HOME" ]] || { echo 'No pude localizar el HOME del usuario.' >&2; exit 13; }

export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
    ca-certificates curl tar locales \
    xfce4 xfce4-panel xfce4-settings xfce4-session xfwm4 xfce4-terminal thunar \
    plank dconf-cli arc-theme papirus-icon-theme \
    fonts-inter fonts-noto-core sassc libglib2.0-dev-bin libxml2-utils \
    gtk2-engines-murrine gtk2-engines-pixbuf \
    xfce4-pulseaudio-plugin xfce4-whiskermenu-plugin xfce4-notifyd \
    pavucontrol pipewire-audio pipewire-pulse wireplumber \
    zram-tools xdg-utils pciutils usbutils vulkan-tools

install -d -m 0755 /usr/share/backgrounds/nova /usr/share/icons/hicolor/scalable/apps \
    /usr/lib/nova-aio /etc/xdg/autostart /usr/share/applications \
    /usr/share/plank/themes/NOVA-Glass /usr/share/doc/nova-aio-theme-licenses
install -d -m 0755 /etc/lightdm/lightdm-gtk-greeter.conf.d

download_extract() {
    local repo="$1" revision="$2" target="$3"
    curl -fL --retry 3 --connect-timeout 15 "$REPO/${repo}/tar.gz/${revision}" -o "$TMP/${target}.tar.gz"
    mkdir -p "$TMP/${target}"
    tar -xzf "$TMP/${target}.tar.gz" --strip-components=1 -C "$TMP/${target}"
}

download_extract WhiteSur-gtk-theme d5782652d412137e26fb8ff55b55a5572e4c6995 gtk
bash "$TMP/gtk/install.sh" -d /usr/share/themes -c dark -o normal -t blue -a normal
cp -f "$TMP/gtk/COPYING" /usr/share/doc/nova-aio-theme-licenses/WhiteSur-gtk-theme-COPYING 2>/dev/null || true

download_extract WhiteSur-icon-theme 73d8040da51a9ed74e47c7366e7e9ff437601a5c icons
bash "$TMP/icons/install.sh" -d /usr/share/icons -t default
cp -f "$TMP/icons/COPYING" /usr/share/doc/nova-aio-theme-licenses/WhiteSur-icon-theme-COPYING 2>/dev/null || true

download_extract WhiteSur-cursors e190baf618ed95ee217d2fd45589bd309b37672b cursors
bash "$TMP/cursors/install.sh"
cp -f "$TMP/cursors/LICENSE" /usr/share/doc/nova-aio-theme-licenses/WhiteSur-cursors-LICENSE 2>/dev/null || true

# Copia los mismos valores que utiliza la ISO, para que la AIO actual y las futuras PCs sean iguales.
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" /usr/lib/nova-aio/apply-desktop-profile
install -m 0644 "$ROOT/config/includes.chroot/etc/xdg/autostart/nova-desktop-first-run.desktop" /etc/xdg/autostart/nova-desktop-first-run.desktop
install -m 0644 "$ROOT/config/includes.chroot/usr/share/backgrounds/nova/nova-wallpaper.svg" /usr/share/backgrounds/nova/nova-wallpaper.svg
install -m 0644 "$ROOT/config/includes.chroot/usr/share/icons/hicolor/scalable/apps/nova-finder.svg" /usr/share/icons/hicolor/scalable/apps/nova-finder.svg
install -m 0644 "$ROOT/config/includes.chroot/usr/share/applications/nova-finder.desktop" /usr/share/applications/nova-finder.desktop
install -m 0644 "$ROOT/config/includes.chroot/usr/share/plank/themes/NOVA-Glass/dock.theme" /usr/share/plank/themes/NOVA-Glass/dock.theme

cat > /etc/lightdm/lightdm-gtk-greeter.conf.d/99-nova-desktop.conf <<'EOF_GREETER'
[greeter]
background=/usr/share/backgrounds/nova/nova-wallpaper.svg
theme-name=WhiteSur-Dark-blue
icon-theme-name=WhiteSur-dark
cursor-theme-name=WhiteSur-cursors
font-name=Inter 10
indicators=~host;~spacer;~clock;~spacer;~session;~power
EOF_GREETER

if ! grep -q '^es_CO.UTF-8 UTF-8$' /etc/locale.gen; then
    printf '%s\n' 'es_CO.UTF-8 UTF-8' >> /etc/locale.gen
fi
locale-gen es_CO.UTF-8
update-locale LANG=es_CO.UTF-8
timedatectl set-timezone America/Bogota 2>/dev/null || true

cat > /etc/default/zramswap <<'EOF_ZRAM'
ALGO=zstd
PERCENT=50
PRIORITY=100
EOF_ZRAM
systemctl enable --now zramswap.service 2>/dev/null || true

gtk-update-icon-cache -f /usr/share/icons/hicolor >/dev/null 2>&1 || true
gtk-update-icon-cache -f /usr/share/icons/WhiteSur >/dev/null 2>&1 || true
update-desktop-database /usr/share/applications >/dev/null 2>&1 || true

# Si se ejecutó desde una sesión gráfica activa, aplica ya mismo; si no, se ejecutará al próximo inicio.
if [[ -S "/run/user/$USER_ID/bus" && -n "${DISPLAY:-}" ]]; then
    runuser -u "$TARGET_USER" -- env \
        HOME="$USER_HOME" USER="$TARGET_USER" LOGNAME="$TARGET_USER" \
        DISPLAY="$DISPLAY" XAUTHORITY="${XAUTHORITY:-$USER_HOME/.Xauthority}" \
        XDG_RUNTIME_DIR="/run/user/$USER_ID" \
        DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=/run/user/$USER_ID/bus}" \
        /usr/lib/nova-aio/apply-desktop-profile --force || true
fi

echo
echo 'NOVA Desktop instalado. Cierra sesión y vuelve a entrar en XFCE para activar el perfil completo.'
echo 'El fondo, el dock y la apariencia se aplican al primer inicio de cada usuario.'
echo 'El efecto Genie exacto de macOS no forma parte de XFCE/Plank; el dock incluye zoom, auto-ocultación y rebote.'
