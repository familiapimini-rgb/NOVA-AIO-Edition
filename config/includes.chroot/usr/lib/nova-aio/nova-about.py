#!/usr/bin/env python3
import os
import re
import socket
import subprocess
import tkinter as tk
from tkinter import ttk, messagebox

BG = "#0b1224"
PANEL = "#121d34"
CARD = "#182744"
TEXT = "#eef4ff"
MUTED = "#a9b8d1"
ACCENT = "#75baff"
GREEN = "#86e3c2"

def read(path, fallback="No disponible"):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            return f.read().strip()
    except Exception:
        return fallback

def command(*args):
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=4)
        return p.stdout.strip() if p.returncode == 0 else ""
    except Exception:
        return ""

def os_info():
    data = {}
    for line in read("/etc/os-release", "").splitlines():
        if "=" in line:
            k, v = line.split("=", 1)
            data[k] = v.strip('"')
    return data

def cpu_info():
    cpu = read("/proc/cpuinfo", "")
    model = next((x.split(":", 1)[1].strip() for x in cpu.splitlines() if x.lower().startswith("model name")), "CPU no identificada")
    count = command("getconf", "_NPROCESSORS_ONLN") or "?"
    return model, count

def memory_info():
    values = {}
    for line in read("/proc/meminfo", "").splitlines():
        m = re.match(r"(\w+):\s+(\d+)", line)
        if m:
            values[m.group(1)] = int(m.group(2)) * 1024
    total = values.get("MemTotal", 0)
    avail = values.get("MemAvailable", 0)
    return total, avail

def size(n):
    if n <= 0:
        return "No detectado"
    units = ["B", "KB", "MB", "GB", "TB"]
    value = float(n)
    idx = 0
    while value >= 1024 and idx < len(units)-1:
        value /= 1024
        idx += 1
    return f"{value:.1f} {units[idx]}"

def gpu_info():
    out = command("lspci", "-nn")
    matches = [line.split(": ", 1)[-1] for line in out.splitlines() if re.search(r"VGA compatible controller|3D controller|Display controller", line, re.I)]
    return " · ".join(matches) if matches else "No identificada (consulta lspci)"

def disk_info():
    out = command("lsblk", "-dn", "-o", "MODEL,SIZE,TYPE")
    rows = [x.strip() for x in out.splitlines() if x.strip() and x.strip().endswith("disk")]
    return " · ".join(rows) if rows else "Consulta lsblk"

def battery_info():
    found = []
    root = "/sys/class/power_supply"
    try:
        for name in os.listdir(root):
            d = os.path.join(root, name)
            if read(os.path.join(d, "type"), "") == "Battery":
                cap = read(os.path.join(d, "capacity"), "?")
                status = read(os.path.join(d, "status"), "Estado desconocido")
                found.append(f"{cap}% ({status})")
    except Exception:
        pass
    return " · ".join(found) if found else "No hay batería detectada (equipo de escritorio)"

def network_info():
    out = command("nmcli", "-t", "-f", "DEVICE,TYPE,STATE", "device")
    return " · ".join(line.replace(":", " · ") for line in out.splitlines() if line) or "Estado no disponible"

def machine_model():
    return read("/sys/class/dmi/id/product_name", socket.gethostname())

def board_info():
    vendor = read("/sys/class/dmi/id/board_vendor", "")
    name = read("/sys/class/dmi/id/board_name", "")
    value = " · ".join(x for x in (vendor, name) if x and x != "No disponible")
    return value or "No identificada"

def firmware_info():
    vendor = read("/sys/class/dmi/id/bios_vendor", "")
    version = read("/sys/class/dmi/id/bios_version", "")
    date = read("/sys/class/dmi/id/bios_date", "")
    value = " · ".join(x for x in (vendor, version, date) if x and x != "No disponible")
    return value or "No identificado"

def form_factor():
    model = machine_model().lower()
    chassis = read("/sys/class/dmi/id/chassis_type", "")
    if "all-in-one" in model or "aio" in model or "all in one" in model:
        return "Todo en uno · familia de formato iMac"
    if chassis == "10" or any(x in model for x in ("laptop", "notebook", "book")):
        return "Portátil · familia de formato MacBook"
    if any(x in model for x in ("mini", "tiny", "micro", "sff")):
        return "Compacto · familia de formato Mac mini"
    if any(x in model for x in ("workstation", "tower", "studio")):
        return "Estación de trabajo · familia de formato Mac Studio"
    return "PC de escritorio · formato Mac de escritorio como referencia"

def report():
    info = os_info()
    cpu, cores = cpu_info()
    total, avail = memory_info()
    return [
        ("Sistema operativo", info.get("PRETTY_NAME", "NOVAOS basado en Debian")),
        ("Versión NOVAOS", read("/etc/novaos-release", "NOVAOS versión no registrada")),
        ("Kernel", command("uname", "-r")),
        ("Equipo", machine_model()),
        ("Placa base", board_info()),
        ("Firmware BIOS/UEFI", firmware_info()),
        ("Arquitectura", command("uname", "-m") or "No disponible"),
        ("Formato físico", form_factor()),
        ("Procesador", cpu),
        ("Núcleos/hilos visibles", cores),
        ("Memoria RAM", f"{size(total)} total · {size(avail)} disponibles"),
        ("Gráficos", gpu_info()),
        ("Almacenamiento", disk_info()),
        ("Red", network_info()),
        ("Batería", battery_info()),
        ("Hostname", socket.gethostname()),
    ]

class NovaAbout:
    def __init__(self, root):
        self.root = root
        root.title("Acerca de este equipo · NOVAOS")
        root.geometry("860x620")
        root.minsize(720, 520)
        root.configure(bg=BG)
        style = ttk.Style()
        style.theme_use("clam")
        style.configure("TFrame", background=BG)
        style.configure("Card.TFrame", background=CARD)
        style.configure("TLabel", background=BG, foreground=TEXT, font=("Inter", 10))
        style.configure("Muted.TLabel", background=BG, foreground=MUTED, font=("Inter", 9))
        style.configure("Title.TLabel", background=BG, foreground=TEXT, font=("Inter", 21, "bold"))
        style.configure("Section.TLabel", background=CARD, foreground=TEXT, font=("Inter", 12, "bold"))
        style.configure("TNotebook", background=BG, borderwidth=0)
        style.configure("TNotebook.Tab", background=PANEL, foreground=MUTED, padding=(16, 9))
        style.map("TNotebook.Tab", background=[("selected", CARD)], foreground=[("selected", TEXT)])
        style.configure("TButton", background="#243b60", foreground=TEXT, borderwidth=0, padding=(12, 8))
        style.map("TButton", background=[("active", "#31527e")])

        header = tk.Frame(root, bg=PANEL, height=76)
        header.pack(fill="x")
        header.pack_propagate(False)
        logo = tk.Label(header, text="N", font=("Inter", 23, "bold"), fg="#07152f", bg=ACCENT, width=2, height=1)
        logo.pack(side="left", padx=(20, 12), pady=15)
        tk.Label(header, text="NOVAOS", font=("Inter", 17, "bold"), fg=TEXT, bg=PANEL).pack(side="left", pady=19)
        self.version = read("/etc/novaos-release", "NOVAOS 1.0")
        tk.Label(header, text=self.version, font=("Inter", 9), fg=MUTED, bg=PANEL).pack(side="right", padx=22)

        self.tabs = ttk.Notebook(root)
        self.tabs.pack(fill="both", expand=True, padx=18, pady=18)
        self.overview = ttk.Frame(self.tabs)
        self.hardware = ttk.Frame(self.tabs)
        self.compare = ttk.Frame(self.tabs)
        self.tabs.add(self.overview, text="General")
        self.tabs.add(self.hardware, text="Componentes")
        self.tabs.add(self.compare, text="Comparación Mac")
        self.populate()

        footer = tk.Frame(root, bg=BG)
        footer.pack(fill="x", padx=20, pady=(0, 14))
        tk.Label(footer, text="Inspirado en macOS 27 Golden Gate · NOVAOS sigue siendo Debian/Linux.", bg=BG, fg=MUTED, font=("Inter", 8)).pack(side="left")
        ttk.Button(footer, text="Actualizar datos", command=self.refresh).pack(side="right")
        ttk.Button(footer, text="Copiar informe", command=self.copy_report).pack(side="right", padx=8)

    def tile(self, parent, title, value, col, row):
        frame = tk.Frame(parent, bg=CARD, padx=16, pady=13)
        frame.grid(row=row, column=col, sticky="nsew", padx=7, pady=7)
        tk.Label(frame, text=title.upper(), fg=MUTED, bg=CARD, font=("Inter", 8, "bold")).pack(anchor="w")
        tk.Label(frame, text=value, fg=TEXT, bg=CARD, font=("Inter", 11, "bold"), wraplength=300, justify="left").pack(anchor="w", pady=(7, 0))

    def populate(self):
        for tab in (self.overview, self.hardware, self.compare):
            for w in tab.winfo_children():
                w.destroy()
        rows = report()
        d = dict(rows)
        cpu, cores = cpu_info()
        total, avail = memory_info()
        self.overview.columnconfigure(0, weight=1)
        self.overview.columnconfigure(1, weight=1)
        title = ttk.Label(self.overview, text="Este equipo", style="Title.TLabel")
        title.grid(row=0, column=0, columnspan=2, sticky="w", padx=12, pady=(14, 2))
        ttk.Label(self.overview, text=d["Formato físico"], style="Muted.TLabel").grid(row=1, column=0, columnspan=2, sticky="w", padx=12, pady=(0, 12))
        self.tile(self.overview, "Procesador", cpu, 0, 2)
        self.tile(self.overview, "Memoria libre", f"{size(avail)} de {size(total)}", 1, 2)
        self.tile(self.overview, "Gráficos", d["Gráficos"], 0, 3)
        self.tile(self.overview, "Sistema", d["Sistema operativo"], 1, 3)
        self.tile(self.overview, "Almacenamiento", d["Almacenamiento"], 0, 4)
        self.tile(self.overview, "Red", d["Red"], 1, 4)

        self.hardware.columnconfigure(0, weight=1)
        tk.Label(self.hardware, text="Componentes detectados", font=("Inter", 18, "bold"), bg=BG, fg=TEXT).pack(anchor="w", padx=12, pady=(14, 10))
        for key, value in rows:
            row = tk.Frame(self.hardware, bg=CARD, padx=12, pady=8)
            row.pack(fill="x", padx=10, pady=3)
            tk.Label(row, text=key, width=25, anchor="w", bg=CARD, fg=MUTED, font=("Inter", 9, "bold")).pack(side="left")
            tk.Label(row, text=value, anchor="w", justify="left", wraplength=530, bg=CARD, fg=TEXT, font=("Inter", 9)).pack(side="left", fill="x", expand=True)

        self.compare.columnconfigure(0, weight=1)
        tk.Label(self.compare, text="Referencia de formato Mac", font=("Inter", 18, "bold"), bg=BG, fg=TEXT).pack(anchor="w", padx=12, pady=(14, 8))
        tk.Label(self.compare, text=d["Formato físico"], font=("Inter", 12, "bold"), bg=CARD, fg=ACCENT, padx=14, pady=12).pack(fill="x", padx=10, pady=4)
        entries = [
            ("Formato", d["Equipo"], f"Familia Mac de referencia: {d['Formato físico']}. Se compara el formato físico, no la potencia."),
            ("Procesador", d["Procesador"], "Apple Silicon de la familia M como referencia arquitectónica. No existe equivalencia 1:1 entre x86-64 y ARM64; comparar benchmarks."),
            ("Gráficos", d["Gráficos"], "GPU integrada de Apple Silicon o GPU dedicada de un Mac, según la clase detectada. No implica el mismo rendimiento ni controladores."),
            ("Memoria", d["Memoria RAM"], "Memoria unificada de Apple Silicon como referencia de diseño; la RAM del PC no es idéntica."),
            ("Almacenamiento", d["Almacenamiento"], "SSD interno de Mac como referencia de tipo de unidad; la interfaz y velocidad dependen del disco real."),
            ("Placa base", d["Placa base"], "Placa lógica Apple con SoC integrado; no es una equivalencia eléctrica ni de reemplazo."),
            ("Firmware", d["Firmware BIOS/UEFI"], "Firmware EFI de Apple como referencia funcional; NOVA informa el BIOS/UEFI real del PC."),
            ("Red", d["Red"], "Wi-Fi/Bluetooth integrado en la plataforma Mac como referencia; se muestran los dispositivos Linux detectados."),
            ("Sistema", d["Sistema operativo"], "macOS es la referencia visual; NOVAOS sigue siendo Debian GNU/Linux y no ejecuta servicios propietarios de Apple."),
        ]
        for label, ours, note in entries:
            card = tk.Frame(self.compare, bg=CARD, padx=13, pady=10)
            card.pack(fill="x", padx=10, pady=4)
            tk.Label(card, text=label, bg=CARD, fg=ACCENT, font=("Inter", 9, "bold")).pack(anchor="w")
            tk.Label(card, text=ours, bg=CARD, fg=TEXT, font=("Inter", 10, "bold"), wraplength=700, justify="left").pack(anchor="w", pady=(4, 2))
            tk.Label(card, text=f"Referencia Mac: {note}", bg=CARD, fg=MUTED, font=("Inter", 8), wraplength=700, justify="left").pack(anchor="w")

    def refresh(self):
        self.populate()

    def copy_report(self):
        text = "\n".join(f"{k}: {v}" for k, v in report())
        self.root.clipboard_clear()
        self.root.clipboard_append(text)
        self.root.update()
        messagebox.showinfo("NOVAOS", "Informe copiado al portapapeles.")

if __name__ == "__main__":
    root = tk.Tk()
    NovaAbout(root)
    root.mainloop()
