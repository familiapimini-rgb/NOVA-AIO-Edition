#!/usr/bin/env python3
"""NOVA Wallpaper Gallery — pick and persist a built-in landscape."""
from __future__ import annotations
import os, subprocess, sys
from pathlib import Path
import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gdk, GdkPixbuf, GLib, Gtk
ROOT=Path("/usr/share/backgrounds/nova")
STATE=Path.home()/".config/nova-aio/wallpaper"
ITEMS=(("Río glacial","Agua turquesa entre montañas alpinas","nova-river.svg"),("Costa turquesa","Playa tropical y mar cristalino","nova-coast.svg"),("Cascada esmeralda","Bosque y salto de agua","nova-waterfall.svg"),("Lago alpino","Cumbres reflejadas al amanecer","nova-lake.svg"),("Dunas doradas","Arena cálida al atardecer","nova-dunes.svg"),("NOVA Glass","El fondo abstracto original","nova-wallpaper.svg"))
CSS=b"""
window.nova-wallpapers { background:#101b30; color:#f4f8ff; }
.nova-title { color:#f8fbff; font-size:25px; font-weight:700; }
.nova-subtitle { color:rgba(225,237,255,.68); font-size:12px; }
.nova-card { color:#f5f8ff; background:rgba(255,255,255,.055); border:1px solid rgba(220,238,255,.14); border-radius:17px; padding:10px; }
.nova-card:hover { background:rgba(255,255,255,.12); border-color:rgba(150,205,255,.62); }
.nova-card.selected { background:rgba(61,131,203,.24); border:2px solid rgba(145,205,255,.86); }
.nova-caption { color:#f7faff; font-size:13px; font-weight:600; }
.nova-description { color:rgba(225,237,255,.66); font-size:10px; }
.nova-status { color:#a9d9ff; font-size:11px; }
.nova-close { color:#f5f8ff; background:rgba(255,255,255,.08); border:1px solid rgba(220,238,255,.16); border-radius:12px; padding:7px 15px; }
"""
def run(args):
    return subprocess.run(args,capture_output=True,text=True,check=False)
def setxf(path,value,kind):
    q=["xfconf-query","-c","xfce4-desktop","-p",path]
    r=run(q)
    r=run(q+["-s",value] if r.returncode==0 else q+["--create","-t",kind,"-s",value])
    if r.returncode: raise RuntimeError((r.stderr or r.stdout or "xfconf-query falló").strip())
class Gallery(Gtk.Window):
    def __init__(self):
        super().__init__(title="Fondos de pantalla — NOVA")
        self.set_name("nova-wallpapers"); self.get_style_context().add_class("nova-wallpapers")
        self.set_default_size(1040,760); self.set_position(Gtk.WindowPosition.CENTER); self.set_border_width(28)
        provider=Gtk.CssProvider(); provider.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_screen(Gdk.Screen.get_default(),provider,Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
        root=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=14); self.add(root)
        header=Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL,spacing=12)
        titles=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=3)
        title=Gtk.Label(label="Fondos de pantalla"); title.set_xalign(0); title.get_style_context().add_class("nova-title")
        sub=Gtk.Label(label="Paisajes NOVA en alta resolución. El cambio se aplica al instante.")
        sub.set_xalign(0); sub.get_style_context().add_class("nova-subtitle")
        titles.pack_start(title,False,False,0); titles.pack_start(sub,False,False,0); header.pack_start(titles,True,True,0)
        close=Gtk.Button(label="Cerrar  ×"); close.get_style_context().add_class("nova-close"); close.connect("clicked",lambda *_:self.destroy())
        header.pack_end(close,False,False,0); root.pack_start(header,False,False,0)
        scroll=Gtk.ScrolledWindow(); scroll.set_policy(Gtk.PolicyType.NEVER,Gtk.PolicyType.AUTOMATIC); scroll.set_overlay_scrolling(True)
        self.flow=Gtk.FlowBox(); self.flow.set_selection_mode(Gtk.SelectionMode.NONE); self.flow.set_homogeneous(True)
        self.flow.set_min_children_per_line(2); self.flow.set_max_children_per_line(3); self.flow.set_row_spacing(15); self.flow.set_column_spacing(15)
        scroll.add(self.flow); root.pack_start(scroll,True,True,0)
        self.status=Gtk.Label(label="Selecciona un paisaje para aplicarlo."); self.status.set_xalign(0); self.status.get_style_context().add_class("nova-status")
        root.pack_start(self.status,False,False,0)
        try:self.current=STATE.read_text(encoding="utf-8").strip()
        except OSError:self.current="nova-river.svg"
        self.buttons={}; self.populate()
    def populate(self):
        for title,desc,name in ITEMS:
            path=ROOT/name
            if not path.is_file():continue
            card=Gtk.Button(); card.set_relief(Gtk.ReliefStyle.NONE); card.get_style_context().add_class("nova-card")
            if name==self.current:card.get_style_context().add_class("selected")
            card.set_tooltip_text(desc); box=Gtk.Box(orientation=Gtk.Orientation.VERTICAL,spacing=8)
            try:img=Gtk.Image.new_from_pixbuf(GdkPixbuf.Pixbuf.new_from_file_at_scale(str(path),320,180,True))
            except GLib.Error:img=Gtk.Image.new_from_icon_name("image-x-generic",Gtk.IconSize.DIALOG)
            label=Gtk.Label(label=title); label.set_xalign(0); label.get_style_context().add_class("nova-caption")
            detail=Gtk.Label(label=desc); detail.set_xalign(0); detail.get_style_context().add_class("nova-description")
            box.pack_start(img,False,False,0); box.pack_start(label,False,False,0); box.pack_start(detail,False,False,0)
            card.add(box); card.connect("clicked",self.apply,name,title); self.buttons[name]=card; self.flow.add(card)
        self.flow.show_all()
    def apply(self,_button,name,title):
        if name not in {i[2] for i in ITEMS} or not (ROOT/name).is_file():
            self.status.set_text("No se encontró ese fondo en NOVA."); return
        try:
            STATE.parent.mkdir(parents=True,exist_ok=True)
            tmp=STATE.with_suffix(".tmp"); tmp.write_text(name+chr(10),encoding="ascii"); tmp.chmod(0o600); tmp.replace(STATE)
            listing=run(["xfconf-query","-c","xfce4-desktop","-l"])
            if listing.returncode:raise RuntimeError((listing.stderr or "No se pudo consultar XFCE").strip())
            props=[p.strip() for p in listing.stdout.splitlines() if p.strip().startswith("/backdrop/") and p.strip().endswith("/last-image")]
            if not props:props=["/backdrop/screen0/monitor0/workspace0/last-image"]
            for p in props:
                setxf(p,str(ROOT/name),"string"); setxf(p.rsplit("/",1)[0]+"/image-style","5","int")
            run(["xfdesktop","--reload"])
            for saved,button in self.buttons.items():
                ctx=button.get_style_context()
                ctx.add_class("selected") if saved==name else ctx.remove_class("selected")
            self.current=name; self.status.set_text("Fondo aplicado: "+title)
        except (OSError,RuntimeError) as exc:self.status.set_text("No se pudo aplicar: "+str(exc))
def main():
    if not os.environ.get("DISPLAY") and not os.environ.get("WAYLAND_DISPLAY"):return 2
    if run(["xfconf-query","--version"]).returncode:return 3
    win=Gallery(); win.connect("destroy",Gtk.main_quit); win.show_all(); Gtk.main(); return 0
if __name__=="__main__":raise SystemExit(main())
