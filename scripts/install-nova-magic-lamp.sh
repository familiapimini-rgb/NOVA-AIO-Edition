#!/usr/bin/env bash
set -Eeuo pipefail

# Install optional Compiz Magic Lamp effects; do not burden the default NOVA install.
if ! command -v apt-get >/dev/null || ! grep -qi debian /etc/os-release; then
  echo "Este complemento requiere Debian o un derivado con APT." >&2
  exit 1
fi
if [[ "$EUID" -eq 0 ]]; then
  echo "Ejecuta este complemento desde tu sesión normal, no como root." >&2
  exit 1
fi
if ! command -v sudo >/dev/null; then
  echo "Se necesita sudo para instalar los paquetes opcionales." >&2
  exit 1
fi

echo "Instalando Compiz y su decorador GTK como complemento opcional..."
sudo apt-get update
sudo apt-get install -y --no-install-recommends compiz compiz-gtk

mkdir -p "$HOME/.config/nova-aio"
touch "$HOME/.config/nova-aio/magic-lamp-ready"
chmod 600 "$HOME/.config/nova-aio/magic-lamp-ready"

echo "Magic Lamp disponible. Abre NOVA Effects y selecciona Magic Lamp."
echo "Si la sesión gráfica falla, vuelve a XFWM con Ctrl+Alt+F2, inicia sesión y ejecuta:"
echo "  xfwm4 --replace"
