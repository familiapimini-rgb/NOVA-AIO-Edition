#!/usr/bin/env python3
"""NOVA offline MT7902 Wi-Fi diagnostic and repair GUI."""
import datetime
import pathlib
import re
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
REPAIR_HELPER = "/usr/lib/nova-aio/nova-wifi-prepare"

def run_cmd(args, timeout=20):
    if not shutil.which(args[0]):
        return "[No instalado: {}]".format(args[0])
    try:
        result = subprocess.run(
            args, capture_output=True, text=True, errors="replace",
            timeout=timeout, check=False
        )
        output = (result.stdout or "").strip()
        error = (result.stderr or "").strip()
        text = output
        if error:
            text = (text + "\n" if text else "") + "[stderr]\n" + error
        if result.returncode:
            text += ("\n" if text else "") + "[código de salida {}]".format(result.returncode)
        return text or "(sin salida)"
    except subprocess.TimeoutExpired:
        return "[Tiempo agotado tras {} segundos]".format(timeout)
    except Exception as exc:
        return "[Error ejecutando {}: {}]".format(args[0], exc)

def firmware_status():
    # SHA-256 from the official linux-firmware blobs pinned by KingAkeem/mt7902.
    expected = {
        "WIFI_RAM_CODE_MT7902_1.bin":
            ("b5958ac72c71fb8405e080f52d378d02b484812b9f1010c8843727056bbfc998", 716944),
        "WIFI_MT7902_patch_mcu_1_1_hdr.bin":
            ("d73ba9e982f781221a2b9f10c42031f20a9dce046929fc0d55c791a417efe30a", 119328),
    }
    base_dirs = (
        pathlib.Path("/lib/firmware/mediatek"),
        pathlib.Path("/usr/lib/firmware/mediatek"),
    )
    lines = []
    has_symlink = False
    bad_firmware = False
    for filename in FIRMWARE_FILES:
        found = None
        for directory in base_dirs:
            for suffix in ("", ".zst", ".xz", ".gz"):
                candidate = directory / (filename + suffix)
                if candidate.is_file():
                    found = candidate
                    break
            if found:
                break
        if found is None:
            lines.append("{}: NO ENCONTRADO".format(filename))
            bad_firmware = True
            continue
        if found.is_symlink():
            has_symlink = True
            bad_firmware = True
            try:
                target = str(found.resolve(strict=True))
            except OSError:
                target = "(destino roto)"
            lines.append("{}: ENLACE SIMBÓLICO -> {} [RECHAZADO]".format(filename, target))
            continue
        if found.suffix in (".zst", ".xz", ".gz"):
            lines.append("{}: comprimido; presente, hash sin verificar".format(filename))
            continue
        digest = run_cmd(["sha256sum", str(found)], 8).split()
        actual_hash = digest[0] if digest else ""
        expected_hash, expected_size = expected[filename]
        actual_size = found.stat().st_size
        if actual_hash != expected_hash or actual_size != expected_size:
            bad_firmware = True
            lines.append("{}: HASH/TAMAÑO INCORRECTO ({} bytes, SHA256 {})".format(
                filename, actual_size, actual_hash or "no disponible"
            ))
        else:
            lines.append("{}: OFICIAL VERIFICADO ({} bytes, SHA256 OK)".format(
                filename, actual_size
            ))
    package = run_cmd(["dpkg-query", "-W", "firmware-mediatek"], 8)
    lines.append("Paquete firmware-mediatek: " + package)
    if has_symlink:
        lines.append("ALERTA: firmware enlazado; se rechaza.")
    if bad_firmware:
        lines.append("ALERTA: firmware ausente, modificado o sin verificación.")
    return "\n".join(lines), bad_firmware

def relevant_logs():
    terms = (
        "mt79", "mt792", "7902", "14c3", "firmware", "wlan", "wifi",
        "80211", "cfg80211", "rfkill", "country", "regulatory",
        "auth", "association", "associat", "handshake", "wpa",
        "disconnect", "deauth", "dhcp", "failed", "error", "timeout",
    )
    sections = []
    for label, command in (
        ("KERNEL", ["journalctl", "-b", "-k", "--no-pager", "-o", "short-monotonic"]),
        ("NETWORKMANAGER", ["journalctl", "-b", "-u", "NetworkManager", "--no-pager", "-o", "short-monotonic"]),
    ):
        raw = run_cmd(command, 15)
        matches = [line for line in raw.splitlines()
                   if any(term in line.lower() for term in terms)]
        sections.append("[" + label + "]\n" +
                        ("\n".join(matches[-90:]) if matches else "(sin mensajes coincidentes)"))
    return "\n\n".join(sections)

def pci_runtime_status():
    root = pathlib.Path("/sys/bus/pci/devices")
    lines = []
    try:
        devices = sorted(root.glob("*"))
    except OSError:
        return "(no se pudo leer sysfs PCI)"
    for device in devices:
        try:
            vendor = (device / "vendor").read_text().strip().lower()
            product = (device / "device").read_text().strip().lower()
        except OSError:
            continue
        if vendor != "0x14c3" or product != "0x7902":
            continue
        driver_link = device / "driver"
        driver = driver_link.resolve().name if driver_link.exists() else "none"
        net_dir = device / "net"
        interfaces = ", ".join(p.name for p in net_dir.glob("*")) if net_dir.exists() else "(ninguna)"
        power = []
        for name in ("control", "runtime_status", "runtime_suspended_time"):
            try:
                power.append(name + "=" + (device / "power" / name).read_text().strip())
            except OSError:
                pass
        lines.append("{} driver={} interfaces={} {}".format(
            device.name, driver, interfaces, " ".join(power)
        ))
    return "\\n".join(lines) if lines else "(no aparece 14c3:7902 en sysfs)"

def collect_report():
    pci = run_cmd(["lspci", "-nnk", "-d", TARGET_PCI])
    pci_sysfs = pci_runtime_status()
    prepare_log_path = pathlib.Path("/var/log/nova-wifi-prepare.log")
    try:
        prepare_log = prepare_log_path.read_text(encoding="utf-8", errors="replace")[-14000:]
    except OSError:
        prepare_log = "(no existe todavía el registro del servicio de recuperación)")
    nm_devices = run_cmd(["nmcli", "-f", "DEVICE,TYPE,STATE,CONNECTION", "device", "status"])
    nm_radio = run_cmd(["nmcli", "radio", "all"])
    nm_general = run_cmd(["nmcli", "general", "status"])
    networks = run_cmd([
        "nmcli", "--colors", "no", "-f",
        "IN-USE,SSID,BSSID,CHAN,FREQ,RATE,SIGNAL,SECURITY",
        "device", "wifi", "list", "--rescan", "yes"
    ], 35)
    rfkill = run_cmd(["rfkill", "list", "all"])
    iw_links = run_cmd(["iw", "dev"])
    regdom = run_cmd(["iw", "reg", "get"])
    links = run_cmd(["ip", "-brief", "link"])
    modules = run_cmd(["lsmod"])
    modinfo = run_cmd(["modinfo", "mt7921e"])
    modparams = run_cmd(["modinfo", "-p", "mt7921e"])
    kernel = run_cmd(["uname", "-r"])
    firmware, firmware_invalid = firmware_status()
    logs = relevant_logs()

    interface = None
    for line in iw_links.splitlines():
        match = re.match(r"\s*Interface\s+(\S+)", line)
        if match:
            interface = match.group(1)
            break
    link_state = run_cmd(["iw", "dev", interface, "link"]) if interface else "(no existe interfaz inalámbrica)"
    device_detail = run_cmd(["nmcli", "device", "show", interface]) if interface else "(sin interfaz)"
    pci_found = TARGET_PCI in pci.lower()
    driver_bound = "kernel driver in use: mt7921e" in pci.lower()
    module_loaded = any(line.split() and line.split()[0] == "mt7921e"
                        for line in modules.splitlines())
    soft_blocked = bool(re.search(r"Soft blocked:\s+yes", rfkill, re.I))
    hard_blocked = bool(re.search(r"Hard blocked:\s+yes", rfkill, re.I))
    wifi_disabled = bool(re.search(r"WIFI:\s+disabled", nm_radio, re.I))
    scan_lines = [
        line for line in networks.splitlines()
        if line.strip()
        and "SSID" not in line
        and not line.lower().startswith(("error:", "[stderr]", "device "))
        and not set(line.strip()) <= set("-")
    ]
    scan_empty = len(scan_lines) == 0
    network_seen = "nisa 5g" in networks.lower()
    connected = "connected to " in link_state.lower() or bool(
        re.search(r"\bwifi\s+connected\b", nm_devices, re.I)
    )
    active_ip = bool(re.search(r"IP4.ADDRESS\[\d+\]:\s+\d", device_detail))

    if hard_blocked:
        summary = "RADIO BLOQUEADA POR HARDWARE"
        detail = "El sistema informa un bloqueo físico/firmware. Ningún driver genérico puede saltarse ese bloqueo."
    elif soft_blocked or wifi_disabled:
        summary = "RADIO WI-FI APAGADA O BLOQUEADA"
        detail = "La tarjeta puede estar reconocida, pero rfkill o NetworkManager impide escanear. Usa «Reparar Wi-Fi ahora»."
    elif not pci_found:
        summary = "NO SE DETECTA LA MT7902"
        detail = "La tarjeta PCI 14c3:7902 no aparece en el bus."
    elif firmware_invalid:
        summary = "FIRMWARE MT7902 AUSENTE O ALTERADO"
        detail = ("Uno o más blobs no coinciden con los binarios oficiales (SHA-256/tamaño), "
                  "faltan o son enlaces simbólicos. El informe identifica cada archivo; "
                  "reinstala firmware-mediatek de trixie-backports.")
    elif not driver_bound:
        summary = "TARJETA DETECTADA; DRIVER NO ENLAZADO"
        detail = "El kernel ve el hardware, pero mt7921e no aparece como driver activo."
    elif not interface:
        summary = "DRIVER ENLAZADO; NO SE CREÓ INTERFAZ"
        detail = "El driver está asociado al PCI, pero iw no encuentra una interfaz inalámbrica."
    elif scan_empty:
        summary = "INTERFAZ PRESENTE; ESCANEO SIN REDES"
        detail = "Revisar firmware, país/regulación, logs del kernel y radio. El informe incluye esas causas."
    elif connected and active_ip:
        summary = "WI-FI CONECTADO Y CON DIRECCIÓN IP"
        detail = "La interfaz está asociada y recibió dirección IPv4."
    elif connected:
        summary = "ASOCIADO AL ROUTER; REVISAR DHCP"
        detail = "La radio está enlazada, pero no se ve una dirección IPv4 en NetworkManager."
    elif network_seen:
        summary = "SE VE NISA 5G; FALTA ASOCIACIÓN"
        detail = "El escaneo funciona. Revisar contraseña/seguridad WPA, asociación y handshake en los logs."
    else:
        summary = "ESCANEO WI-FI FUNCIONA"
        detail = "Se encontraron redes. Si no conecta, revisar autenticación, WPA y DHCP en los logs."

    now = datetime.datetime.now().astimezone().isoformat(timespec="seconds")
    sections = [
        "NOVAOS - INFORME WIFI MT7902",
        "Fecha: " + now,
        "Kernel: " + kernel,
        "",
        "RESULTADO: " + summary,
        detail,
        "Interfaz inalámbrica: " + (interface or "NO ENCONTRADA"),
        "NISA 5G visible en escaneo: " + ("SI" if network_seen else "NO / NO CONFIRMADO"),
        "",
        "1. HARDWARE PCI MT7902",
        pci,
        "",
        "2. ESTADO PCI EN SYSFS (driver, interfaz y energía)",
        pci_sysfs,
        "",
        "3. INTERFACES Y ESTADO DE NETWORKMANAGER",
        nm_devices,
        "",
        "4. RADIO NETWORKMANAGER",
        nm_radio,
        "",
        "5. ESTADO GENERAL DE RED",
        nm_general,
        "",
        "6. REDES WI-FI CERCANAS",
        networks,
        "",
        "7. BLOQUEOS RFKILL",
        rfkill,
        "",
        "8. INTERFAZ WI-FI (iw dev)",
        iw_links,
        "",
        "9. ENLACE ACTUAL",
        link_state,
        "",
        "10. DETALLES NETWORKMANAGER",
        device_detail,
        "",
        "11. DOMINIO REGULATORIO",
        regdom,
        "",
        "12. MODULO MT7921E",
        "Modulo cargado: " + ("SI" if module_loaded else "NO CONFIRMADO"),
        "Driver enlazado: " + ("SI" if driver_bound else "NO"),
        modinfo[:5000],
        "",
        "Parametros del modulo:",
        modparams,
        "",
        "13. FIRMWARE MT7902",
        firmware,
        "",
        "14. LOGS DE KERNEL Y NETWORKMANAGER",
        logs,
        "",
        "15. REGISTRO DEL SERVICIO DE RECUPERACION MT7902",
        prepare_log,
        "",
        "Ajustes NOVA: región CO, radio desbloqueada, escaneo sin MAC aleatoria, "
        "ahorro Wi-Fi desactivado y ASPM desactivado para mt7921e.",
        "Este Live usa el controlador oficial mt7921e del kernel 7.3.4. "
        "Los parches MT7902 de MediaTek ya están integrados en esa rama; "
        "no se mezclan módulos PCIe alternativos que competirían por el mismo dispositivo."
    ]
    return summary, detail, "\n".join(sections)

class WifiDiagnosticApp:
    def __init__(self, root):
        self.root = root
        self.root.title("NOVA - Wi-Fi / MediaTek MT7902")
        self.root.geometry("980x760")
        self.root.minsize(760, 600)
        self.report = ""
        self.running = False

        style = ttk.Style()
        try:
            style.theme_use("clam")
        except tk.TclError:
            pass
        style.configure("Title.TLabel", font=("Inter", 19, "bold"))
        style.configure("Info.TLabel", font=("Inter", 10))
        style.configure("Action.TButton", font=("Inter", 10, "bold"), padding=8)

        outer = ttk.Frame(root, padding=16)
        outer.pack(fill="both", expand=True)
        ttk.Label(outer, text="Wi-Fi NOVA · MediaTek MT7902", style="Title.TLabel").pack(anchor="w")
        ttk.Label(
            outer,
            text=("Diagnóstico y reparación local. No necesita Internet ni escribir comandos. "
                  "Comprueba si el controlador realmente crea la interfaz y detecta redes; "
                  "la reparación reintenta el enlace PCI cuando la MT7902 queda bloqueada."),
            style="Info.TLabel", wraplength=900
        ).pack(anchor="w", pady=(5, 12))

        self.status = tk.StringVar(value="Listo para analizar la tarjeta y la conexión.")
        ttk.Label(outer, textvariable=self.status, font=("Inter", 11, "bold"),
                  wraplength=900).pack(anchor="w", pady=(0, 10))

        buttons = ttk.Frame(outer)
        buttons.pack(fill="x", pady=(0, 10))
        self.run_button = ttk.Button(
            buttons, text="Diagnosticar Wi-Fi", style="Action.TButton",
            command=self.start_test
        )
        self.run_button.pack(side="left")
        self.repair_button = ttk.Button(
            buttons, text="Reparar Wi-Fi ahora", style="Action.TButton",
            command=self.start_repair
        )
        self.repair_button.pack(side="left", padx=8)
        self.save_button = ttk.Button(
            buttons, text="Guardar informe…", command=self.save_report,
            state="disabled"
        )
        self.save_button.pack(side="left")

        frame = ttk.Frame(outer)
        frame.pack(fill="both", expand=True)
        self.output = tk.Text(
            frame, wrap="word", font=("DejaVu Sans Mono", 9),
            padx=12, pady=12, height=28, state="disabled"
        )
        scrollbar = ttk.Scrollbar(frame, orient="vertical", command=self.output.yview)
        self.output.configure(yscrollcommand=scrollbar.set)
        self.output.pack(side="left", fill="both", expand=True)
        scrollbar.pack(side="right", fill="y")
        self.set_output(
            "PRUEBA SIN INTERNET\n\n"
            "1. Pulsa «Diagnosticar Wi-Fi» para ver si la MT7902 está enlazada, "
            "si aparece la interfaz inalámbrica y si se detecta NISA 5G.\n\n"
            "2. Pulsa «Reparar Wi-Fi ahora» para desbloquear el radio, establecer Colombia "
            "y reinicializar la MT7902 si el controlador quedó enlazado pero no responde.\n\n"
            "3. Guarda el informe y compártelo desde Windows si la conexión sigue fallando."
        )

    def set_output(self, value):
        self.output.configure(state="normal")
        self.output.delete("1.0", "end")
        self.output.insert("1.0", value)
        self.output.configure(state="disabled")

    def set_busy(self, busy, message):
        self.running = busy
        state = "disabled" if busy else "normal"
        self.run_button.configure(state=state)
        self.repair_button.configure(state=state)
        self.status.set(message)

    def start_test(self):
        if self.running:
            return
        self.set_busy(True, "Analizando PCI, driver, radio, firmware y conexión…")
        self.save_button.configure(state="disabled")
        threading.Thread(target=self.worker_test, daemon=True).start()

    def worker_test(self):
        result = collect_report()
        self.root.after(0, self.finish_test, *result)

    def finish_test(self, summary, detail, report):
        self.report = report
        self.set_output(report)
        self.save_button.configure(state="normal")
        self.set_busy(False, summary + " — " + detail)
        self.save_to_desktop()

    def start_repair(self):
        if self.running:
            return
        if not shutil.which("pkexec"):
            messagebox.showerror("NOVA", "No está disponible pkexec/polkit para autorizar la reparación.")
            return
        self.set_busy(True, "Solicitando permisos para reparar la radio Wi-Fi…")
        self.set_output(
            "NOVA está solicitando permiso de administrador.\n"
            "Acepta el diálogo del sistema para desbloquear el radio y activar Wi-Fi."
        )
        threading.Thread(target=self.worker_repair, daemon=True).start()

    def worker_repair(self):
        try:
            result = subprocess.run(
                ["pkexec", REPAIR_HELPER, "--now"],
                capture_output=True, text=True, errors="replace", timeout=90, check=False
            )
            output = (result.stdout or "").strip()
            error = (result.stderr or "").strip()
            text = output
            if error:
                text += ("\n" if text else "") + error
            if result.returncode:
                text += ("\n" if text else "") + "La reparación terminó con código {}.".format(result.returncode)
            else:
                text += ("\n" if text else "") + "Ajustes aplicados. Se ejecutará un nuevo diagnóstico."
            self.root.after(0, self.finish_repair, result.returncode, text)
        except Exception as exc:
            self.root.after(0, self.finish_repair, 1, "No se pudo ejecutar la reparación: {}".format(exc))

    def finish_repair(self, returncode, output):
        self.set_output(output)
        if returncode:
            self.set_busy(False, "No se pudo aplicar completamente la reparación.")
            messagebox.showwarning("NOVA", "No se completó la reparación.\n" + output)
            return
        self.set_busy(False, "Ajustes aplicados. Volviendo a escanear…")
        self.start_test()

    def save_to_desktop(self):
        try:
            desktop = pathlib.Path.home() / "Desktop"
            if desktop.is_dir() and self.report:
                stamp = datetime.datetime.now().strftime("%Y%m%d-%H%M%S")
                path = desktop / ("NOVA-WiFi-" + stamp + ".txt")
                path.write_text(self.report, encoding="utf-8")
        except Exception:
            pass

    def save_report(self):
        if not self.report:
            return
        target = filedialog.asksaveasfilename(
            parent=self.root, title="Guardar informe de NOVA",
            initialfile="NOVA-WiFi-diagnostico.txt",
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
