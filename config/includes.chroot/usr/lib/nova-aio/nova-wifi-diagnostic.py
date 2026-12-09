#!/usr/bin/env python3
"""NOVA offline Wi-Fi diagnostic GUI for Live sessions."""
import datetime
import pathlib
import shutil
import subprocess
import threading
import tkinter as tk
from tkinter import filedialog, messagebox, ttk

TARGET_PCI = "14c3:7902"
FIRMWARE_FILES = (
    "WIFI_MT7902_patch_mcu_1_1_hdr.bin",
    "WIFI_RAM_CODE_MT7902_1.bin",
)

def run_cmd(args, timeout=18):
    if not shutil.which(args[0]):
        return "[No instalado: {}]".format(args[0])
    try:
        result = subprocess.run(
            args, capture_output=True, text=True, errors="replace",
            timeout=timeout, check=False
        )
        output = (result.stdout or "").strip()
        error = (result.stderr or "").strip()
        if output and error:
            return output + "\n[stderr]\n" + error
        return output or error or "(sin salida)"
    except subprocess.TimeoutExpired:
        return "[Tiempo agotado tras {} segundos]".format(timeout)
    except Exception as exc:
        return "[Error ejecutando {}: {}]".format(args[0], exc)

def firmware_status():
    base_dirs = (pathlib.Path("/lib/firmware/mediatek"),
                 pathlib.Path("/usr/lib/firmware/mediatek"))
    lines = []
    for filename in FIRMWARE_FILES:
        candidates = [filename, filename + ".zst", filename + ".xz",
                      filename + ".gz"]
        found = None
        for directory in base_dirs:
            for candidate in candidates:
                path = directory / candidate
                if path.exists():
                    found = str(path)
                    break
            if found:
                break
        lines.append("{}: {}".format(filename, found or "NO ENCONTRADO"))
    return "\n".join(lines)

def relevant_kernel_log():
    raw = run_cmd(["journalctl", "-b", "-k", "--no-pager", "-o", "cat"], 12)
    if raw.startswith("[No instalado") or raw.startswith("[Error"):
        raw = run_cmd(["dmesg"], 8)
    terms = ("mt79", "7902", "14c3", "firmware", "wlan", "wifi",
             "80211", "failed", "error", "timeout")
    lines = [line for line in raw.splitlines()
             if any(term in line.lower() for term in terms)]
    return "\n".join(lines[-55:]) if lines else "(No se encontraron mensajes relevantes.)"

def collect_report():
    pci = run_cmd(["lspci", "-nnk", "-d", TARGET_PCI])
    nm_devices = run_cmd(["nmcli", "-f", "DEVICE,TYPE,STATE,CONNECTION",
                          "device", "status"])
    nm_radio = run_cmd(["nmcli", "radio", "wifi"])
    networks = run_cmd(["nmcli", "-f", "IN-USE,SSID,SIGNAL,SECURITY",
                        "device", "wifi", "list", "--rescan", "yes"], 25)
    rfkill = run_cmd(["rfkill", "list", "all"])
    links = run_cmd(["ip", "-brief", "link"])
    modules = run_cmd(["lsmod"])
    modinfo = run_cmd(["modinfo", "mt7921e"])
    kernel = run_cmd(["uname", "-r"])
    firmware = firmware_status()
    logs = relevant_kernel_log()

    pci_found = TARGET_PCI in pci.lower()
    driver_bound = "kernel driver in use: mt7921e" in pci.lower()
    module_loaded = any(line.split() and line.split()[0] == "mt7921e"
                        for line in modules.splitlines())
    nm_wifi = any("wifi" in line.lower() or "wireless" in line.lower()
                  or "802-11" in line.lower()
                  for line in nm_devices.splitlines())

    if pci_found and driver_bound and nm_wifi:
        summary = "TARJETA MT7902 Y CONTROLADOR DETECTADOS"
        detail = ("La MT7902 aparece en PCI, usa mt7921e y NetworkManager "
                  "presenta una interfaz Wi-Fi.")
    elif pci_found and (module_loaded or "mt7921e" in modinfo.lower()):
        summary = "TARJETA DETECTADA; FALTA COMPLETAR EL CONTROLADOR"
        detail = ("El hardware aparece, pero no consta que el controlador "
                  "esté enlazado correctamente a la tarjeta.")
    elif pci_found:
        summary = "TARJETA DETECTADA; CONTROLADOR NO CONFIRMADO"
        detail = ("El sistema ve la MT7902, pero no confirma que mt7921e "
                  "esté funcionando.")
    else:
        summary = "NO SE PUDO CONFIRMAR LA MT7902"
        detail = ("La tarjeta no aparece en la consulta PCI. Puede faltar "
                  "detección del bus o estar deshabilitada por firmware.")

    now = datetime.datetime.now().astimezone().isoformat(timespec="seconds")
    sections = [
        "NOVAOS - INFORME DE DIAGNOSTICO WIFI (SIN INTERNET)",
        "Fecha: " + now,
        "Kernel: " + kernel,
        "",
        "RESULTADO: " + summary,
        detail,
        "",
        "1. TARJETA PCI MEDIA TEK MT7902",
        pci,
        "",
        "2. DISPOSITIVOS Y ESTADO DE NETWORKMANAGER",
        nm_devices,
        "",
        "3. RADIO WIFI (enabled/disabled)",
        nm_radio,
        "",
        "4. REDES WIFI CERCANAS (el escaneo no requiere Internet)",
        networks,
        "",
        "5. BLOQUEO DE RADIO (rfkill)",
        rfkill,
        "",
        "6. ENLACES DE RED",
        links,
        "",
        "7. MODULO mt7921e",
        "Modulo cargado: " + ("SI" if module_loaded else "NO CONFIRMADO"),
        modinfo[:5000],
        "",
        "8. FIRMWARE MT7902",
        firmware,
        "",
        "9. MENSAJES DEL KERNEL RELACIONADOS CON WIFI/FIRMWARE",
        logs,
        "",
        "Nota: detectar redes Wi-Fi no equivale a probar acceso a Internet. "
        "La prueba verifica hardware, controlador, firmware, radio y escaneo."
    ]
    return summary, detail, "\n".join(sections)

class WifiDiagnosticApp:
    def __init__(self, root):
        self.root = root
        self.root.title("NOVA - Diagnóstico Wi-Fi sin Internet")
        self.root.geometry("920x720")
        self.root.minsize(720, 560)
        self.report = ""
        self.running = False

        style = ttk.Style()
        try:
            style.theme_use("clam")
        except tk.TclError:
            pass
        style.configure("Title.TLabel", font=("Inter", 19, "bold"))
        style.configure("Info.TLabel", font=("Inter", 10))
        style.configure("Action.TButton", font=("Inter", 11, "bold"), padding=9)

        outer = ttk.Frame(root, padding=18)
        outer.pack(fill="both", expand=True)

        ttk.Label(outer, text="Diagnóstico de Wi-Fi", style="Title.TLabel").pack(anchor="w")
        ttk.Label(
            outer,
            text=("Prueba local para NOVAOS Live. No necesita conexión a Internet "
                  "ni escribir comandos."),
            style="Info.TLabel", wraplength=850
        ).pack(anchor="w", pady=(5, 14))

        self.status = tk.StringVar(
            value="Listo para comprobar la MediaTek Wi-Fi 6E MT7902."
        )
        self.status_label = ttk.Label(
            outer, textvariable=self.status, font=("Inter", 12, "bold"),
            wraplength=850
        )
        self.status_label.pack(anchor="w", pady=(0, 10))

        buttons = ttk.Frame(outer)
        buttons.pack(fill="x", pady=(0, 12))
        self.run_button = ttk.Button(
            buttons, text="Ejecutar diagnóstico", style="Action.TButton",
            command=self.start_test
        )
        self.run_button.pack(side="left")
        self.save_button = ttk.Button(
            buttons, text="Guardar informe…", command=self.save_report,
            state="disabled"
        )
        self.save_button.pack(side="left", padx=8)

        self.output = tk.Text(
            outer, wrap="word", font=("DejaVu Sans Mono", 9),
            padx=12, pady=12, height=28, state="disabled"
        )
        scrollbar = ttk.Scrollbar(outer, orient="vertical",
                                  command=self.output.yview)
        self.output.configure(yscrollcommand=scrollbar.set)
        self.output.pack(side="left", fill="both", expand=True)
        scrollbar.pack(side="right", fill="y")

        self.set_output(
            "Pulsa «Ejecutar diagnóstico».\n\n"
            "La prueba se ejecuta dentro del USB Live, aunque no haya Wi-Fi "
            "ni Internet. Detecta la tarjeta, el controlador mt7921e, el "
            "firmware y las redes cercanas.\n\n"
            "Al terminar podrás guardar el informe en otro pendrive o tomar "
            "una foto del resultado."
        )

    def set_output(self, text):
        self.output.configure(state="normal")
        self.output.delete("1.0", "end")
        self.output.insert("1.0", text)
        self.output.configure(state="disabled")

    def start_test(self):
        if self.running:
            return
        self.running = True
        self.run_button.configure(state="disabled")
        self.save_button.configure(state="disabled")
        self.status.set("Comprobando tarjeta, controlador, firmware y redes…")
        self.set_output(
            "La prueba está ejecutándose localmente.\n"
            "No apagues el equipo durante el escaneo de redes."
        )
        threading.Thread(target=self.worker, daemon=True).start()

    def worker(self):
        summary, detail, report = collect_report()
        self.root.after(0, self.finish_test, summary, detail, report)

    def finish_test(self, summary, detail, report):
        self.running = False
        self.run_button.configure(state="normal")
        self.save_button.configure(state="normal")
        self.status.set(summary + " — " + detail)
        self.report = report
        self.set_output(report)
        try:
            desktop = pathlib.Path.home() / "Desktop"
            if desktop.is_dir():
                stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
                destination = desktop / ("NOVA-WiFi-" + stamp + ".txt")
                destination.write_text(report, encoding="utf-8")
                self.status.set(self.status.get() +
                                "\nInforme guardado en el Escritorio.")
        except Exception:
            pass

    def save_report(self):
        if not self.report:
            return
        filename = "NOVA-WiFi-diagnostico.txt"
        target = filedialog.asksaveasfilename(
            parent=self.root, title="Guardar informe de NOVA",
            initialfile=filename,
            defaultextension=".txt",
            filetypes=[("Informe de texto", "*.txt"), ("Todos los archivos", "*.*")]
        )
        if not target:
            return
        try:
            pathlib.Path(target).write_text(self.report, encoding="utf-8")
            messagebox.showinfo("NOVA", "Informe guardado correctamente.")
        except Exception as exc:
            messagebox.showerror("NOVA", "No se pudo guardar el informe:\n{}".format(exc))

def main():
    root = tk.Tk()
    WifiDiagnosticApp(root)
    root.mainloop()

if __name__ == "__main__":
    main()
