#!/usr/bin/env python3
"""NOVA Hardware Assistant: BIOS, firmware, PCI drivers, Wi-Fi and gaming support."""
import pathlib
import re
import subprocess
import threading
import tkinter as tk
from tkinter import ttk, messagebox

ASUS_BIOS_URL = "https://www.asus.com/co/laptops/for-home/vivobook/vivobook-15-x1502/helpdesk_bios/?model2Name=X1502VA"
ASUS_DRIVERS_URL = "https://www.asus.com/co/laptops/for-home/vivobook/vivobook-15-x1502/helpdesk_download/?model2Name=X1502VA"
EPIC_LAUNCHER_URL = "https://store.epicgames.com/en-US/download"

def run(args, timeout=30):
    try:
        p = subprocess.run(args, capture_output=True, text=True, errors="replace",
                           timeout=timeout, check=False)
        return p.returncode, ((p.stdout or "") + (p.stderr or "")).strip()
    except FileNotFoundError:
        return 127, "Command not installed: " + args[0]
    except subprocess.TimeoutExpired:
        return 124, "Timed out: " + " ".join(args)
    except Exception as exc:
        return 1, str(exc)

def read_dmi(name):
    path = pathlib.Path("/sys/devices/virtual/dmi/id") / name
    try:
        return path.read_text(encoding="utf-8").strip()
    except OSError:
        return "unavailable"

def pci_inventory():
    entries = []
    root = pathlib.Path("/sys/bus/pci/devices")
    if not root.exists():
        return ["PCI sysfs is unavailable."]
    for device in sorted(root.iterdir()):
        try:
            vendor = (device / "vendor").read_text().strip()
            product = (device / "device").read_text().strip()
            class_code = int((device / "class").read_text().strip(), 16)
        except (OSError, ValueError):
            continue
        # Bridges are intentionally managed by the PCI core and normally have no driver binding.
        if ((class_code >> 16) & 0xff) == 0x06:
            continue
        driver = device / "driver"
        driver_name = driver.resolve().name if driver.exists() else "NO DRIVER BOUND"
        module = ""
        modalias = device / "modalias"
        if modalias.exists():
            _, module = run(["sh", "-c", "modprobe --resolve-alias " + modalias.read_text().strip() + " 2>/dev/null"])
            if module:
                module = " | candidate modules: " + module.replace("\n", ", ")
        status = "BOUND: " + driver_name if driver.exists() else "REVIEW: no driver binding detected"
        entries.append("{}  {}:{}  class {:06x}  {}{}".format(
            device.name, vendor, product, class_code, status, module))
    return entries or ["No unbound PCI devices were found."]

def hardware_report():
    vendor = read_dmi("sys_vendor")
    product = read_dmi("product_name")
    bios = read_dmi("bios_version")
    bios_date = read_dmi("bios_date")
    lines = [
        "NOVA Hardware Assistant",
        "Manufacturer: " + vendor,
        "Model: " + product,
        "BIOS version: " + bios,
        "BIOS date: " + bios_date,
        "",
        "BIOS / firmware guidance:",
        "ASUS X1502VA support currently lists BIOS 306 (Windows BIOS and EZ Flash files). The laptop reported BIOS 306 in the project baseline; confirm the live DMI value above and re-check ASUS before flashing.",
        "Never flash firmware automatically from NOVA. Use the ASUS EZ Flash instructions, AC power and a charged battery. Do not interrupt a firmware update.",
        "",
        "PCI devices and kernel driver binding:"
    ]
    lines.extend(pci_inventory())
    lines.extend([
        "",
        "Wi-Fi / MediaTek MT7902:",
        run(["lspci", "-nnk", "-d", "14c3:7902"])[1] or "PCI 14c3:7902 not present.",
        run(["pacman", "-Q", "linux-firmware-mediatek"])[1],
        run(["iw", "dev"])[1],
        run(["nmcli", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"])[1],
        "",
        "USB device tree:",
        run(["lsusb", "-t"])[1],
        "",
        "Firmware updates (LVFS/fwupd):",
        run(["fwupdmgr", "get-devices"], 45)[1],
        "",
        "Available firmware updates:",
        run(["fwupdmgr", "get-updates"], 60)[1],
        "",
        "Secure Boot / EAC:",
        run(["mokutil", "--sb-state"])[1],
        run(["sbctl", "status"])[1],
        "",
        "Driver notes:",
        "A PCI device without a driver binding is a candidate for investigation, not proof of a missing driver. Bridges and firmware-managed devices can legitimately lack a Linux driver.",
        "NOVA checks the installed kernel and firmware packages first. Do not install random Windows drivers in Linux; use the kernel module/firmware that matches the exact PCI ID.",
        "For a missing ASUS Windows driver, use the official support page only in Windows. Linux drivers come from the kernel and linux-firmware packages."
    ])
    return "\n".join(lines)

class App:
    def __init__(self, root):
        self.root = root
        root.title("NOVA · BIOS, Drivers & Hardware")
        root.geometry("1000x760")
        root.minsize(760, 580)
        outer = ttk.Frame(root, padding=14)
        outer.pack(fill="both", expand=True)
        ttk.Label(outer, text="NOVA Hardware & Updates", font=("Inter", 18, "bold")).pack(anchor="w")
        ttk.Label(outer,
                  text="BIOS · drivers not bound · firmware · MT7902 Wi-Fi · Secure Boot · Fortnite EAC",
                  wraplength=950).pack(anchor="w", pady=6)
        bar = ttk.Frame(outer)
        bar.pack(fill="x", pady=(0, 8))
        ttk.Button(bar, text="Scan hardware", command=self.scan).pack(side="left")
        ttk.Button(bar, text="Refresh firmware catalog", command=self.refresh_fw).pack(side="left", padx=5)
        ttk.Button(bar, text="ASUS BIOS support", command=lambda: self.open_url(ASUS_BIOS_URL)).pack(side="left", padx=5)
        ttk.Button(bar, text="ASUS Windows drivers", command=lambda: self.open_url(ASUS_DRIVERS_URL)).pack(side="left", padx=5)
        ttk.Button(bar, text="Epic Games Launcher", command=lambda: self.open_url(EPIC_LAUNCHER_URL)).pack(side="left", padx=5)
        self.status = tk.StringVar(value="Scanning hardware…")
        ttk.Label(outer, textvariable=self.status, wraplength=950).pack(anchor="w", pady=(0, 6))
        self.output = tk.Text(outer, wrap="word", font=("DejaVu Sans Mono", 9), height=34)
        self.output.pack(fill="both", expand=True)
        ttk.Label(outer,
                  text="Firmware and BIOS updates are not installed automatically. Review the exact model, release notes and recovery procedure before applying them.",
                  wraplength=950).pack(anchor="w", pady=(7, 0))
        self.scan()

    def open_url(self, url):
        code, output = run(["xdg-open", url], 15)
        if code != 0:
            messagebox.showerror("NOVA", output or "Could not open the support page.")

    def show(self, status, text):
        self.status.set(status)
        self.output.delete("1.0", "end")
        self.output.insert("1.0", text)

    def scan(self):
        self.status.set("Collecting BIOS, PCI, Wi-Fi and firmware information…")
        def worker():
            report = hardware_report()
            self.root.after(0, self.show, "Hardware scan complete · unbound devices are candidates, not automatic failures", report)
        threading.Thread(target=worker, daemon=True).start()

    def refresh_fw(self):
        if not messagebox.askyesno("NOVA Firmware", "Refresh the LVFS metadata catalog and list available updates? This does not install firmware."):
            return
        self.status.set("Refreshing firmware catalog…")
        def worker():
            code, output = run(["pkexec", "fwupdmgr", "refresh", "--force"], 180)
            report = hardware_report()
            self.root.after(0, self.show,
                            "Firmware catalog refreshed" if code == 0 else "Firmware catalog refresh failed",
                            output + "\n\n" + report)
        threading.Thread(target=worker, daemon=True).start()

def main():
    root = tk.Tk()
    App(root)
    root.mainloop()

if __name__ == "__main__":
    main()
