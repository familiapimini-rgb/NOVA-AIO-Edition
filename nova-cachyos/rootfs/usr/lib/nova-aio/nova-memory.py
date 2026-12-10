#!/usr/bin/env python3
"""NOVA Memory: Linux memory pressure, ZRAM and optional cache reclaim."""
import os
import pathlib
import subprocess
import sys
import threading
import tkinter as tk
from tkinter import ttk, messagebox

COMMAND = "/usr/bin/nova-memory"

def run(args, timeout=20):
    try:
        p = subprocess.run(args, capture_output=True, text=True, errors="replace",
                           timeout=timeout, check=False)
        return p.returncode, ((p.stdout or "") + (p.stderr or "")).strip()
    except Exception as exc:
        return 1, str(exc)

def reclaim_cache():
    if os.geteuid() != 0:
        raise SystemExit("Administrator permission is required.")
    os.sync()
    pathlib.Path("/proc/sys/vm/drop_caches").write_text("1\n", encoding="ascii")
    print("Requested reclaim of clean page cache only.")
    print("Application memory and dirty pages were not forcibly cleared.")
    return 0

def report():
    pressure = pathlib.Path("/proc/pressure/memory")
    zram_config = pathlib.Path("/etc/systemd/zram-generator.conf")
    meminfo = {}
    try:
        for line in pathlib.Path("/proc/meminfo").read_text().splitlines():
            if ":" in line:
                key, value = line.split(":", 1)
                meminfo[key] = value.strip()
    except OSError:
        pass
    return "\n".join([
        "NOVA Memory · Linux memory and cache manager",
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
        "ZRAM configuration:",
        zram_config.read_text() if zram_config.exists() else "No zram-generator configuration found.",
        "",
        "ISLC compatibility note:",
        "Windows ISLC cleans a Windows standby list. Linux does not use the same standby-list model.",
        "NOVA relies on reclaimable page cache, PSI and compressed ZRAM; the kernel reclaims cache automatically when applications need RAM.",
        "The optional button reclaims clean page cache only. It does not clear application memory and is not recommended as a periodic performance tweak."
    ])

class App:
    def __init__(self, root):
        root.title("NOVA Memory")
        root.geometry("780x600")
        root.minsize(620, 480)
        outer = ttk.Frame(root, padding=14)
        outer.pack(fill="both", expand=True)
        ttk.Label(outer, text="NOVA Memory", font=("Inter", 18, "bold")).pack(anchor="w")
        ttk.Label(outer, text="RAM · ZRAM · PSI · optional ISLC-style cache reclaim",
                  wraplength=720).pack(anchor="w", pady=8)
        self.output = tk.Text(outer, font=("DejaVu Sans Mono", 9), wrap="word", height=25)
        self.output.pack(fill="both", expand=True)
        bar = ttk.Frame(outer)
        bar.pack(fill="x", pady=8)
        ttk.Button(bar, text="Refresh", command=self.refresh).pack(side="left")
        ttk.Button(bar, text="Reclaim clean cache", command=self.reclaim).pack(side="left", padx=8)
        ttk.Label(outer,
                  text="Do not run cache reclaim continuously. It can make applications load more slowly; Linux normally manages this automatically.",
                  wraplength=720).pack(anchor="w")
        self.refresh()

    def refresh(self):
        self.output.delete("1.0", "end")
        self.output.insert("1.0", report())

    def reclaim(self):
        if not messagebox.askyesno("NOVA Memory",
                "Request reclaim of clean page cache only? This does not free RAM used by applications and may slow the next file loads."):
            return
        def worker():
            code, output = run(["pkexec", COMMAND, "reclaim"], timeout=90)
            title = "Cache reclaim requested" if code == 0 else "Reclaim failed: {}".format(code)
            self.root_after(title, output)
        self.root = self.output.winfo_toplevel()
        threading.Thread(target=worker, daemon=True).start()

    def root_after(self, title, output):
        self.output.after(0, self.show_result, title, output)

    def show_result(self, title, output):
        self.output.delete("1.0", "end")
        self.output.insert("1.0", title + "\n\n" + (output or "No output.") + "\n\n" + report())

def main():
    if len(sys.argv) > 1 and sys.argv[1] == "--reclaim":
        raise SystemExit(reclaim_cache())
    root = tk.Tk()
    App(root)
    root.mainloop()

if __name__ == "__main__":
    main()
