#!/usr/bin/env bash
set -Eeuo pipefail

ROOT="$(cd -- "$(dirname -- "$0")/../.." && pwd)"
PROFILE="$ROOT/nova-cachyos"
fail() { echo "NOVAOS validation failed: $*" >&2; exit 1; }
require_file() { [[ -s "$1" ]] || fail "required file missing or empty: $1"; }

echo "[1/7] Checking NOVA source files and shell syntax"
for path in \
  "$PROFILE/scripts/build-iso.sh" \
  "$PROFILE/scripts/secureboot-sign-iso.sh" \
  "$PROFILE/scripts/validate-project.sh" \
  "$PROFILE/profiledef.sh" \
  "$PROFILE/pkg/novaos-core/PKGBUILD" \
  "$PROFILE/rootfs/usr/bin/nova-installer" \
  "$PROFILE/rootfs/usr/bin/nova-installer-preflight" \
  "$PROFILE/rootfs/usr/bin/nova-desktop-session" \
  "$PROFILE/rootfs/usr/bin/nova-secureboot-install" \
  "$PROFILE/rootfs/usr/bin/nova-secureboot-sign-kernel" \
  "$PROFILE/rootfs/usr/bin/nova-firstboot" \
  "$PROFILE/rootfs/usr/bin/nova-asus-control" \
  "$PROFILE/rootfs/etc/skel/.xinitrc"; do
  require_file "$path"
done

for script in "$PROFILE"/scripts/*.sh "$PROFILE"/rootfs/usr/bin/nova-* "$PROFILE/pkg/novaos-core/PKGBUILD" "$PROFILE/profiledef.sh"; do
  [[ -f "$script" ]] || continue
  bash -n "$script" || fail "Bash syntax error: $script"
done
sh -n "$PROFILE/rootfs/etc/skel/.xinitrc" || fail "POSIX shell syntax error in .xinitrc"
echo "Shell syntax: OK"

echo "[2/7] Parsing Calamares YAML and validating installation flow"
python3 - "$ROOT" <<'PY'
from pathlib import Path
import sys
import yaml

root = Path(sys.argv[1])
profile = root / "nova-cachyos"
calamares = profile / "airootfs/etc/calamares"
yaml_files = [
    calamares / "settings.conf",
    calamares / "modules/partition.conf",
    calamares / "modules/bootloader.conf",
    calamares / "modules/pacstrap.conf",
    calamares / "modules/users.conf",
    calamares / "modules/grubcfg.conf",
    calamares / "modules/secureboot-install.conf",
    calamares / "modules/nova-installer-preflight.conf",
]
parsed = {}
for path in yaml_files:
    if not path.is_file():
        raise SystemExit(f"Missing Calamares YAML file: {path}")
    try:
        parsed[path.name + "/" + path.parent.name] = yaml.safe_load(path.read_text(encoding="utf-8"))
    except Exception as exc:
        raise SystemExit(f"Invalid YAML in {path}: {exc}") from exc

settings = yaml.safe_load((calamares / "settings.conf").read_text(encoding="utf-8"))
sequence = settings.get("sequence", [])
show_steps = sequence[0].get("show", []) if sequence else []
exec_steps = sequence[1].get("exec", []) if len(sequence) > 1 else []
show_names = [step.split("@", 1)[0] if isinstance(step, str) else next(iter(step.keys())) for step in show_steps]
exec_names = [step.split("@", 1)[0] if isinstance(step, str) else next(iter(step.keys())) for step in exec_steps]
required_show = {"welcome", "locale", "keyboard", "partition", "users", "summary"}
required_exec = {
    "shellprocess", "partition", "mount", "pacstrap", "initcpio",
    "users", "grubcfg", "bootloader", "services-systemd", "umount"
}
if not required_show.issubset(set(show_names)):
    raise SystemExit("Calamares UI is missing one of: welcome, locale, keyboard, guided partitioning, users, summary.")
if not required_exec.issubset(set(exec_names)):
    raise SystemExit("Calamares execution flow is missing a required install job.")
if "packagechooser" in (calamares / "settings.conf").read_text(encoding="utf-8"):
    raise SystemExit("The empty packagechooser screen must not be shown; NOVA installs GRUB deterministically.")
if "installer-preflight" not in (calamares / "settings.conf").read_text(encoding="utf-8"):
    raise SystemExit("Calamares must run NOVA preflight before touching the target disk.")
if "secureboot-install" not in (calamares / "settings.conf").read_text(encoding="utf-8"):
    raise SystemExit("Calamares must install the NOVA Secure Boot shim chain after GRUB configuration.")

partition = yaml.safe_load((calamares / "modules/partition.conf").read_text(encoding="utf-8"))
if partition.get("defaultPartitionTableType") != "gpt":
    raise SystemExit("Guided install must default to GPT.")
if "gpt" not in partition.get("requiredPartitionTableType", []):
    raise SystemExit("UEFI installation must require GPT.")
if partition.get("initialPartitioningChoice") != "erase":
    raise SystemExit("Guided erase must be the default partition choice.")
if partition.get("allowManualPartitioning") is not False:
    raise SystemExit("NOVA installer must not require manual partitioning.")
if partition.get("efi", {}).get("mountPoint") != "/boot/efi":
    raise SystemExit("EFI System Partition must be mounted at /boot/efi.")
if partition.get("efi", {}).get("recommendedSize") != "512M":
    raise SystemExit("NOVA guided UEFI layout must allocate a 512 MiB EFI partition.")

bootloader = yaml.safe_load((calamares / "modules/bootloader.conf").read_text(encoding="utf-8"))
if bootloader.get("efiBootLoader") != "grub" or "efiBootLoaderVar" in bootloader:
    raise SystemExit("Calamares must select GRUB directly, without packagechooser global storage.")

users = yaml.safe_load((calamares / "modules/users.conf").read_text(encoding="utf-8"))
password_rules = users.get("passwordRequirements", {}).get("libpwquality", [])
if "dictcheck=1" not in password_rules:
    raise SystemExit("Calamares password rules must enable CrackLib dictionary checks.")
if users.get("allowWeakPasswords") is not True or users.get("allowWeakPasswordsDefault") is not False:
    raise SystemExit("Calamares must allow an explicit weak-password override, but keep it unchecked by default.")

pacstrap = yaml.safe_load((calamares / "modules/pacstrap.conf").read_text(encoding="utf-8"))
base = set(pacstrap.get("basePackages", []))
required_target = {
    "base", "linux-cachyos", "linux-cachyos-eac", "linux-firmware",
    "linux-firmware-mediatek", "cracklib", "libpwquality", "grub", "mokutil",
    "sbsigntools", "openssl", "novaos-core"
}
missing = sorted(required_target - base)
if missing:
    raise SystemExit("Target package list is missing required packages: " + ", ".join(missing))
if "openbox" in base:
    raise SystemExit("Openbox is unused by the Xfce desktop and must not be installed in the target.")
print("Calamares YAML, deterministic GRUB, guided GPT partitioning and target package list: OK")
PY

echo "[3/7] Checking Secure Boot chain and kernel-signing hook"
python3 - "$PROFILE" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
secure = (p / "rootfs/usr/bin/nova-secureboot-install").read_text(encoding="utf-8")
sign_iso = (p / "scripts/secureboot-sign-iso.sh").read_text(encoding="utf-8")
kernel_hook = (p / "rootfs/usr/bin/nova-secureboot-sign-kernel").read_text(encoding="utf-8")
copy_grub = 'install -m 0644 "$GRUB_SIGNED_TMP" "$ESP_NOVA/grubx64.efi"'
remove_grub = 'rm -f "$GRUB_SIGNED_TMP"'
if copy_grub not in secure or remove_grub not in secure or secure.index(copy_grub) > secure.index(remove_grub, secure.index(copy_grub)):
    raise SystemExit("Signed GRUB must be copied to the ESP before its temporary file is removed.")
if "--delete-bootnum" in secure:
    raise SystemExit("Secure Boot hook must preserve all pre-existing firmware boot entries.")
for token in ["shimx64.efi", "mmx64.efi", "NOVAOS Secure Boot", "efibootmgr --bootorder", "efibootmgr --bootnext", "mokutil --import", "mokutil --test-key"]:
    if token not in secure:
        raise SystemExit("Secure Boot installer is missing required step: " + token)
if 'NEW_ENTRY="$(efibootmgr -v | grep -i "Boot$NEW_BOOT_ID" | head -n 1)"' not in secure:
    raise SystemExit("Secure Boot hook must verify that the new firmware entry exists.")
if "shimx64.efi" not in secure[secure.index("NEW_ENTRY="):]:
    raise SystemExit("Secure Boot NVRAM verification must confirm the shim target.")
if "UEFI CA 2023" not in sign_iso or "shim_lock" not in sign_iso or "SBAT" not in sign_iso:
    raise SystemExit("ISO signing must validate the Microsoft UEFI 2023 chain, shim_lock and SBAT.")
if "sbverify" not in kernel_hook or "sbsign" not in kernel_hook:
    raise SystemExit("Installed-kernel update hook must sign and verify future kernel updates.")
if "NOVA-MOK-2026" not in secure or "Enroll MOK" not in secure:
    raise SystemExit("First-boot MOK instructions/password are missing.")
print("Shim -> MOK GRUB -> MOK kernel, NVRAM entry preservation and update signing: OK")
PY

echo "[4/7] Checking graphical installer and desktop dock"
python3 - "$PROFILE" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
installer = (p / "rootfs/usr/bin/nova-installer").read_text(encoding="utf-8")
session = (p / "rootfs/usr/bin/nova-desktop-session").read_text(encoding="utf-8")
autostart = (p / "rootfs/etc/xdg/autostart/nova-desktop-session.desktop").read_text(encoding="utf-8")
pkgb = (p / "pkg/novaos-core/PKGBUILD").read_text(encoding="utf-8")
pkglist = (p / "packages.x86_64").read_text(encoding="utf-8")
if "/usr/bin/calamares" not in installer or "pkexec" not in installer or "polkit-gnome-authentication-agent-1" not in installer:
    raise SystemExit("NOVA installer launcher must start Calamares through PolicyKit.")
if "Exec=/usr/bin/nova-desktop-session" not in autostart or "OnlyShowIn=" in autostart:
    raise SystemExit("NOVA session autostart is missing or filtered by desktop-name.")
if "/usr/bin/plank" not in session or "NOVA-Glass" not in session:
    raise SystemExit("NOVA desktop helper must start Plank with the NOVA-Glass theme.")
if "plank" not in pkglist or "plank" not in pkgb or "polkit-gnome" not in pkgb:
    raise SystemExit("The Live/installed packages must include Plank and the PolicyKit agent.")
for rel in [
    "rootfs/usr/share/plank/themes/NOVA-Glass/dock.theme",
    "rootfs/etc/skel/.config/plank/dock1/launchers/00-firefox.dockitem",
    "rootfs/etc/skel/.config/plank/dock1/launchers/01-thunar.dockitem",
    "rootfs/etc/skel/Desktop/Install-NOVAOS.desktop",
]:
    if not (p / rel).is_file():
        raise SystemExit("Missing NOVA desktop/dock asset: " + rel)
print("Calamares launcher, PolicyKit startup, Plank autostart and dock assets: OK")
PY

echo "[5/7] Checking lightweight defaults and required firmware"
python3 - "$PROFILE" <<'PY'
from pathlib import Path
import sys
p = Path(sys.argv[1])
live = [x.strip() for x in (p / "packages.x86_64").read_text(encoding="utf-8").splitlines() if x.strip() and not x.lstrip().startswith("#")]
if len(live) != len(set(live)):
    raise SystemExit("Live package list contains duplicate package entries.")
if "openbox" in live:
    raise SystemExit("Unused Openbox must not be part of the Live package set.")
if "cracklib" not in live or "libpwquality" not in live or "cachyos-calamares" not in live or "xorg-xinit" not in live:
    raise SystemExit("Live ISO is missing Calamares, CrackLib dictionary or X startup dependencies.")
if "linux-cachyos-lts-headers" in live:
    raise SystemExit("The secondary LTS kernel should not be included in the target package list.")
preflight = (p / "rootfs/usr/bin/nova-installer-preflight").read_text(encoding="utf-8")
for token in ["pw_dict.pwd", "pw_dict.pwi", "pwscore", "libpwquality", "mokutil --test-key", "SecureBoot enabled"]:
    if token not in preflight:
        raise SystemExit("Installer preflight is missing required validation: " + token)
zram = (p / "rootfs/etc/systemd/zram-generator.conf").read_text(encoding="utf-8")
journal = (p / "rootfs/etc/systemd/journald.conf.d/50-novaos-limits.conf").read_text(encoding="utf-8")
if "zram-size" not in zram or "zstd" not in zram:
    raise SystemExit("Compressed zram must be enabled to reduce RAM pressure.")
if "SystemMaxUse=" not in journal or "RuntimeMaxUse=" not in journal:
    raise SystemExit("Journald disk/RAM limits are missing.")
wifi = (p / "rootfs/usr/lib/nova-aio/nova-wifi-diagnostic.py").read_text(encoding="utf-8").lower()
if "14c3:7902" not in wifi:
    raise SystemExit("MT7902 diagnostic support is missing.")
print("Lean package set, zram/journald limits, CrackLib and MT7902 diagnostics: OK")
PY

echo "[6/7] Checking XML, SVG, Python and branding assets"
python3 - "$PROFILE" <<'PY'
from pathlib import Path
import sys
import xml.etree.ElementTree as ET
p = Path(sys.argv[1])
for rel in [
    "rootfs/usr/share/backgrounds/nova/nova-wallpaper.svg",
    "rootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-desktop.xml",
    "rootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfce4-panel.xml",
    "rootfs/etc/skel/.config/xfce4/xfconf/xfce-perchannel-xml/xfwm4.xml",
]:
    ET.parse(p / rel)
print("SVG and Xfce XML: OK")
PY
PYTHONPYCACHEPREFIX=/tmp/novaos-pycache python3 -m py_compile "$PROFILE/scripts/generate-assets.py" "$PROFILE"/rootfs/usr/lib/nova-aio/*.py

echo "[7/7] Verifying build-time GRUB fallback and installer integration"
grep -Fq 'new_bootloader' "$PROFILE/scripts/build-iso.sh" || fail "build script does not default pacstrap to GRUB."
grep -Fq 'efiBootLoader: "grub"' "$PROFILE/airootfs/etc/calamares/modules/bootloader.conf" || fail "Calamares GRUB selection is not fixed."
! grep -q 'packagechooser' "$PROFILE/airootfs/etc/calamares/settings.conf" || fail "obsolete packagechooser page remains enabled."
bash -n "$ROOT/VALIDATE-PROJECT.sh"
echo "NOVAOS project validation: PASS"
