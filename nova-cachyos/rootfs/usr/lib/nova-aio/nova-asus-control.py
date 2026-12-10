#!/usr/bin/env python3
"""NOVA Thermal & Power: safe Intel RAPL, PROCHOT telemetry and fan capability."""
import pathlib
import subprocess
import threading
import tkinter as tk
from tkinter import ttk, messagebox

COMMAND = "/usr/bin/nova-asus-control"
CONFIG = pathlib.Path("/etc/default/nova-asus-control")

def read_limits():
    values = {"PL1_W": "18", "PL2_W": "30"}
    try:
        for line in CONFIG.read_text(encoding="utf-8").splitlines():
            if "=" not in line:
                continue
            key, value = line.split("=", 1)
            if key in values and value.strip().isdigit():
                values[key] = value.strip()
    except OSError:
        pass
    return values

def run(args, timeout=60):
    try:
        p = subprocess.run(args, capture_output=True, text=True, errors="replace",
                           timeout=timeout, check=False)
        return p.returncode, ((p.stdout or "") + (p.stderr or "")).strip()
    except Exception as exc:
        return 1, str(exc)

class App:
    def __init__(self, root):
        self.root = root
        root.title("NOVA Thermal & Power")
        root.geometry("940x720")
        root.minsize(740, 560)
        root.configure(bg="#0b1224")
        style = ttk.Style()
        style.theme_use("clam")
        style.configure("TButton", padding=(9, 7))
        style.configure("TLabel", background="#0b1224", foreground="#dce9fb")
        style.configure("Header.TLabel", font=("Inter", 17, "bold"), foreground="#f4f8ff")
        style.configure("Small.TLabel", font=("Inter", 9), foreground="#aebfd7")

        header = tk.Frame(root, bg="#14223c", height=78)
        header.pack(fill="x")
        header.pack_propagate(False)
        ttk.Label(header, text="NOVA Thermal & Power", style="Header.TLabel",
                  background="#14223c").pack(anchor="w", padx=18, pady=(12, 2))
        tk.Label(header, text="PL1 / PL2 · Intel PROCHOT telemetry · ACPI profiles · fan interface",
                 bg="#14223c", fg="#b4c5df", font=("Inter", 9)).pack(anchor="w", padx=18)

        limits = ttk.LabelFrame(root, text="Intel RAPL · límites configurables", padding=10)
        limits.pack(fill="x", padx=14, pady=(12, 6))
        saved = read_limits()
        self.pl1 = tk.StringVar(value=saved["PL1_W"])
        self.pl2 = tk.StringVar(value=saved["PL2_W"])
        ttk.Label(limits, text="PL1 sostenido (W):").grid(row=0, column=0, sticky="w", padx=4, pady=4)
        tk.Spinbox(limits, from_=5, to=100, increment=1, width=6, textvariable=self.pl1).grid(row=0, column=1, padx=4)
        ttk.Label(limits, text="PL2 turbo (W):").grid(row=0, column=2, sticky="w", padx=(18, 4), pady=4)
        tk.Spinbox(limits, from_=5, to=150, increment=1, width=6, textvariable=self.pl2).grid(row=0, column=3, padx=4)
        ttk.Button(limits, text="Apply custom limits", command=self.apply_limits).grid(row=0, column=4, padx=(14, 4))
        ttk.Button(limits, text="Restore original", command=lambda: self.action(["limits", "restore"])).grid(row=0, column=5, padx=4)
        ttk.Label(limits, text="The kernel/firmware min/max limits are enforced. Defaults for this profile: 18 W / 30 W.",
                  style="Small.TLabel").grid(row=1, column=0, columnspan=6, sticky="w", padx=4, pady=(4, 0))

        actions = ttk.Frame(root, padding=(14, 4))
        actions.pack(fill="x")
        ttk.Button(actions, text="Gaming · 18/30 W", command=lambda: self.action(["gaming"])).pack(side="left", padx=3)
        ttk.Button(actions, text="Balanced", command=lambda: self.action(["profile", "balanced"])).pack(side="left", padx=3)
        ttk.Button(actions, text="Quiet / cool", command=lambda: self.action(["cool"])).pack(side="left", padx=3)
        ttk.Button(actions, text="Refresh status", command=self.refresh).pack(side="left", padx=3)

        fans = ttk.LabelFrame(root, text="Ventiladores", padding=10)
        fans.pack(fill="x", padx=14, pady=6)
        ttk.Button(fans, text="Automatic / OEM curve", command=lambda: self.action(["fans", "auto"])).pack(side="left", padx=3)
        self.fan50 = ttk.Button(fans, text="Fan 50%", command=lambda: self.action(["fans", "set", "50"]))
        self.fan75 = ttk.Button(fans, text="Fan 75%", command=lambda: self.action(["fans", "set", "75"]))
        self.fan100 = ttk.Button(fans, text="Fan 100%", command=lambda: self.action(["fans", "set", "100"]))
        for button in (self.fan50, self.fan75, self.fan100):
            button.pack(side="left", padx=3)
        self.fan_note = tk.StringVar(value="Detecting fan controller…")
        ttk.Label(fans, textvariable=self.fan_note, style="Small.TLabel", wraplength=820).pack(anchor="w", pady=(8, 0))

        self.status = tk.StringVar(value="Reading hardware…")
        tk.Label(root, textvariable=self.status, bg="#0b1224", fg="#8fd3ff",
                 font=("Inter", 9, "bold")).pack(anchor="w", padx=18, pady=(6, 3))
        self.output = tk.Text(root, bg="#111d32", fg="#dce9fb", relief="flat",
                              wrap="word", font=("DejaVu Sans Mono", 9), padx=13, pady=11)
        self.output.pack(fill="both", expand=True, padx=16, pady=8)
        tk.Label(root,
                 text="PROCHOT is a hardware safety guard: NOVA monitors throttle events and TCC offset but never disables it or raises the trip temperature.",
                 bg="#0b1224", fg="#e5bf86", font=("Inter", 8), wraplength=900,
                 justify="left").pack(anchor="w", padx=18, pady=(0, 10))
        self.refresh()

    def show(self, title, output):
        self.status.set(title)
        self.output.delete("1.0", "end")
        self.output.insert("1.0", output)

    def refresh(self):
        code, output = run([COMMAND, "status"])
        self.show("Hardware status" if code == 0 else "Hardware status · some interfaces unavailable", output)
        _, fans = run([COMMAND, "fans", "status"])
        manual = ("writable=yes" in fans) and ("Manual fan PWM: not exposed" not in fans)
        state = "normal" if manual else "disabled"
        for button in (self.fan50, self.fan75, self.fan100):
            button.configure(state=state)
        if manual:
            self.fan_note.set("A writable PWM controller with RPM feedback was detected. Manual requests are limited to 50–100%.")
        else:
            self.fan_note.set("No verified manual PWM + RPM interface is exposed. The laptop keeps its OEM fan curve; ACPI Quiet/Balanced/Performance profiles remain available.")

    def apply_limits(self):
        try:
            pl1, pl2 = int(self.pl1.get()), int(self.pl2.get())
            if pl1 <= 0 or pl2 < pl1:
                raise ValueError("PL2 must be at least PL1 and both must be positive.")
        except ValueError as exc:
            messagebox.showerror("NOVA Thermal & Power", str(exc))
            return
        if not messagebox.askyesno("Apply RAPL limits",
                "Apply PL1={} W and PL2={} W? Values outside hardware/kernel bounds will be rejected. PROCHOT stays enabled.".format(pl1, pl2)):
            return
        self.action(["limits", "set", str(pl1), str(pl2)])

    def action(self, args):
        if not messagebox.askyesno("NOVA Thermal & Power",
                "Apply this hardware profile? Thermal protections and PROCHOT remain enabled."):
            return
        self.status.set("Requesting administrator approval…")
        def worker():
            code, output = run(["pkexec", COMMAND] + args, timeout=900)
            title = "Operation complete" if code == 0 else "Operation error {}".format(code)
            self.root.after(0, self.show, title, output or "No output.")
            self.root.after(400, self.refresh)
        threading.Thread(target=worker, daemon=True).start()

def main():
    root = tk.Tk()
    App(root)
    root.mainloop()

if __name__ == "__main__":
    main()
