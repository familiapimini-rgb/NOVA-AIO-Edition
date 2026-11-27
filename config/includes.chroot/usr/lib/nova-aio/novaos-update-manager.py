#!/usr/bin/env python3
"""NOVA Update: Debian, kernel, drivers, firmware and NOVAOS updates."""
import argparse
import getpass
import json
import os
import queue
import re
import shutil
import subprocess
import sys
import tempfile
import threading
import urllib.error
import urllib.request
import zipfile
from datetime import datetime, timezone
from pathlib import Path
import tkinter as tk
from tkinter import ttk, messagebox, simpledialog

STATE_DIR=Path("/var/lib/novaos-updater")
STATE_FILE=STATE_DIR/"status.json"
LOG_FILE=Path("/var/log/novaos-updater.log")
CONFIG_FILE=Path("/etc/novaos-updater.conf")
TOKEN_FILE=Path("/etc/novaos-updater-token")
API="https://api.github.com"
DEFAULT_REPO="familiapimini-rgb/NOVA-AIO-Edition"
DRIVER_PREFIXES=("linux-image","linux-headers","linux-base","firmware-","amd64-microcode",
                 "intel-microcode","mesa-","libdrm","xserver-xorg-video-","dkms","fwupd","libfwupd")

def log(msg):
    stamp=datetime.now().astimezone().strftime("%Y-%m-%d %H:%M:%S %z")
    try:
        LOG_FILE.parent.mkdir(parents=True,exist_ok=True)
        if LOG_FILE.exists() and LOG_FILE.stat().st_size>5*1024*1024:
            LOG_FILE.replace(LOG_FILE.with_suffix(".log.1"))
        with LOG_FILE.open("a",encoding="utf-8") as f:
            f.write(f"[{stamp}] {msg}\n")
    except OSError:
        pass
    print(msg,flush=True)

def run(args,timeout=900):
    try:
        p=subprocess.run(args,stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,
                         errors="replace",timeout=timeout,check=False)
        return p.returncode,p.stdout.strip()
    except subprocess.TimeoutExpired:
        return 124,"Tiempo de espera agotado."
    except FileNotFoundError:
        return 127,f"No se encontró {args[0]}."
    except Exception as e:
        return 1,str(e)

def require_root():
    if os.geteuid()!=0:
        raise SystemExit("Esta operación requiere autorización de administrador.")

def read(path,default=""):
    try: return Path(path).read_text(encoding="utf-8",errors="replace").strip()
    except OSError: return default

def state_read():
    try: return json.loads(STATE_FILE.read_text(encoding="utf-8"))
    except Exception: return {}

def state_write(data):
    STATE_DIR.mkdir(parents=True,exist_ok=True)
    tmp=STATE_FILE.with_suffix(".tmp")
    tmp.write_text(json.dumps(data,ensure_ascii=False,indent=2),encoding="utf-8")
    os.replace(tmp,STATE_FILE)

def os_release():
    d={}
    for line in read("/etc/os-release").splitlines():
        if "=" in line:
            k,v=line.split("=",1); d[k]=v.strip().strip('"')
    return d

def nova_version():
    s=read("/etc/novaos-release") or read("/usr/share/nova-aio/release")
    m=re.search(r"NOVAOS\s+([0-9]+(?:\.[0-9]+)*)",s,re.I)
    return m.group(1) if m else (s.splitlines()[0][:70] if s else "No registrada")

def build_commit():
    return read("/etc/novaos-build-commit","sin-registro").splitlines()[0]

def settings():
    d={"REPOSITORY":DEFAULT_REPO,"BRANCH":"main","TOKEN_FILE":str(TOKEN_FILE)}
    for line in read(CONFIG_FILE).splitlines():
        line=line.strip()
        if line and not line.startswith("#") and "=" in line:
            k,v=line.split("=",1); d[k.strip()]=v.strip().strip('"').strip("'")
    return d

def token_from(path):
    try: return Path(path).read_text(encoding="utf-8").strip()
    except OSError: return ""

def save_github_token():
    """Store a GitHub read-only token as a root-only file, without logging it."""
    require_root()
    value = sys.stdin.readline(4097).strip()
    if not value or len(value) > 4096 or any(char.isspace() for char in value):
        raise SystemExit("El token está vacío, es demasiado largo o contiene espacios.")
    path = Path(settings()["TOKEN_FILE"])
    if not path.is_absolute() or path.is_symlink():
        raise SystemExit("La ruta del token debe ser absoluta y no puede ser un enlace simbólico.")
    path.parent.mkdir(parents=True, exist_ok=True)
    temporary = path.with_name(path.name + f".tmp-{os.getpid()}")
    descriptor = os.open(temporary, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o600)
    try:
        with os.fdopen(descriptor, "w", encoding="utf-8") as stream:
            stream.write(value + chr(10))
        os.chmod(temporary, 0o600)
        os.replace(temporary, path)
    except Exception:
        try:
            temporary.unlink()
        except OSError:
            pass
        raise
    log("Token de lectura GitHub guardado con permisos de administrador.")
    print("Acceso privado a GitHub configurado.")

def github_json(url,token=""):
    headers={"Accept":"application/vnd.github+json","User-Agent":"NOVAOS-Update/1.0",
             "X-GitHub-Api-Version":"2022-11-28"}
    if token: headers["Authorization"]="Bearer "+token
    req=urllib.request.Request(url,headers=headers)
    with urllib.request.urlopen(req,timeout=20) as response:
        return json.loads(response.read().decode("utf-8"))

def check_nova():
    cfg=settings(); repo=cfg["REPOSITORY"]; branch=cfg["BRANCH"]
    token=token_from(cfg["TOKEN_FILE"]); local=build_commit()
    result={"repository":repo,"branch":branch,"installed_commit":local,"remote_commit":"",
            "ahead_by":0,"status":"unavailable","message":"No se pudo consultar GitHub."}
    if local in ("","sin-registro","unknown"):
        result["status"]="unknown"
        result["message"]="Esta instalación no tiene SHA de compilación registrado."
        return result
    try:
        ref=github_json(f"{API}/repos/{repo}/git/ref/heads/{branch}",token)
        remote=ref.get("object",{}).get("sha","")
        result["remote_commit"]=remote
        if not re.fullmatch(r"[0-9a-f]{40}",remote):
            result["status"]="error"; result["message"]="GitHub no devolvió un SHA válido."
            return result
        if remote==local:
            result["status"]="current"; result["message"]="NOVAOS está en la revisión actual."
            return result
        comp=github_json(f"{API}/repos/{repo}/compare/{local}...{remote}",token)
        ahead=int(comp.get("ahead_by",0)); result["ahead_by"]=ahead
        if ahead>0:
            result["status"]="update_available"
            result["message"]=f"Hay {ahead} commit(s) nuevos de NOVAOS."
        elif comp.get("status")=="identical":
            result["status"]="current"; result["message"]="NOVAOS está actualizado."
        else:
            result["status"]="different"
            result["message"]="Las revisiones divergen; se requiere revisión manual."
    except urllib.error.HTTPError as e:
        if e.code==404:
            result["status"]="private_or_missing"
            result["message"]="Repositorio privado o sin acceso. Configura el token local de lectura."
        else:
            result["status"]="network_error"; result["message"]=f"GitHub respondió HTTP {e.code}."
    except Exception as e:
        result["status"]="network_error"; result["message"]=f"No se pudo consultar GitHub: {e}"
    return result

def parse_upgrades(text):
    result=[]
    for line in text.splitlines():
        m=re.match(r"^Inst\s+(\S+)(?:\s+\[([^\]]+)\])?\s+\(([^ )]+)",line.strip())
        if m:
            name,old,new=m.groups()
            result.append({"name":name,"old":old or "?","new":new,
                           "driver":name.startswith(DRIVER_PREFIXES)})
    return result

def check_fwupd():
    if not shutil.which("fwupdmgr"):
        return {"available":False,"updates":False,"summary":"fwupd no está instalado.","details":"","devices":""}
    refresh_code,refresh=run(["fwupdmgr","refresh","--force"],180)
    update_code,updates=run(["fwupdmgr","get-updates"],180)
    _,devices=run(["fwupdmgr","get-devices"],120)
    text=(updates+"\n"+refresh).strip(); low=text.lower()
    none=any(x in low for x in ("no updates available","no updatable devices","no upgrades available"))
    found=bool(re.search(r"(update version:|available version:|upgrade available|update available)",low))
    return {"available":True,"updates":found and not none,
            "summary":"Hay firmware compatible pendiente." if found and not none else
                      "No se detectaron actualizaciones UEFI compatibles." if update_code==0 else
                      "fwupd no pudo consultar el catálogo o el hardware.",
            "details":text[-12000:],"devices":devices[-8000:],
            "refresh_exit":refresh_code,"update_exit":update_code}

def do_check(scheduled=False):
    require_root()
    log("Buscando actualizaciones Debian, drivers y NOVAOS.")
    apt_code,apt_out=run(["apt-get","update","-o","Acquire::Retries=2"],1200)
    if apt_out: log(apt_out[-12000:])
    sim_code,sim=run(["apt-get","-s","upgrade","--with-new-pkgs"],600)
    packages=parse_upgrades(sim)
    firmware=check_fwupd()
    nova=check_nova()
    osinfo=os_release()
    data={
      "checked_at":datetime.now(timezone.utc).isoformat(),"scheduled":bool(scheduled),
      "os_name":osinfo.get("PRETTY_NAME","Debian GNU/Linux"),
      "os_version":osinfo.get("VERSION_ID","?"),"kernel":os.uname().release,
      "nova_version":nova_version(),"build_commit":build_commit(),
      "apt_update_exit":apt_code,"apt_simulation_exit":sim_code,
      "updates":packages,"driver_updates":[x for x in packages if x["driver"]],
      "firmware":firmware,"nova_source":nova,"errors":[]
    }
    if apt_code: data["errors"].append("APT no pudo actualizar todos los índices; revisa Internet y repositorios.")
    if sim_code: data["errors"].append("No se pudo simular la actualización de paquetes.")
    state_write(data)
    log(f"Comprobación terminada: {len(packages)} paquetes; {len(data['driver_updates'])} de kernel/drivers.")
    print(json.dumps(data,ensure_ascii=False,indent=2))
    return 0 if apt_code==0 and sim_code==0 else 1

def do_apply():
    require_root()
    log("Instalación autorizada de actualizaciones de Debian.")
    env={**os.environ,"DEBIAN_FRONTEND":"noninteractive"}
    try:
        p=subprocess.run(["apt-get","upgrade","-y","--with-new-pkgs","--no-install-recommends",
                          "-o","Dpkg::Options::=--force-confold"],stdout=subprocess.PIPE,
                         stderr=subprocess.STDOUT,text=True,errors="replace",timeout=7200,
                         check=False,env=env)
        out=p.stdout.strip(); code=p.returncode
    except subprocess.TimeoutExpired:
        code=124; out="Tiempo de espera agotado durante la actualización."
    if out: log(out[-20000:])
    if code: raise SystemExit(code)
    return do_check(False)

def do_fw_apply():
    require_root()
    if not shutil.which("fwupdmgr"): raise SystemExit("fwupd no está instalado.")
    log("Actualizando firmware mediante fwupd. No apagar ni desconectar el equipo.")
    code,out=run(["fwupdmgr","update","-y"],7200)
    if out: log(out[-20000:])
    if code: raise SystemExit(code)
    return do_check(False)

def update_nova(username):
    require_root()
    if not re.fullmatch(r"[a-z_][a-z0-9_-]*\$?",username):
        raise SystemExit("Nombre de usuario no válido.")
    cfg=settings(); repo=cfg["REPOSITORY"]; branch=cfg["BRANCH"]
    token=token_from(cfg["TOKEN_FILE"])
    ref=github_json(f"{API}/repos/{repo}/git/ref/heads/{branch}",token)
    sha=ref.get("object",{}).get("sha","")
    if not re.fullmatch(r"[0-9a-f]{40}",sha): raise SystemExit("SHA remoto no válido.")
    headers={"Accept":"application/vnd.github+json","User-Agent":"NOVAOS-Update/1.0"}
    if token: headers["Authorization"]="Bearer "+token
    req=urllib.request.Request(f"{API}/repos/{repo}/zipball/{sha}",headers=headers)
    with tempfile.TemporaryDirectory(prefix="novaos-update-") as temp:
        with urllib.request.urlopen(req,timeout=90) as response: payload=response.read()
        zpath=Path(temp)/"novaos.zip"; zpath.write_bytes(payload)
        target=Path(temp)/"source"; target.mkdir()
        with zipfile.ZipFile(zpath) as zf:
            members=zf.infolist()
            if len(members)>20000 or sum(x.file_size for x in members)>250*1024*1024:
                raise SystemExit("El archivo del repositorio supera el límite permitido.")
            for item in members:
                p=Path(item.filename)
                if p.is_absolute() or ".." in p.parts:
                    raise SystemExit("El ZIP contiene una ruta no segura.")
            zf.extractall(target)
        roots=[p for p in target.iterdir() if p.is_dir()]
        if len(roots)!=1: raise SystemExit("Estructura del repositorio no reconocida.")
        installer=roots[0]/"install-nova-desktop.sh"
        if not installer.is_file(): raise SystemExit("Falta el instalador NOVAOS.")
        log(f"Aplicando el escritorio NOVAOS desde {sha[:12]}.")
        code,out=run(["bash",str(installer),"--user",username],7200)
        if out: log(out[-20000:])
        if code: raise SystemExit(code)
    Path("/etc/novaos-build-commit").write_text(sha+"\n",encoding="ascii")
    passwd=run(["getent","passwd",username],30)[1]
    if passwd:
        home=Path(passwd.split(":")[5])
        try: (home/".config/nova-aio/desktop-profile-version").unlink()
        except OSError: pass
    log("NOVAOS actualizado. El nuevo perfil se aplicará al volver a iniciar sesión.")
    return do_check(False)

def display_state(data):
    packages=data.get("updates",[]); drivers=data.get("driver_updates",[])
    fw=data.get("firmware",{}); nova=data.get("nova_source",{})
    lines=[
      f"Última comprobación: {data.get('checked_at','Nunca')}",
      f"Linux: {data.get('os_name','No disponible')} · kernel {data.get('kernel','?')}",
      f"NOVAOS: {data.get('nova_version','?')}",
      f"Paquetes Debian pendientes: {len(packages)}",
      f"Paquetes de kernel/drivers/firmware/Mesa: {len(drivers)}",
      "Acceso al repositorio privado: " + ("configurado" if Path(settings()["TOKEN_FILE"]).is_file() else "pendiente (botón Acceso GitHub)"), ""
    ]
    for item in packages:
        tag="DRIVER" if item.get("driver") else "SISTEMA"
        lines.append(f"[{tag}] {item['name']}: {item['old']} → {item['new']}")
    lines.extend(["","Firmware UEFI:",fw.get("summary","Sin comprobar")])
    if fw.get("details"): lines.extend(["",fw["details"][-4000:]])
    lines.extend(["","NOVAOS:",nova.get("message","Sin comprobar")])
    if nova.get("remote_commit"): lines.append("Commit remoto: "+nova["remote_commit"][:12])
    if data.get("errors"): lines.extend(["","Avisos:",*data["errors"]])
    return "\n".join(lines)

class UpdateWindow:
    def __init__(self,root):
        self.root=root; self.events=queue.Queue(); self.busy=False
        root.title("NOVA Update"); root.geometry("900x720"); root.minsize(760,620); root.configure(bg="#0b1224")
        style=ttk.Style(); style.theme_use("clam")
        style.configure("TButton",background="#294a78",foreground="#f4f8ff",borderwidth=0,padding=(12,9))
        style.map("TButton",background=[("active","#41689e"),("disabled","#28364b")])
        header=tk.Frame(root,bg="#14223c",height=82); header.pack(fill="x"); header.pack_propagate(False)
        tk.Label(header,text="N",bg="#83caff",fg="#07152f",font=("Inter",22,"bold"),width=2).pack(side="left",padx=(18,12),pady=16)
        titles=tk.Frame(header,bg="#14223c"); titles.pack(side="left",pady=15)
        tk.Label(titles,text="NOVA Update",bg="#14223c",fg="#f4f8ff",font=("Inter",19,"bold")).pack(anchor="w")
        tk.Label(titles,text="Comprobaciones diarias de sistema, kernel, drivers, firmware y NOVAOS",
                 bg="#14223c",fg="#b4c5df",font=("Inter",9)).pack(anchor="w")
        cards=tk.Frame(root,bg="#0b1224"); cards.pack(fill="x",padx=15,pady=12)
        osinfo=os_release()
        for title,value in (("NOVAOS",nova_version()),("LINUX / KERNEL",os.uname().release),
                            ("DEBIAN",osinfo.get("PRETTY_NAME","No detectado"))):
            card=tk.Frame(cards,bg="#182744",padx=12,pady=11); card.pack(side="left",fill="both",expand=True,padx=5)
            tk.Label(card,text=title,bg="#182744",fg="#9eb8da",font=("Inter",8,"bold")).pack(anchor="w")
            tk.Label(card,text=value,bg="#182744",fg="#edf4ff",font=("Inter",10,"bold"),
                     wraplength=220,justify="left").pack(anchor="w",pady=(7,0))
        self.status=tk.Label(root,text="Leyendo estado guardado…",bg="#0b1224",fg="#8fd3ff",font=("Inter",10,"bold"))
        self.status.pack(anchor="w",padx=22,pady=(0,4))
        self.out=tk.Text(root,bg="#111d32",fg="#dce9fb",insertbackground="white",relief="flat",
                         wrap="word",font=("DejaVu Sans Mono",9),padx=13,pady=11)
        self.out.pack(fill="both",expand=True,padx=16,pady=7)
        bar=tk.Frame(root,bg="#0b1224"); bar.pack(fill="x",padx=16,pady=(3,13))
        self.check_btn=ttk.Button(bar,text="Buscar ahora",command=self.check); self.check_btn.pack(side="left")
        self.apply_btn=ttk.Button(bar,text="Instalar paquetes",command=self.apply); self.apply_btn.pack(side="left",padx=7)
        self.fw_btn=ttk.Button(bar,text="Actualizar firmware",command=self.firmware); self.fw_btn.pack(side="left")
        self.nova_btn=ttk.Button(bar,text="Actualizar NOVAOS",command=self.update_nova); self.nova_btn.pack(side="left",padx=7)
        self.github_btn=ttk.Button(bar,text="Acceso GitHub",command=self.configure_github); self.github_btn.pack(side="left",padx=7)
        ttk.Button(bar,text="Ver registro",command=self.show_log).pack(side="right")
        self.refresh(); root.after(250,self.poll)

    def refresh(self):
        data=state_read()
        self.out.configure(state="normal"); self.out.delete("1.0","end")
        self.out.insert("end",display_state(data) if data else
            "Aún no hay una comprobación guardada.\n\nNOVAOS busca paquetes Debian, kernel y drivers cada día. Pulsa Buscar ahora para consultar de inmediato.")
        self.out.configure(state="disabled")
        self.status.configure(text=f"Última búsqueda: {data.get('checked_at','pendiente')} · {len(data.get('updates',[]))} paquetes")
        self.check_btn.configure(state="normal")
        self.github_btn.configure(state="normal")
        self.apply_btn.configure(state="normal" if data.get("updates") else "disabled")
        fw=data.get("firmware",{})
        self.fw_btn.configure(state="normal" if fw.get("available") and fw.get("updates") else "disabled")
        self.nova_btn.configure(state="normal" if data.get("nova_source",{}).get("status")=="update_available" else "disabled")

    def task(self,args,stdin_data=None):
        if self.busy: return
        self.busy=True
        for b in (self.check_btn,self.apply_btn,self.fw_btn,self.nova_btn,self.github_btn): b.configure(state="disabled")
        self.status.configure(text="Procesando… autoriza la operación en la ventana del sistema.")
        def worker():
            try:
                cmd=["pkexec",sys.executable,str(Path(__file__).resolve()),*args]
                proc=subprocess.Popen(cmd,stdin=subprocess.PIPE if stdin_data is not None else None,
                                      stdout=subprocess.PIPE,stderr=subprocess.STDOUT,text=True,
                                      encoding="utf-8",errors="replace",bufsize=1)
                if stdin_data is not None:
                    proc.stdin.write(stdin_data + chr(10))
                    proc.stdin.close()
                for line in proc.stdout: self.events.put(("line",line.rstrip()))
                self.events.put(("done",proc.wait()))
            except Exception as e: self.events.put(("error",str(e)))
        threading.Thread(target=worker,daemon=True).start()

    def check(self): self.task(["--check"])
    def apply(self):
        count=len(state_read().get("updates",[]))
        if count and messagebox.askyesno("NOVA Update",f"Se instalarán {count} actualizaciones Debian, kernel y drivers. Guarda tus archivos. ¿Continuar?"):
            self.task(["--apply"])
    def firmware(self):
        if messagebox.askyesno("Firmware UEFI","El firmware puede reiniciar el equipo. Conéctalo a la corriente y no lo apagues durante el proceso. ¿Continuar?"):
            self.task(["--firmware-apply"])
    def update_nova(self):
        if messagebox.askyesno("Actualizar NOVAOS","Se descargará la rama configurada de GitHub y se ejecutará el instalador NOVA. No se particiona ni formatea el disco. ¿Continuar?"):
            self.task(["--update-nova","--user",getpass.getuser()])
    def configure_github(self):
        messagebox.showinfo(
            "Acceso privado a GitHub",
            "NOVAOS usa un repositorio privado. Crea un Fine-grained personal access token en GitHub, "
            "limítalo a familiapimini-rgb/NOVA-AIO-Edition y concede solo Metadata: Read-only y "
            "Contents: Read-only. Luego pega el token en la siguiente ventana. NOVA lo guardará "
            "en /etc con permisos 600; no se mostrará ni se escribirá en el registro."
        )
        value = simpledialog.askstring("Token de lectura GitHub", "Pega el token:",
                                       parent=self.root, show="•")
        if not value:
            return
        value = value.strip()
        if len(value) > 4096 or any(char.isspace() for char in value):
            messagebox.showerror("Token no válido", "El token contiene espacios o supera el límite permitido.")
            return
        self.task(["--set-token"], stdin_data=value)
    def show_log(self):
        self.out.configure(state="normal"); self.out.delete("1.0","end")
        self.out.insert("end",read(LOG_FILE,"Todavía no hay registro.")[-30000:])
        self.out.configure(state="disabled")
    def poll(self):
        try:
            while True:
                kind,value=self.events.get_nowait()
                if kind=="line":
                    self.out.configure(state="normal"); self.out.insert("end",value+"\n")
                    self.out.see("end"); self.out.configure(state="disabled")
                elif kind=="done":
                    self.busy=False; self.refresh(); self.status.configure(text=f"Operación terminada (código {value}).")
                elif kind=="error":
                    self.busy=False; self.refresh(); self.status.configure(text="Error: "+value)
        except queue.Empty: pass
        self.root.after(250,self.poll)

def main():
    p=argparse.ArgumentParser(description="NOVAOS update manager")
    p.add_argument("--check",action="store_true"); p.add_argument("--scheduled",action="store_true")
    p.add_argument("--apply",action="store_true"); p.add_argument("--firmware-apply",action="store_true")
    p.add_argument("--update-nova",action="store_true"); p.add_argument("--set-token",action="store_true")
    p.add_argument("--user",default="")
    a=p.parse_args()
    if a.check: return do_check(a.scheduled)
    if a.apply: return do_apply()
    if a.firmware_apply: return do_fw_apply()
    if a.set_token: return save_github_token()
    if a.update_nova:
        if not a.user: raise SystemExit("--update-nova requiere --user.")
        return update_nova(a.user)
    if os.geteuid()==0:
        print(display_state(state_read())); return 0
    root=tk.Tk(); UpdateWindow(root); root.mainloop(); return 0

if __name__=="__main__":
    raise SystemExit(main())
