"""Cuts the approved model sheet into the three texture atlases the pack machine uses.

    python tools/blender/packs/textures.py        (needs Pillow and numpy)

Parts that became their own mesh (sign, button, hanging packs) are painted out of the surface behind them.
"""
import os
import random

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

import layout as L

HERE = os.path.dirname(os.path.abspath(__file__))
SHEET = Image.open(os.path.join(HERE, "source", "model_sheet.png")).convert("RGB")
INK = (10, 12, 14)
TEAL, TEAL_DARK = (0, 140, 124), (0, 92, 88)
MINT, MINT_MID, MINT_DARK = (128, 250, 180), (74, 190, 138), (14, 84, 74)
PINK, PINK_DARK = (255, 46, 124), (178, 20, 92)
NAVY, NAVY_DARK = (52, 64, 84), (16, 26, 42)
random.seed(111)


def bleed(im, keep, steps=24):
    """Grows the kept pixels outwards, so a UV that misses the outline by a little still reads ink."""
    a = np.asarray(im, np.int32).copy()
    m = np.asarray(keep.convert("L")) > 127
    a[~m] = 0
    for _ in range(steps):
        total, count = np.zeros_like(a), np.zeros(m.shape, np.int32)
        for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
            total += np.roll(a, (dy, dx), (0, 1))
            count += np.roll(m, (dy, dx), (0, 1))
        new = ~m & (count > 0)
        a[new] = total[new] // count[new][:, None]
        m |= new
    return Image.fromarray(a.astype(np.uint8))


def mask(size, polys, grow=0):
    m = Image.new("L", size, 0)
    for p in polys:
        ImageDraw.Draw(m).polygon([tuple(q) for q in p], fill=255)
    return m.filter(ImageFilter.MaxFilter(2 * grow + 1)) if grow else m


def not_paper(im, grow=2):
    """Everything that is not the sheet's light grey paper, minus the soft edge."""
    a = np.asarray(im, np.int32)
    paper = (a.min(2) > 188) & (a.max(2) - a.min(2) < 12)
    m = Image.fromarray(np.where(paper, 255, 0).astype(np.uint8)).filter(ImageFilter.MaxFilter(2 * grow + 1))
    return m.point(lambda v: 255 - v)


def both(a, b):
    return Image.fromarray(np.minimum(np.asarray(a), np.asarray(b)))


def hatch(d, box, colour, n, length=(10, 34), width=1.6, scale=1):
    """Short slanted pen strokes, the same direction as the sheet's."""
    x0, y0, x1, y1 = box
    for _ in range(n):
        x, y, r = random.uniform(x0, x1), random.uniform(y0, y1), random.uniform(*length) * scale
        ex, ey = min(x + r * 0.78, x1), max(y - r * 0.62, y0)
        w = width * scale
        d.polygon([(x, y), (ex, ey), (x + w, y + w)], fill=colour)


def swatch(atlas, rect, fill, ink=INK, strokes=10, edge=None):
    x, y, w, h = rect
    k = 3
    s = Image.new("RGB", (w * k, h * k), fill)
    d = ImageDraw.Draw(s)
    hatch(d, (0, 0, w * k, h * k), ink, strokes, scale=k)
    if edge:
        d.rectangle((0, 0, w * k - 1, h * k - 1), outline=edge, width=4 * k)
    atlas.paste(s.resize((w, h), Image.LANCZOS), (x, y))


def place(atlas, im, entry, origin=(0, 0)):
    (x0, y0, x1, y1), pos, s = entry
    c = im.crop((x0 + origin[0], y0 + origin[1], x1 + origin[0], y1 + origin[1]))
    c = c.resize((round((x1 - x0) * s), round((y1 - y0) * s)), Image.LANCZOS)
    if s > 1:
        c = c.filter(ImageFilter.UnsharpMask(1.6, 90, 2))
    atlas.paste(c, pos)


def foot_polys(feet):
    return [[(t[0], 600), (t[1], 600), (b[1], L.FLOOR_Y), (b[0], L.FLOOR_Y)] for t, b in feet]


def front_view():
    im = SHEET.crop((L.FRONT_X0, 0, L.FRONT_X0 + 400, 660))
    body = [(r[1], r[0]) for r in L.RINGS] + [(r[4], r[0]) for r in reversed(L.RINGS)]
    keep = both(mask(im.size, [body, L.BASE_FRONT] + foot_polys(L.FEET_FRONT), 3), not_paper(im))
    d = ImageDraw.Draw(im)
    # Behind the sign and its shadow: plain painted metal again.
    sign = [(88, 134), (352, 134), (345, 196), (78, 196)]
    d.polygon(sign, fill=TEAL)
    hatch(d, (84, 150, 344, 194), INK, 26, (8, 24), 1.3)
    d.line([(60, 139), (374, 139)], fill=INK, width=4)
    # The button's socket.
    x0, y0, x1, y1 = L.BUTTON
    d.polygon([(x0 + 10, y0), (x1 - 10, y0), (x1, y1), (x0, y1)], fill=INK)
    return bleed(im, both(keep, mask(im.size, [[(0, 131), (400, 131), (400, 660), (0, 660)]])))


def side_view():
    im = SHEET.crop((L.SIDE_X0, 0, L.SIDE_X0 + 262, 660))
    body = [(r[6], r[0]) for r in L.RINGS] + [(r[5], r[0]) for r in reversed(L.RINGS)]
    return bleed(im, both(mask(im.size, [body, L.BASE_SIDE] + foot_polys(L.FEET_SIDE), 2), not_paper(im)))


def back_view():
    im = SHEET.crop((L.BACK_X0, 0, L.BACK_X0 + 400, 660))
    return bleed(im, not_paper(im))


def window_wall():
    """The lit back wall. The rail, hooks, packs and glass streaks are their own geometry."""
    im = SHEET.crop((L.FRONT_X0, 0, L.FRONT_X0 + 400, 660))
    d = ImageDraw.Draw(im)
    x0, y0, x1, y1 = L.WINDOW_WALL
    d.rectangle((x0, y0, x1, y1), fill=MINT)
    d.rectangle((x0, y0, x1, y0 + 12), fill=MINT_MID)
    hatch(d, (x0 + 4, y0 + 6, x1 - 4, y0 + 34), MINT_DARK, 30, (10, 24), 1.2)
    hatch(d, (x0 + 4, 262, x1 - 4, 362), MINT_MID, 34, (10, 30), 1.4)
    d.rectangle((x0, y0, x1 - 1, y1 - 1), outline=INK, width=2)
    return im


def cabinet():
    a = Image.new("RGB", L.CABINET_SIZE, INK)
    place(a, front_view(), L.CABINET["front"])
    place(a, side_view(), L.CABINET["side"])
    place(a, back_view(), L.CABINET["back"])
    place(a, window_wall(), L.CABINET["wall"])
    s = L.CABINET_SWATCH
    swatch(a, s["mint_side"], MINT_MID, MINT_DARK, 40, INK)
    swatch(a, s["mint_floor"], MINT, MINT_MID, 10, INK)
    swatch(a, s["mint_top"], MINT_DARK, INK, 16, INK)
    swatch(a, s["tray_side"], NAVY, INK, 60, INK)
    swatch(a, s["tray_floor"], NAVY, INK, 34, INK)
    swatch(a, s["tray_back"], (8, 14, 24), (20, 40, 66), 12, INK)
    swatch(a, s["teal"], TEAL, INK, 12, INK)
    swatch(a, s["pink"], PINK, INK, 10, INK)
    return a


def details():
    a = Image.new("RGB", L.DETAIL_SIZE, INK)
    im = SHEET.crop((L.FRONT_X0, 0, L.FRONT_X0 + 400, 660))
    place(a, bleed(im, both(mask(im.size, [L.MARQUEE], 1), not_paper(im, 1))), L.DETAIL["marquee"])
    x0, y0, x1, y1 = L.BUTTON
    place(a, bleed(im, mask(im.size, [[(157, 393), (271, 393), (281, 432), (278, 450), (149, 450), (146, 432)]])), L.DETAIL["button"])
    s = L.DETAIL_SWATCH
    swatch(a, s["pink"], PINK_DARK, INK, 16, INK)
    swatch(a, s["bulb"], (255, 243, 208), (240, 214, 150), 3)
    swatch(a, s["rail"], MINT_DARK, INK, 4)
    swatch(a, s["shine"], (255, 255, 255), strokes=0)
    swatch(a, s["gold"], (196, 130, 12), INK, 14, INK)
    # Straw: u around, v along. A light streak on one side, ink under the other, a ring line per rib.
    x, y, w, h = s["straw"]
    k = 3
    t = Image.new("RGB", (w * k, h * k), PINK)
    d = ImageDraw.Draw(t)
    for u in (0.14, 0.64):  # shade and shine on both sides, so every camera angle sees one of each
        d.rectangle((w * k * u, 0, w * k * (u + 0.16), h * k), fill=PINK_DARK)
        hatch(d, (w * k * (u - 0.06), 0, w * k * (u + 0.18), h * k), INK, 50, (10, 26), scale=k)
        d.rectangle((w * k * (u + 0.27), 0, w * k * (u + 0.31), h * k), fill=(255, 206, 222))
    for i in range(6):
        yy = h * k * (0.30 + 0.075 * i)
        d.line([(0, yy), (w * k, yy)], fill=INK, width=3 * k)
    d.line([(0, 2 * k), (w * k, 2 * k)], fill=INK, width=5 * k)
    d.line([(0, h * k - 3 * k), (w * k, h * k - 3 * k)], fill=INK, width=5 * k)
    a.paste(t.resize((w, h), Image.LANCZOS), (x, y))
    return a


def pack():
    a = Image.new("RGB", L.PACK_SIZE, INK)
    im = bleed(SHEET, not_paper(SHEET))
    place(a, im, L.PACK["front"])
    place(a, im, L.PACK["back"])
    return a


if __name__ == "__main__":
    for name, im in (("PackMachine_Cabinet", cabinet()), ("PackMachine_Details", details()), ("CardPack", pack())):
        im.save(os.path.join(HERE, "export", name + ".png"), optimize=True)
