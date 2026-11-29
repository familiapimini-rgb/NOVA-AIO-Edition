#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$ROOT"

required=(
  build.sh install-nova-desktop.sh README_ES.md
  ARQUITECTURA-NOVAOS-OWN-SHELL.md
  config/package-lists/nova-aio.list.chroot
  config/hooks/live/0100-nova-branding.hook.chroot
  config/hooks/live/0200-nova-desktop.hook.chroot
  config/includes.chroot/usr/bin/nova-session
  config/includes.chroot/usr/bin/nova-shell
  config/includes.chroot/usr/bin/nova-launcher
  config/includes.chroot/usr/bin/nova-control-center
  config/includes.chroot/usr/lib/novaos/nova-shell.py
  config/includes.chroot/etc/greetd/config.toml
  config/includes.chroot/etc/xdg/labwc/rc.xml
  config/includes.chroot/etc/xdg/labwc/autostart
  config/includes.chroot/usr/share/wayland-sessions/nova.desktop
)
for path in "${required[@]}"; do
  [[ -s "$path" ]] || { echo "ERROR: falta archivo requerido: $path" >&2; exit 1; }
done

packages="config/package-lists/nova-aio.list.chroot"
for package in labwc greetd tuigreet swaybg swaylock gtk-layer-shell gir1.2-gtklayershell-0.1; do
  grep -Eq "^(${package}|gir1.2-gtklayershell-0.1)$" "$packages" || {
    echo "ERROR: falta paquete para NOVA Desktop: $package" >&2; exit 1;
  }
done
for forbidden in xfce4 xfce4-session xfce4-panel xfwm4 plank picom cutefish-desktop cutefish-dm lightdm calamares; do
  if grep -Fxq "$forbidden" "$packages"; then
    echo "ERROR: el paquete-list incluye escritorio/gestor antiguo: $forbidden" >&2
    exit 1
  fi
done

bash -n build.sh
bash -n config/hooks/live/0100-nova-branding.hook.chroot
bash -n config/hooks/live/0200-nova-desktop.hook.chroot
bash -n config/includes.chroot/usr/bin/nova-session
sh -n config/includes.chroot/usr/bin/nova-shell
sh -n config/includes.chroot/usr/bin/nova-launcher
sh -n config/includes.chroot/etc/xdg/labwc/autostart

python3 -m py_compile \
  config/includes.chroot/usr/lib/novaos/nova-shell.py \
  config/includes.chroot/usr/bin/nova-control-center
rm -rf config/includes.chroot/usr/lib/novaos/__pycache__ config/includes.chroot/usr/bin/__pycache__

python3 - <<'PY'
from pathlib import Path
from xml.etree import ElementTree
for path in (
    Path("config/includes.chroot/etc/xdg/labwc/rc.xml"),
):
    ElementTree.parse(path)
    print(f"XML OK: {path}")
PY

if command -v desktop-file-validate >/dev/null 2>&1; then
  desktop-file-validate config/includes.chroot/usr/share/wayland-sessions/nova.desktop
  desktop-file-validate config/includes.chroot/usr/share/applications/nova-control-center.desktop
fi

grep -q 'nova-session' config/includes.chroot/usr/share/wayland-sessions/nova.desktop
grep -q 'labwc' config/includes.chroot/usr/bin/nova-session
grep -q 'GtkLayerShell' config/includes.chroot/usr/lib/novaos/nova-shell.py
echo "NOVAOS VALIDATION PASSED: Debian base + native NOVA Wayland session/shell."
