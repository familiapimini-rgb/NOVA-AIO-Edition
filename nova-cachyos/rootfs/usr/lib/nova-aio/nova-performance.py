#!/usr/bin/env python3
"""NOVA performance helper for Intel CPU and integrated graphics."""
import os, pathlib, subprocess, threading, tkinter as tk
from tkinter import ttk, messagebox

PSTATE = pathlib.Path("/sys/devices/system/cpu/intel_pstate")
PROFILE = pathlib.Path("/sys/firmware/acpi/platform_profile")

def read(path):
    try:
        return pathlib.Path(path).read_text().strip()
    except OSError:
        return "unavailable"

def command(args):
    try:
        p = subprocess.run(args, capture_output=True, text=True, timeout=30, check=False)
        return p.returncode, (p.stdout or p.stderr).strip()
    except Exception as exc:
        return 1, str(exc)

def gpu_nodes():
    nodes = []
    for card in pathlib.Path("/sys/class/drm").glob("card[0-9]*"):
        vendor_path = card / "device" / "vendor"
        if not vendor_path.exists():
            continue
        try:
            vendor = vendor_path.read_text().strip()
        except OSError:
            continue
        if vendor != "0x8086":
            continue
        # i915 exposes these controls on /sys/class/drm/cardN itself on many kernels;
        # some kernel versions expose them below the PCI device. Probe both, never invent paths.
        for name in ("gt_min_freq_mhz", "gt_max_freq_mhz", "gt_RP0_freq_mhz", "gt_RP1_freq_mhz"):
            candidates = (card / name, card / "device" / name)
            path = next((candidate for candidate in candidates if candidate.exists()), None)
            if path is not None:
                nodes.append((name, path, read(path)))
    return nodes

def report():
    cpu = command(["sh", "-c", "awk -F': ' '/model name/ {print $2; exit}' /proc/cpuinfo"])[1]
    lines = [
        "NOVA Performance · Intel CPU + iGPU",
        "CPU: " + cpu,
        "CPU scaling driver: " + read("/sys/devices/system/cpu/cpu0/cpufreq/scaling_driver"),
        "CPU governor: " + read("/sys/devices/system/cpu/cpu0/cpufreq/scaling_governor"),
        "intel_pstate: " + read(PSTATE / "status"),
        "Turbo disable flag (0 means enabled): " + read(PSTATE / "no_turbo"),
        "Max CPU performance percentage: " + read(PSTATE / "max_perf_pct"),
        "ACPI platform profile: " + read(PROFILE),
        "ACPI choices: " + read("/sys/firmware/acpi/platform_profile_choices"),
        "power-profiles-daemon: " + command(["powerprofilesctl", "get"])[1],
        "",
        "Intel iGPU frequency controls:"
    ]
    nodes = gpu_nodes()
    if nodes:
        for name, path, value in nodes:
            lines.append("{}: {} MHz{}".format(name, value, " (writable)" if os.access(path, os.W_OK) else " (read-only)"))
    else:
        lines.append("No Intel GT frequency sysfs controls are exposed by this kernel/firmware.")
    lines.extend([
        "",
        "The performance action raises settings only to hardware/driver-published maximums.",
        "No voltage, arbitrary MSR, PROCHOT or thermal-limit writes are performed.",
        "A requested maximum is a permitted ceiling, not a guarantee of sustained frequency."
    ])
    return "\n".join(lines)

def apply_performance():
    if os.geteuid() != 0:
        raise SystemExit("Administrator permissions are required.")
    messages = []
    code, output = command(["powerprofilesctl", "set", "performance"])
    messages.append(output or ("power profile set" if code == 0 else "power profile unavailable"))
    choices = read("/sys/firmware/acpi/platform_profile_choices").split()
    if "performance" in choices and os.access(PROFILE, os.W_OK):
        try:
            PROFILE.write_text("performance\n")
            messages.append("ACPI platform profile set to performance.")
        except OSError as exc:
            messages.append("ACPI profile could not be changed: " + str(exc))
    no_turbo = PSTATE / "no_turbo"
    if no_turbo.exists() and os.access(no_turbo, os.W_OK):
        try:
            no_turbo.write_text("0\n")
            messages.append("Intel Turbo Boost enabled.")
        except OSError as exc:
            messages.append("Turbo Boost remains unchanged: " + str(exc))
    for name, path, value in gpu_nodes():
        if name == "gt_max_freq_mhz" and os.access(path, os.W_OK):
            rp0 = next((candidate for candidate in (path.parent / "gt_RP0_freq_mhz", path.parent.parent / "gt_RP0_freq_mhz", path.parent / "device" / "gt_RP0_freq_mhz") if candidate.exists()), None)
            try:
                if rp0 is None:\n                    raise FileNotFoundError("Driver did not publish gt_RP0_freq_mhz.")\n                maximum = int(rp0.read_text().strip())
                path.write_text(str(maximum) + "\n")
                messages.append("Intel iGPU maximum set to the driver-advertised GT RP0 of {} MHz.".format(maximum))
            except (OSError, ValueError) as exc:
                messages.append("Intel iGPU ceiling unchanged: " + str(exc))
    return "\n".join(messages) or "No extra performance controls are exposed by this firmware."

class App:
    def __init__(self, root):
        self.root = root
        root.title("NOVA Performance")
        root.geometry("780x580")
        root.minsize(640, 460)
        root.configure(bg="#0b1224")
        header = tk.Frame(root, bg="#14223c", height=76)
        header.pack(fill="x")
        header.pack_propagate(False)
        tk.Label(header, text="NOVA Performance", bg="#14223c", fg="#f4f8ff",
                 font=("Inter", 18, "bold")).pack(anchor="w", padx=18, pady=16)
        self.status = tk.Label(root, text="CPU + Intel iGPU · detected capabilities",
                               bg="#0b1224", fg="#8fd3ff", font=("Inter", 10, "bold"))
        self.status.pack(anchor="w", padx=18, pady=10)
        self.output = tk.Text(root, bg="#111d32", fg="#dce9fb", font=("DejaVu Sans Mono", 9),
                              relief="flat", wrap="word", padx=12, pady=10)
        self.output.pack(fill="both", expand=True, padx=16, pady=6)
        bar = ttk.Frame(root)
        bar.pack(fill="x", padx=16, pady=12)
        ttk.Button(bar, text="Refresh status", command=self.refresh).pack(side="left")
        ttk.Button(bar, text="Enable maximum performance", command=self.apply).pack(side="left", padx=8)
        self.refresh()

    def show(self, text, status):
        self.output.delete("1.0", "end")
        self.output.insert("1.0", text)
        self.status.configure(text=status)

    def refresh(self):
        self.show(report(), "Detected hardware and current policy")

    def apply(self):
        if not messagebox.askyesno("NOVA Performance",
            "Enable Turbo Boost if writable, select performance profile and raise the iGPU ceiling to GT RP0? PROCHOT and thermal protections remain enabled."):
            return
        self.status.configure(text="Requesting administrator approval…")
        def worker():
            p = subprocess.run(["pkexec", "/usr/bin/nova-performance", "apply"],
                               capture_output=True, text=True, check=False)
            output = (p.stdout or "") + (p.stderr or "")
            title = "Applied supported settings" if p.returncode == 0 else "Could not apply all settings"
            self.root.after(0, self.show, output or report(), title)
            self.root.after(1500, self.refresh)
        threading.Thread(target=worker, daemon=True).start()

def main():
    import sys
    if len(sys.argv) > 1:
        if sys.argv[1] == "status":
            print(report())
            return
        if sys.argv[1] == "apply":
            print(apply_performance())
            return
        raise SystemExit("Use status or apply.")
    root = tk.Tk()
    App(root)
    root.mainloop()

if __name__ == "__main__":
    main()
