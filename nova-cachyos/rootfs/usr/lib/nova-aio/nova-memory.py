#!/usr/bin/env python3
"""NOVA Memory: configurable PSI-triggered clean-page-cache reclaim and ZRAM."""
import os
import pathlib
import subprocess
import sys
import threading
import tkinter as tk
from tkinter import ttk, messagebox

COMMAND = "/usr/bin/nova-memory"
CONFIG = pathlib.Path("/etc/novaos-memory.conf")

def run(args, timeout=40):
    try:
        p = subprocess.run(args, capture_output=True, text=True, errors="replace",
                           timeout=timeout, check=False)
        return p.returncode, ((p.stdout or "") + (p.stderr or "")).strip()
    except Exception as exc:
        return 1, str(exc)

def read_config():
    values = {
        "ENABLED": "1",
        "AVAIL_THRESHOLD_PERCENT": "12",
        "PSI_FULL_AVG10_MIN": "0.50",
        "COOLDOWN_SECONDS": "300",
        "POLL_SECONDS": "15"
    }
    try:
        for line in CONFIG.read_text(encoding="utf-8").splitlines():
            if "=" in line:
                key, value = line.split("=", 1)
                if key in values:
                    values[key] = value.strip()
    except OSError:
        pass
    return values

def reclaim_cache():
    if os.geteuid() != 0:
        raise SystemExit("Administrator permission is required.")
    # Linux drop_caches=1 only discards clean page cache; dirty pages and application memory remain.
    pathlib.Path("/proc/sys/vm/drop_caches").write_text("1\n", encoding="ascii")
    print("Requested reclaim of clean page cache only.")
    print("Application memory, dirty pages, dentries and inodes were not forcibly cleared.")
    return 0

def report():
    pressure = pathlib.Path("/proc/pressure/memory")
    meminfo = {}
    try:
        for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
            if ":" in line:
                key, value = line.split(":", 1)
                meminfo[key] = value.strip()
    except OSError:
        pass
    cfg = read_config()
    _, service = run(["systemctl", "is-active", "nova-memory-guard.service"], 10)
    _, journal = run(["journalctl", "-u", "nova-memory-guard.service", "-n", "12", "--no-pager"], 15)
    return "\n".join([
        "NOVA Memory · automatic memory pressure manager",
        "",
        "RAM and swap:",
        run(["free", "-h"])[1],
        "",
        "Key memory counters:",
        "MemTotal: " + meminfo.get("MemTotal", "unavailable"),
        "MemAvailable: " + meminfo.get("MemAvailable", "unavailable"),
        "Cached: " + meminfo.get("Cached", "unavailable"),
        "SReclaimable: " + meminfo.get("SReclaimable", "unavailable"),
        "SwapTotal: " + meminfo.get("SwapTotal", "unavailable"),
        "SwapFree: " + meminfo.get("SwapFree", "unavailable"),
        "",
        "ZRAM:",
        run(["zramctl"])[1],
        "",
        "Memory pressure (PSI):",
        pressure.read_text().strip() if pressure.exists() else "PSI is unavailable.",
        "",
        "Automatic cache manager:",
        "Enabled: " + ("yes" if cfg["ENABLED"] == "1" else "no"),
        "Service: " + (service or "unknown"),
        "MemAvailable trigger: <= " + cfg["AVAIL_THRESHOLD_PERCENT"] + "%",
        "PSI full avg10 trigger: >= " + cfg["PSI_FULL_AVG10_MIN"],
        "Cooldown: " + cfg["COOLDOWN_SECONDS"] + " seconds",
        "",
        "Recent service log:",
        journal or "(no service log yet)",
        "",
        "ISLC model:",
        "Windows ISLC cleans a Windows standby list. Linux uses page cache, PSI and compressed ZRAM instead.",
        "NOVA's automatic helper runs only when BOTH available RAM is below the chosen threshold and full memory PSI exceeds the configured pressure threshold.",
        "It requests drop_caches=1 only (clean page cache). It never kills applications or discards dirty pages. The kernel already reclaims cache automatically; this optional helper may cause extra disk reads."
    ])

class App:
    def __init__(self, root):
        self.root = root
        root.title("NOVA Memory")
        root.geometry("860x680")
        root.minsize(680, 540)
        outer = ttk.Frame(root, padding=14)
        outer.pack(fill="both", expand=True)
        ttk.Label(outer, text="NOVA Memory", font=("Inter", 18, "bold")).pack(anchor="w")
        ttk.Label(outer,
                  text="RAM · ZRAM · PSI · automatic ISLC-style page-cache control",
                  wraplength=800).pack(anchor="w", pady=6)

        cfg = read_config()
        settings = ttk.LabelFrame(outer, text="Automatic memory policy · editable", padding=10)
        settings.pack(fill="x", pady=(4, 8))
        self.enabled = tk.BooleanVar(value=(cfg["ENABLED"] == "1"))
        ttk.Checkbutton(settings, text="Enable automatic NOVA memory guard", variable=self.enabled).grid(row=0, column=0, columnspan=4, sticky="w", pady=(0, 5))
        self.threshold = tk.IntVar(value=int(cfg["AVAIL_THRESHOLD_PERCENT"]))
        self.psi = tk.StringVar(value=cfg["PSI_FULL_AVG10_MIN"])
        self.cooldown = tk.IntVar(value=int(cfg["COOLDOWN_SECONDS"]))
        ttk.Label(settings, text="Trigger when MemAvailable is below (%):").grid(row=1, column=0, sticky="w", padx=4, pady=3)
        tk.Spinbox(settings, from_=5, to=40, increment=1, width=6, textvariable=self.threshold).grid(row=1, column=1, sticky="w", padx=4)
        ttk.Label(settings, text="AND PSI full avg10 is at least:").grid(row=1, column=2, sticky="w", padx=(18, 4), pady=3)
        ttk.Entry(settings, width=8, textvariable=self.psi).grid(row=1, column=3, sticky="w", padx=4)
        ttk.Label(settings, text="Cooldown between cache-reclaim requests (seconds):").grid(row=2, column=0, sticky="w", padx=4, pady=3)
        tk.Spinbox(settings, from_=60, to=1800, increment=30, width=8, textvariable=self.cooldown).grid(row=2, column=1, sticky="w", padx=4)
        ttk.Button(settings, text="Save and apply policy", command=self.save_policy).grid(row=2, column=2, columnspan=2, sticky="e", padx=4)
        ttk.Label(settings,
                  text="Conservative default: 12% RAM available + PSI full avg10 >= 0.50, with a 5-minute cooldown. Only clean page cache is reclaimed.",
                  wraplength=800).grid(row=3, column=0, columnspan=4, sticky="w", padx=4, pady=(6, 0))

        self.output = tk.Text(outer, font=("DejaVu Sans Mono", 9), wrap="word", height=22)
        self.output.pack(fill="both", expand=True)
        bar = ttk.Frame(outer)
        bar.pack(fill="x", pady=8)
        ttk.Button(bar, text="Refresh", command=self.refresh).pack(side="left")
        ttk.Button(bar, text="Reclaim clean cache now", command=self.reclaim).pack(side="left", padx=8)
        ttk.Label(outer,
                  text="This is not a binary port of Windows ISLC: Linux has no identical standby-list model. This manager is pressure-triggered and can be disabled or tuned at any time.",
                  wraplength=800).pack(anchor="w")
        self.refresh()

    def refresh(self):
        self.output.delete("1.0", "end")
        self.output.insert("1.0", report())

    def run_task(self, title, command):
        self.status_popup = tk.Toplevel(self.root)
        self.status_popup.title("NOVA Memory")
        ttk.Label(self.status_popup, text=title, padding=16).pack()
        def worker():
            code, output = run(command, timeout=180)
            def done():
                try:
                    self.status_popup.destroy()
                except tk.TclError:
                    pass
                message = output or ("Operation completed." if code == 0 else "No output.")
                if code == 0:
                    messagebox.showinfo("NOVA Memory", message[:3500])
                else:
                    messagebox.showerror("NOVA Memory", message[:3500])
                self.refresh()
            self.root.after(0, done)
        threading.Thread(target=worker, daemon=True).start()

    def save_policy(self):
        try:
            enabled = 1 if self.enabled.get() else 0
            threshold = int(self.threshold.get())
            cooldown = int(self.cooldown.get())
            psi = self.psi.get().strip()
            if not (5 <= threshold <= 40):
                raise ValueError("MemAvailable threshold must be 5..40%.")
            if not (60 <= cooldown <= 1800):
                raise ValueError("Cooldown must be 60..1800 seconds.")
            psi_value = float(psi)
            if not (0.10 <= psi_value <= 10.0):
                raise ValueError("PSI full avg10 threshold must be 0.10..10.0.")
        except (ValueError, tk.TclError) as exc:
            messagebox.showerror("NOVA Memory", str(exc))
            return
        self.run_task("Saving memory policy…", [
            "pkexec", "/usr/bin/nova-memory-config", "save",
            str(enabled), str(threshold), str(psi_value), str(cooldown)
        ])

    def reclaim(self):
        if not messagebox.askyesno("NOVA Memory",
                "Request reclaim of clean page cache only? Applications and dirty pages are untouched; later file access may be slower."):
            return
        self.run_task("Reclaiming clean page cache…", ["pkexec", COMMAND, "reclaim"])

def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--reclaim":
        raise SystemExit(reclaim_cache())
    root = tk.Tk()
    App(root)
    root.mainloop()

if __name__ == "__main__":
    main()
