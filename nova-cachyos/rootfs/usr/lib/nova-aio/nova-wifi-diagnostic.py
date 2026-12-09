#!/usr/bin/env python3
"""NOVA diagnostic for MediaTek MT7902 PCI 14c3:7902 on Arch/CachyOS."""
import hashlib
import pathlib
import re
import shutil
import subprocess
import threading
import tkinter as tk
from tkinter import ttk, filedialog, messagebox
from datetime import datetime

PCI_ID = "14c3:7902"
FIRMWARE = {
    "WIFI_MT7902_patch_mcu_1_1_hdr.bin": ("d73ba9e982f781221a2b9f10c42031f20a9dce046929fc0d55c791a417efe30a", 119328),
    "WIFI_RAM_CODE_MT7902_1.bin": ("b5958ac72c71fb8405e080f52d378d02b484812b9f1010c8843727056bbfc998", 716944),
}

def run(args, timeout=25):
    if not shutil.which(args[0]):
        return "NOT INSTALLED: " + args[0]
    try:
        p = subprocess.run(args, capture_output=True, text=True, errors="replace", timeout=timeout, check=False)
        out = (p.stdout or "").strip()
        err = (p.stderr or "").strip()
        if err:
            out += ("\n" if out else "") + err
        return out or "(no output)"
    except Exception as exc:
        return "ERROR: " + str(exc)

def firmware_file(filename):
    base = pathlib.Path("/usr/lib/firmware/mediatek")
    for suffix in ("", ".zst", ".xz"):
        path = base / (filename + suffix)
        if path.is_file():
            return path
    return None

def firmware_status():
    lines = []
    invalid = False
    for filename, expected in FIRMWARE.items():
        path = firmware_file(filename)
        if path is None:
            lines.append(filename + ": MISSING")
            invalid = True
            continue
        try:
            if path.suffix == ".zst":
                process = subprocess.run(["zstd", "-dc", str(path)], capture_output=True, timeout=30, check=True)
                payload = process.stdout
            elif path.suffix == ".xz":
                process = subprocess.run(["xz", "-dc", str(path)], capture_output=True, timeout=30, check=True)
                payload = process.stdout
            else:
                payload = path.read_bytes()
            digest = hashlib.sha256(payload).hexdigest()
            ok = len(payload) == expected[1] and digest == expected[0]
            lines.append("{}: {} ({} bytes, sha256 {})".format(
                filename, "OFFICIAL HASH OK" if ok else "HASH OR SIZE MISMATCH",
                len(payload), digest))
            invalid = invalid or not ok
        except Exception as exc:
            lines.append(filename + ": VERIFY ERROR: " + str(exc))
            invalid = True
    lines.append("linux-firmware-mediatek: " + run(["pacman", "-Q", "linux-firmware-mediatek"]))
    return "\n".join(lines), invalid

def pci_status():
    pci = run(["lspci", "-nnk", "-d", PCI_ID])
    module = run(["modinfo", "mt7921e"])
    aliases = [line for line in module.splitlines()
               if line.lower().startswith("alias:") and "14c3" in line.lower() and "7902" in line.lower()]
    sysroot = pathlib.Path("/sys/bus/pci/devices")
    runtime = []
    for device in sorted(sysroot.glob("*")):
        try:
            vendor = (device / "vendor").read_text().strip().lower()
            product = (device / "device").read_text().strip().lower()
        except OSError:
            continue
        if vendor != "0x14c3" or product != "0x7902":
            continue
        driver = (device / "driver").resolve().name if (device / "driver").exists() else "NOT BOUND"
        netdir = device / "net"
        interfaces = ", ".join(x.name for x in netdir.glob("*")) if netdir.exists() else "(none)"
        runtime.append("{} driver={} interfaces={}".format(device.name, driver, interfaces))
    return pci, aliases, "\n".join(runtime) or "PCI 14c3:7902 not present in sysfs"

def collect():
    pci, aliases, runtime = pci_status()
    firmware, bad_firmware = firmware_status()
    rfkill = run(["rfkill", "list", "all"])
    radio = run(["nmcli", "radio", "all"])
    devices = run(["nmcli", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"])
    scan = run(["nmcli", "--colors", "no", "-f", "IN-USE,SSID,CHAN,FREQ,RATE,SIGNAL,SECURITY",
                "device", "wifi", "list", "--rescan", "yes"], 45)
    iwdev = run(["iw", "dev"])
    regdom = run(["iw", "reg", "get"])
    interface_match = re.search(r"^\\s*Interface\\s+(\\S+)", iwdev, re.M)
    interface = interface_match.group(1) if interface_match else ""
    link = run(["iw", "dev", interface, "link"]) if interface else "No Wi-Fi interface exists."
    ipinfo = run(["nmcli", "-g", "IP4.ADDRESS,IP6.ADDRESS", "device", "show", interface]) if interface else ""
    journal = run(["journalctl", "-b", "-k", "--no-pager"], 20)
    errors = "\n".join(line for line in journal.splitlines()
                        if re.search(r"mt79|mt792|7902|14c3|firmware|wlan|wpa|timeout|failed|error", line, re.I))
    scan_rows = [line for line in scan.splitlines()
                 if line.strip() and "SSID" not in line and not set(line.strip()) <= set("-")]
    bound = "Kernel driver in use: mt7921e" in pci
    pci_seen = PCI_ID in pci.lower()
    hard_block = bool(re.search(r"Hard blocked:\\s+yes", rfkill, re.I))
    soft_block = bool(re.search(r"Soft blocked:\\s+yes", rfkill, re.I))
    connected = "connected to " in link.lower()
    has_ip = bool(re.search(r"\\d+\\.\\d+\\.\\d+\\.\\d+", ipinfo))
    if hard_block:
        status = "Hardware/radio switch blocks Wi-Fi; software cannot override it."
    elif soft_block:
        status = "Wi-Fi soft-blocked by rfkill."
    elif not pci_seen:
        status = "PCI 14c3:7902 not detected."
    elif not aliases:
        status = "mt7921e does not expose the MT7902 PCI alias."
    elif bad_firmware:
        status = "MT7902 firmware missing or checksum mismatch."
    elif not bound:
        status = "MT7902 found, but mt7921e is not bound."
    elif not interface:
        status = "mt7921e bound but no wireless interface was created."
    elif connected and has_ip:
        status = "CONNECTED with IP address."
    elif connected:
        status = "Associated to an AP; DHCP/IP still needs checking."
    elif scan_rows:
        status = "Wi-Fi scan works; association/WPA connection not yet established."
    else:
        status = "Interface exists but scan returned no visible networks."
    report = "\n".join([
        "NOVAOS - MediaTek MT7902 report",
        "Date: " + datetime.now().astimezone().isoformat(timespec="seconds"),
        "Kernel: " + run(["uname", "-r"]),
        "RESULT: " + status,
        "",
        "PCI device and driver:\n" + pci,
        "Sysfs binding:\n" + runtime,
        "mt7921e PCI aliases:\n" + ("\n".join(aliases) or "NO MT7902 ALIAS"),
        "Firmware verification:\n" + firmware,
        "rfkill:\n" + rfkill,
        "NetworkManager radio:\n" + radio,
        "NetworkManager devices:\n" + devices,
        "Nearby networks:\n" + scan,
        "Wireless interfaces:\n" + iwdev,
        "Current link:\n" + link,
        "IP addresses:\n" + ipinfo,
        "Regulatory domain:\n" + regdom,
        "Relevant kernel messages:\n" + (errors[-12000:] or "No matching kernel errors found."),
        "",
        "No Wi-Fi passwords or stored connection secrets are collected."
    ])
    return status, report

class App:
    def __init__(self, root):
        self.root = root
        self.report = ""
        root.title("NOVA - Wi-Fi / MediaTek MT7902")
        root.geometry("960x720")
        root.minsize(720, 540)
        style = ttk.Style()
        style.theme_use("clam")
        style.configure("TButton", padding=8)
        outer = ttk.Frame(root, padding=14)
        outer.pack(fill="both", expand=True)
        ttk.Label(outer, text="NOVA Wi-Fi · MediaTek MT7902", font=("Inter", 18, "bold")).pack(anchor="w")
        ttk.Label(outer, text="Comprueba PCI, mt7921e, firmware oficial, escaneo, asociación y DHCP.",
                  wraplength=900).pack(anchor="w", pady=(4, 10))
        self.status = tk.StringVar(value="Ready to diagnose.")
        ttk.Label(outer, textvariable=self.status, font=("Inter", 10, "bold"),
                  wraplength=900).pack(anchor="w", pady=(0, 8))
        row = ttk.Frame(outer)
        row.pack(fill="x", pady=(0, 8))
        ttk.Button(row, text="Diagnose Wi-Fi", command=self.test).pack(side="left")
        ttk.Button(row, text="Repair radio", command=self.repair).pack(side="left", padx=8)
        ttk.Button(row, text="Save report", command=self.save).pack(side="left")
        self.output = tk.Text(outer, wrap="word", font=("DejaVu Sans Mono", 9), height=28)
        self.output.pack(fill="both", expand=True)
        self.output.insert("end", "Press Diagnose Wi-Fi. The repair action only sets regulatory domain CO, unblocks rfkill, and loads the upstream mt7921e module.")
    def test(self):
        self.status.set("Scanning hardware, firmware and nearby networks…")
        threading.Thread(target=self.worker, daemon=True).start()
    def worker(self):
        status, report = collect()
        self.root.after(0, self.finish, status, report)
    def finish(self, status, report):
        self.report = report
        self.output.delete("1.0", "end")
        self.output.insert("1.0", report)
        self.status.set(status)
        try:
            desktop = pathlib.Path.home() / "Desktop"
            if desktop.is_dir():
                name = "NOVA-WiFi-" + datetime.now().strftime("%Y%m%d-%H%M%S") + ".txt"
                (desktop / name).write_text(report, encoding="utf-8")
        except OSError:
            pass
    def repair(self):
        if not shutil.which("pkexec"):
            messagebox.showerror("NOVA", "polkit/pkexec is unavailable.")
            return
        self.status.set("Waiting for administrator approval…")
        def worker():
            try:
                p = subprocess.run(["pkexec", "/usr/bin/nova-wifi-prepare", "--now"],
                                   capture_output=True, text=True, timeout=90)
                output = (p.stdout or "") + (p.stderr or "")
                self.root.after(0, self.status.set, output or "Radio preparation finished.")
                if p.returncode == 0:
                    self.root.after(1200, self.test)
            except Exception as exc:
                self.root.after(0, self.status.set, "Repair error: " + str(exc))
        threading.Thread(target=worker, daemon=True).start()
    def save(self):
        if not self.report:
            return
        path = filedialog.asksaveasfilename(defaultextension=".txt", initialfile="NOVA-WiFi-report.txt")
        if path:
            pathlib.Path(path).write_text(self.report, encoding="utf-8")
            messagebox.showinfo("NOVA", "Report saved.")

def main():
    root = tk.Tk()
    App(root)
    root.mainloop()

if __name__ == "__main__":
    main()
