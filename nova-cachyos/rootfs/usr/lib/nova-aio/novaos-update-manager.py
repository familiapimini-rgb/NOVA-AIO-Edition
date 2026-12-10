#!/usr/bin/env python3
"""NOVA Update: Arch/CachyOS packages, NOVA core, firmware and hardware guidance."""
import hashlib
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import urllib.request
import webbrowser
import tkinter as tk
from tkinter import ttk, messagebox, filedialog
from datetime import datetime, timezone

REPO = "familiapimini-rgb/NOVA-AIO-Edition"
PREFIX = "novaos-cachyos-"
ASUS_SUPPORT = "https://www.asus.com/co/laptops/for-home/vivobook/vivobook-15-x1502/helpdesk_bios/?model2Name=X1502VA"
FORTNITE_GUIDE = "https://www.epicgames.com/help/c-34254770/c-38015632/can-i-play-fortnite-on-linux-a22610900"
CACHY_EAC_GUIDE = "https://wiki.cachyos.org/configuration/easy_anti_cheat/"
STATE = pathlib.Path(os.environ.get("XDG_STATE_HOME", str(pathlib.Path.home() / ".local/state"))) / "novaos-updater/status.json"
LOG = pathlib.Path("/var/log/novaos-updater.log")
API = "https://api.github.com"

def run(args, timeout=1800):
    try:
        p = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           text=True, errors="replace", timeout=timeout, check=False)
        return p.returncode, p.stdout.strip()
    except FileNotFoundError:
        return 127, "Command not found: " + args[0]
    except subprocess.TimeoutExpired:
        return 124, "Operation timed out."
    except Exception as exc:
        return 1, str(exc)

def log(message):
    LOG.parent.mkdir(parents=True, exist_ok=True)
    with LOG.open("a", encoding="utf-8") as handle:
        handle.write("[{}] {}\n".format(datetime.now().astimezone().isoformat(timespec="seconds"), message))
    print(message, flush=True)

def github_json(url):
    request = urllib.request.Request(url, headers={
        "Accept": "application/vnd.github+json",
        "User-Agent": "NOVAOS-Update/1.1",
        "X-GitHub-Api-Version": "2022-11-28"
    })
    with urllib.request.urlopen(request, timeout=25) as response:
        return json.loads(response.read().decode("utf-8"))

def get_nova_release():
    releases = github_json(API + "/repos/" + REPO + "/releases?per_page=50")
    for release in releases:
        if release.get("draft") or not str(release.get("tag_name", "")).startswith(PREFIX):
            continue
        assets = release.get("assets", [])
        package = next((a for a in assets if a.get("name", "").startswith("novaos-core-")
                        and a.get("name", "").endswith("-any.pkg.tar.zst")), None)
        checksum = next((a for a in assets if package and a.get("name") == package.get("name") + ".sha256"), None)
        if package and checksum:
            return {"tag": release["tag_name"], "package": package, "checksum": checksum}
    raise RuntimeError("No NOVAOS core package with a matching SHA-256 asset has been published yet.")

def local_version():
    code, output = run(["pacman", "-Q", "novaos-core"], 15)
    return output.split()[-1] if code == 0 and len(output.split()) >= 2 else "(not installed)"

def check_system_updates():
    if not shutil.which("checkupdates"):
        return [], "Install pacman-contrib to use checkupdates."
    code, output = run(["checkupdates"], 300)
    if code in (0, 2):
        return [line for line in output.splitlines() if line.strip()], ""
    return [], output or "checkupdates returned exit code {}.".format(code)

def check_nova_update():
    result = {"local": local_version(), "remote": "", "available": False, "tag": "", "error": ""}
    try:
        release = get_nova_release()
        filename = release["package"]["name"]
        match = re.fullmatch(r"novaos-core-(.+)-any\.pkg\.tar\.zst", filename)
        if not match:
            raise RuntimeError("Remote package filename is not recognised.")
        result["remote"] = match.group(1)
        result["tag"] = release["tag"]
        result["package_url"] = release["package"]["browser_download_url"]
        result["checksum_url"] = release["checksum"]["browser_download_url"]
        if result["local"] == "(not installed)":
            result["available"] = True
        else:
            code, comparison = run(["vercmp", result["local"], result["remote"]], 10)
            result["available"] = code == 0 and comparison.strip().startswith("-")
    except Exception as exc:
        result["error"] = str(exc)
    return result

def dmi_value(name):
    path = pathlib.Path("/sys/class/dmi/id") / name
    try:
        return path.read_text(encoding="utf-8", errors="replace").strip() or "Unknown"
    except OSError:
        return "Unavailable"

def hardware_report():
    pci_code, pci = run(["lspci", "-nnk"], 45)
    usb_code, usb = run(["lsusb", "-t"], 30)
    usb_ids_code, usb_ids = run(["lsusb"], 30)
    net_code, net = run(["bash", "-lc", "ip -brief link; echo; nmcli -f DEVICE,TYPE,STATE,CONNECTION device status"], 30)
    wifi_code, wifi = run(["lspci", "-nnk", "-d", "14c3:7902"], 20)
    lines = [
        "NOVAOS · Hardware and driver diagnostic",
        "Generated: " + datetime.now().astimezone().isoformat(timespec="seconds"),
        "Product: " + dmi_value("product_name"),
        "Vendor: " + dmi_value("sys_vendor"),
        "BIOS version: " + dmi_value("bios_version"),
        "BIOS date: " + dmi_value("bios_date"),
        "Kernel: " + os.uname().release,
        "",
        "PCI devices and bound kernel drivers:",
        pci or "lspci unavailable (exit {}).".format(pci_code),
        "",
        "USB topology and negotiated speeds:",
        usb or "lsusb -t unavailable (exit {}).".format(usb_code),
        "",
        "USB devices:",
        usb_ids or "lsusb unavailable (exit {}).".format(usb_ids_code),
        "",
        "Network interfaces and NetworkManager:",
        net or "ip/nmcli report unavailable (exit {}).".format(net_code),
        "",
        "MediaTek MT7902 / 14c3:7902:",
        wifi or "MT7902 not currently enumerated by PCI. This does not by itself prove that firmware or the driver package is missing.",
        "",
        "Interpretation:",
        "- A PCI device with 'Kernel driver in use' has a driver bound now.",
        "- 'Kernel modules' without 'Kernel driver in use' means the module is available but not bound; inspect device state before installing anything.",
        "- Devices without either field require investigation; do not install random vendor packages.",
        "- USB 2.0 vs SuperSpeed is shown by the USB topology, not by the laptop's host-controller name."
    ]
    return "\n".join(lines)

def firmware_report():
    lines = [
        "NOVAOS · Firmware / BIOS update check",
        "Product: " + dmi_value("product_name"),
        "Current BIOS: " + dmi_value("bios_version"),
        "BIOS date: " + dmi_value("bios_date"),
        "",
        "fwupd devices:"
    ]
    if shutil.which("fwupdmgr"):
        code, output = run(["fwupdmgr", "get-devices"], 90)
        lines.append(output or "fwupdmgr get-devices returned no output (exit {}).".format(code))
        lines.extend(["", "fwupd updates:"])
        code, output = run(["fwupdmgr", "get-updates"], 180)
        lines.append(output or "No fwupd update information (exit {}).".format(code))
    else:
        lines.append("fwupdmgr is not installed.")
    lines.extend([
        "",
        "ASUS X1502VA support:",
        ASUS_SUPPORT,
        "",
        "BIOS/driver policy:",
        "NOVA does not flash the BIOS or install vendor drivers automatically.",
        "Use only files for the exact X1502VA model, check the displayed current version and published SHA-256, read ASUS instructions, connect AC power and retain your BitLocker/Device Encryption recovery key.",
        "If fwupd does not offer a device, that does not mean the BIOS is outdated. Use the ASUS support page."
    ])
    return "\n".join(lines)

def check_all():
    updates, system_error = check_system_updates()
    nova = check_nova_update()
    data = {
        "checked_at": datetime.now(timezone.utc).isoformat(),
        "kernel": os.uname().release,
        "bios_version": dmi_value("bios_version"),
        "bios_date": dmi_value("bios_date"),
        "system_updates": updates,
        "system_error": system_error,
        "nova": nova
    }
    STATE.parent.mkdir(parents=True, exist_ok=True)
    STATE.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    return data

def require_root():
    if os.geteuid() != 0:
        raise SystemExit("Administrator authorisation is required.")

def apply_system():
    require_root()
    log("Running a full pacman -Syu transaction for packages, kernel and firmware.")
    code, output = run(["pacman", "-Syu", "--noconfirm", "--needed"], 7200)
    if output:
        log(output)
    if code:
        raise SystemExit(code)
    return check_all()

def apply_nova():
    require_root()
    release = get_nova_release()
    filename = release["package"]["name"]
    with tempfile.TemporaryDirectory(prefix="novaos-core-update-") as temp:
        package_path = pathlib.Path(temp) / filename
        checksum_path = pathlib.Path(temp) / (filename + ".sha256")
        for url, target in (
            (release["package"]["browser_download_url"], package_path),
            (release["checksum"]["browser_download_url"], checksum_path)
        ):
            request = urllib.request.Request(url, headers={"User-Agent": "NOVAOS-Update/1.1"})
            with urllib.request.urlopen(request, timeout=180) as response:
                payload = response.read(256 * 1024 * 1024 + 1)
            if len(payload) > 256 * 1024 * 1024:
                raise SystemExit("Downloaded file exceeds the 256 MiB safety limit.")
            target.write_bytes(payload)
        words = checksum_path.read_text(encoding="ascii").split()
        expected = words[0].lower() if words else ""
        actual = hashlib.sha256(package_path.read_bytes()).hexdigest()
        if not re.fullmatch(r"[0-9a-f]{64}", expected) or actual != expected:
            raise SystemExit("NOVA core SHA-256 mismatch; refusing installation.")
        log("Installing checksum-verified package " + filename)
        code, output = run(["pacman", "-U", "--noconfirm", str(package_path)], 1800)
        if output:
            log(output)
        if code:
            raise SystemExit(code)
    return check_all()

def command_line():
    if len(sys.argv) < 2:
        raise SystemExit("Use --check, --apply-system, --apply-nova, --hardware or --firmware.")
    action = sys.argv[1]
    if action == "--check":
        print(json.dumps(check_all(), ensure_ascii=False, indent=2))
        return 0
    if action == "--apply-system":
        apply_system()
        return 0
    if action == "--apply-nova":
        apply_nova()
        return 0
    if action == "--hardware":
        print(hardware_report())
        return 0
    if action == "--firmware":
        print(firmware_report())
        return 0
    raise SystemExit("Unknown action.")

class Window:
    def __init__(self, root):
        self.root = root
        root.title("NOVA Update · Device Center")
        root.geometry("980x760")
        root.minsize(760, 600)
        root.configure(bg="#0b1224")
        style = ttk.Style()
        style.theme_use("clam")
        style.configure("TButton", padding=(10, 7))
        header = tk.Frame(root, bg="#14223c", height=82)
        header.pack(fill="x")
        header.pack_propagate(False)
        tk.Label(header, text="NOVA Update", bg="#14223c", fg="#f4f8ff",
                 font=("Inter", 19, "bold")).pack(anchor="w", padx=20, pady=(12, 2))
        tk.Label(header, text="System · NOVA core · BIOS · firmware · drivers · Wi-Fi · EAC",
                 bg="#14223c", fg="#b4c5df", font=("Inter", 9)).pack(anchor="w", padx=20)
        self.status = tk.StringVar(value="Checking updates…")
        tk.Label(root, textvariable=self.status, bg="#0b1224", fg="#8fd3ff",
                 font=("Inter", 10, "bold"), wraplength=920).pack(anchor="w", padx=18, pady=10)
        self.output = tk.Text(root, bg="#111d32", fg="#dce9fb", relief="flat",
                              wrap="word", font=("DejaVu Sans Mono", 9), padx=13, pady=11)
        self.output.pack(fill="both", expand=True, padx=16, pady=6)
        bar1 = tk.Frame(root, bg="#0b1224")
        bar1.pack(fill="x", padx=16, pady=(8, 4))
        self.buttons = []
        self.add_button(bar1, "Check updates", self.check)
        self.add_button(bar1, "Update system / kernel", self.system)
        self.add_button(bar1, "Update NOVA", self.nova)
        bar2 = tk.Frame(root, bg="#0b1224")
        bar2.pack(fill="x", padx=16, pady=(4, 12))
        self.add_button(bar2, "Hardware / driver report", self.hardware)
        self.add_button(bar2, "BIOS / firmware report", self.firmware)
        self.add_button(bar2, "ASUS BIOS & drivers", lambda: webbrowser.open(ASUS_SUPPORT))
        self.add_button(bar2, "Fortnite Linux guide", lambda: webbrowser.open(FORTNITE_GUIDE))
        self.check()

    def add_button(self, parent, label, action):
        button = ttk.Button(parent, text=label, command=action)
        button.pack(side="left", padx=(0, 7))
        self.buttons.append(button)

    def show(self, title, output):
        self.status.set(title)
        self.output.delete("1.0", "end")
        self.output.insert("1.0", output or "(no output)")

    def worker(self, operation, label, admin=False, timeout=7200):
        for button in self.buttons:
            button.configure(state="disabled")
        self.status.set(label + "…")
        def task():
            command = [sys.executable, str(pathlib.Path(__file__).resolve()), operation]
            if admin:
                command = ["pkexec"] + command
            code, output = run(command, timeout)
            title = label + (" · complete" if code == 0 else " · error {}".format(code))
            self.root.after(0, self.finish, title, output)
        threading.Thread(target=task, daemon=True).start()

    def finish(self, title, output):
        self.show(title, output)
        for button in self.buttons:
            button.configure(state="normal")

    def check(self):
        self.worker("--check", "Checking system and NOVA updates", timeout=600)

    def system(self):
        if messagebox.askyesno("NOVA Update",
                "Run a full pacman -Syu transaction for system packages, kernel, graphics and firmware? Keep power connected and do not interrupt."):
            self.worker("--apply-system", "Updating system, kernel and firmware", admin=True)

    def nova(self):
        if messagebox.askyesno("NOVA Update",
                "Download the latest NOVA core package, verify SHA-256, then install it?"):
            self.worker("--apply-nova", "Updating NOVA core", admin=True)

    def hardware(self):
        self.worker("--hardware", "Collecting hardware and driver report", timeout=180)

    def firmware(self):
        self.worker("--firmware", "Checking firmware and BIOS updates", timeout=300)

def main():
    if len(sys.argv) > 1:
        raise SystemExit(command_line())
    root = tk.Tk()
    Window(root)
    root.mainloop()

if __name__ == "__main__":
    main()
