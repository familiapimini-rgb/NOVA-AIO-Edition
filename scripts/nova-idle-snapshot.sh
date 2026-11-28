#!/usr/bin/env bash
set -Eeuo pipefail

echo "NOVA Idle Snapshot — $(date -Is)"
echo "== Memoria (Linux cache se recupera; mirar available) =="
free -h
echo
echo "== Top 15 procesos por RSS =="
ps -eo pid,comm,rss,%cpu --sort=-rss | head -n 16
echo
echo "== Servicios relevantes =="
for unit in NetworkManager bluetooth ModemManager cups avahi-daemon fwupd zramswap; do
  if systemctl list-unit-files "$unit.service" --no-legend 2>/dev/null | grep -q "$unit.service"; then
    printf "%-20s " "$unit"
    systemctl is-active "$unit.service" 2>/dev/null || true
  fi
done
echo
echo "== Compositor / dock =="
pgrep -a -x picom || true
pgrep -a -x compiz || true
pgrep -a -x plank || true
echo
echo "== Tamaño instalado de paquetes (top 20) =="
if command -v dpkg-query >/dev/null; then
  dpkg-query -W -f='${Installed-Size}\t${Package}\n' 2>/dev/null | sort -nr | head -n 20 | awk '{printf "%7.1f MiB  %s\n",$1/1024,$2}'
fi
echo
echo "Snapshot terminado; no se modificó ningún servicio ni configuración."
