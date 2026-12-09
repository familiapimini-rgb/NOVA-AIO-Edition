#!/usr/bin/env python3
"""NOVA Update for the native CachyOS/Arch package system."""
import hashlib, json, os, pathlib, re, shutil, subprocess, sys, tempfile, threading, urllib.request
import tkinter as tk
from tkinter import ttk, messagebox
from datetime import datetime, timezone

REPO = "familiapimini-rgb/NOVA-AIO-Edition"
PREFIX = "novaos-cachyos-"
STATE = pathlib.Path(os.environ.get("XDG_STATE_HOME", str(pathlib.Path.home() / ".local/state"))) / "novaos-updater/status.json"
LOG = pathlib.Path("/var/log/novaos-updater.log")
API = "https://api.github.com"

def run(args, timeout=1800):
    try:
        p = subprocess.run(args, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                           text=True, errors="replace", timeout=timeout, check=False)
        return p.returncode, p.stdout.strip()
    except FileNotFoundError:
        return 127, "Command not found: " + args[0]
    except subprocess.TimeoutExpired:
        return 124, "Operation timed out."
    except Exception as exc:
        return 1, str(exc)

def log(message):
    LOG.parent.mkdir(parents=True, exist_ok=True)
    with LOG.open("a", encoding="utf-8") as handle:
        handle.write("[{}] {}\n".format(datetime.now().astimezone().isoformat(timespec="seconds"), message))
    print(message, flush=True)

def github_json(url):
    request = urllib.request.Request(url, headers={
        "Accept": "application/vnd.github+json",
        "User-Agent": "NOVAOS-Update/1.0",
        "X-GitHub-Api-Version": "2022-11-28"
    })
    with urllib.request.urlopen(request, timeout=25) as response:
        return json.loads(response.read().decode("utf-8"))

def get_nova_release():
    releases = github_json(API + "/repos/" + REPO + "/releases?per_page=50")
    for release in releases:
        if release.get("draft") or not str(release.get("tag_name", "")).startswith(PREFIX):
            continue
        assets = release.get("assets", [])
        package = next((a for a in assets if a.get("name", "").startswith("novaos-core-")
                        and a.get("name", "").endswith("-any.pkg.tar.zst")), None)
        checksum = next((a for a in assets if package and a.get("name") == package.get("name") + ".sha256"), None)
        if package and checksum:
            return {"tag": release["tag_name"], "package": package, "checksum": checksum}
    raise RuntimeError("No NOVAOS core package with a matching SHA-256 asset has been published yet.")

def local_version():
    code, output = run(["pacman", "-Q", "novaos-core"], 15)
    return output.split()[-1] if code == 0 and len(output.split()) >= 2 else "(not installed)"

def check_system_updates():
    if not shutil.which("checkupdates"):
        return [], "Install pacman-contrib to use checkupdates."
    code, output = run(["checkupdates"], 300)
    if code in (0, 2):
        return [line for line in output.splitlines() if line.strip()], ""
    return [], output or "checkupdates returned exit code {}.".format(code)

def check_nova_update():
    result = {"local": local_version(), "remote": "", "available": False, "tag": "", "error": ""}
    try:
        release = get_nova_release()
        filename = release["package"]["name"]
        match = re.fullmatch(r"novaos-core-(.+)-any\.pkg\.tar\.zst", filename)
        if not match:
            raise RuntimeError("Remote package filename is not recognised.")
        result["remote"] = match.group(1)
        result["tag"] = release["tag"]
        result["package_url"] = release["package"]["browser_download_url"]
        result["checksum_url"] = release["checksum"]["browser_download_url"]
        if result["local"] == "(not installed)":
            result["available"] = True
        else:
            code, comparison = run(["vercmp", result["local"], result["remote"]], 10)
            result["available"] = code == 0 and comparison.strip().startswith("-")
    except Exception as exc:
        result["error"] = str(exc)
    return result

def check_all():
    updates, system_error = check_system_updates()
    nova = check_nova_update()
    data = {
        "checked_at": datetime.now(timezone.utc).isoformat(),
        "kernel": os.uname().release,
        "system_updates": updates,
        "system_error": system_error,
        "nova": nova
    }
    STATE.parent.mkdir(parents=True, exist_ok=True)
    STATE.write_text(json.dumps(data, ensure_ascii=False, indent=2), encoding="utf-8")
    return data

def require_root():
    if os.geteuid() != 0:
        raise SystemExit("Administrator authorisation is required.")

def apply_system():
    require_root()
    log("Running a full pacman -Syu transaction.")
    code, output = run(["pacman", "-Syu", "--noconfirm", "--needed"], 7200)
    if output:
        log(output)
    if code:
        raise SystemExit(code)
    return check_all()

def apply_nova():
    require_root()
    release = get_nova_release()
    filename = release["package"]["name"]
    with tempfile.TemporaryDirectory(prefix="novaos-core-update-") as temp:
        package_path = pathlib.Path(temp) / filename
        checksum_path = pathlib.Path(temp) / (filename + ".sha256")
        for url, target in (
            (release["package"]["browser_download_url"], package_path),
            (release["checksum"]["browser_download_url"], checksum_path)
        ):
            request = urllib.request.Request(url, headers={"User-Agent": "NOVAOS-Update/1.0"})
            with urllib.request.urlopen(request, timeout=180) as response:
                payload = response.read(256 * 1024 * 1024 + 1)
            if len(payload) > 256 * 1024 * 1024:
                raise SystemExit("Downloaded file exceeds the 256 MiB safety limit.")
            target.write_bytes(payload)
        words = checksum_path.read_text(encoding="ascii").split()
        expected = words[0].lower() if words else ""
        actual = hashlib.sha256(package_path.read_bytes()).hexdigest()
        if not re.fullmatch(r"[0-9a-f]{64}", expected) or actual != expected:
            raise SystemExit("NOVA core SHA-256 mismatch; refusing installation.")
        log("Installing checksum-verified package " + filename)
        code, output = run(["pacman", "-U", "--noconfirm", str(package_path)], 1800)
        if output:
            log(output)
        if code:
            raise SystemExit(code)
    return check_all()

def command_line():
    if len(sys.argv) < 2:
        raise SystemExit("Use --check, --apply-system or --apply-nova.")
    action = sys.argv[1]
    if action == "--check":
        print(json.dumps(check_all(), ensure_ascii=False, indent=2))
        return 0
    if action == "--apply-system":
        apply_system()
        return 0
    if action == "--apply-nova":
        apply_nova()
        return 0
    raise SystemExit("Unknown action.")

class Window:
    def __init__(self, root):
        self.root = root
        root.title("NOVA Update")
        root.geometry("840x650")
        root.minsize(680, 520)
        root.configure(bg="#0b1224")
        style = ttk.Style()
        style.theme_use("clam")
        style.configure("TButton", padding=(12, 8), background="#294a78", foreground="#f4f8ff")
        header = tk.Frame(root, bg="#14223c", height=82)
        header.pack(fill="x")
        header.pack_propagate(False)
        tk.Label(header, text="NOVA Update", bg="#14223c", fg="#f4f8ff",
                 font=("Inter", 19, "bold")).pack(anchor="w", padx=20, pady=(14, 2))
        tk.Label(header, text="Arch / CachyOS · kernel · firmware · NOVA core",
                 bg="#14223c", fg="#b4c5df", font=("Inter", 9)).pack(anchor="w", padx=20)
        self.status = tk.StringVar(value="Checking updates…")
        tk.Label(root, textvariable=self.status, bg="#0b1224", fg="#8fd3ff",
                 font=("Inter", 10, "bold"), wraplength=780).pack(anchor="w", padx=18, pady=10)
        self.output = tk.Text(root, bg="#111d32", fg="#dce9fb", relief="flat",
                              wrap="word", font=("DejaVu Sans Mono", 9), padx=13, pady=11)
        self.output.pack(fill="both", expand=True, padx=16, pady=6)
        bar = tk.Frame(root, bg="#0b1224")
        bar.pack(fill="x", padx=16, pady=12)
        self.buttons = []
        for label, action in (("Check now", self.check), ("Update system", self.system), ("Update NOVA", self.nova)):
            button = ttk.Button(bar, text=label, command=action)
            button.pack(side="left", padx=(0, 8))
            self.buttons.append(button)
        self.check()

    def task(self, operation, admin=False):
        for button in self.buttons:
            button.configure(state="disabled")
        self.status.set("Working. Authorise the operation if prompted.")
        def worker():
            command = [sys.executable, str(pathlib.Path(__file__).resolve()), operation]
            if admin:
                command = ["pkexec"] + command
            code, output = run(command, 7200)
            self.root.after(0, self.finish, code, output)
        threading.Thread(target=worker, daemon=True).start()

    def finish(self, code, output):
        self.output.delete("1.0", "end")
        self.output.insert("1.0", output or "Operation finished.")
        self.status.set("Done" if code == 0 else "Error · exit code {}".format(code))
        for button in self.buttons:
            button.configure(state="normal")

    def check(self):
        self.task("--check")

    def system(self):
        if messagebox.askyesno("NOVA Update", "Run a complete pacman -Syu transaction for the system, kernel, graphics and firmware?"):
            self.task("--apply-system", True)

    def nova(self):
        if messagebox.askyesno("NOVA Update", "Download novaos-core and verify its SHA-256 before installation?"):
            self.task("--apply-nova", True)

def main():
    if len(sys.argv) > 1:
        raise SystemExit(command_line())
    root = tk.Tk()
    Window(root)
    root.mainloop()

if __name__ == "__main__":
    main()
