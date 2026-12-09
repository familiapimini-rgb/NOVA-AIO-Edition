#!/usr/bin/env python3
import pathlib, tkinter as tk
release = pathlib.Path("/etc/novaos-release")
version = release.read_text().strip() if release.exists() else "NOVAOS Rolling"
root = tk.Tk()
root.title("About NOVAOS")
root.geometry("520x380")
root.configure(bg="#0b1224")
tk.Label(root, text="N O V A O S", bg="#0b1224", fg="#8acfff",
         font=("Inter", 27, "bold")).pack(pady=(48, 14))
tk.Label(root, text=version, bg="#0b1224", fg="#edf5ff", font=("Inter", 12)).pack()
tk.Label(root, text="Arch Linux + CachyOS kernel base\nNOVA desktop · Openbox · Tint2 · Plank\n\nNOVAOS owns the interface and applications.\nCachyOS supplies the rolling package base and hardware kernel.",
         bg="#0b1224", fg="#b4c5df", justify="center", font=("Inter", 10)).pack(pady=28)
root.mainloop()
