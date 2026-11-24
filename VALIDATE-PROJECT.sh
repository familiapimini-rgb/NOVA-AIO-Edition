#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd)"
fail=0
for required in \
  build.sh LIMPIAR-BUILD.sh README_ES.md ESPECIFICACIONES.md GRABAR_USB.md \
  config/package-lists/nova-aio.list.chroot \
  config/hooks/live/0100-nova-branding.hook.chroot \
  config/includes.chroot/usr/share/backgrounds/nova/nova-wallpaper.svg \
  .github/workflows/build-iso.yml; do
  if [[ ! -e "$ROOT/$required" ]]; then echo "FALTA: $required"; fail=1; fi
done
for script in "$ROOT"/*.sh "$ROOT"/config/hooks/live/*.hook.chroot; do
  [[ -f "$script" ]] || continue
  if bash -n "$script"; then echo "Sintaxis OK: ${script#$ROOT/}"; else fail=1; fi
done
if grep -RInE '^[[:space:]]*policykit-1[[:space:]]*$' "$ROOT/config/package-lists"; then
  echo 'ERROR: se encontró el nombre antiguo policykit-1; Debian 13 utiliza polkitd/pkexec.'
  fail=1
fi
if ! grep -q '^firmware-amd-graphics$' "$ROOT/config/package-lists/nova-aio.list.chroot"; then
  echo 'ERROR: falta firmware-amd-graphics.'; fail=1
fi
if ! grep -q '^calamares$' "$ROOT/config/package-lists/nova-aio.list.chroot"; then
  echo 'ERROR: falta Calamares.'; fail=1
fi
if [[ "$fail" -ne 0 ]]; then echo 'VALIDACIÓN FALLIDA.'; exit 1; fi
echo 'Estructura y sintaxis del proyecto: OK.'
echo 'Nota: esta validación no descarga paquetes, no construye la ISO ni prueba el arranque.'
