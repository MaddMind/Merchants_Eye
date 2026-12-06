"""Draws Merchant's Eye's own interface art (Media/UI/*.tga) and PNG copies for the UI test's
renders (Tests/ui/art/*.png). Everything here is painted from code, nothing is taken from another
addon or the game. Run from the addon folder: python3 Tools/art/make_art.py
"""
import math, os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT_TGA = "Media/UI"
OUT_PNG = "Tests/ui/art"
os.makedirs(OUT_TGA, exist_ok=True)
os.makedirs(OUT_PNG, exist_ok=True)


def save(img, name):
    img.save(os.path.join(OUT_TGA, name + ".tga"))  # uncompressed 32-bit TGA, as WoW reads it
    img.save(os.path.join(OUT_PNG, name + ".png"))


def rounded(size, radius, width=None, ss=8):
    """White rounded rectangle (filled, or an outline `width` px thick), anti-aliased."""
    S = size * ss
    m = Image.new("L", (S, S), 0)
    d = ImageDraw.Draw(m)
    inset = ss // 2
    if width is None:
        d.rounded_rectangle([inset, inset, S - 1 - inset, S - 1 - inset], radius * ss, fill=255)
    else:
        d.rounded_rectangle([inset, inset, S - 1 - inset, S - 1 - inset], radius * ss, outline=255, width=int(width * ss))
    m = m.resize((size, size), Image.LANCZOS)
    img = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    img.putalpha(m)
    return img


# Nine-slice pieces: 32 px, 8 px corners (radius 5).
save(rounded(32, 5), "fill")
save(rounded(32, 5, width=1.25), "edge")

# A soft glow around a rounded box: 64 px, 16 px corners.
g = Image.new("L", (64 * 4, 64 * 4), 0)
ImageDraw.Draw(g).rounded_rectangle([64, 64, 191, 191], 24, outline=255, width=14)
g = g.filter(ImageFilter.GaussianBlur(22)).resize((64, 64), Image.LANCZOS)
glow = Image.new("RGBA", (64, 64), (255, 255, 255, 0)); glow.putalpha(g)
save(glow, "glow")

# A horizontal fade, opaque on the left to clear on the right (smoothstep).
x = np.linspace(0, 1, 128)
a = (1 - (3 * x ** 2 - 2 * x ** 3)) * 255
fade = Image.new("RGBA", (128, 8), (255, 255, 255, 0))
fade.putalpha(Image.fromarray(np.tile(a.astype(np.uint8), (8, 1))))
save(fade, "fade")

# A line that is brightest in the middle and fades out to both ends (dividers, the glow under a tab).
c = np.sin(np.linspace(0, math.pi, 128)) ** 1.5 * 255
line = Image.new("RGBA", (128, 8), (255, 255, 255, 0))
line.putalpha(Image.fromarray(np.tile(c.astype(np.uint8), (8, 1))))
save(line, "line")


def glyph(draw_fn, size=32, ss=8):
    S = size * ss
    m = Image.new("L", (S, S), 0)
    draw_fn(ImageDraw.Draw(m), S)
    m = m.resize((size, size), Image.LANCZOS)
    img = Image.new("RGBA", (size, size), (255, 255, 255, 0)); img.putalpha(m)
    return img


def close(d, S):
    w = S * 0.11
    for a, b in (((0.27, 0.27), (0.73, 0.73)), ((0.73, 0.27), (0.27, 0.73))):
        d.line([(a[0] * S, a[1] * S), (b[0] * S, b[1] * S)], fill=255, width=int(w))
    for p in ((0.27, 0.27), (0.73, 0.73), (0.73, 0.27), (0.27, 0.73)):
        d.ellipse([p[0] * S - w / 2, p[1] * S - w / 2, p[0] * S + w / 2, p[1] * S + w / 2], fill=255)


def gear(d, S):
    cx = cy = S / 2
    teeth, ro, ri = 8, S * 0.44, S * 0.33
    pts = []
    for i in range(teeth * 4):
        ang = (i / (teeth * 4)) * 2 * math.pi
        r = ro if (i % 4) in (1, 2) else ri
        pts.append((cx + r * math.cos(ang), cy + r * math.sin(ang)))
    d.polygon(pts, fill=255)
    d.ellipse([cx - S * 0.13, cy - S * 0.13, cx + S * 0.13, cy + S * 0.13], fill=0)


def arrow(d, S):  # a triangle pointing up (sort order); turned with texture coordinates
    d.polygon([(S * 0.5, S * 0.25), (S * 0.85, S * 0.72), (S * 0.15, S * 0.72)], fill=255)


save(glyph(close), "close")
save(glyph(gear), "gear")
save(glyph(arrow, 16), "arrow")


# The header banner: a market street at dusk. Painted wide (2048x144, the shape it has in the
# window) and stored squeezed into 1024x64, which the window stretches back.
W, H = 2048, 144
rng = np.random.default_rng(7)
yy = np.linspace(0, 1, H)[:, None]
xx = np.linspace(0, 1, W)[None, :]
top = np.array([0.10, 0.07, 0.11]); mid = np.array([0.42, 0.22, 0.10]); hor = np.array([0.95, 0.62, 0.26])
t = np.clip(yy * 1.25, 0, 1)
sky = np.where(t[..., None] < 0.6, top + (mid - top) * (t[..., None] / 0.6), mid + (hor - mid) * ((t[..., None] - 0.6) / 0.4))
sky = np.broadcast_to(sky, (H, W, 3)).copy()
# a warm sun low on the right
sun = np.exp(-(((xx - 0.78) * 7) ** 2 + ((yy - 0.92) * 3.2) ** 2))[..., None]
sky = sky + sun * np.array([0.55, 0.35, 0.12])
img = Image.fromarray((np.clip(sky, 0, 1) * 255).astype(np.uint8), "RGB").convert("RGBA")

def layer(color, alpha=255):
    lay = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    return lay, ImageDraw.Draw(lay), color + (alpha,)

# far hills
lay, d, col = layer((70, 40, 32), 255)
pts = [(0, H)]
for i in range(0, W + 64, 64):
    pts.append((i, H * 0.62 + 10 * math.sin(i / 170) + 7 * math.sin(i / 53)))
pts.append((W, H)); d.polygon(pts, fill=col)
img = Image.alpha_composite(img, lay.filter(ImageFilter.GaussianBlur(2)))

# distant towers and roofs of a city
lay, d, col = layer((45, 26, 24))
x = 380
while x < W:
    w = rng.integers(30, 80); h = rng.integers(18, 46)
    base = H * 0.78
    d.rectangle([x, base - h, x + w, H], fill=col)
    if rng.random() < 0.5:
        d.polygon([(x - 4, base - h), (x + w / 2, base - h - rng.integers(10, 30)), (x + w + 4, base - h)], fill=col)
    if rng.random() < 0.18:
        tx = x + w / 2; th = rng.integers(40, 62)
        d.rectangle([tx - 7, base - h - th, tx + 7, base - h], fill=col)
        d.polygon([(tx - 11, base - h - th), (tx, base - h - th - 26), (tx + 11, base - h - th)], fill=col)
    x += w + rng.integers(4, 30)
img = Image.alpha_composite(img, lay.filter(ImageFilter.GaussianBlur(1)))

# warm windows in the city
lay, d, _ = layer((0, 0, 0))
for _ in range(110):
    wx = rng.integers(400, W); wy = rng.integers(int(H * 0.6), int(H * 0.86))
    d.rectangle([wx, wy, wx + 3, wy + 4], fill=(255, 190, 90, int(rng.integers(90, 200))))
img = Image.alpha_composite(img, lay)

# market stalls in front: posts, awnings with stripes
lay, d, _ = layer((0, 0, 0))
x = 520
awn = [(150, 52, 40), (60, 88, 120), (170, 120, 50), (90, 60, 110), (60, 110, 70)]
while x < W - 40:
    w = int(rng.integers(120, 190)); ground = H - 6; roof = ground - int(rng.integers(52, 66))
    dark = (28, 16, 14, 255)
    d.rectangle([x, roof, x + 5, ground], fill=dark); d.rectangle([x + w - 5, roof, x + w, ground], fill=dark)
    d.rectangle([x + 4, ground - 22, x + w - 4, ground], fill=dark)  # the counter
    c1 = awn[int(rng.integers(0, len(awn)))]
    stripes = 7
    for s in range(stripes):
        sx0 = x - 10 + s * (w + 20) / stripes; sx1 = sx0 + (w + 20) / stripes
        colr = c1 if s % 2 == 0 else (225, 205, 170)
        colr = tuple(int(v * 0.62) for v in colr) + (255,)
        d.polygon([(sx0 + 6, roof - 18), (sx1 + 6, roof - 18), (sx1, roof + 2), (sx0, roof + 2)], fill=colr)
        d.pieslice([sx0, roof - 6, sx1, roof + 10], 0, 180, fill=colr)
    # wares on the counter
    for k in range(int(rng.integers(3, 7))):
        bx = x + 12 + k * (w - 24) / 6; bh = int(rng.integers(6, 14))
        d.ellipse([bx, ground - 22 - bh, bx + 14, ground - 22 + 2], fill=(40, 24, 18, 255))
    x += w + int(rng.integers(90, 200))
img = Image.alpha_composite(img, lay)

# a string of lanterns over the street
lay, d, _ = layer((0, 0, 0))
glowl = Image.new("RGBA", (W, H), (0, 0, 0, 0)); gd = ImageDraw.Draw(glowl)
for seg in range(3):
    x0 = 560 + seg * 500; x1 = x0 + 460; sag = 18
    prev = None
    for i in range(41):
        u = i / 40; px = x0 + (x1 - x0) * u; py = 22 + sag * 4 * u * (1 - u)
        if prev: d.line([prev, (px, py)], fill=(30, 18, 16, 255), width=2)
        prev = (px, py)
        if i % 5 == 2:
            d.line([(px, py), (px, py + 6)], fill=(30, 18, 16, 255), width=1)
            d.ellipse([px - 4, py + 6, px + 4, py + 16], fill=(255, 205, 120, 255))
            gd.ellipse([px - 16, py - 4, px + 16, py + 26], fill=(255, 170, 70, 120))
img = Image.alpha_composite(img, glowl.filter(ImageFilter.GaussianBlur(9)))
img = Image.alpha_composite(img, lay)

# a few gold motes in the air
lay, d, _ = layer((0, 0, 0))
for _ in range(60):
    px = rng.integers(450, W); py = rng.integers(10, int(H * 0.7)); r = rng.random() * 1.6 + 0.4
    d.ellipse([px - r, py - r, px + r, py + r], fill=(255, 220, 140, int(rng.integers(60, 180))))
img = Image.alpha_composite(img, lay.filter(ImageFilter.GaussianBlur(0.6)))

# the left part stays the window's dark colour behind the emblem and title, and fades into the picture
BG = np.array([17, 15, 13], dtype=float)
arr = np.asarray(img).astype(float)
fadex = np.clip((np.linspace(0, 1, W) - 0.16) / 0.30, 0, 1)
fadex = fadex * fadex * (3 - 2 * fadex)
fadey = 1 - np.clip((np.linspace(0, 1, H) - 0.82) / 0.18, 0, 1) ** 1.5  # and into the window at the bottom
k = (fadex[None, :] * fadey[:, None])[..., None] * 1.0
arr[..., :3] = BG + (arr[..., :3] - BG) * k
arr[..., 3] = 255
banner = Image.fromarray(arr.astype(np.uint8), "RGBA").resize((1024, 64), Image.LANCZOS)
save(banner.convert("RGB"), "banner")
Image.fromarray(arr.astype(np.uint8), "RGBA").convert("RGB").save("/tmp/banner_wide.png")
print("art written")

# PNG copies of the emblem for the UI test's renders.
for n in ("Icon", "IconRound"):
    Image.open("Media/%s.tga" % n).save(os.path.join(OUT_PNG, n + ".png"))
