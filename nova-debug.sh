#!/usr/bin/env bash
set -Eeuo pipefail

USER_NAME="${SUDO_USER:-${USER:-$(id -un)}}"
USER_HOME="$(getent passwd "$USER_NAME" | cut -d: -f6)"
[[ -n "$USER_HOME" && -d "$USER_HOME" ]] || USER_HOME="$HOME"
STAMP="$(date +%Y%m%d-%H%M%S)"
OUT="$USER_HOME/NOVA-DEBUG-$STAMP"
mkdir -p "$OUT"
REPORT="$OUT/report.txt"

if [[ "$EUID" -eq 0 ]]; then ROOT=(); else
  command -v sudo >/dev/null 2>&1 || { echo "Instala sudo para recopilar registros protegidos."; exit 2; }
  sudo -v
  ROOT=(sudo)
fi

exec > >(tee "$REPORT") 2>&1
section(){ printf '\n\n========== %s ==========\n' "$*"; }
run(){ printf '\n$'; printf ' %q' "$@"; printf '\n'; "$@" 2>&1 || printf '[código %s]\n' "$?"; }
run_root(){ printf '\n$'; printf ' %q' "${ROOT[@]}" "$@"; printf '\n'; "${ROOT[@]}" "$@" 2>&1 || printf '[código %s]\n' "$?"; }
run_shell(){ local title="$1" script="$2"; printf '\n--- %s ---\n' "$title"; bash -c "$script" 2>&1 || true; }

section "SISTEMA"
date -Is
run cat /etc/os-release
run uname -a
run hostnamectl
run pacman -Q linux-cachyos linux-firmware-mediatek novaos-core 2>/dev/null || true

section "CPU / RAM / ALMACENAMIENTO"
run lscpu
run free -h
run df -hT /
run lsblk -o NAME,TYPE,SIZE,FSTYPE,MOUNTPOINTS,MODEL

section "GPU / VULKAN"
run lspci -nnk
command -v glxinfo >/dev/null 2>&1 && run glxinfo -B || true
command -v vulkaninfo >/dev/null 2>&1 && run_shell "Vulkan" "vulkaninfo --summary | head -n 100" || true

section "MT7902 / RED"
run lspci -nnk -d 14c3:7902
run modinfo mt7921e
run iw dev
run rfkill list
run nmcli device status
run_root journalctl -b -k --no-pager | grep -Ei 'mt7921|mt7902|firmware|wlan|wifi|NetworkManager' | tail -n 250 || true

section "SECURE BOOT / EFI"
run mokutil --sb-state
run mokutil --list-enrolled
command -v sbctl >/dev/null 2>&1 && run sbctl status || true
[[ -d /sys/firmware/efi ]] && run efibootmgr -v || echo "Arranque Legacy BIOS: no hay variables EFI."
run findmnt

section "ESCRITORIO OPENBOX / TINT2 / PLANK"
run_shell "Procesos" 'pgrep -a -f "openbox|tint2|plank|picom|lightdm" || true'
run_shell "Versiones" 'openbox --version 2>&1 | head -n 2; plank --version 2>&1 | head -n 2; picom --version 2>&1 | head -n 2'

section "AUDIO"
command -v wpctl >/dev/null 2>&1 && run wpctl status || true
command -v pactl >/dev/null 2>&1 && run pactl info || true

section "ENERGIA / TERMAL / ZRAM"
run_root powerprofilesctl list
run_root sensors
run_root zramctl
run_root swapon --show
run_root cat /sys/class/powercap/intel-rapl:0/constraint_0_power_limit_uw 2>/dev/null || true
run_root systemctl --failed --no-pager

section "ERRORES DEL ARRANQUE"
run_root journalctl -b -p warning..alert --no-pager -n 350
run_root dmesg -T | grep -Ei 'error|failed|firmware|thermal|wifi|wlan|drm|gpu|snd|audio' | tail -n 250 || true

section "FIN"
echo "Informe: $REPORT"
tar -czf "$USER_HOME/NOVA-DEBUG-$STAMP.tar.gz" -C "$USER_HOME" "NOVA-DEBUG-$STAMP"
if [[ "$EUID" -eq 0 ]]; then
  chown -R "$USER_NAME:$(id -gn "$USER_NAME")" "$OUT" "$USER_HOME/NOVA-DEBUG-$STAMP.tar.gz"
fi
echo "Archivo: $USER_HOME/NOVA-DEBUG-$STAMP.tar.gz"
