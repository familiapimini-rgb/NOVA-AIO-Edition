#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)"
PROFILE="$ROOT/nova-cachyos"
fail(){ echo "FAIL: $*" >&2; exit 1; }
grep -qx 'linux-cachyos' "$PROFILE/packages.x86_64" || fail "linux-cachyos kernel missing"
grep -qx 'linux-cachyos-eac' "$PROFILE/packages.x86_64" || fail "EAC kernel missing"
grep -qx 'linux-firmware-mediatek' "$PROFILE/packages.x86_64" || fail "MediaTek firmware package missing"
grep -qx 'novaos-core' "$PROFILE/packages.x86_64" || fail "NOVAOS core package missing"
if grep -Eqi '^(apt|apt-get|dpkg|live-build|debian|firmware-mediatek)$' "$PROFILE/packages.x86_64"; then
  fail "Debian packages/build system found in Arch package list"
fi
for file in "$PROFILE"/scripts/*.sh; do bash -n "$file" || fail "shell syntax: $file"; done
python -m compileall -q "$PROFILE/rootfs/usr/lib/nova-aio" || fail "Python syntax error"
grep -q '14c3:7902' "$PROFILE/rootfs/usr/lib/nova-aio/nova-wifi-diagnostic.py" || fail "MT7902 PCI diagnostic missing"
grep -q 'WIFI_MT7902_patch_mcu_1_1_hdr.bin' "$PROFILE/rootfs/usr/lib/nova-aio/nova-wifi-diagnostic.py" || fail "MT7902 patch check missing"
grep -q 'WIFI_RAM_CODE_MT7902_1.bin' "$PROFILE/rootfs/usr/lib/nova-aio/nova-wifi-diagnostic.py" || fail "MT7902 RAM code check missing"
grep -q 'PROCHOT' "$PROFILE/rootfs/usr/lib/nova-aio/nova-performance.py" || fail "thermal protection statement missing"
grep -q 'pacman -Syu' "$PROFILE/rootfs/usr/lib/nova-aio/novaos-update-manager.py" || fail "native Arch updater missing"
echo "NOVAOS CachyOS static validation: PASS"
