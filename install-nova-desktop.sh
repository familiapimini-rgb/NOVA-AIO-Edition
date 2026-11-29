#!/usr/bin/env bash
set -Eeuo pipefail
if [[ "$EUID" -ne 0 ]]; then
    command -v sudo >/dev/null 2>&1 || { echo "Necesitas sudo." >&2; exit 10; }
    exec sudo -E bash "$0" "$@"
fi
. /etc/os-release
if [[ "$ID" != debian || "$VERSION_CODENAME" != trixie ]]; then
    echo "Este instalador Cutefish de NOVAOS requiere Debian 13 Trixie amd64." >&2
    exit 11
fi
[[ "$(dpkg --print-architecture)" == amd64 ]] || { echo "Solo se admite amd64 en esta edición." >&2; exit 12; }
command -v gpg >/dev/null 2>&1 || { echo "Falta gpg." >&2; exit 13; }
TMP="$(mktemp -d /tmp/novaos-cutefish.XXXXXX)"
trap 'rm -rf "$TMP"' EXIT
cat > "$TMP/cutefish.asc" <<'EOF_KEY'
-----BEGIN PGP PUBLIC KEY BLOCK-----

mDMEatZvuxYJKwYBBAHaRw8BAQdARji0+AHpCUfrx9WCtcBLG4q070D2vrkHkeD4
ac3zigK0JkN1dGVmaXNoIEFyY2hpdmUgPHJlaW9ud29uZ0BnbWFpbC5jb20+iJAE
ExYKADgWIQRfUn8MuXZLoK+ZuuX0pDC8nhCRpwUCatZvuwIbAwULCQgHAgYVCgkI
CwIEFgIDAQIeAQIXgAAKCRD0pDC8nhCRpwbTAP9pqV4NWhodXudbXoFnlZiJfEDn
Jm4ZRbaJYXRfN/uQKgD/f0zTuMoymHBSDBZSkc7Et8D8Vhn4rtlbUD7DZxLgKw4=
=n4iE
-----END PGP PUBLIC KEY BLOCK-----
EOF_KEY
FINGERPRINT="$(gpg --show-keys --with-colons "$TMP/cutefish.asc" 2>/dev/null | awk -F: '$1=="fpr" {print $10; exit}')"
[[ "$FINGERPRINT" == 5F527F0CB9764BA0AF99BAE5F4A430BC9E1091A7 ]] || {
    echo "La huella GPG del repositorio Cutefish no coincide; instalación cancelada." >&2
    exit 14
}
install -d -m 0755 /usr/share/keyrings /etc/apt/sources.list.d
gpg --dearmor --yes --output /usr/share/keyrings/cutefish-nova.gpg "$TMP/cutefish.asc"
cat > /etc/apt/sources.list.d/cutefish-nova.list <<'EOF_REPO'
deb [signed-by=/usr/share/keyrings/cutefish-nova.gpg] https://download.cutefish.org/debian trixie-nightly main
EOF_REPO
export DEBIAN_FRONTEND=noninteractive
apt-get update
apt-get install -y --no-install-recommends cutefish-desktop firefox-esr \
    network-manager pipewire-audio pipewire-pulse wireplumber \
    mesa-vulkan-drivers mesa-va-drivers firmware-linux firmware-amd-graphics \
    firmware-iwlwifi firmware-realtek systemd-timesyncd
# El metapaquete Cutefish instala su propio archivo .sources y llave firmada.
# Se retira el archivo temporal de bootstrap para no duplicar repositorios APT.
rm -f /etc/apt/sources.list.d/cutefish-nova.list /usr/share/keyrings/cutefish-nova.gpg

# No se elimina XFCE automáticamente: queda como recuperación hasta verificar Wayland.
for dm in lightdm gdm3 sddm; do
    systemctl disable "$dm.service" >/dev/null 2>&1 || true
done
rm -f /etc/systemd/system/display-manager.service
systemctl enable cutefish-dm.service
systemctl enable systemd-timesyncd.service
systemctl set-default graphical.target
echo "Cutefish Desktop instalado y habilitado. Reinicia para iniciar la sesión Wayland."
echo "La sesión anterior queda instalada como recuperación; no se borran archivos personales."
