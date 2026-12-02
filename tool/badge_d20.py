"""Draws the Patreon member badge (assets/badges/member.webp): a flat d20, transparent. Usage: python3 tool/badge_d20.py <out.webp>"""
import math, sys
from PIL import Image, ImageDraw, ImageFont

S = 4  # supersample
W = 256 * S
c = W / 2
r = W * 0.47
hexv = [(c + r * math.cos(math.radians(a)), c + r * math.sin(math.radians(a)))
        for a in (-90, -30, 30, 90, 150, 210)]  # top, ur, lr, bottom, ll, ul
top, ur, lr, bot, ll, ul = hexv
t = r * 0.56
tri_top = (c, c - t)
tri_l = (c - t * math.sin(math.radians(60)), c + t * 0.5)
tri_r = (c + t * math.sin(math.radians(60)), c + t * 0.5)

img = Image.new('RGBA', (W, W), (0, 0, 0, 0))
d = ImageDraw.Draw(img)
faces = [  # (polygon, fill): lit from the upper left
    ([top, ul, tri_top], '#7FB6E0'), ([top, tri_top, ur], '#5E9CCB'),
    ([ul, tri_l, tri_top], '#6FA9D6'), ([ur, tri_top, tri_r], '#4A86B5'),
    ([ul, ll, tri_l], '#5E9CCB'), ([ur, tri_r, lr], '#3B729E'),
    ([ll, bot, tri_l], '#4A86B5'), ([lr, tri_r, bot], '#2F5F86'),
    ([tri_l, bot, tri_r], '#3B729E'), ([tri_top, tri_l, tri_r], '#8DC3EA'),
]
for poly, fill in faces:
    d.polygon(poly, fill=fill)
edge = '#1D3F5C'
lw = int(W * 0.022)
for a, b in [(top, tri_top), (ul, tri_top), (ur, tri_top), (ul, tri_l), (ll, tri_l), (bot, tri_l),
             (ur, tri_r), (lr, tri_r), (bot, tri_r), (tri_top, tri_l), (tri_l, tri_r), (tri_r, tri_top)]:
    d.line([a, b], fill=edge, width=lw)
d.line(hexv + [hexv[0]], fill=edge, width=int(lw * 1.6), joint='curve')

font = ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSerif-Bold.ttf', int(t * 0.62))
d.text((c, c + t * 0.12), '20', font=font, fill='#FFFFFF', anchor='mm',
       stroke_width=int(W * 0.006), stroke_fill=edge)

img = img.resize((256, 256), Image.LANCZOS)
img = img.crop(img.getbbox())
img.save(sys.argv[1], 'WEBP', lossless=True)
print(img.size)
