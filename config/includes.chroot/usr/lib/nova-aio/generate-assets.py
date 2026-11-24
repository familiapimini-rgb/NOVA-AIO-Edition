#!/usr/bin/env python3
"""Genera arte original de arranque NOVAOS y un tono de inicio propio."""
import math
import os
import struct
import wave
from PIL import Image, ImageDraw, ImageFont

theme_dir = "/usr/share/plymouth/themes/novaos"
sound_dir = "/usr/share/sounds/novaos"
os.makedirs(theme_dir, exist_ok=True)
os.makedirs(sound_dir, exist_ok=True)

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
tw, th = box[2]-box[0], box[3]-box[1]
draw.text(((n-tw)//2-box[0], (n-th)//2-box[1]-7), "N", font=font, fill=(245,252,255,255))
im.save(os.path.join(theme_dir, "watermark.png"), optimize=True)

# Firma sonora NOVA original de 720 ms y volumen bajo (no usa sonido de Apple).
rate = 44100
notes = [(659.25, 0.00, 0.28), (880.00, 0.20, 0.50), (987.77, 0.43, 0.27)]
samples = []
for i in range(int(rate*0.72)):
    t = i/rate
    value = 0.0
    for freq, start, length in notes:
        local = t-start
        if 0 <= local <= length:
            env = min(1.0, local/0.035) * min(1.0, max(0.0, (length-local)/0.08))
            value += 0.11*env*(math.sin(2*math.pi*freq*local)+0.16*math.sin(2*math.pi*freq*2*local))
    samples.append(struct.pack("<h", int(max(-0.25, min(0.25, value))*32767)))
with wave.open(os.path.join(sound_dir, "startup-chime.wav"), "wb") as wav:
    wav.setnchannels(1)
    wav.setsampwidth(2)
    wav.setframerate(rate)
    wav.writeframes(b"".join(samples))
print("Assets originales NOVAOS generados.")
