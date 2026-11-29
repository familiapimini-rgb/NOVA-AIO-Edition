#!/usr/bin/env python3
"""NOVA Shell — first native Wayland shell for NOVAOS.

Panels and launcher are NOVA code using GTK 3 + gtk-layer-shell. labwc is
the small window compositor; it is not the desktop shell.
"""
from __future__ import annotations

import os
import signal
import subprocess
import sys
from datetime import datetime
from pathlib import Path

import gi
gi.require_version("Gtk", "3.0")
gi.require_version("GtkLayerShell", "0.1")
from gi.repository import Gio, GLib, Gtk, Gdk, Pango, GtkLayerShell

APP_NAME = "NOVA"
PID_FILE = Path(os.environ.get("XDG_RUNTIME_DIR", f"/tmp/nova-{os.getuid()}")) / "nova-shell.pid"
CSS = b"""
* { font-family: Inter, 'Noto Sans', sans-serif; }
window.nova-panel, window.nova-dock, window.nova-launcher { background: transparent; }
.nova-bar {
  background: rgba(17, 27, 46, 0.91);
  border: 1px solid rgba(224, 241, 255, 0.20);
  border-radius: 15px;
  color: #f6f9ff;
  padding: 0 17px;
}
.nova-brand { color: #ffffff; font-size: 14px; font-weight: 800; letter-spacing: 1.1px; }
.nova-context { color: rgba(240,247,255,.82); font-size: 12px; }
.nova-clock { color: #ffffff; font-size: 13px; font-weight: 700; }
.nova-status { color: #e9f3ff; font-size: 12px; }
.nova-panel button, .nova-dock button {
  color: #f6f9ff; background: transparent; border: 0; box-shadow: none;
  text-shadow: none; border-radius: 12px; padding: 4px 8px;
}
.nova-panel button:hover { background: rgba(255,255,255,.13); }
.nova-dock-surface {
  background: rgba(229, 239, 255, 0.23);
  border: 1px solid rgba(255,255,255,.48);
  border-radius: 23px;
  padding: 7px 10px;
}
.nova-dock button { padding: 4px 7px; }
.nova-dock button:hover { background: rgba(255,255,255,.30); }
.nova-dock image { -gtk-icon-size: 40px; }
.nova-launcher-surface {
  background: rgba(9, 17, 33, .90);
  border: 1px solid rgba(220,238,255,.22);
  border-radius: 28px;
  padding: 26px;
}
.nova-title { color: #fff; font-size: 30px; font-weight: 700; }
.nova-subtitle { color: rgba(238,246,255,.64); font-size: 12px; }
.nova-search {
  color: white; background: rgba(255,255,255,.13);
  border: 1px solid rgba(225,239,255,.24); border-radius: 16px;
  padding: 12px 15px; font-size: 15px;
}
.nova-app {
  color: white; background: transparent; border: 1px solid transparent;
  border-radius: 18px; padding: 12px; min-width: 105px; min-height: 105px;
}
.nova-app:hover { background: rgba(255,255,255,.13); border-color: rgba(255,255,255,.23); }
.nova-app label { color: #f5f8ff; font-size: 11px; }
.nova-launcher-close {
  background: rgba(255,255,255,.12); color: white;
  border: 1px solid rgba(255,255,255,.18); border-radius: 13px; padding: 7px 13px;
}
.nova-menu {
  background: rgba(17,27,46,.97); color: white;
  border: 1px solid rgba(220,238,255,.22); border-radius: 16px;
}
tooltip { background: rgba(12,22,39,.96); color: white; border: 1px solid rgba(255,255,255,.18); }
"""

def run_command(command: str) -> None:
    try:
        subprocess.Popen(command, shell=True, start_new_session=True,
                         stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    except OSError as exc:
        print(f"NOVA: no se pudo iniciar {command}: {exc}", file=sys.stderr)

def icon_button(icon: str, tooltip: str, callback, size=Gtk.IconSize.DIALOG) -> Gtk.Button:
    button = Gtk.Button()
    image = Gtk.Image.new_from_icon_name(icon, size)
    button.add(image)
    button.set_tooltip_text(tooltip)
    button.connect("clicked", callback)
    return button

class NovaShell:
    def __init__(self) -> None:
        if not GtkLayerShell.is_supported():
            raise RuntimeError("NOVA Shell necesita Wayland con protocolo wlr-layer-shell (labwc).")
        self.applications = self._get_apps()
        self.launcher = None
        self.query = ""
        self._install_css()
        self._create_panel()
        self._create_dock()
        self._refresh_clock()
        GLib.timeout_add_seconds(15, self._refresh_clock)
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGUSR1, self.toggle_launcher)
        PID_FILE.parent.mkdir(parents=True, exist_ok=True)
        PID_FILE.write_text(str(os.getpid()), encoding="ascii")
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGTERM, self._quit)
        GLib.unix_signal_add(GLib.PRIORITY_DEFAULT, signal.SIGINT, self._quit)

    def _install_css(self) -> None:
        provider = Gtk.CssProvider()
        provider.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

    @staticmethod
    def _layer(window: Gtk.Window, layer, anchors: tuple, keyboard=False) -> None:
        screen = Gdk.Screen.get_default()
        if screen is not None:
            visual = screen.get_rgba_visual()
            if visual is not None:
                window.set_visual(visual)
        window.set_app_paintable(True)
        GtkLayerShell.init_for_window(window)
        GtkLayerShell.set_layer(window, layer)
        for edge, enabled in anchors:
            GtkLayerShell.set_anchor(window, edge, enabled)
        GtkLayerShell.set_keyboard_interactivity(window, keyboard)

    @staticmethod
    def _get_apps():
        apps = []
        seen = set()
        for info in Gio.AppInfo.get_all():
            try:
                if not info.should_show():
                    continue
                app_id = info.get_id() or info.get_name()
                if not app_id or app_id in seen:
                    continue
                seen.add(app_id)
                apps.append(info)
            except Exception:
                continue
        return sorted(apps, key=lambda item: (item.get_display_name() or item.get_name()).casefold())

    def _create_panel(self) -> None:
        self.panel = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
        self.panel.set_name("nova-panel")
        self.panel.get_style_context().add_class("nova-panel")
        self.panel.set_decorated(False)
        self.panel.set_app_paintable(True)
        self._layer(self.panel, GtkLayerShell.Layer.TOP, (
            (GtkLayerShell.Edge.TOP, True), (GtkLayerShell.Edge.LEFT, True),
            (GtkLayerShell.Edge.RIGHT, True),
        ))
        GtkLayerShell.set_margin(self.panel, GtkLayerShell.Edge.LEFT, 12)
        GtkLayerShell.set_margin(self.panel, GtkLayerShell.Edge.RIGHT, 12)
        GtkLayerShell.set_margin(self.panel, GtkLayerShell.Edge.TOP, 8)
        GtkLayerShell.set_exclusive_zone(self.panel, 48)

        bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
        bar.get_style_context().add_class("nova-bar")
        brand = Gtk.Button()
        brand_label = Gtk.Label()
        brand_label.set_markup("<b>◈  NOVA</b>")
        brand_label.get_style_context().add_class("nova-brand")
        brand.add(brand_label)
        brand.set_tooltip_text("Abrir NOVA Launcher")
        brand.connect("clicked", lambda *_: self.toggle_launcher())
        bar.pack_start(brand, False, False, 0)

        self.context_label = Gtk.Label(label="Escritorio")
        self.context_label.get_style_context().add_class("nova-context")
        bar.pack_start(self.context_label, False, False, 4)
        spacer = Gtk.Box()
        bar.pack_start(spacer, True, True, 0)

        wifi = Gtk.Button(label="◉  Red")
        wifi.get_style_context().add_class("nova-status")
        wifi.connect("clicked", lambda *_: run_command("nm-connection-editor"))
        wifi.set_tooltip_text("Configuración de red")
        bar.pack_end(wifi, False, False, 0)

        audio = Gtk.Button(label="◖))")
        audio.get_style_context().add_class("nova-status")
        audio.connect("clicked", lambda *_: run_command("pavucontrol"))
        audio.set_tooltip_text("Sonido")
        bar.pack_end(audio, False, False, 0)

        self.clock = Gtk.Label()
        self.clock.get_style_context().add_class("nova-clock")
        bar.pack_end(self.clock, False, False, 4)

        menu = Gtk.Button(label="⌄")
        menu.get_style_context().add_class("nova-status")
        menu.set_tooltip_text("Centro rápido")
        menu.connect("clicked", self._show_quick_menu)
        bar.pack_end(menu, False, False, 0)
        self.panel.add(bar)
        self.panel.show_all()

    def _create_dock(self) -> None:
        self.dock = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
        self.dock.set_name("nova-dock")
        self.dock.get_style_context().add_class("nova-dock")
        self.dock.set_decorated(False)
        self.dock.set_app_paintable(True)
        self._layer(self.dock, GtkLayerShell.Layer.TOP, (
            (GtkLayerShell.Edge.BOTTOM, True), (GtkLayerShell.Edge.LEFT, True),
        ))
        self.dock.set_default_size(560, 78)
        display = Gdk.Display.get_default()
        monitor = display.get_primary_monitor() if display else None
        width = monitor.get_geometry().width if monitor else 1366
        GtkLayerShell.set_margin(self.dock, GtkLayerShell.Edge.LEFT, max(12, (width - 560) // 2))
        GtkLayerShell.set_margin(self.dock, GtkLayerShell.Edge.BOTTOM, 16)
        GtkLayerShell.set_exclusive_zone(self.dock, 0)

        capsule = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=5)
        capsule.get_style_context().add_class("nova-dock-surface")
        for icon, label, command in (
            ("system-file-manager", "NOVA Finder", "thunar"),
            ("firefox-esr", "NOVA Browser", "firefox-esr"),
            ("utilities-terminal", "Terminal", "foot"),
            ("preferences-system", "Ajustes", "nova-control-center"),
            ("system-software-install", "Aplicaciones", "nova-launcher"),
        ):
            button = Gtk.Button()
            image = Gtk.Image.new_from_icon_name(icon, Gtk.IconSize.DIALOG)
            image.set_pixel_size(42)
            button.add(image)
            button.set_tooltip_text(label)
            button.connect("clicked", lambda _button, cmd=command: run_command(cmd))
            capsule.pack_start(button, False, False, 0)
        self.dock.add(capsule)
        self.dock.show_all()

    def _refresh_clock(self) -> bool:
        if hasattr(self, "clock"):
            self.clock.set_text(datetime.now().strftime("%a %d %b   %H:%M"))
        return True

    def _show_quick_menu(self, button) -> None:
        menu = Gtk.Menu()
        menu.get_style_context().add_class("nova-menu")
        for label, command in (
            ("Wi-Fi y redes", "nm-connection-editor"),
            ("Sonido", "pavucontrol"),
            ("Archivos", "thunar"),
            ("Terminal", "foot"),
            ("Ajustes NOVA", "nova-control-center"),
            ("Bloquear sesión", "loginctl lock-session"),
            ("Cerrar sesión", "loginctl terminate-user " + os.environ.get("USER", "nova")),
        ):
            item = Gtk.MenuItem(label=label)
            item.connect("activate", lambda _item, cmd=command: run_command(cmd))
            menu.append(item)
        menu.show_all()
        menu.popup_at_widget(button, Gdk.Gravity.SOUTH_WEST, Gdk.Gravity.NORTH_WEST, None)

    def toggle_launcher(self, *_args) -> bool:
        if self.launcher and self.launcher.get_visible():
            self.launcher.hide()
        else:
            self._show_launcher()
        return True

    def _show_launcher(self) -> None:
        if self.launcher is None:
            self.launcher = Gtk.Window(type=Gtk.WindowType.TOPLEVEL)
            self.launcher.set_name("nova-launcher")
            self.launcher.get_style_context().add_class("nova-launcher")
            self.launcher.set_decorated(False)
            self.launcher.set_app_paintable(True)
            self._layer(self.launcher, GtkLayerShell.Layer.OVERLAY, (
                (GtkLayerShell.Edge.TOP, True), (GtkLayerShell.Edge.BOTTOM, True),
                (GtkLayerShell.Edge.LEFT, True), (GtkLayerShell.Edge.RIGHT, True),
            ), keyboard=True)
            self.launcher.connect("key-press-event", self._launcher_key)
            outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
            outer.set_halign(Gtk.Align.CENTER)
            outer.set_valign(Gtk.Align.CENTER)
            outer.set_size_request(930, 650)
            outer.get_style_context().add_class("nova-launcher-surface")
            heading = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
            title = Gtk.Label(label="NOVA")
            title.get_style_context().add_class("nova-title")
            title.set_xalign(0)
            subtitle = Gtk.Label(label="Todo lo que necesitas, en un solo lugar")
            subtitle.get_style_context().add_class("nova-subtitle")
            subtitle.set_xalign(0)
            title_box.pack_start(title, False, False, 0)
            title_box.pack_start(subtitle, False, False, 0)
            heading.pack_start(title_box, True, True, 0)
            close = Gtk.Button(label="Cerrar  ×")
            close.get_style_context().add_class("nova-launcher-close")
            close.connect("clicked", lambda *_: self.launcher.hide())
            heading.pack_end(close, False, False, 0)
            outer.pack_start(heading, False, False, 0)
            self.search = Gtk.SearchEntry()
            self.search.set_placeholder_text("Buscar aplicaciones…")
            self.search.get_style_context().add_class("nova-search")
            self.search.connect("search-changed", self._filter_apps)
            outer.pack_start(self.search, False, False, 0)
            scroll = Gtk.ScrolledWindow()
            scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
            scroll.set_overlay_scrolling(True)
            self.flow = Gtk.FlowBox()
            self.flow.set_selection_mode(Gtk.SelectionMode.NONE)
            self.flow.set_homogeneous(True)
            self.flow.set_filter_func(self._visible_app)
            self.flow.set_min_children_per_line(4)
            self.flow.set_max_children_per_line(7)
            self.flow.set_row_spacing(8)
            self.flow.set_column_spacing(8)
            for info in self.applications:
                self._add_app_tile(info)
            scroll.add(self.flow)
            outer.pack_start(scroll, True, True, 0)
            self.launcher.add(outer)
            self.launcher.show_all()
            self.search.grab_focus()
        else:
            self.launcher.show_all()
            self.search.set_text("")
            self.search.grab_focus()
        self.launcher.present()

    def _add_app_tile(self, info) -> None:
        tile = Gtk.Button()
        tile.get_style_context().add_class("nova-app")
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=7)
        icon = info.get_icon()
        image = Gtk.Image.new_from_gicon(icon, Gtk.IconSize.DIALOG) if icon else Gtk.Image.new_from_icon_name("application-x-executable", Gtk.IconSize.DIALOG)
        image.set_pixel_size(42)
        name = info.get_display_name() or info.get_name() or "Aplicación"
        label = Gtk.Label(label=name)
        label.set_ellipsize(Pango.EllipsizeMode.END)
        label.set_max_width_chars(17)
        box.pack_start(image, True, True, 0)
        box.pack_start(label, False, False, 0)
        tile.add(box)
        tile.app_info = info
        tile.search_text = name.casefold()
        tile.connect("clicked", self._launch_app, info)
        self.flow.add(tile)

    def _filter_apps(self, entry) -> None:
        self.query = entry.get_text().strip().casefold()
        self.flow.invalidate_filter()

    def _visible_app(self, child) -> bool:
        tile = child.get_child()
        return not self.query or self.query in getattr(tile, "search_text", "")

    def _launch_app(self, _button, info) -> None:
        try:
            info.launch([], None)
            self.launcher.hide()
        except GLib.Error as exc:
            print(f"NOVA Launcher: {exc}", file=sys.stderr)

    def _launcher_key(self, _window, event) -> bool:
        if event.keyval == Gdk.KEY_Escape:
            self.launcher.hide()
            return True
        return False

    def _quit(self, *_args) -> bool:
        try:
            PID_FILE.unlink(missing_ok=True)
        except OSError:
            pass
        Gtk.main_quit()
        return False

def main() -> int:
    if "--toggle-launcher" in sys.argv:
        try:
            pid = int(PID_FILE.read_text(encoding="ascii").strip())
            os.kill(pid, signal.SIGUSR1)
            return 0
        except (OSError, ValueError):
            print("NOVA Shell no está activo todavía.", file=sys.stderr)
            return 1
    try:
        NovaShell()
        Gtk.main()
        return 0
    except Exception as exc:
        print(f"NOVA Shell no pudo arrancar: {exc}", file=sys.stderr)
        return 1

if __name__ == "__main__":
    raise SystemExit(main())
