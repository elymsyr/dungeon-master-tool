"""Draws the newsletter badge, transparent, in the style of tool/badge_github.py:
  herald.webp — a rolled parchment scroll tied shut with a red wax seal (newsletter subscriber)
Usage: python3 tool/badge_newsletter.py <out_dir>"""
import math, sys
from PIL import Image, ImageDraw

S = 4  # supersample
W = 256 * S
c = W / 2

img = Image.new('RGBA', (W, W), (0, 0, 0, 0))
d = ImageDraw.Draw(img)

# parchment sheet between two rolls
top, bot, hw = W * 0.14, W * 0.86, W * 0.30
d.rectangle([c - hw, top, c + hw, bot], fill='#E9D3A0')
d.rectangle([c - hw, top, c - hw * 0.35, bot], fill='#F3E2B8')               # lit side
d.rectangle([c + hw * 0.55, top, c + hw, bot], fill='#D2B57C')                # shade
for k in range(5):                                                            # writing lines
    y = W * (0.26 + k * 0.075)
    d.line([(c - hw * 0.70, y), (c + hw * (0.70 if k % 2 else 0.45), y)], fill='#8A6A3A', width=int(W * 0.012))
d.rectangle([c - hw, top, c + hw, bot], outline='#6B4A1E', width=int(W * 0.014))

# rolls: wooden-knobbed cylinders at top and bottom
for y in (top, bot):
    rh = W * 0.065
    d.rounded_rectangle([c - hw * 1.12, y - rh, c + hw * 1.12, y + rh], radius=rh, fill='#D9BE84', outline='#6B4A1E', width=int(W * 0.014))
    d.line([(c - hw * 1.05, y - rh * 0.35), (c + hw * 1.05, y - rh * 0.35)], fill='#F6E8C4', width=int(W * 0.012))
    for x in (c - hw * 1.22, c + hw * 1.22):                                  # knobs
        kr = W * 0.05
        d.ellipse([x - kr, y - kr, x + kr, y + kr], fill='#7A4E2A', outline='#3E2510', width=int(W * 0.012))

# ribbon across the middle + wax seal
sy = W * 0.62
d.polygon([(c - W * 0.10, sy), (c - W * 0.16, sy + W * 0.26), (c - W * 0.10, sy + W * 0.22), (c - W * 0.05, sy + W * 0.27)], fill='#8E1B1B')
d.polygon([(c + W * 0.10, sy), (c + W * 0.16, sy + W * 0.26), (c + W * 0.10, sy + W * 0.22), (c + W * 0.05, sy + W * 0.27)], fill='#6E1212')
sr = W * 0.13
blob = [(c + sr * (1 + 0.08 * ((k % 2) * 2 - 1)) * math.cos(k * 0.5236),
         sy + sr * (1 + 0.08 * ((k % 2) * 2 - 1)) * math.sin(k * 0.5236)) for k in range(12)]
d.polygon(blob, fill='#B3261E', outline='#5A0E0A')
d.ellipse([c - sr * 0.70, sy - sr * 0.70, c + sr * 0.70, sy + sr * 0.70], fill='#9C1F18', outline='#E06A55', width=int(W * 0.01))
# embossed quill on the seal
d.line([(c - sr * 0.40, sy + sr * 0.42), (c + sr * 0.38, sy - sr * 0.40)], fill='#F0A08F', width=int(W * 0.016))
d.polygon([(c + sr * 0.38, sy - sr * 0.40), (c - sr * 0.05, sy - sr * 0.12), (c + sr * 0.10, sy + sr * 0.05)], fill='#F0A08F')

img = img.resize((256, 256), Image.LANCZOS)
img = img.crop(img.getbbox())
img.save(f'{sys.argv[1]}/herald.webp', 'WEBP', lossless=True)
print('herald', img.size)
