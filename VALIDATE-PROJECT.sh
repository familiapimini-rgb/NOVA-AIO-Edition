#!/usr/bin/env bash
set -Eeuo pipefail
ROOT="$(cd -- "$(dirname -- "$0")" && pwd)"
cd "$ROOT"
FAIL=0
fail(){ echo "FAIL: $*" >&2; FAIL=1; }
pass(){ echo "PASS: $*"; }

required=(
  build.sh install-nova-desktop.sh README_ES.md
  config/package-lists/nova-aio.list.chroot
  config/archives/cutefish.list.chroot
  config/archives/cutefish.key.chroot
  config/includes.chroot/usr/share/wayland-sessions/cutefish-wayland.desktop
  config/hooks/live/0100-nova-branding.hook.chroot
  config/hooks/live/0200-nova-desktop.hook.chroot
  config/includes.chroot/etc/novaos-release
  config/includes.chroot/usr/share/backgrounds/nova/nova-river.svg
  config/includes.chroot/usr/share/backgrounds/nova/nova-coast.svg
  config/includes.chroot/usr/share/backgrounds/nova/nova-lake.svg
  config/includes.chroot/usr/share/backgrounds/nova/nova-dunes.svg
  config/includes.chroot/usr/lib/nova-aio/nova-hardware-report
  config/includes.chroot/usr/lib/nova-aio/novaos-update-manager.py
  config/includes.chroot/usr/share/applications/nova-finder.desktop
  config/includes.chroot/usr/share/applications/nova-settings.desktop
  config/includes.chroot/usr/share/applications/nova-update.desktop
  config/includes.chroot/usr/share/applications/nova-hardware-report.desktop
  config/includes.chroot/usr/share/applications/nova-browser.desktop
  config/includes.chroot/etc/xdg/autostart/nova-startup-sound.desktop
  config/includes.chroot/usr/share/plymouth/themes/novaos/novaos.plymouth
  config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh
  vendor/cutefish-sources.lock
  config/includes.chroot/usr/lib/novaos/qemu-session-marker
  config/includes.chroot/etc/systemd/system/nova-qemu-session-marker.service
  config/includes.chroot/etc/systemd/system/nova-qemu-session-marker.path
  config/includes.chroot/usr/lib/nova-aio/startup-chime
  config/includes.chroot/etc/xdg/autostart/nova-startup-sound.desktop
  config/includes.chroot/usr/share/icons/hicolor/scalable/apps/nova-menu.svg
  scripts/test-live-image.sh
  scripts/test-boot-qemu.sh
  .github/workflows/novaos-pipeline.yml
)
for item in "${required[@]}"; do
  [[ -s "$item" ]] || fail "missing: $item"
done
(( FAIL == 0 )) && pass "Project structure and NOVA assets"

PKG="config/package-lists/nova-aio.list.chroot"
for package in cutefish-desktop cutefish-compositor cutefish-core cutefish-dm \
  cutefish-filemanager cutefish-settings cutefish-terminal cutefish-installer \
  chromium xwayland live-boot live-config network-manager pipewire-audio \
  gir1.2-gtk-3.0 appmenu-gtk3-module appmenu-registrar qt6-wayland qt6-svg-plugins qtwayland5 \
  pipewire-pulse wireplumber firmware-amd-graphics amd64-microcode intel-microcode \
  mesa-vulkan-drivers grub-efi-amd64-bin grub-pc-bin squashfs-tools zram-tools; do
  grep -Eq "^[[:space:]]*$package([[:space:]]|$)" "$PKG" || fail "missing package: $package"
done
for package in xfce4 xfce4-session xfce4-panel xfwm4 plank picom lightdm \
  lightdm-gtk-greeter calamares labwc greetd tuigreet; do
  if grep -Eq "^[[:space:]]*$package([[:space:]]|$)" "$PKG"; then
    fail "legacy desktop package in package-list: $package"
  fi
done
(( FAIL == 0 )) && pass "NOVA Desktop source fork; previous XFCE/labwc/greetd stack excluded"
if grep -Eq "^[[:space:]]*cutefish-icons([[:space:]]|$)" "$PKG"; then fail "nonexistent cutefish-icons package must be built from source"; fi

grep -Fq 'trixie-nightly main' config/archives/cutefish.list.chroot || fail "Cutefish repository line missing."
fingerprint="$(gpg --show-keys --with-colons config/archives/cutefish.key.chroot 2>/dev/null | awk -F: '$1=="fpr" {print $10; exit}')"
[[ "$fingerprint" == 5F527F0CB9764BA0AF99BAE5F4A430BC9E1091A7 ]] || fail "Cutefish signing key fingerprint unexpected."
(( FAIL == 0 )) && pass "Cutefish APT repository signature key"

bash -n build.sh || fail "build.sh syntax"
bash -n install-nova-desktop.sh || fail "installer syntax"
bash -n config/hooks/live/0100-nova-branding.hook.chroot || fail "branding hook syntax"
bash -n config/hooks/live/0200-nova-desktop.hook.chroot || fail "desktop hook syntax"
bash -n config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "Cutefish source customization syntax"
bash -n config/includes.chroot/usr/lib/nova-aio/startup-chime || fail "NOVA session-ready autostart syntax"
bash -n config/includes.chroot/usr/lib/novaos/qemu-session-marker || fail "NOVA QEMU marker syntax"
bash -n scripts/test-boot-qemu.sh || fail "QEMU graphical login test syntax"
bash -n scripts/test-live-image.sh || fail "Live ISO inspection test syntax"

python3 - <<'PY' || FAIL=1
from pathlib import Path
from xml.etree import ElementTree
root = Path("config/includes.chroot")
for source in (root / "usr/lib/nova-aio").glob("*.py"):
    compile(source.read_text(encoding="utf-8"), str(source), "exec")
    print("Python OK:", source)
for icon in (root / "usr/share/icons/hicolor/scalable/apps").glob("*.svg"):
    ElementTree.parse(icon)
for wallpaper in (root / "usr/share/backgrounds/nova").glob("*.svg"):
    ElementTree.parse(wallpaper)
print("SVG/Python syntax OK")
PY
(( FAIL == 0 )) && pass "Python and SVG assets"

if command -v desktop-file-validate >/dev/null 2>&1; then
  while IFS= read -r -d '' desktop; do
    desktop-file-validate "$desktop" || fail "invalid desktop file: $desktop"
  done < <(find config -type f -name '*.desktop' -print0)
fi

grep -Fq 'systemctl enable cutefish-dm.service' config/hooks/live/0200-nova-desktop.hook.chroot || fail "Cutefish DM not enabled"
grep -Fq 'Default=nova' config/hooks/live/0200-nova-desktop.hook.chroot || fail "NOVA Wayland default session not configured"
grep -Fq 'Name=NOVA Desktop' config/hooks/live/0200-nova-desktop.hook.chroot || fail "NOVA Wayland session descriptor missing"
grep -Fq 'XDG_CURRENT_DESKTOP=NOVA:Cutefish' config/hooks/live/0200-nova-desktop.hook.chroot || fail "NOVA session environment identity missing"
grep -Fq 'GlassTint=0.72' config/hooks/live/0200-nova-desktop.hook.chroot || fail "Dock glass tint not configured"
grep -Fq 'MagnifiedIconSize=104' config/hooks/live/0200-nova-desktop.hook.chroot || fail "Dock magnification not configured"
grep -Fq 'Visibility=2' config/hooks/live/0200-nova-desktop.hook.chroot || fail "Dock intelligent hide not configured"
grep -Fq 'Wallpaper=/usr/share/backgrounds/cutefishos/novaos/nova-river.png' config/hooks/live/0200-nova-desktop.hook.chroot || fail "NOVA wallpaper not configured"
grep -Fq 'live-config.noautologin' build.sh || fail "Live login password screen is not enforced"
grep -Fq 'user-password=live' build.sh || fail "Live password is not explicitly provisioned"
grep -Fq 'kFontPointSize = 13' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "NOVA menu bar font patch is missing"
grep -Fq 'kHeight = 42' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "NOVA menu bar height patch is missing"
grep -Fq 'novaMenuIcon' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "NOVA top-left system menu icon patch is missing"
grep -Fq 'menu_bar_window.cpp' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "NOVA top bar glass patch is missing"
grep -Fq 'm_label->setFontSize(17);' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "Large upper-right clock patch is missing"
grep -Fq 'CORE_COMMIT="a4c62455ff628dda79d6650bae7be2eddce05099"' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "Pinned Cutefish core source revision is missing"
grep -Fq 'DM_COMMIT="36abaf4a7e44430b0c3306330d7f80baa55bc052"' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "Pinned Cutefish display-manager source revision is missing"
grep -Fq 'm_compositorProcess->start(kCompositor, m_waylandSocket, m_controlSocket, 150000,' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "Slow compositor readiness timeout patch is missing"
grep -Fq 'static constexpr int kControlTimeoutMs = 150000;' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "Slow display-manager takeover timeout patch is missing"
grep -Fq 'm_date = addChild<RaisedLabel>(20,' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "NOVA login date size invariant is missing"
grep -Fq 'm_time = addChild<RaisedLabel>(96,' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "NOVA login clock size invariant is missing"
grep -Fq 'm_brand = addChild<RaisedLabel>(15,' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "NOVA AuthScreen wordmark patch is missing"
grep -Fq 'm_password->setPlaceholder(tr("Contraseña"));' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "NOVA Spanish AuthScreen prompt patch is missing"
grep -Fq 'novaos-cutefish-patches.txt' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "NOVA source patch report is missing"
grep -Fq 'ICONS_COMMIT="79e92537a2c67d7023db9fd9395b36f09de18218"' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "Pinned Cutefish icon theme build is missing"
grep -Fq 'cutefishos/icons' vendor/cutefish-sources.lock || fail "Cutefish icon theme source is not pinned"
grep -Fq 'dpkg-divert --local --rename --add' config/includes.chroot/usr/lib/novaos/build-nova-cutefish-compositor.sh || fail "Upstream compositor backup/diversion is missing"
grep -Fq 'systemctl enable nova-qemu-session-marker.path' config/hooks/live/0200-nova-desktop.hook.chroot || fail "Graphical session QA marker is not enabled"
grep -Fq 'chmod 0755 /usr/lib/novaos/qemu-session-marker /usr/lib/nova-aio/startup-chime' config/hooks/live/0100-nova-branding.hook.chroot || fail "NOVA session markers are not made executable before preflight"
grep -Fq 'required_configuration=(' config/hooks/live/0100-nova-branding.hook.chroot || fail "NOVA configuration files are not checked separately from executables"
grep -Fqx 'Exec=/usr/bin/cutefish-wayland-session' config/includes.chroot/usr/share/wayland-sessions/cutefish-wayland.desktop || fail "Cutefish Wayland session Exec is missing"
grep -Fqx 'TryExec=/usr/bin/cutefish-compositor' config/includes.chroot/usr/share/wayland-sessions/cutefish-wayland.desktop || fail "Cutefish Wayland session TryExec is missing"
grep -Fq 'user-password=live' build.sh || fail "Live account password is not explicit"
(( FAIL == 0 )) && pass "NOVA source fork, NOVA session identity, AuthScreen, Dock Glass, global menu and wallpaper configured"

if (( FAIL != 0 )); then
  echo "NOVAOS validation failed." >&2
  exit 1
fi
echo "NOVAOS VALIDATION PASSED."
