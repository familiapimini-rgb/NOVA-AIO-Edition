#!/usr/bin/env python3
"""Panel nativo de perfiles energéticos y control térmico ASUS para NOVA AIO."""
import subprocess
import threading
import tkinter as tk
from tkinter import ttk

COMMAND = "/usr/bin/nova-asus-control"

class ControlApp:
    def __init__(self, root):
        self.root = root
        root.title("NOVA ASUS Control")
        root.geometry("820x650")
        root.minsize(720, 560)
        root.configure(bg="#0b1224")
        style = ttk.Style()
        style.theme_use("clam")
        style.configure("TButton", padding=(11, 8), background="#294a78",
                        foreground="#f4f8ff", borderwidth=0)
        style.map("TButton", background=[("active", "#41689e")])
        header = tk.Frame(root, bg="#14223c", height=78)
        header.pack(fill="x")
        header.pack_propagate(False)
        tk.Label(header, text="NOVA ASUS Control", bg="#14223c",
                 fg="#f4f8ff", font=("Inter", 18, "bold")).pack(anchor="w", padx=18, pady=(14, 2))
        tk.Label(header, text="Perfiles ACPI, Intel RAPL, temperaturas, memoria y firmware",
                 bg="#14223c", fg="#b4c5df", font=("Inter", 9)).pack(anchor="w", padx=18)
        actions = tk.Frame(root, bg="#0b1224")
        actions.pack(fill="x", padx=14, pady=12)
        buttons = [
            ("Gaming · 18/30 W", "gaming"), ("Equilibrado", "profile balanced"),
            ("Silencioso", "cool"), ("Aplicar límites", "limits apply"),
            ("Restaurar límites", "restore"), ("Buscar BIOS/firmware", "firmware-check")
        ]
        for label, command in buttons:
            ttk.Button(actions, text=label,
                       command=lambda value=command: self.action(value)).pack(side="left", padx=3, pady=3)
        self.status = tk.Label(root, text="Leyendo hardware…", bg="#0b1224",
                               fg="#8fd3ff", font=("Inter", 9, "bold"))
        self.status.pack(anchor="w", padx=18)
        self.output = tk.Text(root, bg="#111d32", fg="#dce9fb",
                              insertbackground="white", relief="flat",
                              wrap="word", font=("DejaVu Sans Mono", 9),
                              padx=13, pady=11)
        self.output.pack(fill="both", expand=True, padx=16, pady=8)
        footer = ("Los límites 18/30 W solo se aplican si kernel y firmware exponen Intel RAPL escribible. "
                  "No cambia PROCHOT, voltajes ni curvas de ventilador. BIOS mediante fwupd solo si ASUS publica "
                  "una cápsula compatible en LVFS.")
        tk.Label(root, text=footer, bg="#0b1224", fg="#9eb0c8",
                 font=("Inter", 8), wraplength=780, justify="left").pack(anchor="w", padx=18, pady=(0, 12))
        self.refresh()

    def show(self, title, text):
        self.status.configure(text=title)
        self.output.configure(state="normal")
        self.output.delete("1.0", "end")
        self.output.insert("end", text)
        self.output.configure(state="disabled")

    def refresh(self):
        try:
            p = subprocess.run([COMMAND, "status"], capture_output=True, text=True, timeout=15)
            self.show("Estado del equipo", (p.stdout or "") + (p.stderr or ""))
        except Exception as exc:
            self.show("No se pudo consultar el estado", str(exc))

    def action(self, command):
        argv = ["pkexec", COMMAND] + command.split()
        self.status.configure(text="Aplicando configuración…")
        def worker():
            try:
                p = subprocess.run(argv, capture_output=True, text=True, timeout=900)
                result = (p.stdout or "") + (p.stderr or "")
                title = "Operación terminada" if p.returncode == 0 else "Operación con código " + str(p.returncode)
                if not result:
                    result = "Operación terminada."
            except Exception as exc:
                result, title = str(exc), "Error"
            self.root.after(0, lambda: self.show(title, result))
            self.root.after(1000, self.refresh)
        threading.Thread(target=worker, daemon=True).start()

def main():
    root = tk.Tk()
    ControlApp(root)
    root.mainloop()

if __name__ == "__main__":
    main()
