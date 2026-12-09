#!/usr/bin/env python3
import subprocess, tkinter as tk
APPS = [
    ("NOVA Update", ["/usr/bin/nova-update-manager"]),
    ("Wi-Fi MT7902", ["/usr/bin/python", "/usr/lib/nova-aio/nova-wifi-diagnostic.py"]),
    ("CPU + Intel iGPU", ["/usr/bin/nova-performance"]),
    ("Thermal / PL1 / PL2", ["/usr/bin/python", "/usr/lib/nova-aio/nova-asus-control.py"]),
    ("RAM / ZRAM", ["/usr/bin/nova-memory"]),
    ("EAC status", ["/usr/bin/lxterminal", "-e", "/usr/bin/nova-eac-check"]),
    ("Files", ["/usr/bin/thunar"]),
    ("Browser", ["/usr/bin/firefox"]),
]
root = tk.Tk()
root.title("NOVA Settings")
root.geometry("640x520")
root.configure(bg="#0b1224")
header = tk.Frame(root, bg="#14223c", height=84)
header.pack(fill="x")
header.pack_propagate(False)
tk.Label(header, text="NOVA Settings", bg="#14223c", fg="#f4f8ff",
         font=("Inter", 20, "bold")).pack(anchor="w", padx=20, pady=(14, 2))
tk.Label(header, text="System control center", bg="#14223c", fg="#b4c5df",
         font=("Inter", 9)).pack(anchor="w", padx=20)
body = tk.Frame(root, bg="#0b1224")
body.pack(fill="both", expand=True, padx=18, pady=16)
for index, (label, command) in enumerate(APPS):
    button = tk.Button(body, text=label, command=lambda args=command: subprocess.Popen(args),
                       bg="#1a2b49", fg="#edf5ff", activebackground="#315685",
                       activeforeground="white", relief="flat",
                       font=("Inter", 11, "bold"), height=2)
    button.grid(row=index // 2, column=index % 2, sticky="nsew", padx=6, pady=6)
body.grid_columnconfigure(0, weight=1)
body.grid_columnconfigure(1, weight=1)
for index in range(4):
    body.grid_rowconfigure(index, weight=1)
root.mainloop()
