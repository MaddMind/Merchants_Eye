"""Draws each screen the UI harness dumped (Tests/ui/out/*.json) as a PNG, so the layout can be
looked at without the game. Boxes, buttons, edit boxes and check boxes are drawn plainly; text is
drawn in a font sized like the game's; anything the harness flagged gets a magenta outline.
    python3 Hand/Tests/ui/render.py   (from the addon root, after lua5.1 Hand/Tests/ui.lua)
"""
import glob, json, os, re
from PIL import Image, ImageDraw, ImageFont

FONT = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
SIZES = {"GameFontNormal": (12, "ffd100"), "GameFontHighlight": (12, "ffffff"), "GameFontDisable": (12, "808080"),
         "GameFontNormalSmall": (10, "ffd100"), "GameFontHighlightSmall": (10, "ffffff"),
         "GameFontDisableSmall": (10, "808080"), "GameFontNormalLarge": (16, "ffd100"),
         "GameFontHighlightLarge": (16, "ffffff"), "NumberFontNormalSmall": (11, "ffffff"), "NumberFontNormal": (12, "ffffff")}
S = 2  # pixels per UI unit
K = 0.965  # same width scale as Tests/ui/metrics.lua
fonts = {}


def font(size):
    if size not in fonts:
        fonts[size] = ImageFont.truetype(FONT, int(size * S * K))
    return fonts[size]


def rgb(h, a=1.0):
    h = h or "ffffff"
    return (int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16), int(255 * a))


def runs(text, base):
    """Splits |cffRRGGBB...|r colour codes into (text, colour) pieces."""
    text = re.sub(r"\|T.-\|t", "  ", text)
    text = re.sub(r"\|H.-\|h(.*?)\|h", r"\1", text)
    out, col, i = [], base, 0
    for m in re.finditer(r"\|c[0-9a-fA-F]{2}([0-9a-fA-F]{6})|\|r", text):
        if m.start() > i:
            out.append((text[i:m.start()], col))
        col = m.group(1) if m.group(0) != "|r" else base
        i = m.end()
    out.append((text[i:], col))
    return out


def draw_text(d, e):
    size, base = SIZES.get(e.get("font"), (10, "ffffff"))
    base = e.get("color") or base
    f = font(size)
    lines = e["text"].split("\n")
    if e.get("wrap") and e["r"] - e["l"] > 4:  # the game wraps at the width, by words
        wrapped = []
        for line in lines:
            cur = ""
            for word in line.split(" "):
                tryl = word if not cur else cur + " " + word
                if cur and f.getlength(re.sub(r"\|c\w{8}|\|r", "", tryl)) > (e["r"] - e["l"]) * S:
                    wrapped.append(cur); cur = word
                else:
                    cur = tryl
            wrapped.append(cur)
        if e.get("maxLines"):
            wrapped = wrapped[:int(e["maxLines"])]
        lines = wrapped
    l, t, r = e["l"] * S, e["t"] * S, e["r"] * S
    for n, line in enumerate(lines):
        pieces = runs(line, base)
        width = sum(f.getlength(p[0]) for p in pieces)
        if not e.get("wrap") and r - l > 4 and width > r - l + 2:  # the game cuts it off with "..."
            room, cut = r - l - f.getlength("..."), []
            for txt, col in pieces:
                keep = ""
                for ch in txt:
                    if f.getlength(keep + ch) > room:
                        break
                    keep += ch
                cut.append((keep, col))
                room -= f.getlength(keep)
                if len(keep) < len(txt):
                    break
            pieces = cut + [("...", base)]
            width = r - l
        x = l
        j = e.get("justify") or "CENTER"
        if j == "CENTER":
            x = l + ((r - l) - width) / 2
        elif j == "RIGHT":
            x = r - width
        y = t + n * size * S
        for txt, col in pieces:
            d.text((x, y), txt, font=f, fill=rgb(col))
            x += f.getlength(txt)


def render(path):
    items = json.load(open(path))
    if not items:
        return
    l = min(e["l"] for e in items) - 10
    t = min(e["t"] for e in items) - 10
    r = max(e["r"] for e in items) + 10
    b = max(e["b"] for e in items) + 10
    for e in items:
        for k in ("l", "r"):
            e[k] -= l
        for k in ("t", "b"):
            e[k] -= t
    img = Image.new("RGB", (int((r - l) * S), int((b - t) * S)), (40, 40, 40))
    d = ImageDraw.Draw(img, "RGBA")
    items.sort(key=lambda e: (e.get("strata") == "DIALOG", e["kind"] == "FontString", e["id"]))
    for e in items:
        box = [e["l"] * S, e["t"] * S, e["r"] * S, e["b"] * S]
        if box[2] <= box[0] or box[3] <= box[1]:
            box = None
        if box and "bg" in e:
            d.rectangle(box, fill=rgb(e["bg"]), outline=rgb(e.get("border") or "707080"), width=S)
        if box and "fill" in e and e.get("layer") not in ("HIGHLIGHT",):
            d.rectangle(box, fill=rgb(e["fill"], e.get("alpha", 1)))
        if box and e.get("icon"):
            d.rectangle(box, fill=(90, 70, 40, 255), outline=(150, 120, 60, 255))
        if box and e.get("button"):
            d.rectangle(box, fill=(110, 20, 15, 255) if e.get("enabled", True) else (60, 40, 40, 255),
                        outline=(200, 170, 60, 255), width=S)
        if box and e.get("close"):
            d.rectangle(box, fill=(110, 20, 15, 255)); d.text((box[0] + 8, box[1] + 2), "x", font=font(14), fill=(255, 255, 255))
        if box and e.get("check"):
            d.rectangle([box[0] + 3 * S, box[1] + 3 * S, box[2] - 3 * S, box[3] - 3 * S], outline=(200, 200, 200, 255), width=S)
            if e.get("checked"):
                d.line([box[0] + 6 * S, box[1] + 11 * S, box[0] + 10 * S, box[3] - 6 * S, box[2] - 5 * S, box[1] + 5 * S], fill=(255, 210, 0), width=2 * S)
        if box and e.get("edit"):
            d.rectangle(box, fill=(10, 10, 10, 255), outline=(120, 120, 120, 255), width=S)
            if e.get("text"):
                d.text((box[0] + 5 * S, box[1] + 3 * S), re.sub(r"\|c\w{8}|\|r", "", e["text"]), font=font(12), fill=(255, 255, 255))
        if e["kind"] == "FontString" and e.get("text"):
            draw_text(d, e)
        if e.get("flag") and box:
            d.rectangle(box, outline=(255, 0, 255, 255), width=S)
    img.save(path[:-5] + ".png")


for p in sorted(glob.glob("Hand/Tests/ui/out/*.json")):
    render(p)
    print("drew", p[:-5] + ".png")
