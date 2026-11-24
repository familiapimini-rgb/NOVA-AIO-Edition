#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
fail=0
for required in \
  build.sh install-nova-desktop.sh nova-debug.sh LIMPIAR-BUILD.sh README_ES.md ESPECIFICACIONES.md GRABAR_USB.md \
  config/package-lists/nova-aio.list.chroot \
  config/hooks/live/0100-nova-branding.hook.chroot \
  config/hooks/live/0200-nova-desktop.hook.chroot \
  config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile \
  config/includes.chroot/etc/xdg/autostart/nova-desktop-first-run.desktop \
  config/includes.chroot/usr/share/applications/nova-finder.desktop \
  config/includes.chroot/usr/share/icons/hicolor/scalable/apps/nova-finder.svg \
  config/includes.chroot/usr/share/plank/themes/NOVA-Glass/dock.theme \
  config/includes.chroot/usr/share/backgrounds/nova/nova-wallpaper.svg \
  .github/workflows/build-iso.yml; do
  if [[ ! -e "$ROOT/$required" ]]; then echo "FALTA: $required"; fail=1; fi
done
for script in "$ROOT"/*.sh "$ROOT"/config/hooks/live/*.hook.chroot "$ROOT"/config/includes.chroot/usr/lib/nova-aio/apply-desktop-profile; do
  [[ -f "$script" ]] || continue
  if bash -n "$script"; then echo "Sintaxis OK: ${script#$ROOT/}"; else fail=1; fi
done
if grep -nF '${' "$ROOT/config/hooks/live/0200-nova-desktop.hook.chroot"; then
  echo 'ERROR: interpolación doble $${...} encontrada en el hook de escritorio.'
  fail=1
fi
if grep -RInE '^[[:space:]]*policykit-1[[:space:]]*
  echo 'ERROR: se encontró el nombre antiguo policykit-1; Debian 13 utiliza polkitd/pkexec.'
  fail=1
fi
for pkg in firmware-amd-graphics calamares plank pipewire-pulse zram-tools; do
  if ! grep -qx "$pkg" "$ROOT/config/package-lists/nova-aio.list.chroot"; then
    echo "ERROR: falta $pkg en la lista de paquetes."; fail=1
  fi
done
if [[ "$fail" -ne 0 ]]; then echo 'VALIDACIÓN FALLIDA.'; exit 1; fi
echo 'Estructura y sintaxis del proyecto: OK.'
echo 'Nota: la validación no resuelve paquetes, no construye la ISO ni prueba el hardware.'
 "$ROOT/config/package-lists"; then
  echo 'ERROR: se encontró el nombre antiguo policykit-1; Debian 13 utiliza polkitd/pkexec.'
  fail=1
fi
for pkg in firmware-amd-graphics calamares plank pipewire-pulse zram-tools; do
  if ! grep -qx "$pkg" "$ROOT/config/package-lists/nova-aio.list.chroot"; then
    echo "ERROR: falta $pkg en la lista de paquetes."; fail=1
  fi
done
if [[ "$fail" -ne 0 ]]; then echo 'VALIDACIÓN FALLIDA.'; exit 1; fi
echo 'Estructura y sintaxis del proyecto: OK.'
echo 'Nota: la validación no resuelve paquetes, no construye la ISO ni prueba el hardware.'
