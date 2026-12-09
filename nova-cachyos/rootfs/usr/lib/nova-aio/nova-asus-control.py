#!/usr/bin/env python3
"""NOVA GUI for safe Intel RAPL limits, ACPI profiles and sensor readout."""
import subprocess, threading, tkinter as tk
from tkinter import ttk, messagebox
COMMAND = "/usr/bin/nova-asus-control"

class App:
    def __init__(self, root):
        self.root = root
        root.title("NOVA Thermal & Power")
        root.geometry("850x660")
        root.minsize(700, 540)
        root.configure(bg="#0b1224")
        style = ttk.Style()
        style.theme_use("clam")
        style.configure("TButton", padding=(10, 8), background="#294a78", foreground="#f4f8ff")
        header = tk.Frame(root, bg="#14223c", height=78)
        header.pack(fill="x")
        header.pack_propagate(False)
        tk.Label(header, text="NOVA Thermal & Power", bg="#14223c", fg="#f4f8ff",
                 font=("Inter", 18, "bold")).pack(anchor="w", padx=18, pady=(13, 2))
        tk.Label(header, text="Intel RAPL · ACPI · temperatures · fan telemetry",
                 bg="#14223c", fg="#b4c5df", font=("Inter", 9)).pack(anchor="w", padx=18)
        bar = tk.Frame(root, bg="#0b1224")
        bar.pack(fill="x", padx=14, pady=12)
        buttons = [
            ("Gaming · 18/30 W", ["gaming"]),
            ("Balanced", ["profile", "balanced"]),
            ("Quiet", ["cool"]),
            ("Apply PL1/PL2", ["limits", "apply"]),
            ("Restore limits", ["limits", "restore"]),
            ("Fans: automatic", ["fans", "auto"]),
            ("Fan 50%", ["fans", "set", "50"]),
            ("Fan 75%", ["fans", "set", "75"]),
            ("Fan 100%", ["fans", "set", "100"])
        ]
        for label, args in buttons:
            ttk.Button(bar, text=label, command=lambda a=args: self.action(a)).pack(side="left", padx=3)
        self.status = tk.Label(root, text="Reading hardware…", bg="#0b1224", fg="#8fd3ff",
                               font=("Inter", 9, "bold"))
        self.status.pack(anchor="w", padx=18)
        self.output = tk.Text(root, bg="#111d32", fg="#dce9fb", relief="flat",
                              wrap="word", font=("DejaVu Sans Mono", 9), padx=13, pady=11)
        self.output.pack(fill="both", expand=True, padx=16, pady=8)
        footer = ("PL1/PL2 change only when the kernel and firmware expose writable Intel RAPL controls. "
                  "PROCHOT is never disabled or adjusted. Fan curves remain firmware-controlled unless the model "
                  "exposes a verified supported hardware interface.")
        tk.Label(root, text=footer, bg="#0b1224", fg="#9eb0c8", font=("Inter", 8),
                 wraplength=800, justify="left").pack(anchor="w", padx=18, pady=(0, 12))
        self.refresh()

    def show(self, title, output):
        self.status.configure(text=title)
        self.output.delete("1.0", "end")
        self.output.insert("1.0", output)

    def refresh(self):
        p = subprocess.run([COMMAND, "status"], capture_output=True, text=True, timeout=20)
        self.show("Hardware status", (p.stdout or "") + (p.stderr or ""))

    def action(self, args):
        if not messagebox.askyesno("NOVA Thermal & Power",
                                   "Apply this ACPI/RAPL profile? PROCHOT and hardware protections stay enabled."):
            return
        self.status.configure(text="Requesting administrator approval…")
        def worker():
            try:
                p = subprocess.run(["pkexec", COMMAND] + args, capture_output=True,
                                   text=True, timeout=900, check=False)
                output = (p.stdout or "") + (p.stderr or "")
                title = "Operation complete" if p.returncode == 0 else "Operation error {}".format(p.returncode)
            except Exception as exc:
                output, title = str(exc), "Error"
            self.root.after(0, self.show, title, output)
            self.root.after(1200, self.refresh)
        threading.Thread(target=worker, daemon=True).start()

def main():
    root = tk.Tk()
    App(root)
    root.mainloop()

if __name__ == "__main__":
    main()
