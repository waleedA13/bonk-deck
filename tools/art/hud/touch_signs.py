"""Draws the signs over the words FIRE, JUMP and DODGE on the touch buttons (#18), for ui TouchControls.

    python tools/art/hud/touch_signs.py <out folder>

Look and numbers: vault Design/Bonk Deck Phone Buttons.md. Needs Pillow. Points are px on the smallest phone, from the
button's middle; each picture covers the button's face (72 x 68 for FIRE, 48 x 44 for the other two).
"""
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw

INK, WHITE = (26, 26, 46, 255), (255, 255, 255, 255)
OUT = 6  # px in the file for one on the phone
SS = 4  # drawn this many times bigger, then shrunk, for smooth edges
G = 12 / 11


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def bar(x0, y0, x1, y1, width):
    n = math.hypot(x1 - x0, y1 - y0)
    u, v = (y0 - y1) / n * width / 2, (x1 - x0) / n * width / 2
    return [(x0 + u, y0 + v), (x1 + u, y1 + v), (x1 - u, y1 - v), (x0 - u, y0 - v)]


def turned(points, degrees, x, y):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return [(x + a * c - b * s, y + a * s + b * c) for a, b in points]


def sign(size, parts):
    """parts: (points, colour, corner radius, scale)."""
    k = OUT * SS
    im = Image.new("RGBA", (size * k, (size - 4) * k), INK[:3] + (0,))  # see-through ink, so no light rim when shrunk
    d = ImageDraw.Draw(im)
    for points, colour, radius, scale in parts:
        p = [((size / 2 + x * scale) * k, (size / 2 + y * scale) * k) for x, y in points]
        r = radius * k
        d.polygon(p, fill=colour)
        d.line(p + p[:2], fill=colour, width=round(2 * r))
        for x, y in p:
            d.ellipse((x - r, y - r, x + r, y + r), fill=colour)
    return im.resize((size * OUT, (size - 4) * OUT), Image.LANCZOS)


def fire():  # a toy blaster, 3 px of air, a flash
    body = [
        (rect(-17, -7, 9, 5), INK, 1),
        (rect(8, -9, 14, 7), INK, 1),  # a fat muzzle, so it stays a toy
        (rect(-13, -10, -7, -7), INK, 1),
        ([(-17, 5), (-6, 5), (-9, 13.5), (-19, 13.5)], INK, 1),
        (bar(-6, 10, 1, 9, 2), INK, 1),
        (bar(1, 9, 3, 5, 2), INK, 1),
        (rect(-13, -4, 4, -1.4), WHITE, 0.6),
        ([(17.5, -4), (21, -11), (22.5, -5), (29, -6), (26, -1), (32, 5), (24, 3.4), (22.5, 10), (17.5, 3)], INK, 0.6),
        ([(19.6, -2.6), (25, -1), (19.6, 1.8)], WHITE, 0.5),
    ]
    return sign(72, [(turned(p, -16, -5.5, -11), c, r, G) for p, c, r in body])


def jump():  # an arrow that takes off
    parts = [([(0, -19.5), (12, -8), (4, -8.6), (3, -1), (-3, -1), (-4, -8.6), (-12, -8)], INK, 0.65, G)]
    parts += [([(v * 5.4, -1), (v * 8, -6), (v * 12.4, -5)], INK, 0.35, G) for v in (1, -1)]
    return sign(48, parts + [([(-6.6, -11), (-0.6, -16.6), (-1.4, -12.8)], WHITE, 0.42, G)])


def dodge():  # quick feet: a sneaker and two speed lines. No arrow, a dodge goes to any side
    shoe = [(-7.4, -17), (-4.6, -15.2), (-1.6, -17.6), (0.6, -17.6), (2.4, -14.4), (7.4, -11.9), (12, -11), (13.4, -7), (-7, -7)]
    parts = [(shoe, INK, 0.9, G), (rect(-6.6, -9.4, 12.9, -7.8), WHITE, 0.2, G)]
    parts += [(bar(x, y, x + 1.7, y - 2.2, 1.2), WHITE, 0.2, G) for x, y in ((3, -12.6), (6, -11.4))]
    return sign(48, parts + [(rect(x + 0.5, y + 0.5, -11.3, y + 2), INK, 0.5, 1) for x, y in ((-14.3, -13), (-17.3, -8.5))])


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    for name, draw in (("Fire", fire), ("Jump", jump), ("Dodge", dodge)):
        im = draw()
        margin = im.getchannel("A").getbbox()
        assert margin[0] > 0 and margin[1] > 0 and margin[2] < im.width and margin[3] < im.height, f"{name} runs off its face"
        im.save(out / f"BonkDeck_Touch_{name}.png")
        print(name, im.size, margin)
