#!/usr/bin/env python3
"""NOVA Thermal & Power: RAPL limits, Intel DPTF/TCC cooling offset and fan control."""
import pathlib
import subprocess
import threading
import tkinter as tk
from tkinter import ttk, messagebox

COMMAND = "/usr/bin/nova-asus-control"
CONFIG = pathlib.Path("/etc/default/nova-asus-control")

def read_config():
    values = {"PL1_W": 18, "PL2_W": 30, "PROCHOT_OFFSET_C": 40}
    try:
        for line in CONFIG.read_text(encoding="utf-8").splitlines():
            if "=" not in line:
                continue
            key, raw = line.split("=", 1)
            if key in values:
                try:
                    values[key] = int(raw.strip())
                except ValueError:
                    pass
    except OSError:
        pass
    return values

def run(args, timeout=90):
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
        root.geometry("960x760")
        root.minsize(760, 590)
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
        tk.Label(header, text="Intel RAPL · TCC/PROCHOT offset (DPTF or intel_tcc_cooling) · temperatures · fan control",
                 bg="#14223c", fg="#b4c5df", font=("Inter", 9)).pack(anchor="w", padx=18)

        saved = read_config()
        limits = ttk.LabelFrame(root, text="Power limits · PL1 / PL2", padding=10)
        limits.pack(fill="x", padx=14, pady=(12, 6))
        self.pl1 = tk.IntVar(value=saved["PL1_W"])
        self.pl2 = tk.IntVar(value=saved["PL2_W"])
        ttk.Label(limits, text="PL1 sustained (W):").grid(row=0, column=0, sticky="w", padx=4, pady=4)
        tk.Spinbox(limits, from_=5, to=100, increment=1, width=7, textvariable=self.pl1).grid(row=0, column=1, padx=4)
        ttk.Label(limits, text="PL2 turbo (W):").grid(row=0, column=2, sticky="w", padx=(18, 4), pady=4)
        tk.Spinbox(limits, from_=5, to=150, increment=1, width=7, textvariable=self.pl2).grid(row=0, column=3, padx=4)
        ttk.Button(limits, text="Apply + save on boot", command=self.apply_limits).grid(row=0, column=4, padx=(14, 4))
        ttk.Button(limits, text="Restore original", command=lambda: self.action(["limits", "restore"])).grid(row=0, column=5, padx=4)
        ttk.Label(limits,
                  text="Defaults 18/30 W. Limits are checked against the kernel/firmware min/max; readback is shown below.",
                  style="Small.TLabel").grid(row=1, column=0, columnspan=6, sticky="w", padx=4, pady=(4, 0))

        thermal = ttk.LabelFrame(root, text="TCC / PROCHOT temperature offset", padding=10)
        thermal.pack(fill="x", padx=14, pady=6)
        self.offset = tk.IntVar(value=max(0, min(40, saved["PROCHOT_OFFSET_C"])))
        row = ttk.Frame(thermal)
        row.pack(fill="x")
        ttk.Label(row, text="Offset from the CPU critical temperature (°C):").pack(side="left")
        self.offset_label = tk.StringVar(value=str(self.offset.get()) + " °C")
        ttk.Label(row, textvariable=self.offset_label).pack(side="right")
        scale = tk.Scale(thermal, from_=0, to=40, orient="horizontal", resolution=1,
                         variable=self.offset, showvalue=False, length=480,
                         command=self.update_offset_label, bg="#0b1224", fg="#dce9fb",
                         highlightthickness=0, troughcolor="#294a78")
        scale.pack(fill="x", pady=(2, 4))
        ttk.Button(thermal, text="Apply + save on boot", command=self.apply_offset).pack(anchor="w")
        ttk.Label(thermal,
                  text="A larger offset makes hardware throttle earlier. NOVA can change it only when Intel DPTF exposes a writable tcc_offset_degree_celsius sysfs control. No raw MSR writes; PROCHOT is never disabled.",
                  style="Small.TLabel", wraplength=880).pack(anchor="w", pady=(6, 0))

        actions = ttk.Frame(root, padding=(14, 4))
        actions.pack(fill="x")
        ttk.Button(actions, text="Gaming profile", command=lambda: self.action(["gaming"])).pack(side="left", padx=3)
        ttk.Button(actions, text="Balanced", command=lambda: self.action(["profile", "balanced"])).pack(side="left", padx=3)
        ttk.Button(actions, text="Quiet / cool", command=lambda: self.action(["cool"])).pack(side="left", padx=3)
        ttk.Button(actions, text="Refresh status", command=self.refresh).pack(side="left", padx=3)

        fans = ttk.LabelFrame(root, text="Fan speed manager", padding=10)
        fans.pack(fill="x", padx=14, pady=6)
        ttk.Button(fans, text="Automatic / OEM curve", command=lambda: self.action(["fans", "auto"])).pack(side="left", padx=3)
        self.fan_buttons = []
        for pct in (50, 75, 100):
            button = ttk.Button(fans, text="Fan {}%".format(pct),
                                command=lambda value=pct: self.action(["fans", "set", str(value)]))
            button.pack(side="left", padx=3)
            self.fan_buttons.append(button)
        self.fan_note = tk.StringVar(value="Detecting fan controller…")
        ttk.Label(fans, textvariable=self.fan_note, style="Small.TLabel",
                  wraplength=900).pack(anchor="w", pady=(8, 0))

        self.status = tk.StringVar(value="Reading hardware…")
        tk.Label(root, textvariable=self.status, bg="#0b1224", fg="#8fd3ff",
                 font=("Inter", 9, "bold")).pack(anchor="w", padx=18, pady=(6, 3))
        self.output = tk.Text(root, bg="#111d32", fg="#dce9fb", relief="flat",
                              wrap="word", font=("DejaVu Sans Mono", 9), padx=13, pady=11)
        self.output.pack(fill="both", expand=True, padx=16, pady=8)
        tk.Label(root,
                 text="PROCHOT is a hardware safety mechanism. NOVA adjusts only the documented TCC offset when available and never disables PROCHOT or raises the critical limit.",
                 bg="#0b1224", fg="#e5bf86", font=("Inter", 8), wraplength=920,
                 justify="left").pack(anchor="w", padx=18, pady=(0, 10))
        self.refresh()

    def update_offset_label(self, value):
        self.offset_label.set("{} °C".format(int(float(value))))

    def show(self, title, output):
        self.status.set(title)
        self.output.delete("1.0", "end")
        self.output.insert("1.0", output or "(no output)")

    def refresh(self):
        code, output = run([COMMAND, "status"])
        self.show("Hardware status" if code == 0 else "Some hardware interfaces unavailable", output)
        _, fans = run([COMMAND, "fans", "status"])
        manual = ("writable=yes" in fans) and ("Manual fan PWM: not exposed" not in fans)
        for button in self.fan_buttons:
            button.configure(state="normal" if manual else "disabled")
        if manual:
            self.fan_note.set("Writable PWM + RPM feedback detected. Manual speed requests are limited to 50–100%.")
        else:
            self.fan_note.set("No writable PWM controller with RPM feedback is exposed. Manual buttons stay disabled; ACPI quiet/balanced/performance and the firmware OEM fan curve remain available.")

    def apply_limits(self):
        try:
            pl1, pl2 = int(self.pl1.get()), int(self.pl2.get())
            if pl1 <= 0 or pl2 < pl1:
                raise ValueError("PL1 must be positive and PL2 must be at least PL1.")
            if pl1 > 100 or pl2 > 150:
                raise ValueError("The NOVA UI range is PL1 ≤100 W and PL2 ≤150 W.")
        except (ValueError, tk.TclError) as exc:
            messagebox.showerror("NOVA Thermal & Power", str(exc))
            return
        if not messagebox.askyesno("Apply power limits",
                "Apply and save PL1={} W / PL2={} W? The kernel rejects values outside hardware bounds. PROCHOT remains enabled.".format(pl1, pl2)):
            return
        self.action(["limits", "set", str(pl1), str(pl2)])

    def apply_offset(self):
        value = int(self.offset.get())
        if not messagebox.askyesno("Apply TCC / PROCHOT offset",
                "Set the hardware TCC offset to {} °C? Higher values cause earlier thermal throttling. The setting is saved for next boot only after sysfs confirms it.".format(value)):
            return
        self.action(["prochot", "set", str(value)])

    def action(self, args):
        self.status.set("Requesting administrator approval…")
        def worker():
            code, output = run(["pkexec", COMMAND] + args, timeout=900)
            title = "Applied and verified" if code == 0 else "Not applied · interface or hardware rejected the request"
            self.root.after(0, self.show, title, output)
            self.root.after(500, self.refresh)
        threading.Thread(target=worker, daemon=True).start()

def main():
    root = tk.Tk()
    App(root)
    root.mainloop()

if __name__ == "__main__":
    main()
