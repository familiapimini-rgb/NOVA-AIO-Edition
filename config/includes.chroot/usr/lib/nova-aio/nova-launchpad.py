#!/usr/bin/env python3
"""NOVA Launchpad: macOS-inspired application grid for XFCE."""
from __future__ import annotations

import os
import sys
from dataclasses import dataclass

import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gio, Gtk, Gdk, GLib, Pango  # noqa: E402


CSS = b"""
window.nova-launchpad {
  background-color: rgba(10, 17, 32, 0.48);
  border: 1px solid rgba(225, 240, 255, 0.20);
  color: #f4f7ff;
  border: 0;
  border-radius: 0;
}
.nova-title { color: #f8fbff; font-size: 22px; font-weight: 700; }
.nova-subtitle { color: rgba(225, 237, 255, 0.65); font-size: 11px; }
.nova-search {
  color: #f7faff;
  background: rgba(255,255,255,0.13);
  border: 1px solid rgba(255,255,255,0.18);
  border-radius: 16px;
  padding: 10px 14px;
  min-height: 24px;
}
.nova-search:focus { border-color: rgba(115,174,255,0.9); }
.nova-category {
  color: rgba(236,244,255,0.78);
  background: rgba(255,255,255,0.09);
  border: 1px solid rgba(255,255,255,0.10);
  border-radius: 14px;
  padding: 7px 12px;
}
.nova-category:checked {
  color: white;
  background: rgba(76,137,220,0.56);
  border-color: rgba(164,203,255,0.55);
}
.nova-app-tile {
  color: #f4f7ff;
  background: transparent;
  border: 1px solid transparent;
  border-radius: 18px;
  padding: 12px 8px;
  min-width: 112px;
  min-height: 112px;
}
.nova-app-tile:hover, .nova-app-tile:focus {
  background: rgba(255,255,255,0.12);
  border-color: rgba(220,238,255,0.22);
}
.nova-app-name { color: #f7faff; font-size: 11px; }
.nova-close {
  color: rgba(255,255,255,0.8);
  background: rgba(255,255,255,0.09);
  border: 1px solid rgba(255,255,255,0.14);
  border-radius: 14px;
  padding: 6px 12px;
}
scrollbar slider { background: rgba(210,230,255,0.34); border-radius: 8px; }
"""

CATEGORY_MAP = {
    "Internet": ("Network",),
    "Productividad": ("Office", "Development"),
    "Multimedia": ("AudioVideo",),
    "Gráficos": ("Graphics",),
    "Juegos": ("Game",),
    "Sistema": ("System", "Settings"),
    "Utilidades": ("Utility", "Accessories"),
}
CATEGORIES = ("Todo", "Productividad", "Internet", "Multimedia", "Gráficos", "Juegos", "Sistema", "Utilidades")


@dataclass
class AppItem:
    info: Gio.AppInfo
    name: str
    search: str
    categories: tuple[str, ...]


def _desktop_apps() -> list[AppItem]:
    found: dict[str, AppItem] = {}
    for info in Gio.AppInfo.get_all():
        try:
            if not info.should_show():
                continue
            app_id = info.get_id() or info.get_name()
            if not app_id or app_id in found:
                continue
            name = info.get_display_name() or info.get_name() or app_id
            get_string = getattr(info, "get_string", None)
            categories_raw = get_string("Categories") if callable(get_string) else ""
            categories = tuple((categories_raw or "").split(";"))
            description = info.get_description() or ""
            found[app_id] = AppItem(
                info=info,
                name=name,
                search=f"{name} {app_id} {description} {' '.join(categories)}".casefold(),
                categories=categories,
            )
        except Exception:
            continue
    return sorted(found.values(), key=lambda item: item.name.casefold())


class Launchpad(Gtk.Window):
    def __init__(self) -> None:
        super().__init__(title="Launchpad NOVA")
        self.set_name("nova-launchpad")
        self.get_style_context().add_class("nova-launchpad")
        self.set_decorated(False)
        self.set_resizable(True)
        self.set_decorated(False)
        self.set_keep_above(True)
        self.set_type_hint(Gdk.WindowTypeHint.DIALOG)
        self.set_border_width(56)
        screen = self.get_screen()
        if screen is not None and screen.get_rgba_visual() is not None:
            self.set_visual(screen.get_rgba_visual())
            self.set_app_paintable(True)
        self.apps = _desktop_apps()
        self.current_category = "Todo"

        provider = Gtk.CssProvider()
        provider.load_from_data(CSS)
        Gtk.StyleContext.add_provider_for_screen(
            Gdk.Screen.get_default(), provider, Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION
        )

        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        self.add(outer)

        header = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        title = Gtk.Label(label="Launchpad")
        title.get_style_context().add_class("nova-title")
        title.set_xalign(0)
        subtitle = Gtk.Label(label="Tus aplicaciones, en un solo lugar")
        subtitle.get_style_context().add_class("nova-subtitle")
        subtitle.set_xalign(0)
        title_box.pack_start(title, False, False, 0)
        title_box.pack_start(subtitle, False, False, 0)
        header.pack_start(title_box, True, True, 0)

        close = Gtk.Button(label="Cerrar  ×")
        close.get_style_context().add_class("nova-close")
        close.connect("clicked", lambda *_: self.close())
        header.pack_end(close, False, False, 0)
        outer.pack_start(header, False, False, 0)

        self.search_entry = Gtk.SearchEntry()
        self.search_entry.set_placeholder_text("Buscar aplicaciones…")
        self.search_entry.get_style_context().add_class("nova-search")
        self.search_entry.connect("search-changed", self._refresh)
        outer.pack_start(self.search_entry, False, False, 0)

        category_row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=7)
        self.category_buttons: dict[str, Gtk.ToggleButton] = {}
        for category in CATEGORIES:
            button = Gtk.ToggleButton(label=category)
            button.get_style_context().add_class("nova-category")
            button.set_active(category == "Todo")
            button.connect("toggled", self._category_changed, category)
            self.category_buttons[category] = button
            category_row.pack_start(button, False, False, 0)
        outer.pack_start(category_row, False, False, 0)

        scroll = Gtk.ScrolledWindow()
        scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        scroll.set_overlay_scrolling(True)
        self.flow = Gtk.FlowBox()
        self.flow.set_selection_mode(Gtk.SelectionMode.NONE)
        self.flow.set_homogeneous(True)
        self.flow.set_min_children_per_line(4)
        self.flow.set_max_children_per_line(8)
        self.flow.set_row_spacing(12)
        self.flow.set_column_spacing(12)
        self.flow.set_activate_on_single_click(True)
        scroll.add(self.flow)
        outer.pack_start(scroll, True, True, 0)

        footer = Gtk.Label(label=f"{len(self.apps)} aplicaciones disponibles  ·  Escribe para filtrar  ·  Esc para cerrar")
        footer.get_style_context().add_class("nova-subtitle")
        footer.set_xalign(0)
        outer.pack_end(footer, False, False, 0)

        self._populate()
        self.connect("key-press-event", self._key_pressed)
        self.connect("focus-out-event", self._focus_out)
        GLib.idle_add(self.search_entry.grab_focus)

    def _populate(self) -> None:
        for child in self.flow.get_children():
            self.flow.remove(child)
        for item in self.apps:
            tile = Gtk.Button()
            tile.set_relief(Gtk.ReliefStyle.NONE)
            tile.get_style_context().add_class("nova-app-tile")
            tile._nova_search = item.search  # type: ignore[attr-defined]
            tile._nova_categories = item.categories  # type: ignore[attr-defined]
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=9)
            icon = item.info.get_icon()
            image = Gtk.Image.new_from_gicon(icon, Gtk.IconSize.DIALOG) if icon else Gtk.Image.new_from_icon_name("application-x-executable", Gtk.IconSize.DIALOG)
            image.set_pixel_size(58)
            label = Gtk.Label(label=item.name)
            label.set_max_width_chars(17)
            label.set_ellipsize(Pango.EllipsizeMode.END)
            label.get_style_context().add_class("nova-app-name")
            box.pack_start(image, True, True, 0)
            box.pack_start(label, False, False, 0)
            tile.add(box)
            tile.set_tooltip_text(item.info.get_description() or item.name)
            tile.connect("clicked", self._launch, item)
            self.flow.add(tile)
        self.flow.show_all()

    def _category_changed(self, button: Gtk.ToggleButton, category: str) -> None:
        if not button.get_active():
            return
        self.current_category = category
        for name, other in self.category_buttons.items():
            if name != category and other.get_active():
                other.set_active(False)
        self._refresh()

    def _refresh(self, *_args) -> None:
        query = self.search_entry.get_text().strip().casefold()
        required = CATEGORY_MAP.get(self.current_category, ())
        for child in self.flow.get_children():
            button = child.get_child()
            searchable = getattr(button, "_nova_search", "")
            app_categories = getattr(button, "_nova_categories", ())
            matches_query = not query or query in searchable
            matches_category = not required or any(value in app_categories for value in required)
            child.set_visible(matches_query and matches_category)
        self.flow.invalidate_filter()

    def _launch(self, _button: Gtk.Button, item: AppItem) -> None:
        try:
            item.info.launch([], None)
            self.close()
        except GLib.Error as exc:
            dialog = Gtk.MessageDialog(
                transient_for=self, flags=Gtk.DialogFlags.MODAL,
                message_type=Gtk.MessageType.ERROR, buttons=Gtk.ButtonsType.CLOSE,
                text=f"No se pudo abrir {item.name}",
            )
            dialog.format_secondary_text(str(exc))
            dialog.run()
            dialog.destroy()

    def _key_pressed(self, _widget, event) -> bool:
        if event.keyval == Gdk.KEY_Escape:
            self.close()
            return True
        return False

    def _focus_out(self, *_args) -> bool:
        # Keep the overlay open when focus moves to child widgets.
        return False


def main() -> int:
    if not os.environ.get("DISPLAY") and not os.environ.get("WAYLAND_DISPLAY"):
        print("NOVA Launchpad necesita una sesión gráfica.", file=sys.stderr)
        return 2
    window = Launchpad()
    window.connect("destroy", Gtk.main_quit)
    window.fullscreen()
    window.show_all()
    Gtk.main()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
