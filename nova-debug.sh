#!/usr/bin/env bash
set -Eeuo pipefail

USER_NAME="${SUDO_USER:-$USER}"
USER_HOME="$(getent passwd "$USER_NAME" | cut -d: -f6)"
[[ -n "$USER_HOME" && -d "$USER_HOME" ]] || USER_HOME="$HOME"
STAMP="$(date +%Y%m%d-%H%M%S)"
OUT="$USER_HOME/NOVA-DEBUG-$STAMP"
mkdir -p "$OUT"
REPORT="$OUT/report.txt"

if [[ "$EUID" -eq 0 ]]; then
    ROOT=()
else
    command -v sudo >/dev/null 2>&1 || { echo "Instala sudo para capturar logs del kernel."; exit 2; }
    sudo -v
    ROOT=(sudo)
fi

exec > >(tee "$REPORT") 2>&1
section() { printf '\n\n========== %s ==========\n' "$*"; }
run() {
    printf '\n$'
    printf ' %q' "$@"
    printf '\n'
    "$@" 2>&1 || printf '[comando terminó con código %s]\n' "$?"
}
run_shell() {
    local title="$1" script="$2"
    printf '\n--- %s ---\n' "$title"
    bash -c "$script" 2>&1 || printf '[consulta terminó con código %s]\n' "$?"
}

section "NOVA DEBUG: FECHA / SISTEMA"
date -Is
run cat /etc/os-release
run uname -a
run hostnamectl
run_shell "Sesión gráfica" 'printf "XDG_CURRENT_DESKTOP=%s\nXDG_SESSION_TYPE=%s\nDISPLAY=%s\nWAYLAND_DISPLAY=%s\n" "$XDG_CURRENT_DESKTOP" "$XDG_SESSION_TYPE" "$DISPLAY" "$WAYLAND_DISPLAY"'

section "HARDWARE / RAM / DISCO"
run lscpu
run free -h
run df -hT /
run lsblk -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINTS,MODEL
command -v lspci >/dev/null 2>&1 && run lspci -nnk || echo "lspci no instalado"
command -v lsusb >/dev/null 2>&1 && run lsusb || echo "lsusb no instalado"

section "GPU / DRIVER / ACELERACIÓN"
run_shell "Controladores PCI de vídeo" 'lspci -nnk | grep -A5 -Ei "VGA|3D|Display" || true'
run_shell "Módulos gráficos" 'lsmod | grep -E "amdgpu|radeon|drm|gpu" || true'
run_shell "Firmware AMD/DRM: errores del arranque actual" 'sudo journalctl -b -k --no-pager | grep -Ei "amdgpu|radeon|drm|firmware|gpu|ring.*timeout|failed|error" | tail -n 220 || true'
command -v glxinfo >/dev/null 2>&1 && run glxinfo -B || echo "glxinfo no instalado"
command -v vulkaninfo >/dev/null 2>&1 && run_shell "Vulkan" 'vulkaninfo --summary 2>&1 | head -n 100' || echo "vulkaninfo no instalado"
command -v xrandr >/dev/null 2>&1 && run xrandr --query || true

section "PANELES XFCE / PLANK"
command -v xfconf-query >/dev/null 2>&1 && {
    run xfconf-query -c xfce4-panel -p /panels
    run xfconf-query -c xfce4-panel -l -v
    run xfconf-query -c xfwm4 -p /general/theme
} || echo "xfconf-query no instalado"
command -v dconf >/dev/null 2>&1 && run dconf dump /net/launchpad/plank/docks/ || true
run_shell "Procesos de escritorio" 'pgrep -a -f "plank|xfce4-panel|xfwm4|picom" || true'
command -v plank >/dev/null 2>&1 && run plank --version || true

section "AUDIO"
command -v wpctl >/dev/null 2>&1 && run wpctl status || true
command -v pactl >/dev/null 2>&1 && run pactl info || true

section "SERVICIOS FALLIDOS"
run systemctl --failed --no-pager
run_shell "Servicios de NOVA" 'systemctl --no-pager --full status NetworkManager zramswap pipewire pipewire-pulse wireplumber lightdm 2>&1 | tail -n 180 || true'
run_shell "ZRAM / swap" 'sudo zramctl 2>&1; sudo swapon --show 2>&1; cat /etc/default/zramswap 2>&1 || true'

section "ERRORES Y WARNINGS DE ESTE ARRANQUE"
run_shell "Journal warning/error" 'sudo journalctl -b -p warning..alert --no-pager -n 350 2>&1'
run_shell "Dmesg: drivers, firmware y fallos" 'sudo dmesg -T 2>&1 | grep -Ei "error|failed|firmware|amdgpu|drm|gpu|snd|audio|wifi|wlan|usb" | tail -n 250 || true'

section "FIN"
echo "Reporte: $REPORT"
tar -czf "$USER_HOME/NOVA-DEBUG-$STAMP.tar.gz" -C "$USER_HOME" "NOVA-DEBUG-$STAMP"
if [[ "$EUID" -eq 0 ]]; then
    chown -R "$USER_NAME":"$(id -gn "$USER_NAME")" "$OUT" "$USER_HOME/NOVA-DEBUG-$STAMP.tar.gz"
fi
echo "Archivo comprimido: $USER_HOME/NOVA-DEBUG-$STAMP.tar.gz"
