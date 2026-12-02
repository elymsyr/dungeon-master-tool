"""Draws the GitHub badges, transparent, fantasy RPG objects carrying a GitHub sign:
  stargazer.webp   — a celestial astrolabe medallion with a gold star (starred the repo)
  pathfinder.webp  — a runestone with the git-fork glyph carved and glowing (forked it)
  contributor.webp — a heraldic shield and sword bearing the closed-issue seal (2+ issues done)
Usage: python3 tool/badge_github.py <out_dir>"""
import math, sys
from PIL import Image, ImageDraw, ImageFilter

S = 4  # supersample
W = 256 * S
c = W / 2


def new():
    img = Image.new('RGBA', (W, W), (0, 0, 0, 0))
    return img, ImageDraw.Draw(img)


def save(img, name):
    img = img.resize((256, 256), Image.LANCZOS)
    img = img.crop(img.getbbox())
    img.save(f'{sys.argv[1]}/{name}.webp', 'WEBP', lossless=True)
    print(name, img.size)


def star(cx, cy, ro, ri, rot=-90):
    return [(cx + (ro if k % 2 == 0 else ri) * math.cos(math.radians(rot + 36 * k)),
             cy + (ro if k % 2 == 0 else ri) * math.sin(math.radians(rot + 36 * k))) for k in range(10)]


def glow(img, draw_fn, radius):
    """Draws [draw_fn] on its own layer, blurs a copy behind it."""
    layer = Image.new('RGBA', img.size, (0, 0, 0, 0))
    draw_fn(ImageDraw.Draw(layer))
    halo = layer.filter(ImageFilter.GaussianBlur(radius))
    img.alpha_composite(halo)
    img.alpha_composite(halo)
    img.alpha_composite(layer)


# ── Stargazer: astrolabe medallion ──
img, d = new()
R = W * 0.47
d.ellipse([c - R, c - R, c + R, c + R], fill='#7A4E0C')                      # outer edge
d.ellipse([c - R * 0.93, c - R * 0.93, c + R * 0.93, c + R * 0.93], fill='#E3A83A')  # gold rim
d.ellipse([c - R * 0.86, c - R * 0.86, c + R * 0.86, c + R * 0.86], fill='#7A4E0C')
d.ellipse([c - R * 0.82, c - R * 0.82, c + R * 0.82, c + R * 0.82], fill='#1B2350')  # night sky
for k in range(24):                                                           # astrolabe ticks
    a = math.radians(k * 15)
    r0 = R * (0.70 if k % 6 == 0 else 0.75)
    d.line([(c + r0 * math.cos(a), c + r0 * math.sin(a)),
            (c + R * 0.80 * math.cos(a), c + R * 0.80 * math.sin(a))],
           fill='#C9A75A', width=int(W * (0.012 if k % 6 else 0.02)))
d.ellipse([c - R * 0.62, c - R * 0.62, c + R * 0.62, c + R * 0.62], outline='#3C4A8C', width=int(W * 0.01))
for (x, y, s) in [(-0.42, -0.30, 0.05), (0.45, 0.22, 0.04), (-0.30, 0.45, 0.035), (0.30, -0.48, 0.03)]:
    d.polygon(star(c + R * x, c + R * y, W * s, W * s * 0.3, rot=-90), fill='#DDE6FF')  # sparkles
glow(img, lambda g: g.polygon(star(c, c + W * 0.01, R * 0.52, R * 0.22), fill='#FFD45C'), W * 0.03)
d = ImageDraw.Draw(img)
big = star(c, c + W * 0.01, R * 0.52, R * 0.22)
for k in range(5):                                                             # lit / shaded halves
    tip, l, r = big[2 * k], big[2 * k - 1], big[2 * k + 1]
    d.polygon([(c, c + W * 0.01), l, tip], fill='#FFE08A')
    d.polygon([(c, c + W * 0.01), tip, r], fill='#E8A92A')
d.line(big + [big[0]], fill='#7A4E0C', width=int(W * 0.018), joint='curve')
save(img, 'stargazer')

# ── Pathfinder: runestone with the fork glyph ──
img, d = new()
stone = [(c - W * 0.30, W * 0.96), (c - W * 0.36, W * 0.55), (c - W * 0.30, W * 0.18),
         (c - W * 0.12, W * 0.04), (c + W * 0.14, W * 0.06), (c + W * 0.31, W * 0.20),
         (c + W * 0.36, W * 0.58), (c + W * 0.30, W * 0.96)]
d.polygon(stone, fill='#6B7280')
d.polygon([stone[0], stone[1], stone[2], stone[3], (c - W * 0.05, W * 0.30), (c - W * 0.10, W * 0.96)], fill='#8A93A0')  # lit face
d.polygon([(c + W * 0.14, W * 0.06), stone[5], stone[6], stone[7], (c + W * 0.16, W * 0.96), (c + W * 0.10, W * 0.40)], fill='#555C68')  # shade
d.line(stone + [stone[0]], fill='#2B2F37', width=int(W * 0.03), joint='curve')
for a, b in [((c - W * 0.28, W * 0.70), (c - W * 0.18, W * 0.76)), ((c + W * 0.22, W * 0.24), (c + W * 0.30, W * 0.32))]:
    d.line([a, b], fill='#3E444F', width=int(W * 0.012))                       # cracks
d.ellipse([c - W * 0.34, W * 0.90, c + W * 0.34, W * 0.99], fill='#4E7A3A')  # moss at the base
# git-fork glyph: two nodes above, one below, right branch bends into the trunk
lx, rx, ty, by = c - W * 0.11, c + W * 0.11, W * 0.28, W * 0.74
nr = W * 0.055


def fork_glyph(g, col, w):
    g.line([(lx, ty + nr), (lx, by - nr)], fill=col, width=w)                  # trunk
    g.line([(rx, ty + nr), (rx, W * 0.46)], fill=col, width=w)                 # right branch down
    g.line([(rx, W * 0.46), (lx, W * 0.60)], fill=col, width=w)                # bends into trunk
    for (x, y) in [(lx, ty), (rx, ty), (lx, by)]:
        g.ellipse([x - nr, y - nr, x + nr, y + nr], outline=col, width=w)


fork_glyph(d, '#1E2229', int(W * 0.06))                                       # carved groove
glow(img, lambda g: fork_glyph(g, '#5FE3FF', int(W * 0.032)), W * 0.025)      # rune light
save(img, 'pathfinder')

# ── Contributor: heraldic shield, sword, closed-issue seal ──
img, d = new()
# sword behind the shield: pommel + grip + guard on top, blade tip below
d.rectangle([c - W * 0.025, W * 0.02, c + W * 0.025, W * 0.16], fill='#5A3A1E')           # grip
d.ellipse([c - W * 0.045, W * 0.0, c + W * 0.045, W * 0.07], fill='#E3A83A', outline='#7A4E0C', width=int(W * 0.01))  # pommel
d.rounded_rectangle([c - W * 0.24, W * 0.14, c + W * 0.24, W * 0.20], radius=W * 0.03, fill='#E3A83A', outline='#7A4E0C', width=int(W * 0.012))  # guard
d.polygon([(c - W * 0.05, W * 0.80), (c + W * 0.05, W * 0.80), (c, W * 0.995)], fill='#C9D1DC', outline='#3A4250')  # blade tip
w, top, mid, bot = W * 0.36, W * 0.20, W * 0.46, W * 0.90


def curve(p0, p1, p2, n=24):  # quadratic Bézier
    return [((1 - t) ** 2 * p0[0] + 2 * (1 - t) * t * p1[0] + t * t * p2[0],
             (1 - t) ** 2 * p0[1] + 2 * (1 - t) * t * p1[1] + t * t * p2[1]) for t in (i / n for i in range(n + 1))]


right = curve((c + w, mid), (c + w, bot * 0.92), (c, bot))
left = curve((c, bot), (c - w, bot * 0.92), (c - w, mid))
shield = [(c - w, top), (c + w, top)] + right + left
d.polygon(shield, fill='#7A1E2C')
d.polygon([(c - w, top), (c, top), (c, bot)] + left[1:], fill='#9B2C3C')  # lit half
d.line(shield + [shield[0]], fill='#E3A83A', width=int(W * 0.035), joint='curve')  # gold border
d.line(shield + [shield[0]], fill='#4A0F18', width=int(W * 0.012), joint='curve')
# closed-issue seal: gold ring with a check
sr, sy = W * 0.16, W * 0.50
d.ellipse([c - sr, sy - sr, c + sr, sy + sr], outline='#3A0A12', width=int(W * 0.06))
d.ellipse([c - sr, sy - sr, c + sr, sy + sr], outline='#FFD45C', width=int(W * 0.035))
chk = [(c - W * 0.075, sy + W * 0.005), (c - W * 0.015, sy + W * 0.065), (c + W * 0.085, sy - W * 0.06)]
d.line(chk, fill='#3A0A12', width=int(W * 0.065), joint='curve')
d.line(chk, fill='#FFD45C', width=int(W * 0.038), joint='curve')
save(img, 'contributor')
