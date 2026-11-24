#!/usr/bin/env python3
"""Genera arte NOVAOS original, progreso real de Plymouth y tono de inicio."""
import glob
import math
import os
import struct
import wave
from PIL import Image, ImageDraw, ImageFont

THEME_DIR = os.environ.get("NOVA_PLYMOUTH_DIR", "/usr/share/plymouth/themes/novaos")
SOUND_DIR = os.environ.get("NOVA_SOUND_DIR", "/usr/share/sounds/novaos")
os.makedirs(THEME_DIR, exist_ok=True)
os.makedirs(SOUND_DIR, exist_ok=True)

# Remove obsolete spinner frames: they would occupy the same coordinates as
# the progress strip in Plymouth's two-step plugin.
for obsolete in glob.glob(os.path.join(THEME_DIR, "throbber-*.png")):
    os.remove(obsolete)

# Centered NOVA boot mark, using original artwork rather than Apple assets.
n = 512
im = Image.new("RGBA", (n, n), (0, 0, 0, 0))
draw = ImageDraw.Draw(im)
draw.rounded_rectangle((30, 30, 482, 482), radius=138,
                       fill=(11, 31, 64, 245), outline=(180, 225, 255, 180), width=7)
pixels = im.load()
for y in range(48, 464):
    for x in range(48, 464):
        if (x - 256) ** 2 + (y - 256) ** 2 < 190 ** 2:
            t = (x + y) / 928.0
            pixels[x, y] = (int(75 + 62*t), int(151 + 48*t), 255, 255)
draw.rounded_rectangle((50, 50, 462, 462), radius=120,
                       outline=(230, 247, 255, 100), width=3)
font_path = "/usr/share/fonts/truetype/inter/Inter-ExtraBold.ttf"
if not os.path.exists(font_path):
    font_path = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"
font = ImageFont.truetype(font_path, 265) if os.path.exists(font_path) else ImageFont.load_default()
box = draw.textbbox((0, 0), "N", font=font)
tw, th = box[2] - box[0], box[3] - box[1]
draw.text(((n-tw)//2-box[0], (n-th)//2-box[1]-7), "N", font=font,
          fill=(245, 252, 255, 255))
im.save(os.path.join(THEME_DIR, "watermark.png"), optimize=True)

# Generate Calamares brand art only when the build hook provides its target
# directory. The installer uses NOVA artwork without borrowing Apple assets.
CALAMARES_DIR = os.environ.get("NOVA_CALAMARES_DIR", "")
if CALAMARES_DIR:
    os.makedirs(CALAMARES_DIR, exist_ok=True)
    im.save(os.path.join(CALAMARES_DIR, "nova-mark.png"), optimize=True)

    welcome = Image.new("RGBA", (720, 300), (12, 23, 42, 255))
    welcome_draw = ImageDraw.Draw(welcome)
    for y in range(300):
        t = y / 299.0
        color = (int(11 + 10*t), int(23 + 17*t), int(43 + 37*t), 255)
        welcome_draw.line((0, y, 719, y), fill=color)
    welcome_mark = im.resize((205, 205), Image.Resampling.LANCZOS)
    welcome.alpha_composite(welcome_mark, (34, 47))
    title_font_path = font_path if os.path.exists(font_path) else None
    title_font = ImageFont.truetype(title_font_path, 40) if title_font_path else ImageFont.load_default()
    subtitle_font = ImageFont.truetype(title_font_path, 21) if title_font_path else ImageFont.load_default()
    welcome_draw = ImageDraw.Draw(welcome)
    welcome_draw.text((270, 104), "NOVA AIO Edition", font=title_font, fill=(245, 250, 255, 255))
    welcome_draw.text((272, 164), "Una instalación preparada para tu equipo", font=subtitle_font,
                      fill=(181, 204, 232, 255))
    welcome.save(os.path.join(CALAMARES_DIR, "welcome.png"), optimize=True)

# Plymouth's two-step engine does not read ProgressBarWidth/Height from the
# theme file. It reads progress-*.png frames, selecting one by boot progress.
# These 101 fixed-size transparent frames create a genuine, centered fill bar.
bar_width, bar_height, frame_count = 420, 8, 101
track = (35, 53, 82, 235)
for frame in range(frame_count):
    canvas = Image.new("RGBA", (bar_width, bar_height), (0, 0, 0, 0))
    pen = ImageDraw.Draw(canvas)
    pen.rounded_rectangle((0, 0, bar_width - 1, bar_height - 1),
                          radius=bar_height // 2, fill=track)
    fill = round((bar_width - 1) * frame / (frame_count - 1))
    if fill > 1:
        pen.rounded_rectangle((0, 0, fill, bar_height - 1),
                              radius=bar_height // 2, fill=(116, 183, 255, 255))
        if fill > 8:
            pen.line((4, 2, fill - 4, 2), fill=(220, 240, 255, 105), width=1)
    canvas.save(os.path.join(THEME_DIR, f"progress-{frame:04d}.png"), optimize=True)

# Small NOVA end/reveal sequence used when Plymouth switches boot phases.
for frame in range(12):
    canvas = Image.new("RGBA", (256, 256), (0, 0, 0, 0))
    reveal = ImageDraw.Draw(canvas)
    progress = (frame + 1) / 12.0
    radius = 67 + int(16 * progress)
    alpha = int(55 + 150 * progress)
    reveal.ellipse((128-radius, 128-radius, 128+radius, 128+radius),
                   outline=(125, 197, 255, alpha), width=3)
    canvas.save(os.path.join(THEME_DIR, f"animation-{frame+1:04d}.png"), optimize=True)

# Original 720 ms startup chime; it does not use Apple's startup sound.
rate = 44100
notes = [(659.25, 0.00, 0.28), (880.00, 0.20, 0.50), (987.77, 0.43, 0.27)]
samples = []
for i in range(int(rate * 0.72)):
    t = i / rate
    value = 0.0
    for freq, start, length in notes:
        local = t - start
        if 0 <= local <= length:
            env = min(1.0, local / 0.035) * min(1.0, max(0.0, (length - local) / 0.08))
            value += 0.11 * env * (math.sin(2 * math.pi * freq * local) +
                                   0.16 * math.sin(2 * math.pi * freq * 2 * local))
    samples.append(struct.pack("<h", int(max(-0.25, min(0.25, value)) * 32767)))
with wave.open(os.path.join(SOUND_DIR, "startup-chime.wav"), "wb") as wav:
    wav.setnchannels(1)
    wav.setsampwidth(2)
    wav.setframerate(rate)
    wav.writeframes(b"".join(samples))

print(f"Original NOVA assets and {frame_count} real Plymouth progress frames generated.")
