#!/usr/bin/env python3
from PIL import Image, ImageDraw, ImageFont
import math, os, struct, wave
root = "/workspace/nova-cachyos"
brand = root + "/airootfs/usr/share/calamares/branding/novaos"
os.makedirs(brand, exist_ok=True)

def draw_logo(size, output):
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle((size*.06, size*.06, size*.94, size*.94),
                           radius=int(size*.23), fill=(18,39,75,255),
                           outline=(213,234,255,110), width=max(2,size//90))
    x0, y0, x1, y1 = size*.28, size*.27, size*.72, size*.73
    points = [
        (x0,y0),(x0+size*.10,y0),(x1,y1-size*.10),(x1,y0),
        (x1+size*.09,y0),(x1+size*.09,y1),(x1-size*.10,y1),
        (x0+size*.09,y0+size*.10),(x0+size*.09,y1),(x0,y1)
    ]
    draw.polygon(points, fill=(138,207,255,255))
    draw.ellipse((size*.69,size*.18,size*.77,size*.26),fill=(199,246,255,255))
    image.save(output)

draw_logo(512, brand + "/logo.png")
draw_logo(256, brand + "/icon.png")
welcome = Image.new("RGB", (900, 420), (11,18,36))
draw = ImageDraw.Draw(welcome)
logo_path = "/tmp/nova-logo.png"
draw_logo(256, logo_path)
logo = Image.open(logo_path).resize((240,240))
welcome.paste(logo, (330, 25), logo)
try:
    font = ImageFont.truetype("/usr/share/fonts/TTF/Inter-Regular.ttf", 46)
except OSError:
    font = ImageFont.load_default()
draw.text((450, 335), "NOVAOS", font=font, fill=(237,245,255), anchor="mm")
welcome.save(brand + "/welcome.png")

sound = root + "/rootfs/usr/share/sounds/novaos-startup.wav"
os.makedirs(os.path.dirname(sound), exist_ok=True)
sample_rate = 22050
frames = []
for frequency in (523.25, 659.25, 783.99):
    length = int(sample_rate * 0.13)
    for index in range(length):
        envelope = min(1.0, index/(sample_rate*0.008), (length-index)/(sample_rate*0.025))
        sample = int(7000 * envelope * math.sin(2*math.pi*frequency*index/sample_rate))
        frames.append(struct.pack("<h", sample))
with wave.open(sound, "wb") as wav:
    wav.setnchannels(1)
    wav.setsampwidth(2)
    wav.setframerate(sample_rate)
    wav.writeframes(b"".join(frames))
