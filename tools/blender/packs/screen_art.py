"""Cuts the approved pack screen pictures into the 2D art the pack screen draws.

    python tools/blender/packs/screen_art.py      (needs Pillow and numpy; run build.py --renders first for the icon)

main_screen.png gives the backdrop, the odds panel and its row strip; emblem_sheet.png the rarity emblems and
buttons; reveal.png the burst and the food bits.
"""
import os
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

HERE = os.path.dirname(os.path.abspath(__file__))
OUT = os.path.join(HERE, "export", "screen")
PURPLE = np.array((188, 4, 227), np.float64)
NAVY = (8, 16, 38)
CARD = (512, 720)


def source(name):
    return Image.open(os.path.join(HERE, "source", name)).convert("RGB")


def arr(im):
    return np.asarray(im, np.float64)


def img(a):
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))


def polygon(size, points, k=4):
    m = Image.new("L", (size[0] * k, size[1] * k), 0)
    ImageDraw.Draw(m).polygon([(x * k, y * k) for x, y in points], fill=255)
    return m.resize(size, Image.LANCZOS)


def rounded(size, box, r, k=4):
    m = Image.new("L", (size[0] * k, size[1] * k), 0)
    ImageDraw.Draw(m).rounded_rectangle([v * k for v in box], r * k, fill=255)
    return m.resize(size, Image.LANCZOS)


def grow(m, r):
    """Dilates (or erodes, r < 0) a mask with a round-ish brush."""
    f = ImageFilter.MaxFilter if r > 0 else ImageFilter.MinFilter
    for _ in range(abs(r)):
        m = m.filter(f(3))
    return m


def cut(im, alpha):
    out = im.convert("RGB")
    out.putalpha(alpha)
    return out


def trim(im, pad=2):
    x0, y0, x1, y1 = im.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    return im.crop((max(0, x0 - pad), max(0, y0 - pad), min(im.width, x1 + pad), min(im.height, y1 + pad)))


def fit(im, w, h, fill=1.0):
    """The picture centred in a w x h cell."""
    s = min(w * fill / im.width, h * fill / im.height)
    small = im.resize((round(im.width * s), round(im.height * s)), Image.LANCZOS)
    cell = Image.new("RGBA", (w, h))
    cell.paste(small, ((w - small.width) // 2, (h - small.height) // 2))
    return cell


def bleed(im):
    """Colour under the transparent pixels, so a scaled edge never picks up a light fringe."""
    a = np.asarray(im).copy()
    a[a[..., 3] == 0, :3] = 0  # every cut-out ends in black ink
    return Image.fromarray(a)


def fill_holes(a, known):
    """Push-pull: each hole takes the colour of what surrounds it, smoothly."""
    if known.all() or min(a.shape[:2]) < 2:
        return a
    h, w = (a.shape[0] + 1) // 2 * 2, (a.shape[1] + 1) // 2 * 2
    pa = np.pad(a * known[..., None], ((0, h - a.shape[0]), (0, w - a.shape[1]), (0, 0)))
    pk = np.pad(known.astype(np.float64), ((0, h - a.shape[0]), (0, w - a.shape[1])))
    sa = pa.reshape(h // 2, 2, w // 2, 2, 3).sum((1, 3))
    sk = pk.reshape(h // 2, 2, w // 2, 2).sum((1, 3))
    low = fill_holes(sa / np.maximum(sk, 1)[..., None], sk > 0)
    up = arr(img(low).resize((w, h), Image.BICUBIC))[: a.shape[0], : a.shape[1]]
    return np.where(known[..., None], a, up)


TAB = [(704, 160), (742, 70), (754, 64), (1156, 8), (1168, 12), (1178, 38), (1177, 48), (1148, 138), (1140, 143), (718, 194), (706, 190), (698, 172)]
TAPE = [(1496, 128), (1508, 117), (1526, 106), (1574, 166), (1566, 176), (1543, 189)]


def backdrop(main):
    """The cafeteria without the machine, the panel and the button: they are separate on the game's screen."""
    holes = Image.new("L", main.size, 0)
    d = ImageDraw.Draw(holes)
    d.polygon([(110, 820), (150, 300), (170, 0), (660, 60), (690, 300), (690, 820), (740, 850), (730, 890), (100, 890)], fill=255)
    d.polygon([(690, 60), (740, 40), (1150, 0), (1190, 0), (1190, 105), (1600, 98), (1600, 755), (712, 755), (690, 200)], fill=255)
    d.polygon([(805, 755), (1455, 745), (1455, 790), (1390, 890), (1440, 915), (1080, 941), (590, 941), (590, 905), (800, 905)], fill=255)
    d.rectangle((1478, 0, 1672, 23), fill=255)
    for x in (0, 1650):
        d.rectangle((x, 0, x + 22, 22), fill=255)
        d.rectangle((x, 919, x + 22, 941), fill=255)
    filled = fill_holes(arr(main), np.asarray(holes) == 0)
    soft = img(filled).filter(ImageFilter.GaussianBlur(5))
    return soft.resize((1024, 576), Image.LANCZOS)


def panel(main):
    """The frame, title tab and tape, with a plain inside: the rows are drawn per tier in the game."""
    x0, y0, x1, y1 = 694, 4, 1594, 746
    im = main.crop((x0, y0, x1, y1))
    size = im.size
    inside = Image.new("L", size, 0)
    d = ImageDraw.Draw(inside)
    d.rectangle((755 - x0, 192 - y0, 1558 - x0, 708 - y0), fill=255)
    im.paste(Image.new("RGB", size, NAVY), (0, 0), inside.filter(ImageFilter.GaussianBlur(3)))
    alpha = rounded(size, (725 - x0, 119 - y0, 1587 - x0, 740 - y0), 16)
    for p in (TAB, TAPE):
        alpha = ImageChops.lighter(alpha, polygon(size, [(x - x0, y - y0) for x, y in p]))
    return bleed(cut(im, alpha))


def row_strip(main):
    """One slanted odds row, its emblem painted out."""
    x0, y0, x1, y1 = 756, 194, 1556, 338
    im = main.crop((x0, y0, x1, y1))
    a = arr(im)
    clean = a[:, 500:560].mean(1, keepdims=True)  # an empty stretch of the same row
    a[:, 46:200] = clean
    d = ImageDraw.Draw(im := img(a))
    d.line([(64, 8), (8, 136)], fill=(127, 142, 196), width=6)  # its slanted end, hidden by the emblem in places
    return bleed(cut(im, polygon(im.size, [(64, 4), (795, 4), (736, 140), (4, 140)])))


def paper_cut(sheet, box):
    """One object off the emblem sheet's light grey paper."""
    im = sheet.crop(box)
    a = arr(im)
    paper = (a.min(2) > 188) & (a.max(2) - a.min(2) < 12)
    m = Image.fromarray(np.where(paper, 255, 0).astype(np.uint8))
    flood = Image.new("L", (im.width + 2, im.height + 2), 255)  # only paper joined to the edge is outside
    flood.paste(m, (1, 1))
    ImageDraw.floodfill(flood, (0, 0), 128)
    outside = flood.crop((1, 1, im.width + 1, im.height + 1)).point(lambda v: 255 if v == 128 else 0)
    near = np.asarray(grow(outside, 3)) > 0
    light = a.mean(2) / 212.0  # ink over paper: how much paper shows through
    alpha = np.where(np.asarray(outside) > 0, 0, np.where(near & (a.max(2) - a.min(2) < 40), 1 - light, 1))
    rgb = np.where((near & (alpha < 1))[..., None], 0, a)
    out = img(rgb)
    out.putalpha(img(alpha * 255).convert("L"))
    return trim(bleed(piece(out, [(im.width // 2, im.height // 2)])))  # a neighbour's tip can reach into the box


EMBLEMS = [(0, 20, 305, 310), (325, 0, 570, 335), (572, 0, 880, 300), (882, 30, 1275, 305), (1262, 0, 1600, 330)]
PLATES = [(430, 370, 980, 560), (1000, 370, 1560, 555), (420, 570, 980, 770), (1000, 575, 1560, 770)]


def atlas(cells, columns, w, h):
    out = Image.new("RGBA", (columns * w, -(-len(cells) // columns) * h))
    for i, cell in enumerate(cells):
        out.paste(cell, (i % columns * w, i // columns * h))
    return bleed(out)


def off_purple(im):
    """The reveal picture with its flat purple made transparent; blended edges go back to pure ink."""
    a = arr(im)
    flat = np.abs(a - PURPLE).sum(2) < 60
    near = np.asarray(grow(Image.fromarray(np.where(flat, 255, 0).astype(np.uint8)), 3)) > 0
    t = np.clip((a @ PURPLE) / (PURPLE @ PURPLE), 0, 1)
    ink = near & (np.linalg.norm(a - t[..., None] * PURPLE, axis=2) < 60)
    alpha = np.where(flat, 0, np.where(ink, 1 - t, 1))
    a[ink] = 0
    stain = ~flat & ~ink & (a[..., 2] > a[..., 1] + 45) & (a[..., 2] > 0.72 * a[..., 0])  # purple smears on the outlines
    out = img(fill_holes(a, ~stain & ~flat))
    out.putalpha(img(alpha * 255).convert("L"))
    return out


def piece(im, seeds):
    """The connected objects under the seed points."""
    solid = im.getchannel("A").point(lambda v: 255 if v > 40 else 0)
    for s in seeds:
        assert solid.getpixel(s) > 0, f"no object at {s}"
        ImageDraw.floodfill(solid, s, 128)
    keep = grow(solid.point(lambda v: 255 if v == 128 else 0), 2)
    out = im.copy()
    out.putalpha(ImageChops.darker(im.getchannel("A"), keep))
    return out


BITS = [(100, 230), (1495, 520), (180, 515), (1310, 790), (350, 710), (1287, 145), (1333, 590), (1560, 660), (1450, 720),
        (365, 80), (410, 835), (1520, 350)]
CARD_QUAD = [(445, 101), (1064, 18), (1186, 812), (545, 900)]  # the tilted card's corners in the reveal


def torn_mask(reveal):
    """The torn paper with its black shadow, apart from the burst behind it."""
    a = arr(reveal)
    ring = grow(polygon(reveal.size, CARD_QUAD).point(lambda v: 255 if v > 127 else 0), 34)
    white = (a.min(2) > 205) & (a.max(2) - a.min(2) < 26)
    black = Image.fromarray(np.where(a.max(2) < 46, 255, 0).astype(np.uint8))
    thick = grow(grow(black, -4), 5)
    paper = Image.fromarray(np.where(white, 255, 0).astype(np.uint8))
    body = ImageChops.lighter(grow(ImageChops.darker(paper, ring), 5), ImageChops.darker(thick, grow(ring, 22)))
    body = ImageChops.lighter(body, polygon(reveal.size, CARD_QUAD))
    solid = body.point(lambda v: 255 if v > 127 else 0)
    ImageDraw.floodfill(solid, (800, 500), 128)
    return solid.point(lambda v: 255 if v == 128 else 0).filter(ImageFilter.GaussianBlur(0.8))


def burst(reveal, clear):
    """The zigzag burst all the way round, its middle (hidden by the card) in cream."""
    card = torn_mask(reveal)
    im = clear.copy()
    im.putalpha(ImageChops.subtract(clear.getchannel("A"), grow(card, 2)))
    ImageDraw.Draw(im).polygon([(250, 350), (400, 350), (424, 462), (412, 480), (250, 480)], fill=(0, 0, 0, 0))  # a puff
    parts = piece(im, [(330, 250), (420, 500), (455, 660), (1150, 200), (1180, 300), (1180, 440), (1200, 530), (1230, 660)])
    side = 1300
    box = (815 - side // 2, 455 - side // 2, 815 + side // 2, 455 + side // 2)
    across = parts.crop(box)
    out = Image.new("RGBA", across.size)
    for scale in (1, 0.74, 0.52):  # the sheet only shows the spikes beside the card, so rings of them fill the rest
        ring = fit(across.resize((round(side * scale),) * 2, Image.LANCZOS), side, side, scale)
        for turn in (90, 45, 135, 0):
            out.alpha_composite(ring.rotate(turn + 60 * (1 - scale), Image.BICUBIC))
    d = side * 0.16
    ImageDraw.Draw(out).ellipse((side / 2 - d, side / 2 - d, side / 2 + d, side / 2 + d), fill=(255, 240, 190, 255))
    return bleed(out.resize((1024, 1024), Image.LANCZOS))


def card_back(pack):
    """The pack's own front, framed as a card."""
    w, h, k = CARD[0], CARD[1], 3
    sys.path.insert(0, HERE)
    import layout as L
    (x0, y0, x1, y1), (px, py), s = L.PACK["front"]
    pw, ph = (x1 - x0) * s, (y1 - y0) * s
    art = pack.crop((round(px + pw * 0.12), round(py + ph * 0.17), round(px + pw * 0.88), round(py + ph * 0.83)))
    out = Image.new("RGBA", (w * k, h * k))
    d = ImageDraw.Draw(out)
    d.rounded_rectangle((0, 0, w * k - 1, h * k - 1), 40 * k, fill=(10, 12, 14))
    d.rounded_rectangle((12 * k, 12 * k, (w - 12) * k, (h - 12) * k), 30 * k, fill=(255, 240, 205))
    d.rounded_rectangle((34 * k, 34 * k, (w - 34) * k, (h - 34) * k), 18 * k, fill=(10, 12, 14))
    out = out.resize((w, h), Image.LANCZOS)
    iw, ih = w - 84, h - 84
    scale = max(iw / art.width, ih / art.height)
    art = art.resize((round(art.width * scale), round(art.height * scale)), Image.LANCZOS)
    left, top = (art.width - iw) // 2, (art.height - ih) // 2
    out.paste(art.crop((left, top, left + iw, top + ih)), (42, 42), rounded((iw, ih), (0, 0, iw - 1, ih - 1), 12))
    return bleed(out)


def arrow(plate):
    """A chunky arrow cut from the gold plate's face, with the plate's thickness and ink line."""
    size, shape = (256, 208), [(14, 66), (128, 66), (128, 14), (240, 96), (128, 178), (128, 126), (14, 126)]
    face = polygon(size, shape)
    side = ImageChops.lighter(face, ImageChops.offset(face, 0, 12))
    for d in range(2, 12, 2):
        side = ImageChops.lighter(side, ImageChops.offset(face, 0, d))
    top = plate.crop((60, 24, 440, 118)).convert("RGB").resize(size, Image.LANCZOS)
    im = Image.new("RGB", size, (12, 10, 16))
    im.paste(Image.new("RGB", size, (166, 104, 14)), mask=side)
    im.paste(top, mask=face)
    im.paste((12, 10, 16), mask=ImageChops.subtract(face, grow(face, -2)))
    return cut(im, grow(side, 6))


def stickers(plate):
    """The gold plate once per tier (UiStyle.Rarity, in order): only its paint changes, not the ink or the bare chips."""
    a = arr(plate.convert("RGBA"))
    value = a[..., :3].max(2, keepdims=True)
    paint = np.clip((value - a[..., 2:3]) / np.maximum(value, 1) * 1.35 - 0.15, 0, 1)  # 1 on gold, 0 on cream and ink
    paint *= np.clip(value / 40 - 0.6, 0, 1)
    rainbow = np.array([[255, 77, 77], [255, 154, 46], [255, 224, 61], [76, 217, 100], [59, 140, 255], [162, 76, 255]]) / 255
    across = np.linspace(0, len(rainbow) - 1, a.shape[1])
    band = np.stack([np.interp(across, range(len(rainbow)), rainbow[:, c]) for c in range(3)], 1)[None]
    cells = []
    for color in ((154, 163, 173), (59, 140, 255), (162, 76, 255), (255, 176, 32), None):
        tint = band if color is None else np.array(color)[None, None] / 255
        out = a.copy()
        out[..., :3] = a[..., :3] * (1 - paint) + tint * value * paint
        cells.append(img(out))
    return cells


def main():
    os.makedirs(OUT, exist_ok=True)
    screen, sheet, reveal = source("main_screen.png"), source("emblem_sheet.png"), source("reveal.png")
    clear = off_purple(reveal)
    icon = Image.open(sys.argv[1]).convert("RGBA") if len(sys.argv) > 1 else None
    emblems = [fit(paper_cut(sheet, b), 340, 340, 0.96) for b in EMBLEMS]
    if icon:
        emblems.append(fit(trim(icon), 340, 340, 0.96))
    made = {
        "Backdrop": backdrop(screen),
        "OddsPanel": panel(screen),
        "OddsRow": row_strip(screen),
        "Emblems": atlas(emblems, 3, 340, 340),
        "Plates": atlas([fit(paper_cut(sheet, b), 512, 180) for b in PLATES], 2, 512, 180),
        "Stickers": atlas(stickers(fit(paper_cut(sheet, PLATES[0]), 512, 180)), 2, 512, 180),
        "Arrow": arrow(fit(paper_cut(sheet, PLATES[0]), 512, 180)),
        "Burst": burst(reveal, clear),
        "Bits": atlas([fit(trim(piece(clear, [s])), 256, 256, 0.94) for s in BITS], 4, 256, 256),
        "CardBack": card_back(Image.open(os.path.join(HERE, "export", "CardPack.png")).convert("RGB")),
    }
    for name, im in made.items():
        assert max(im.size) <= 1024, name
        im.save(os.path.join(OUT, name + ".png"), optimize=True)
        print(name, im.size)


if __name__ == "__main__":
    main()
