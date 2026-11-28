#!/usr/bin/env python3
"""NOVA Effects: choose a hardware-aware desktop effects profile."""
from pathlib import Path
import shutil
import subprocess
import sys

import gi
gi.require_version("Gtk", "3.0")
from gi.repository import Gtk

CONFIG_DIR = Path.home() / ".config" / "nova-aio"
PROFILE_FILE = CONFIG_DIR / "effects-profile"
COMPOSITOR = "/usr/lib/nova-aio/nova-compositor"

PROFILES = [
    ("auto", "Automático", "Cristal ligero con GLX acelerado desde 4 GiB; Equilibrado entre 3 y 4 GiB; Compatibilidad en equipos modestos."),
    ("glass", "Cristal", "Dock y superficies translúcidas con desenfoque sutil de bajo coste. Requiere GLX acelerado y al menos 4 GiB."),
    ("balanced", "Equilibrado", "Transparencia NOVA sin desenfoque; reduce el trabajo de la GPU."),
    ("legacy", "Compatibilidad", "XRender o composición nativa XFWM, sin desenfoque de fondo."),
]


class EffectsWindow(Gtk.Window):
    def __init__(self):
        super().__init__(title="NOVA Effects")
        self.set_default_size(680, 560)
        self.set_resizable(False)
        self.set_border_width(22)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        self.add(root)

        header = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        title = Gtk.Label()
        title.set_markup("<span size='xx-large' weight='bold'>NOVA Effects</span>")
        title.set_xalign(0)
        subtitle = Gtk.Label(label="Apariencia adaptable al hardware, sin sacrificar compatibilidad.")
        subtitle.set_xalign(0)
        subtitle.set_line_wrap(True)
        subtitle.get_style_context().add_class("dim-label")
        header.pack_start(title, False, False, 0)
        header.pack_start(subtitle, False, False, 0)
        root.pack_start(header, False, False, 0)

        current = self._read_profile()
        self.buttons = {}
        group = None
        for key, name, description in PROFILES:
            frame = Gtk.Frame()
            frame.set_shadow_type(Gtk.ShadowType.IN)
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
            row.set_border_width(12)
            radio = Gtk.RadioButton.new_with_label_from_widget(group, name)
            if group is None:
                group = radio
            radio.set_mode(False)
            radio.set_valign(Gtk.Align.CENTER)
            if key == current:
                radio.set_active(True)
            self.buttons[key] = radio

            texts = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
            name_label = Gtk.Label()
            name_label.set_markup(f"<b>{name}</b>")
            name_label.set_xalign(0)
            desc_label = Gtk.Label(label=description)
            desc_label.set_xalign(0)
            desc_label.set_line_wrap(True)
            desc_label.set_max_width_chars(76)
            desc_label.get_style_context().add_class("dim-label")
            texts.pack_start(name_label, False, False, 0)
            texts.pack_start(desc_label, False, False, 0)
            row.pack_start(radio, False, False, 0)
            row.pack_start(texts, True, True, 0)
            frame.add(row)
            root.pack_start(frame, False, False, 0)

        self.magic_available = (
            shutil.which("compiz") is not None
            and shutil.which("gtk-window-decorator") is not None
            and (CONFIG_DIR / "magic-lamp-ready").is_file()
        )
        if self.magic_available:
            frame = Gtk.Frame()
            frame.set_shadow_type(Gtk.ShadowType.IN)
            row = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
            row.set_border_width(12)
            radio = Gtk.RadioButton.new_with_label_from_widget(group, "Magic Lamp")
            radio.set_mode(False)
            if current == "magic-lamp":
                radio.set_active(True)
            self.buttons["magic-lamp"] = radio
            texts = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=3)
            desc = Gtk.Label(label="Animación Compiz opcional. Puede consumir más recursos y sustituye el gestor de ventanas XFWM.")
            desc.set_xalign(0)
            desc.set_line_wrap(True)
            desc.get_style_context().add_class("dim-label")
            texts.pack_start(desc, False, False, 0)
            row.pack_start(radio, False, False, 0)
            row.pack_start(texts, True, True, 0)
            frame.add(row)
            root.pack_start(frame, False, False, 0)

        note = Gtk.Label(label="Automático activa Cristal ligero solo con GLX acelerado y al menos 4 GiB de RAM; en equipos más modestos reduce los efectos. Los controladores y servicios de hardware no se eliminan.")
        note.set_xalign(0)
        note.set_line_wrap(True)
        note.get_style_context().add_class("dim-label")
        root.pack_start(note, True, True, 0)

        self.status = Gtk.Label(label=f"Perfil guardado: {current}")
        self.status.set_xalign(0)
        root.pack_start(self.status, False, False, 0)

        actions = Gtk.ButtonBox(orientation=Gtk.Orientation.HORIZONTAL)
        actions.set_layout(Gtk.ButtonBoxStyle.END)
        actions.set_spacing(8)
        close_button = Gtk.Button(label="Cerrar")
        close_button.connect("clicked", lambda *_: self.destroy())
        apply_button = Gtk.Button(label="Aplicar perfil")
        apply_button.get_style_context().add_class("suggested-action")
        apply_button.connect("clicked", self._apply)
        actions.add(close_button)
        actions.add(apply_button)
        root.pack_end(actions, False, False, 0)

    @staticmethod
    def _read_profile():
        try:
            value = PROFILE_FILE.read_text(encoding="utf-8").strip()
        except OSError:
            value = "auto"
        allowed = {item[0] for item in PROFILES} | {"magic-lamp"}
        return value if value in allowed else "auto"

    def _apply(self, *_args):
        selected = next((key for key, radio in self.buttons.items() if radio.get_active()), "auto")
        CONFIG_DIR.mkdir(parents=True, exist_ok=True)
        temporary = PROFILE_FILE.with_suffix(".tmp")
        try:
            temporary.write_text(selected + "\n", encoding="ascii")
            temporary.chmod(0o600)
            temporary.replace(PROFILE_FILE)
            result = subprocess.run(
                [COMPOSITOR, "--profile", selected],
                stdout=subprocess.PIPE,
                stderr=subprocess.STDOUT,
                text=True,
                errors="replace",
                timeout=20,
                check=False,
            )
        except (OSError, subprocess.TimeoutExpired) as exc:
            self.status.set_text(f"No se pudo aplicar el perfil: {exc}")
            return
        output = result.stdout.strip().splitlines()
        message = output[-1] if output else f"Perfil {selected} solicitado."
        self.status.set_text(message if result.returncode == 0 else f"Error al aplicar: {message}")


def main():
    if not (Path("/usr/bin/xfconf-query").exists() or Path("/usr/bin/picom").exists()):
        print("NOVA Effects necesita un escritorio compatible.", file=sys.stderr)
        return 2
    window = EffectsWindow()
    window.connect("destroy", Gtk.main_quit)
    window.show_all()
    Gtk.main()
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
