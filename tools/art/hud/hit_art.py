"""Draws the health bar and hit flash pictures (#7, #23): heart, starburst, speed-line screen edge, hit side.

    python tools/art/hud/hit_art.py <out folder>

Shapes and numbers: vault Design/Bonk Deck Health Bar and Hit Flash (I-7).md. Needs numpy and Pillow.
"""
import re
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

INK = "#1A1A2E"
SS = 4  # drawn this many times bigger, then shrunk, for smooth edges


def flatten(path):
    """Points of one closed SVG path made of absolute M, L, C and Q."""
    points = []
    for command, body in re.findall(r"([MLCQ])([^MLCQZ]*)", path):
        n = np.array(re.findall(r"-?[\d.]+", body), float).reshape(-1, 2)
        if command in "ML":
            points += list(n)
            continue
        step = 3 if command == "C" else 2
        t = np.linspace(0, 1, 40)[1:, None]
        for k in range(0, len(n), step):
            p, c = points[-1], n[k : k + step]
            if command == "C":
                curve = (1 - t) ** 3 * p + 3 * (1 - t) ** 2 * t * c[0] + 3 * (1 - t) * t**2 * c[1] + t**3 * c[2]
            else:
                curve = (1 - t) ** 2 * p + 2 * (1 - t) * t * c[0] + t**2 * c[1]
            points += list(curve)
    return [(x * SS, y * SS) for x, y in points]


def stroke(draw, points, width, colour):
    r = width * SS / 2
    draw.line(points, fill=colour, width=round(2 * r))
    for x, y in points:
        draw.ellipse((x - r, y - r, x + r, y + r), fill=colour)


def heart():
    im = Image.new("RGBA", (256 * SS, 256 * SS))
    d = ImageDraw.Draw(im)
    body = flatten("M128 73 C87 7 18 31 18 96 C18 139 55 174 112 220 Q128 234 144 220 C201 174 238 139 238 96 C238 31 169 7 128 73")
    d.polygon(body, fill="#B82054")
    stroke(d, body, 22, INK)
    d.polygon(flatten("M128 76 C89 18 29 38 29 96 C29 130 64 162 114 195 Q128 206 142 195 C192 162 227 130 227 96 C227 38 167 18 128 76"), fill="#FF435E")
    d.polygon(flatten("M35 90 C42 38 95 34 128 83 C157 43 204 37 220 81 C199 58 158 65 128 104 C98 69 62 58 35 90"), fill="#FF7280")
    stroke(d, flatten("M58 99 Q61 71 88 70"), 19, "white")
    d.ellipse([v * SS for v in (56, 123, 72, 139)], fill="white")
    return im.resize((256, 256), Image.LANCZOS)


def starburst():
    im = Image.new("RGBA", (256 * SS, 256 * SS))
    d = ImageDraw.Draw(im)
    star = flatten("M128 61 L169 13 L171 75 L237 51 L197 108 L245 133 L187 151 L222 208 L158 187 L138 244 L105 192 L46 226 L67 164 L11 144 L64 111 L20 60 L88 77 L86 18 L128 61")
    d.polygon(star, fill="white")
    stroke(d, star, 14, INK)
    return im.resize((256, 256), Image.LANCZOS)


def rgba(colour, alpha):
    return (*bytes.fromhex(colour[1:]), round(255 * alpha))


def hurt_edge(width=1024, height=576, seed=23):
    """The red screen edge: a soft wash, then speed lines aimed at the centre. The middle 60 % is empty.

    The side lines are short and faint in the middle third of the height, where enemies stand.
    """
    rng = np.random.default_rng(seed)
    w, h = width * 2, height * 2
    x = np.minimum(np.arange(w) + 0.5, w - np.arange(w) - 0.5) / w
    y = np.minimum(np.arange(h) + 0.5, h - np.arange(h) - 0.5) / h
    at, alpha = [0, 0.035, 0.08, 0.14, 0.18], [0.88, 0.66, 0.36, 0.10, 0]
    side, top = np.interp(x, at, alpha)[None, :], np.interp(y, at, alpha)[:, None]
    im = np.zeros((h, w, 4), np.uint8)
    im[..., :3] = rgba("#FF092E", 1)[:3]
    im[..., 3] = np.round(255 * (1 - (1 - side) * (1 - top)))
    im = Image.fromarray(im, "RGBA")
    centre = np.array([w / 2, h / 2])

    def wedge(base_a, base_b, tip, colour, a):
        layer = Image.new("RGBA", im.size)
        ImageDraw.Draw(layer).polygon([tuple(base_a), tuple(base_b), tuple(tip)], fill=rgba(colour, a))
        im.alpha_composite(layer)

    count = 0
    for edge, slots, reach in (("top", 23, 0.19), ("bottom", 23, 0.19), ("left", 13, 0.17), ("right", 13, 0.17)):
        flat = edge in ("top", "bottom")
        along, deep = (w, h) if flat else (h, w)
        slot = along / slots
        for k in range(slots):
            mid = (k + 0.5 + rng.uniform(-0.25, 0.25)) * slot
            eye_level = not flat and 0.3 < mid / along < 0.7
            length = deep * (0.06 if eye_level else reach * (rng.uniform(0.8, 1) if k % 2 else rng.uniform(0.4, 0.65)))
            base = slot * rng.uniform(0.4, 0.75)
            wall = 0 if edge in ("top", "left") else deep
            strong = 0.6 if eye_level else 1

            def on_edge(v):
                return np.array([v, wall] if flat else [wall, v], float)

            a, m, b = on_edge(mid - base / 2), on_edge(mid), on_edge(mid + base / 2)
            aim = centre - m
            inward = abs(aim[1] if flat else aim[0])

            def tip(from_, depth):
                return from_ + aim * (depth / inward)

            wedge(a, b, tip(m, length), "#FF092E", 0.72 * strong)
            wedge(a, a + (b - a) * 0.6, tip(a + (b - a) * 0.3, length * 0.62), "#CA0023", 0.45 * strong)
            if count % 3 == 1:  # a few pale cuts, for the comic look
                c = a + (b - a) * 0.72
                wedge(c, c + (b - a) * 0.12, tip(c, length * 0.6), "#FFADA3", 0.8 * strong)
            count += 1

    out = np.array(im.resize((width, height), Image.LANCZOS))
    out[..., 3] = np.minimum(out[..., 3], round(255 * 0.88))
    out[round(height * 0.2) : round(height * 0.8), round(width * 0.2) : round(width * 0.8), 3] = 0
    out[out[..., 3] == 0] = (*rgba("#FF092E", 1)[:3], 0)  # red under the clear pixels, so scaling makes no dark rim
    return Image.fromarray(out, "RGBA")


def spike(body, shade, shine):
    """The mark for the side a hit came from (HitSide.luau): points up, its base bends round the crosshair below it."""
    width, height, r = 256, 128, 164
    im = Image.new("RGBA", (width * SS, height * SS))
    draw = ImageDraw.Draw(im)

    def on(turn, reach):
        a = np.radians(turn)
        return ((width / 2 + reach * np.sin(a)) * SS, (243 - reach * np.cos(a)) * SS)

    side = [(37, 2), (27, 17), (23.5, 13), (15, 36), (10.5, 27), (0, 72)]  # degrees, px above the base
    base = [on(a, r) for a in range(36, -37, -2)]
    outline = [on(-a, r + up) for a, up in side] + [on(a, r + up) for a, up in side[-2::-1]] + base
    stroke(draw, outline + outline[:1], 20, INK)
    draw.polygon(outline, fill=body)
    half = [(0, 66), (9.5, 25), (15, 32), (23, 11), (27, 14), (35, 3)]
    draw.polygon([on(a, r + up) for a, up in half] + [on(a, r + 2) for a in range(34, 3, -2)], fill=shade)
    draw.polygon([on(-1.5, r + 58), on(-7, r + 24), on(-4, r + 22)], fill=shine)
    return im.resize((width, height), Image.LANCZOS)


def hit_side():
    """Red for a hit that hurt, then blue for one the shield took."""
    sheet = Image.new("RGBA", (512, 128))
    sheet.paste(spike("#FF1F3D", "#C2002A", "#FFD0C8"), (0, 0))
    sheet.paste(spike("#46CFFF", "#258BFF", "#E0FCFF"), (256, 0))
    return sheet


if __name__ == "__main__":
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    for name, picture in {
        "hp_heart": heart(),
        "hp_burst": starburst(),
        "hurt_edge": hurt_edge(),
        "hit_side": hit_side(),
    }.items():
        picture.save(folder / f"{name}.png")
        print(name, picture.size)
