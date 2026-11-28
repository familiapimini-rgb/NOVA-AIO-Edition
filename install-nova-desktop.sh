#!/usr/bin/env bash
set -Eeuo pipefail

if [[ "$EUID" -ne 0 ]]; then
    command -v sudo >/dev/null 2>&1 || { echo "Necesitas sudo." >&2; exit 10; }
    exec sudo -E bash "$0" "$@"
fi
if ! command -v apt-get >/dev/null 2>&1 || ! grep -qi debian /etc/os-release; then
    echo "Este instalador requiere Debian o un derivado con APT." >&2
    exit 11
fi
TARGET_USER="${SUDO_USER:-}"
if [[ "${1:-}" == "--user" && -n "${2:-}" ]]; then TARGET_USER="$2"; fi
if [[ -z "$TARGET_USER" || "$TARGET_USER" == root ]]; then
    echo "Ejecuta desde la terminal de tu usuario normal con: sudo ./install-nova-desktop.sh" >&2
    exit 12
fi
USER_HOME="$(getent passwd "$TARGET_USER" | cut -d: -f6)"
USER_ID="$(id -u "$TARGET_USER")"
[[ -n "$USER_HOME" && -d "$USER_HOME" ]] || { echo "No se encontró el HOME del usuario." >&2; exit 13; }

ROOT="$(cd -- "$(dirname -- "$0")" && pwd)"
TMP="$(mktemp -d /tmp/nova-desktop.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends \
    ca-certificates curl tar locales squashfs-tools \
    lightdm lightdm-gtk-greeter accountsservice picom python3-gi gir1.2-gtk-3.0 \
    xfce4 xfce4-panel xfce4-settings xfce4-session xfce4-power-manager xfwm4 xfce4-terminal thunar \
    nemo mousepad ristretto file-roller xfce4-appfinder xfce4-whiskermenu-plugin xfce4-pulseaudio-plugin xfce4-notifyd \
    xfce4-genmon-plugin xfce4-battery-plugin xfce4-appmenu-plugin xfce4-windowck-plugin \
    plank dconf-cli libglib2.0-bin arc-theme papirus-icon-theme fonts-inter fonts-noto-core \
    sassc libglib2.0-dev-bin libxml2-utils gtk2-engines-murrine gtk2-engines-pixbuf \
    pavucontrol pipewire-audio pipewire-bin pipewire-pulse wireplumber \
    network-manager network-manager-gnome nm-connection-editor wpasupplicant \
    python3 python3-tk python3-pil plymouth plymouth-themes \
    appmenu-registrar appmenu-gtk3-module wmctrl xdotool firefox-esr mesa-utils \
    librsvg2-common zram-tools xdg-utils pciutils usbutils vulkan-tools fwupd

install -d -m 0755 \
    /usr/share/backgrounds/nova \
    /usr/share/icons/hicolor/scalable/apps \
    /usr/lib/nova-aio /usr/share/applications \
    /usr/share/plank/themes/NOVA-Glass \
    /usr/share/doc/nova-aio-theme-licenses /var/lib/lightdm/.config/gtk-3.0 \
    /usr/share/plymouth/themes/novaos /usr/share/sounds/novaos \
    /usr/share/nova-aio /etc/xdg/autostart /etc/plymouth \
    /etc/systemd/system /etc/lightdm/lightdm.conf.d

download_extract() {
    local repository="$1" revision="$2" target="$3"
    curl -fL --retry 3 --connect-timeout 15 \
        "https://codeload.github.com/vinceliuice/$repository/tar.gz/$revision" \
        -o "$TMP/$target.tar.gz"
    mkdir -p "$TMP/$target"
    tar -xzf "$TMP/$target.tar.gz" --strip-components=1 -C "$TMP/$target"
}
download_extract WhiteSur-gtk-theme d5782652d412137e26fb8ff55b55a5572e4c6995 gtk
bash "$TMP/gtk/install.sh" -d /usr/share/themes -c dark -o normal -t blue -a normal -m
cp -f "$TMP/gtk/COPYING" /usr/share/doc/nova-aio-theme-licenses/WhiteSur-gtk-theme-COPYING 2>/dev/null || true
download_extract WhiteSur-icon-theme 73d8040da51a9ed74e47c7366e7e9ff437601a5c icons
bash "$TMP/icons/install.sh" -d /usr/share/icons -t default
cp -f "$TMP/icons/COPYING" /usr/share/doc/nova-aio-theme-licenses/WhiteSur-icon-theme-COPYING 2>/dev/null || true
download_extract WhiteSur-cursors e190baf618ed95ee217d2fd45589bd309b37672b cursors
bash "$TMP/cursors/install.sh"
cp -f "$TMP/cursors/LICENSE" /usr/share/doc/nova-aio-theme-licenses/WhiteSur-cursors-LICENSE 2>/dev/null || true

install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-app-icons" /usr/lib/nova-aio/apply-app-icons
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile" /usr/lib/nova-aio/apply-desktop-profile
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/configure-statusbar" /usr/lib/nova-aio/configure-statusbar
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/generate-assets.py" /usr/lib/nova-aio/generate-assets.py
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/nova-about.py" /usr/lib/nova-aio/nova-about.py
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/panel-status" /usr/lib/nova-aio/panel-status
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/startup-chime" /usr/lib/nova-aio/startup-chime
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py" /usr/lib/nova-aio/novaos-update-manager.py
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/nova-launchpad.py" /usr/lib/nova-aio/nova-launchpad.py
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/nova-compositor" /usr/lib/nova-aio/nova-compositor
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/nova-effects-center.py" /usr/lib/nova-aio/nova-effects-center.py
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/nova-wallpaper-chooser.py" /usr/lib/nova-aio/nova-wallpaper-chooser.py
install -m 0755 "$ROOT/config/includes.chroot/usr/lib/nova-aio/disable-live-autologin" /usr/lib/nova-aio/disable-live-autologin

install -m 0644 "$ROOT"/config/includes.chroot/usr/share/backgrounds/nova/nova-*.svg /usr/share/backgrounds/nova/
install -m 0644 "$ROOT"/config/includes.chroot/usr/share/icons/hicolor/scalable/apps/*.svg /usr/share/icons/hicolor/scalable/apps/
install -m 0644 "$ROOT/config/includes.chroot/usr/share/applications/nova-finder.desktop" /usr/share/applications/nova-finder.desktop
install -m 0644 "$ROOT/config/includes.chroot/usr/share/applications/nova-about.desktop" /usr/share/applications/nova-about.desktop
install -m 0644 "$ROOT/config/includes.chroot/usr/share/applications/nova-update.desktop" /usr/share/applications/nova-update.desktop
install -m 0644 "$ROOT/config/includes.chroot/usr/share/applications/nova-launchpad.desktop" /usr/share/applications/nova-launchpad.desktop
install -m 0644 "$ROOT/config/includes.chroot/usr/share/applications/nova-settings.desktop" /usr/share/applications/nova-settings.desktop
install -m 0644 "$ROOT/config/includes.chroot/usr/share/applications/nova-effects.desktop" /usr/share/applications/nova-effects.desktop
install -m 0644 "$ROOT/config/includes.chroot/usr/share/applications/nova-wallpaper-chooser.desktop" /usr/share/applications/nova-wallpaper-chooser.desktop
install -m 0644 "$ROOT/config/includes.chroot/var/lib/lightdm/.config/gtk-3.0/gtk.css" /var/lib/lightdm/.config/gtk-3.0/gtk.css
chown lightdm:lightdm /var/lib/lightdm/.config/gtk-3.0/gtk.css 2>/dev/null || true
/usr/lib/nova-aio/apply-app-icons
install -m 0644 "$ROOT/config/includes.chroot/usr/share/plank/themes/NOVA-Glass/dock.theme" /usr/share/plank/themes/NOVA-Glass/dock.theme
install -m 0644 "$ROOT/config/includes.chroot/usr/share/plymouth/themes/novaos/novaos.plymouth" /usr/share/plymouth/themes/novaos/novaos.plymouth
install -m 0644 "$ROOT/config/includes.chroot/usr/share/nova-aio/gtk.css" /usr/share/nova-aio/gtk.css
install -m 0644 "$ROOT/config/includes.chroot/usr/share/nova-aio/picom.conf" /usr/share/nova-aio/picom.conf
install -m 0644 "$ROOT/config/includes.chroot/usr/share/nova-aio/picom-glass.conf" /usr/share/nova-aio/picom-glass.conf
install -m 0644 "$ROOT/config/includes.chroot/usr/share/nova-aio/picom-fallback.conf" /usr/share/nova-aio/picom-fallback.conf
install -m 0644 "$ROOT/config/includes.chroot/etc/lightdm/lightdm.conf.d/60-nova-greeter.conf" /etc/lightdm/lightdm.conf.d/60-nova-greeter.conf
install -m 0644 "$ROOT/config/includes.chroot/etc/lightdm/lightdm-gtk-greeter.conf" /etc/lightdm/lightdm-gtk-greeter.conf
install -m 0644 "$ROOT/config/includes.chroot/etc/novaos-release" /etc/novaos-release
install -m 0644 "$ROOT/config/includes.chroot/etc/novaos-updater.conf" /etc/novaos-updater.conf
install -m 0644 "$ROOT/config/includes.chroot/etc/systemd/system/novaos-update-check.service" /etc/systemd/system/novaos-update-check.service
install -m 0644 "$ROOT/config/includes.chroot/etc/systemd/system/novaos-update-check.timer" /etc/systemd/system/novaos-update-check.timer
install -m 0644 "$ROOT/config/includes.chroot/etc/systemd/system/nova-disable-live-autologin.service" /etc/systemd/system/nova-disable-live-autologin.service
if [[ -f "$ROOT/config/includes.chroot/etc/novaos-build-commit" ]]; then
    install -m 0644 "$ROOT/config/includes.chroot/etc/novaos-build-commit" /etc/novaos-build-commit
elif command -v git >/dev/null 2>&1; then
    git -C "$ROOT" rev-parse HEAD > /etc/novaos-build-commit 2>/dev/null || true
fi
install -m 0644 "$ROOT/config/includes.chroot/etc/plymouth/plymouthd.conf" /etc/plymouth/plymouthd.conf

for file in nova-desktop-first-run.desktop nova-network.desktop nova-startup-sound.desktop; do
    install -m 0644 "$ROOT/config/includes.chroot/etc/xdg/autostart/$file" "/etc/xdg/autostart/$file"
done

python3 /usr/lib/nova-aio/generate-assets.py
if ! command -v plymouth-set-default-theme >/dev/null 2>&1; then
    echo "ERROR: falta plymouth-set-default-theme; no se puede integrar el splash NOVAOS." >&2
    exit 1
fi
plymouth-set-default-theme --rebuild-initrd novaos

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
systemctl daemon-reload
systemctl enable --now novaos-update-check.timer
systemctl enable nova-disable-live-autologin.service
systemctl enable fwupd.service 2>/dev/null || true
systemctl enable NetworkManager 2>/dev/null || true

python3 - <<'PY'
from pathlib import Path
import re
p = Path("/etc/default/grub")
if p.exists():
    result = []
    for line in p.read_text().splitlines():
        if line.startswith("GRUB_CMDLINE_LINUX_DEFAULT="):
            m = re.match(r'GRUB_CMDLINE_LINUX_DEFAULT="(.*)"', line)
            if m:
                args = m.group(1).split()
                for arg in ("quiet", "splash"):
                    if arg not in args:
                        args.append(arg)
                line = 'GRUB_CMDLINE_LINUX_DEFAULT="' + " ".join(args) + '"'
        result.append(line)
    p.write_text("\n".join(result) + "\n")
PY
if command -v update-grub >/dev/null 2>&1; then update-grub >/dev/null 2>&1 || true; fi
gtk-update-icon-cache -f /usr/share/icons/hicolor >/dev/null 2>&1 || true
gtk-update-icon-cache -f /usr/share/icons/WhiteSur >/dev/null 2>&1 || true
update-desktop-database /usr/share/applications >/dev/null 2>&1 || true

mkdir -p "$USER_HOME/.config/nova-aio"
rm -f "$USER_HOME/.config/nova-aio/desktop-profile-version"
chown -R "$TARGET_USER:$TARGET_USER" "$USER_HOME/.config/nova-aio" 2>/dev/null || true

if [[ -S "/run/user/$USER_ID/bus" && -n "${DISPLAY:-}" ]]; then
    runuser -u "$TARGET_USER" -- env \
        HOME="$USER_HOME" USER="$TARGET_USER" LOGNAME="$TARGET_USER" \
        DISPLAY="$DISPLAY" XAUTHORITY="${XAUTHORITY:-$USER_HOME/.Xauthority}" \
        XDG_RUNTIME_DIR="/run/user/$USER_ID" \
        DBUS_SESSION_BUS_ADDRESS="${DBUS_SESSION_BUS_ADDRESS:-unix:path=/run/user/$USER_ID/bus}" \
        /usr/lib/nova-aio/apply-desktop-profile --force || true
fi

echo
echo "NOVAOS instalado: macOS-inspired menu bar, Finder, Launchpad, glass dock and login screen."
echo "Plymouth y el sonido NOVA originales están instalados; reinicia para comprobar el splash y la sesión."
echo "El menú global solo funciona en aplicaciones compatibles con AppMenu/GTK."
