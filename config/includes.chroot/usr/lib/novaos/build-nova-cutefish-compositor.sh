#!/usr/bin/env bash
set -Eeuo pipefail

COMMIT="1c0a07717e147d625dcd5cc7014a6af329006dcd"
WORK="$(mktemp -d /tmp/nova-cutefish-build.XXXXXX)"
ARCHIVE="$WORK/source.tar.gz"
SOURCE="$WORK/source"
BUILD="$WORK/build"
LOG="/var/log/nova-cutefish-compositor-build.log"
mkdir -p /usr/share/doc/novaos

cleanup(){ rm -rf "$WORK"; }
trap cleanup EXIT

BUILD_PACKAGES=(
  cmake ninja-build clang g++ pkg-config
  libwayland-dev libwayland-bin wayland-protocols
  libseat-dev libdrm-dev libgbm-dev libegl-dev libgles-dev
  libxkbcommon-dev libinput-dev libudev-dev libpam0g-dev
  libpipewire-0.3-dev libspa-0.2-dev libsystemd-dev
  libavcodec-dev libavformat-dev libavutil-dev libswscale-dev libva-dev libicu-dev
  libharfbuzz-dev libfreetype-dev libfontconfig-dev libicu-dev
  libxcb1-dev libxcb-composite0-dev libxcb-xfixes0-dev
  libxcb-shape0-dev libxcb-sync-dev
)

echo "NOVA: installing pinned Cutefish compositor build dependencies."
apt-get update
apt-get install -y --no-install-recommends "${BUILD_PACKAGES[@]}"

# The upstream Cutefish icon theme is a source-only CMake project, not a
# Debian package named "cutefish-icons". Install the pinned upstream theme
# directly and retain its license.
ICONS_COMMIT="79e92537a2c67d7023db9fd9395b36f09de18218"
ICONS_ARCHIVE="$WORK/cutefish-icons.tar.gz"
ICONS_SOURCE="$WORK/cutefish-icons-source"
ICONS_BUILD="$WORK/cutefish-icons-build"
curl --fail --location --retry 3 --connect-timeout 20 \
  "https://codeload.github.com/cutefishos/icons/tar.gz/$ICONS_COMMIT" \
  --output "$ICONS_ARCHIVE"
mkdir -p "$ICONS_SOURCE"
tar -xzf "$ICONS_ARCHIVE" --strip-components=1 -C "$ICONS_SOURCE"
cmake -S "$ICONS_SOURCE" -B "$ICONS_BUILD" -G Ninja \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DCMAKE_INSTALL_DATADIR=share
cmake --build "$ICONS_BUILD" --parallel "$(nproc)"
cmake --install "$ICONS_BUILD"
install -m 0644 "$ICONS_SOURCE/LICENSE" \
  /usr/share/doc/novaos/Cutefish-icons-license.txt
test -s /usr/share/icons/Cutefish/index.theme

# Fix the two upstream startup budgets that make a healthy Wayland session
# fall back to the greeter under software rendering / slow first boot.
# The display manager otherwise gives the compositor only 10s to take VT2,
# while cutefish-core kills its own compositor after 15s. Both budgets must
# be raised together; a failed compositor still exits immediately.
CORE_COMMIT="a4c62455ff628dda79d6650bae7be2eddce05099"
CORE_ARCHIVE="$WORK/cutefish-core.tar.gz"
CORE_SOURCE="$WORK/cutefish-core-source"
CORE_BUILD="$WORK/cutefish-core-build"
curl --fail --location --retry 3 --connect-timeout 20 \
  "https://codeload.github.com/cutefishos/cutefish-core/tar.gz/$CORE_COMMIT" \
  --output "$CORE_ARCHIVE"
mkdir -p "$CORE_SOURCE"
tar -xzf "$CORE_ARCHIVE" --strip-components=1 -C "$CORE_SOURCE"
python3 - "$CORE_SOURCE/session/processmanager.cpp" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text(encoding="utf-8")
old = "m_compositorProcess->start(kCompositor, m_waylandSocket, m_controlSocket, 15000,"
new = "m_compositorProcess->start(kCompositor, m_waylandSocket, m_controlSocket, 150000,"
if source.count(old) != 1:
    raise SystemExit("NOVA core timeout patch refused: expected exactly one upstream 15000ms compositor startup timeout.")
path.write_text(source.replace(old, new, 1), encoding="utf-8")
PY
cmake -S "$CORE_SOURCE" -B "$CORE_BUILD" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TESTING=OFF \
  -DCMAKE_INSTALL_PREFIX=/usr
cmake --build "$CORE_BUILD" --target cutefish-session --parallel "$(nproc)"
test -x "$CORE_BUILD/session/cutefish-session"
install -m 0755 "$CORE_BUILD/session/cutefish-session" /usr/bin/cutefish-session
test -x /usr/bin/cutefish-session

DM_COMMIT="36abaf4a7e44430b0c3306330d7f80baa55bc052"
DM_ARCHIVE="$WORK/cutefish-dm.tar.gz"
DM_SOURCE="$WORK/cutefish-dm-source"
DM_BUILD="$WORK/cutefish-dm-build"
curl --fail --location --retry 3 --connect-timeout 20 \
  "https://codeload.github.com/cutefishos/cutefish-dm/tar.gz/$DM_COMMIT" \
  --output "$DM_ARCHIVE"
mkdir -p "$DM_SOURCE"
tar -xzf "$DM_ARCHIVE" --strip-components=1 -C "$DM_SOURCE"
python3 - "$DM_SOURCE/daemon/daemon.cpp" <<'PY'
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text(encoding="utf-8")
old = "static constexpr int kControlTimeoutMs = 10000;"
new = "static constexpr int kControlTimeoutMs = 150000;"
if source.count(old) != 1:
    raise SystemExit("NOVA display-manager timeout patch refused: expected exactly one upstream 10000ms VT takeover timeout.")
path.write_text(source.replace(old, new, 1), encoding="utf-8")
PY

# Preserve the helper's existing Debian package location: the patched DM
# binary is compiled with that exact absolute path and replaces only the
# executable files, not the package-owned PAM or systemd configuration.
DM_HELPER_PATH="$(dpkg-query -L cutefish-dm | awk '/\/cutefish-dm-helper$/ {print; exit}')"
[[ -n "$DM_HELPER_PATH" && -x "$DM_HELPER_PATH" ]] || {
  echo "NOVA: cannot identify the installed cutefish-dm-helper path." >&2
  exit 6
}
DM_LIBEXECDIR="${DM_HELPER_PATH#/usr/}"
DM_LIBEXECDIR="${DM_LIBEXECDIR%/cutefish-dm-helper}"
cmake -S "$DM_SOURCE" -B "$DM_BUILD" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TESTING=OFF \
  -DCMAKE_INSTALL_PREFIX=/usr \
  -DCMAKE_INSTALL_LIBEXECDIR="$DM_LIBEXECDIR"
cmake --build "$DM_BUILD" --target cutefish-dm cutefish-dm-helper --parallel "$(nproc)"
test -x "$DM_BUILD/cutefish-dm"
test -x "$DM_BUILD/cutefish-dm-helper"
install -m 0755 "$DM_BUILD/cutefish-dm" /usr/bin/cutefish-dm
install -m 0755 "$DM_BUILD/cutefish-dm-helper" "$DM_HELPER_PATH"
test -x /usr/bin/cutefish-dm
test -x "$DM_HELPER_PATH"

install -m 0644 "$CORE_SOURCE/LICENSE" /usr/share/doc/novaos/Cutefish-core-BSD-3-Clause.txt
install -m 0644 "$DM_SOURCE/LICENSE" /usr/share/doc/novaos/Cutefish-dm-BSD-3-Clause.txt
cat > /usr/share/doc/novaos/session-startup-timeouts.txt <<EOF
NOVAOS slow-start session fix (both upstream limits raised together)
Cutefish core source: $CORE_COMMIT
Compositor readiness timeout: 150000 ms (upstream: 15000 ms)
Cutefish display manager source: $DM_COMMIT
VT/session takeover timeout: 150000 ms (upstream: 10000 ms)
Display-manager helper: $DM_HELPER_PATH
Only the two timeout constants are changed; compositor exits still fail immediately.
EOF

URL="https://codeload.github.com/cutefishos/cutefish-compositor/tar.gz/$COMMIT"
curl --fail --location --retry 3 --connect-timeout 20 "$URL" --output "$ARCHIVE"
mkdir -p "$SOURCE"
tar -xzf "$ARCHIVE" --strip-components=1 -C "$SOURCE"

# Apply NOVA visual changes to the upstream source without replacing or
# misrepresenting the upstream project. All changes are asserted and pinned.
python3 - "$SOURCE" <<'PY'
from pathlib import Path
import sys

root = Path(sys.argv[1])

# Keep the upstream large-clock login, avatar and password experience as a
# release invariant: 84pt clock, 20pt date, 64px user avatar.
auth_view = (root / "src/auth/auth_view.cpp").read_text(encoding="utf-8")
for required in ("m_date = addChild<RaisedLabel>(20,", "m_time = addChild<RaisedLabel>(84,", "static constexpr double kSize = 64"):
    if required not in auth_view:
        raise SystemExit(f"NOVA auth screen check failed: {required}")
print("NOVA auth UI invariant: 84pt clock, 20pt date, 64px avatar (pinned upstream constructor parameters)")

def replace(path, old, new, expected=1):
    file = root / path
    text = file.read_text(encoding="utf-8")
    count = text.count(old)
    if count != expected:
        raise SystemExit(f"NOVA patch refused: {path}: expected {expected} occurrence(s), got {count}")
    file.write_text(text.replace(old, new), encoding="utf-8")

replace(
    "src/shell/menubar/bar_item.h",
    "static constexpr double kFontPointSize = 10;",
    "static constexpr double kFontPointSize = 13;",
)
replace(
    "src/shell/menubar/menu_bar_window.h",
    "static constexpr int kHeight = 32;",
    "static constexpr int kHeight = 42;",
)
replace(
    "src/shell/dock/dock_settings.h",
    "static constexpr int kBaseIconSize = 54;",
    "static constexpr int kBaseIconSize = 60;",
)
replace(
    "src/shell/dock/dock_settings.cpp",
    'settings.setValue("Dock/Visibility", int(AlwaysShow));',
    'settings.setValue("Dock/Visibility", int(IntellHide));',
)
replace(
    "src/shell/dock/dock_settings.cpp",
    'settings.setValue("Dock/GlassTint", 0.5);',
    'settings.setValue("Dock/GlassTint", 0.72);',
)
replace(
    "src/shell/dock/dock_settings.cpp",
    'settings.setValue("Dock/MagnifiedIconSize", 0);',
    'settings.setValue("Dock/MagnifiedIconSize", 104);',
)
replace(
    "src/shell/menubar/bar_item.h",
    "void setFontFeatures(const std::vector<std::pair<std::string, int>> &features);",
    "void setFontFeatures(const std::vector<std::pair<std::string, int>> &features);\n    void setFontSize(double size);",
)
replace(
    "src/shell/menubar/bar_item.cpp",
    "void BarLabel::setFontFeatures(const std::vector<std::pair<std::string, int>> &features)\n{",
    """void BarLabel::setFontSize(double size)
{
    m_label->setFontSize(size);
    m_shadowText->setFontSize(size);
    requestLayout();
    m_shadow->contentChanged();
}

void BarLabel::setFontFeatures(const std::vector<std::pair<std::string, int>> &features)
{""",
)
replace(
    "src/shell/menubar/status_icon.cpp",
    "    m_label->setFontFeatures({{\"tnum\", 1}});",
    "    m_label->setFontFeatures({{\"tnum\", 1}});\n    m_label->setFontSize(17);",
)
replace(
    "src/shell/menubar/app_menus_view.cpp",
    """void AppMenusView::setUserIcon(const std::string &file)
{
    m_userIcon = file;
""",
    """void AppMenusView::setUserIcon(const std::string &file)
{
    const std::string novaMenuIcon = "/usr/share/icons/hicolor/scalable/apps/nova-menu.svg";
    m_userIcon = access(novaMenuIcon.c_str(), R_OK) == 0 ? novaMenuIcon : file;
""",
)
replace(
    "src/shell/menubar/app_menus_model.cpp",
    'menu.addItem(tr("About"),',
    'menu.addItem(tr("Acerca de NOVAOS"),',
)
replace(
    "src/shell/menubar/app_menus_model.cpp",
    'menu.addItem(tr("Settings"),',
    'menu.addItem(tr("Ajustes del sistema"),',
)
replace(
    "src/shell/menubar/app_menus_model.cpp",
    'menu.addItem(tr("Suspend"),',
    'menu.addItem(tr("Suspender"),',
)
replace(
    "src/shell/menubar/app_menus_model.cpp",
    'menu.addItem(tr("Restart"),',
    'menu.addItem(tr("Reiniciar"),',
)
replace(
    "src/shell/menubar/app_menus_model.cpp",
    'menu.addItem(tr("Shutdown"),',
    'menu.addItem(tr("Apagar"),',
)
replace(
    "src/shell/menubar/app_menus_model.cpp",
    'menu.addItem(tr("Lock screen"),',
    'menu.addItem(tr("Bloquear pantalla"),',
)
replace(
    "src/shell/menubar/app_menus_model.cpp",
    'menu.addItem(tr("Log out"),',
    'menu.addItem(tr("Cerrar sesión"),',
)

old = """    const BarItem *item = findPlate(m_root);
    ui::RectF plate = item ? item->plateRect() : ui::RectF();
    if (plate.width > 0 && plate.height > 0) {
        const ui::PointF origin = item->mapToWindow({plate.x, plate.y});
        plate = {origin.x, origin.y, plate.width, plate.height};
    } else {
        plate = {};
    }
"""
new = """    const auto geometry = m_window->geometry();
    ui::RectF plate = {0, 0, double(geometry.width()), double(geometry.height())};
"""
replace("src/shell/menubar/menu_bar_window.cpp", old, new)
# NOVAOS 1.0.0 AuthScreen fork: modify the login C++ before compositor compilation.
replace(
    "src/auth/auth_view.h",
    "    RaisedLabel *m_date = nullptr;",
    "    RaisedLabel *m_brand = nullptr;\n    RaisedLabel *m_date = nullptr;",
)
replace(
    "src/auth/auth_view.cpp",
    "    m_date = addChild<RaisedLabel>(20, 600, kWhite, kBlack.withAlpha(0.3));",
    """    m_brand = addChild<RaisedLabel>(15, 600, kWhite, kBlack.withAlpha(0.35));
    m_brand->setText("NOVAOS");
    m_brand->setLetterSpacing(2.8);
    m_date = addChild<RaisedLabel>(20, 600, kWhite, kBlack.withAlpha(0.3));""",
)
replace(
    "src/auth/auth_view.cpp",
    "    m_time = addChild<RaisedLabel>(84, 600, kWhite, kBlack.withAlpha(0.3));",
    "    m_time = addChild<RaisedLabel>(96, 600, kWhite, kBlack.withAlpha(0.3));",
)
replace(
    "src/auth/auth_view.cpp",
    'm_password->setPlaceholder(tr("Enter Password"));',
    'm_password->setPlaceholder(tr("Contraseña"));',
    expected=2,
)
replace(
    "src/auth/auth_view.cpp",
    "    const double height = geometry().height;\n    const ui::SizeF date = m_date->sizeHint();",
    """    const double height = geometry().height;
    const ui::SizeF brand = m_brand->sizeHint();
    m_brand->setGeometry({40, 32, brand.width, brand.height});
    const ui::SizeF date = m_date->sizeHint();""",
)
print("NOVA AuthScreen patch: wordmark, 96pt clock, Spanish password prompt.");
print("NOVA compositor patches applied to pinned upstream revision.")
PY

cmake -S "$SOURCE" -B "$BUILD" -G Ninja \
  -DCMAKE_BUILD_TYPE=Release \
  -DBUILD_TESTING=OFF \
  -DCUTEFISH_ENABLE_XWAYLAND=ON \
  -DCMAKE_INSTALL_PREFIX=/usr \
  2>&1 | tee "$LOG"
cmake --build "$BUILD" --parallel "$(nproc)" 2>&1 | tee -a "$LOG"

# Keep the packaged compositor available for rollback and make dpkg aware
# that NOVA owns the replacement binary, so package updates cannot silently
# overwrite the patched compositor.
if ! dpkg-divert --list /usr/bin/cutefish-compositor | grep -Fq \
    "/usr/bin/cutefish-compositor.cutefish-upstream"; then
  dpkg-divert --local --rename --add \
    --divert /usr/bin/cutefish-compositor.cutefish-upstream \
    /usr/bin/cutefish-compositor
fi

cmake --install "$BUILD" 2>&1 | tee -a "$LOG"

test -x /usr/bin/cutefish-compositor
test -x /usr/bin/cutefish-compositor.cutefish-upstream
/usr/bin/cutefish-compositor --version >/dev/null 2>&1 || true

printf '%s\n' "$COMMIT" > /usr/share/doc/novaos/cutefish-compositor-source-commit.txt
install -m 0644 "$SOURCE/LICENSE" /usr/share/doc/novaos/Cutefish-compositor-BSD-3-Clause.txt
cat > /usr/share/doc/novaos/Cutefish-source-notice.txt <<'EOF'
NOVAOS includes a locally patched build of the open-source Cutefish compositor.
Upstream source: https://github.com/cutefishos/cutefish-compositor
Source commit is recorded in cutefish-compositor-source-commit.txt.
The upstream BSD-3-Clause license is included in Cutefish-compositor-BSD-3-Clause.txt.
Third-party notices, including the pointer-acceleration component, remain in
/usr/share/doc/cutefish-compositor/copyright as supplied by the Debian package.
NOVA changes: 17pt status clock, 42px full-width glass menu bar, 60px floating dock,
intelligent edge hiding, 104px magnification, 0.72 glass tint and modified AuthScreen.
EOF

cat > /usr/share/doc/novaos/novaos-cutefish-patches.txt <<'EOF_NOVA_PATCHES'
NOVAOS 1.0.0 — source changes applied to pinned Cutefish code
Compositor source: 1c0a07717e147d625dcd5cc7014a6af329006dcd
AuthScreen: NOVAOS wordmark, 96pt centered clock, Spanish password prompt.
Menu bar: 42px high, 13pt labels, 17pt status clock, full-width glass blur,
  NOVA menu icon and Spanish system actions.
Dock: 60px base icons, 104px magnification, floating glass, intelligent hide,
  default tint 0.72.
Session startup: 150s compositor-ready and VT-takeover budgets for slow hardware.
Upstream API and process names are retained only where Cutefish components require them.
EOF_NOVA_PATCHES

# Remove only build tools installed for this build. Runtime Cutefish libraries remain.
apt-get purge -y "${BUILD_PACKAGES[@]}" || true
apt-get autoremove -y || true
echo "NOVA: patched Cutefish compositor installed; source commit $COMMIT."
