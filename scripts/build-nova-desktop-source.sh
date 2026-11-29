#!/usr/bin/env bash
# Build the NOVA Desktop source stack from pinned, public upstream revisions.
# Run only inside the Debian 13 live-build chroot.
set -Eeuo pipefail

ROOT="/var/tmp/nova-desktop-source"
LOCK="/usr/share/novaos/cutefish-sources.lock"
LOG="/var/log/nova-desktop-source-build.log"
mkdir -p /usr/share/novaos /usr/share/doc/novaos/licenses "$ROOT"
exec > >(tee -a "$LOG") 2>&1

[[ -s "$LOCK" ]] || { echo "ERROR: falta el lock de fuentes $LOCK"; exit 2; }
export DEBIAN_FRONTEND=noninteractive
export NEEDRESTART_MODE=a

BUILD_PACKAGES=(
  git cmake ninja-build pkg-config clang python3 gettext curl minisign ca-certificates
  libwayland-dev libwayland-bin wayland-protocols
  libegl-dev libgles-dev libgbm-dev libdrm-dev
  libxkbcommon-dev libinput-dev libseat-dev libudev-dev libsystemd-dev libpam0g-dev
  libfontconfig-dev libfreetype-dev libharfbuzz-dev libicu-dev libexpat1-dev
  libpng-dev libjpeg-dev zlib1g-dev libwebp-dev libtiff-dev libheif-dev libjxl-dev
  liblcms2-dev libopenjp2-7-dev libhwy-dev libabsl-dev
  libpipewire-0.3-dev libspa-0.2-dev
  libavcodec-dev libavformat-dev libavutil-dev libswscale-dev libva-dev
  libxcb1-dev libxcb-composite0-dev libxcb-xfixes0-dev libxcb-shape0-dev libxcb-sync-dev
  libarchive-dev libfuse3-dev libmtp-dev libsmbclient-dev libssh-dev libzip-dev
  libcrypt-dev libxcursor-dev libpcre2-dev gtk-update-icon-cache
)
apt-get update
apt-get install -y --no-install-recommends "${BUILD_PACKAGES[@]}"

# A fresh temporary source tree prevents stale compiled objects crossing builds.
rm -rf "$ROOT/src" "$ROOT/build"
mkdir -p "$ROOT/src" "$ROOT/build"

while read -r name sha; do
  [[ -n "${name:-}" ]] || continue
  [[ "$name" != \#* ]] || continue
  [[ "$sha" =~ ^[0-9a-f]{40}$ ]] || { echo "Invalid revision for $name: $sha"; exit 3; }
  echo "=== Fetch $name @ $sha ==="
  git clone --quiet --filter=blob:none --no-checkout "https://github.com/cutefishos/$name.git" "$ROOT/src/$name"
  git -C "$ROOT/src/$name" fetch --quiet --depth=1 origin "$sha"
  git -C "$ROOT/src/$name" checkout --quiet --detach FETCH_HEAD
  test "$(git -C "$ROOT/src/$name" rev-parse HEAD)" = "$sha"
  mkdir -p "/usr/share/doc/novaos/licenses/$name"
  find "$ROOT/src/$name" -maxdepth 1 -type f -name 'LICENSE*' -exec cp -f {} "/usr/share/doc/novaos/licenses/$name/" \;
done < "$LOCK"

# Skia and PDFium are fetched at the exact revisions declared by the source projects.
echo "=== Fetch pinned Skia and PDFium dependencies ==="
bash "$ROOT/src/cutefish-toolkit/scripts/fetch-skia.sh"
bash "$ROOT/src/cutefish-framework/scripts/fetch-pdfium.sh"

build_component() {
  local name="$1"
  local src="$ROOT/src/$name"
  local build="$ROOT/build/$name"
  echo "=== Build and install $name ==="
  [[ -f "$src/CMakeLists.txt" ]] || { echo "Missing CMakeLists for $name"; exit 4; }
  cmake -S "$src" -B "$build" -G Ninja \
    -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_INSTALL_PREFIX=/usr \
    -DBUILD_TESTING=OFF
  cmake --build "$build" --parallel "$(nproc)"
  cmake --install "$build"
  ldconfig
}

# This order is the upstream project's documented dependency order.
for component in \
  cutefish-toolkit \
  cutefish-framework \
  icons \
  cutefish-core \
  filemanager \
  settings \
  xdg-desktop-portal-cutefish \
  cutefish-compositor \
  wallpapers; do
  build_component "$component"
done

# Fork the presentation as NOVA while retaining the upstream session and compositor
# binaries/API names needed by their cooperating processes.
SESSION="/usr/bin/cutefish-wayland-session"
if [[ -x "$SESSION" ]]; then
  cp -f "$SESSION" /usr/bin/nova-session
  sed -i \
    -e 's/XDG_CURRENT_DESKTOP=Cutefish/XDG_CURRENT_DESKTOP=NOVA:Cutefish/' \
    -e 's/XDG_SESSION_DESKTOP=Cutefish/XDG_SESSION_DESKTOP=NOVA/' \
    -e 's/DESKTOP_SESSION=Cutefish/DESKTOP_SESSION=nova/' \
    /usr/bin/nova-session
  chmod 0755 /usr/bin/nova-session
else
  echo "ERROR: el source build no instaló cutefish-wayland-session."
  exit 5
fi

if [[ -f /usr/share/wayland-sessions/cutefish-wayland.desktop ]]; then
  cp -f /usr/share/wayland-sessions/cutefish-wayland.desktop /usr/share/wayland-sessions/nova.desktop
  sed -i \
    -e 's/^Name=.*/Name=NOVA Desktop/' \
    -e 's|^Comment=.*|Comment=NOVAOS glass desktop session|' \
    -e 's|^Exec=.*|Exec=/usr/bin/nova-session|' \
    -e 's|^TryExec=.*|TryExec=/usr/bin/cutefish-compositor|' \
    -e 's|^DesktopNames=.*|DesktopNames=NOVA;Cutefish;|' \
    /usr/share/wayland-sessions/nova.desktop
  rm -f /usr/share/wayland-sessions/cutefish-wayland.desktop
else
  echo "ERROR: faltó el archivo de sesión Wayland de Cutefish."
  exit 6
fi

# Make the built-in compositor clock substantially more visible in the top-right
# menu bar, without increasing the height of all menu-bar labels.
BAR_H="$ROOT/src/cutefish-compositor/src/shell/menubar/bar_item.h"
BAR_CPP="$ROOT/src/cutefish-compositor/src/shell/menubar/bar_item.cpp"
CLOCK_CPP="$ROOT/src/cutefish-compositor/src/shell/menubar/status_icon.cpp"
if ! grep -q 'void setFontSize(double size);' "$BAR_H"; then
  python3 - "$BAR_H" "$BAR_CPP" "$CLOCK_CPP" <<'PY'
from pathlib import Path
import sys
header, source, clock = map(Path, sys.argv[1:])
h = header.read_text()
needle = "    void setFontFeatures(const std::vector<std::pair<std::string, int>> &features);"
if h.count(needle) != 1:
    raise SystemExit("BarLabel API changed; refusing an unsafe NOVA clock patch.")
h = h.replace(needle, needle + "\n    void setFontSize(double size);", 1)
header.write_text(h)

c = source.read_text()
needle = "void BarLabel::setFontFeatures(const std::vector<std::pair<std::string, int>> &features)\n{"
method = """void BarLabel::setFontSize(double size)
{
    m_label->setFontSize(size);
    m_shadowText->setFontSize(size);
    requestLayout();
    m_shadow->contentChanged();
}

"""
if c.count(needle) != 1:
    raise SystemExit("BarLabel implementation changed; refusing an unsafe NOVA clock patch.")
source.write_text(c.replace(needle, method + needle, 1))

c = clock.read_text()
needle = "    m_label->setFontFeatures({{\"tnum\", 1}});"
if c.count(needle) != 1:
    raise SystemExit("ClockItem implementation changed; refusing an unsafe NOVA clock patch.")
clock.write_text(c.replace(needle, needle + "\n    m_label->setFontSize(17);", 1))
PY
  # Rebuild the compositor with NOVA's larger upper-right clock.
  cmake --build "$ROOT/build/cutefish-compositor" --parallel "$(nproc)"
  cmake --install "$ROOT/build/cutefish-compositor"
fi

# Save the exact upstream sources and revisions for compliance and debugging.
cp "$LOCK" /usr/share/novaos/cutefish-sources.lock
cat > /usr/share/novaos/desktop-stack.txt <<'EOF'
NOVA Desktop source stack:
- Debian 13 Trixie base and Linux kernel
- Cutefish Wayland compositor/shell, customized for NOVA
- Cutefish native UI toolkit, system framework and session services
- Cutefish File Manager, rebranded in the NOVA desktop menu as NOVA Finder
- Cutefish Settings, integrated as NOVA System Settings
- Cutefish icon and wallpaper resources, plus original NOVA artwork
- SDDM with the NOVA Liquid login theme
Upstream component licenses and notices are retained in /usr/share/doc/novaos/licenses.
EOF

# Preserve source notices, including the compositor's additional upstream licenses.
cp -f "$ROOT/src/cutefish-compositor"/LICENSE* /usr/share/doc/novaos/licenses/ 2>/dev/null || true
cp -f "$ROOT/src/cutefish-toolkit"/LICENSE* /usr/share/doc/novaos/licenses/ 2>/dev/null || true
cp -f "$ROOT/src/cutefish-framework"/LICENSE* /usr/share/doc/novaos/licenses/ 2>/dev/null || true

# Remove build-only artifacts and development packages after successful installation.
rm -rf "$ROOT"
apt-get purge -y --auto-remove \
  git cmake ninja-build pkg-config clang gettext minisign \
  libwayland-dev libwayland-bin libegl-dev libgles-dev libgbm-dev libdrm-dev \
  libxkbcommon-dev libinput-dev libseat-dev libudev-dev libsystemd-dev libpam0g-dev \
  libfontconfig-dev libfreetype-dev libharfbuzz-dev libicu-dev libexpat1-dev \
  libpng-dev libjpeg-dev zlib1g-dev libwebp-dev libtiff-dev libheif-dev libjxl-dev \
  liblcms2-dev libopenjp2-7-dev libhwy-dev libabsl-dev libpipewire-0.3-dev libspa-0.2-dev \
  libavcodec-dev libavformat-dev libavutil-dev libswscale-dev libva-dev \
  libxcb1-dev libxcb-composite0-dev libxcb-xfixes0-dev libxcb-shape0-dev libxcb-sync-dev \
  libarchive-dev libfuse3-dev libmtp-dev libsmbclient-dev libssh-dev libzip-dev \
  libcrypt-dev libxcursor-dev libpcre2-dev || true
apt-get clean
rm -rf /var/lib/apt/lists/* /var/cache/apt/archives/*.deb
echo "NOVA Desktop source stack installed successfully."
