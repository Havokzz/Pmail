"""Draws Pmail's logo as 40x40 pixel art, in the same style as the other Havokzz add-ons' logos.
A WoW take on a webmail envelope (the joke is in the name): a parchment envelope with a big M on it.

  python make_logo.py concepts   -> media/concepts.png, every concept side by side to choose from
  python make_logo.py <A|B|C|D>  -> media/logo.png (400x400, for CurseForge) and
                                    Pmail/Media/logo.tga (128x128: the AddOns list and window icon)

Concepts:
  A  parchment envelope with a red M
  B  parchment envelope with a four-colour M (blue, red, gold, green)
  C  A, sealed with a gold coin (Profiteer's coin)
  D  a round gold coin badge with the red-M envelope inside
"""
import math
import os
import sys

from PIL import Image, ImageDraw

G = 40
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.dirname(HERE)

OUTLINE = "#14100c"
PARCH = ["#9a7a4c", "#c9a970", "#e8d2a0", "#fbefcf"]
RED = ["#8a1a12", "#c42d22", "#ee4b3a", "#ff8a70"]
BLUE = ["#1d3f8a", "#2f63c9", "#5b8ff0"]
GOLDM = ["#8a5a0c", "#d99a17", "#ffc93a"]
GREEN = ["#1f6a2a", "#2f9a3c", "#5ccc5a"]
GOLD = ["#8a5a0c", "#d99a17", "#ffc93a", "#fff0a6"]
NIGHT = ["#141a2c", "#1f2840"]


def rgb(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4)) + (255,)


class Canvas:
    def __init__(self):
        self.px = {}

    def put(self, shape, color_of, outline=OUTLINE):
        """shape: set of (x, y). A 1px outline goes round it, then the shape itself on top."""
        if outline:
            for x, y in shape:
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    p = (x + dx, y + dy)
                    if p not in shape:
                        self.px[p] = rgb(outline)
        for x, y in shape:
            c = color_of(x, y) if callable(color_of) else color_of
            self.px[(x, y)] = rgb(c)

    def image(self):
        img = Image.new("RGBA", (G, G), (0, 0, 0, 0))
        for (x, y), c in self.px.items():
            if 0 <= x < G and 0 <= y < G:
                img.putpixel((x, y), c)
        return img


def cells():
    return ((x, y) for x in range(-2, G + 2) for y in range(-2, G + 2))


def seg_dist(x, y, a, b):
    px, py = x + 0.5, y + 0.5
    ax, ay = a
    bx, by = b
    dx, dy = bx - ax, by - ay
    t = max(0.0, min(1.0, ((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - (ax + t * dx), py - (ay + t * dy))


def stroke(a, b, width):
    return {(x, y) for x, y in cells() if seg_dist(x, y, a, b) <= width / 2}


def disc(cx, cy, r):
    return {(x, y) for x, y in cells() if math.hypot(x + 0.5 - cx, y + 0.5 - cy) <= r}


def ellipse(cx, cy, rx, ry):
    return {(x, y) for x, y in cells() if ((x + 0.5 - cx) / rx) ** 2 + ((y + 0.5 - cy) / ry) ** 2 <= 1}


def ring(cx, cy, r_out, r_in, start=None, end=None):
    """A ring; with start/end (degrees, clockwise from 12 o'clock) only that part of it."""
    out = set()
    for x, y in cells():
        d = math.hypot(x + 0.5 - cx, y + 0.5 - cy)
        if r_in <= d <= r_out:
            if start is not None:
                ang = math.degrees(math.atan2(x + 0.5 - cx, -(y + 0.5 - cy))) % 360
                if not (start <= ang <= end):
                    continue
            out.add((x, y))
    return out


def rect(x0, y0, x1, y1):
    return {(x, y) for x in range(x0, x1 + 1) for y in range(y0, y1 + 1)}


def rounded(x0, y0, x1, y1, cut=2):
    """A rectangle with its corners cut off diagonally."""
    return {(x, y) for x, y in rect(x0, y0, x1, y1)
            if min(x - x0, x1 - x) + min(y - y0, y1 - y) >= cut}


def lit(cx, cy, scale, tones):
    """Shade by position: lighter toward the top left, darker toward the bottom right."""
    def tone(x, y):
        v = ((x + 0.5 - cx) + (y + 0.5 - cy)) / scale
        i = int(round((1 - v) / 2 * (len(tones) - 1)))
        return tones[max(0, min(len(tones) - 1, i))]
    return tone



# Pieces ------------------------------------------------------------------------------------------------

def envelope(c, x0, y0, x1, y1):
    """A parchment envelope with a faint fold line under the M."""
    body = rounded(x0, y0, x1, y1, cut=1)
    c.put(body, lit((x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) * 0.9, PARCH))
    return body


def letter_m(c, x0, y0, x1, y1, w, colors):
    """The M across the envelope: two side posts and a V meeting in the middle. `colors` gives the tones
    for (left post, left half of the V, right half of the V, right post)."""
    mid = (x0 + x1) / 2
    vy = y0 + (y1 - y0) * 0.55
    parts = [
        stroke((x0, y0), (x0, y1), w),
        stroke((x0, y0), (mid, vy), w),
        stroke((mid, vy), (x1, y0), w),
        stroke((x1, y0), (x1, y1), w),
    ]
    whole = set().union(*parts)
    # outline round the whole M first, then each part in its colour
    c.put(whole, PARCH[0], outline=OUTLINE)
    owner = {}
    for i, part in enumerate(parts):
        for p in part:
            owner.setdefault(p, i)
    for p, i in owner.items():
        tones = colors[i]
        c.px[p] = rgb(lit((x0 + x1) / 2, (y0 + y1) / 2, (x1 - x0) * 0.7, tones)(*p))


def coin(c, cx, cy, r):
    face = disc(cx, cy, r)
    c.put(face, lit(cx, cy, r * 1.6, GOLD))
    for p in ring(cx, cy, r - 1.2, r - 2.2):
        if p in face:
            c.px[p] = rgb(GOLD[0])
    for x, y in face:
        if math.hypot(x + 0.5 - (cx - r * 0.35), y + 0.5 - (cy - r * 0.35)) < r * 0.3:
            c.px[(x, y)] = rgb(GOLD[3])


# Concepts ----------------------------------------------------------------------------------------------

def concept_a():
    c = Canvas()
    envelope(c, 3, 8, 36, 32)
    letter_m(c, 7.5, 11.5, 32.5, 29.5, 3.6, [RED, RED, RED, RED])
    return c.image()


def concept_b():
    c = Canvas()
    envelope(c, 3, 8, 36, 32)
    letter_m(c, 7.5, 11.5, 32.5, 29.5, 3.6, [BLUE, RED, GOLDM, GREEN])
    return c.image()


def concept_c():
    c = Canvas()
    envelope(c, 2, 6, 35, 30)
    letter_m(c, 6.5, 9.5, 30.5, 27.5, 3.6, [RED, RED, RED, RED])
    coin(c, 31.5, 30.5, 6.5)
    return c.image()


def concept_d():
    c = Canvas()
    coin(c, 20, 20, 19.5)
    inner = disc(20, 20, 16)
    c.put(inner, lit(20, 20, 30, NIGHT), outline=GOLD[0])
    envelope(c, 8, 12, 31, 28)
    letter_m(c, 11.5, 14.5, 27.5, 26.5, 2.8, [RED, RED, RED, RED])
    return c.image()


CONCEPTS = {"A": concept_a, "B": concept_b, "C": concept_c, "D": concept_d}


def concepts_sheet():
    big = 240
    sheet = Image.new("RGBA", (len(CONCEPTS) * (big + 40) + 20, big + 90), (236, 232, 224, 255))
    draw = ImageDraw.Draw(sheet)
    for i, (key, make) in enumerate(CONCEPTS.items()):
        x = 20 + i * (big + 40)
        art = make()
        sheet.alpha_composite(art.resize((big, big), Image.NEAREST), (x, 20))
        sheet.alpha_composite(art.resize((40, 40), Image.NEAREST), (x, big + 30))
        draw.text((x + 60, big + 40), key, fill=(20, 16, 12, 255))
    out = os.path.join(ROOT, "media", "concepts.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    sheet.save(out)
    print("saved", out)


def final(key):
    art = CONCEPTS[key]()
    out = os.path.join(ROOT, "media", "logo.png")
    os.makedirs(os.path.dirname(out), exist_ok=True)
    art.resize((400, 400), Image.NEAREST).save(out)
    print("saved", out)
    # 40px art at exactly 3x in the middle of a 128x128 texture (a power of two), uncompressed 32-bit TGA
    game = os.path.join(ROOT, "Pmail", "Media", "logo.tga")
    os.makedirs(os.path.dirname(game), exist_ok=True)
    tile = Image.new("RGBA", (128, 128), (0, 0, 0, 0))
    tile.alpha_composite(art.resize((120, 120), Image.NEAREST), (4, 4))
    tile.save(game, compression=None)
    print("saved", game)


if __name__ == "__main__":
    arg = sys.argv[1] if len(sys.argv) > 1 else "concepts"
    if arg == "concepts":
        concepts_sheet()
    else:
        final(arg.upper())
