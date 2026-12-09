#!/usr/bin/env python3
"""NOVA low-memory view: RAM, ZRAM and PSI instead of aggressive cache clearing."""
import pathlib, subprocess, tkinter as tk
from tkinter import ttk

def run(args):
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=15)
        return (p.stdout or p.stderr).strip()
    except Exception as exc:
        return str(exc)

def report():
    pressure = pathlib.Path("/proc/pressure/memory")
    zram_config = pathlib.Path("/etc/systemd/zram-generator.conf")
    return "\n".join([
        "NOVA Memory · Linux memory manager",
        "",
        "RAM and swap:",
        run(["free", "-h"]),
        "",
        "ZRAM:",
        run(["zramctl"]),
        "",
        "Memory pressure (PSI):",
        pressure.read_text().strip() if pressure.exists() else "PSI is unavailable.",
        "",
        "ZRAM configuration:",
        zram_config.read_text() if zram_config.exists() else "No zram-generator configuration found.",
        "",
        "NOVA uses zstd-compressed ZRAM for cold memory pages.",
        "NOVA does not flush the page cache continuously: Linux file cache is useful and clearing it repeatedly can reduce performance."
    ])

class App:
    def __init__(self, root):
        root.title("NOVA Memory")
        root.geometry("700x540")
        outer = ttk.Frame(root, padding=14)
        outer.pack(fill="both", expand=True)
        ttk.Label(outer, text="NOVA Memory", font=("Inter", 18, "bold")).pack(anchor="w")
        ttk.Label(outer, text="RAM · ZRAM · memory pressure · lightweight ISLC alternative",
                  wraplength=650).pack(anchor="w", pady=8)
        self.output = tk.Text(outer, font=("DejaVu Sans Mono", 9), wrap="word")
        self.output.pack(fill="both", expand=True)
        ttk.Button(outer, text="Refresh", command=self.refresh).pack(anchor="w", pady=8)
        self.refresh()
    def refresh(self):
        self.output.delete("1.0", "end")
        self.output.insert("1.0", report())

def main():
    root = tk.Tk()
    App(root)
    root.mainloop()

if __name__ == "__main__":
    main()
