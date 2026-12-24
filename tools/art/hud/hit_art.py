"""Draws the health bar and hit flash pictures (#7, #23): heart, starburst, halftone tile, speed-line screen edge.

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


def dots():
    """One repeat of a staggered dot grid, drawn 8 px wide: 2.7 px dots, 5.7 px apart."""
    size, r = 64, 64 * 2.7 / 8 / 2
    im = Image.new("L", (size * SS, size * SS))
    d = ImageDraw.Draw(im)
    for x, y in [(0, 0), (size, 0), (0, size), (size, size), (size / 2, size / 2)]:
        d.ellipse([v * SS for v in (x - r, y - r, x + r, y + r)], fill=255)
    out = Image.new("RGBA", (size, size), INK)
    out.putalpha(im.resize((size, size), Image.LANCZOS))
    return out


def rgba(colour, alpha):
    return (*bytes.fromhex(colour[1:]), round(255 * alpha))


def hurt_edge(width=1024, height=576, reach=0.192, seed=23):
    """The red screen edge: a soft wash, then speed lines aimed at the centre. The middle 60 % is empty."""
    rng = np.random.default_rng(seed)
    w, h = width * 2, height * 2
    x = np.minimum(np.arange(w) + 0.5, w - np.arange(w) - 0.5) / w
    y = np.minimum(np.arange(h) + 0.5, h - np.arange(h) - 0.5) / h
    at, alpha = [0, 0.0422, 0.0883, 0.1498, reach], [0.76, 0.58, 0.30, 0.07, 0]
    side, top = np.interp(x, at, alpha)[None, :], np.interp(y, at, alpha)[:, None]
    wash = 1 - (1 - side) * (1 - top)
    im = np.zeros((h, w, 4), np.uint8)
    im[..., :3] = rgba("#FF092E", 1)[:3]
    im[..., 3] = np.round(255 * wash)
    im = Image.fromarray(im, "RGBA")
    centre = np.array([w / 2, h / 2])

    def wedge(base_a, base_b, tip, colour, a):
        layer = Image.new("RGBA", im.size)
        ImageDraw.Draw(layer).polygon([tuple(base_a), tuple(base_b), tuple(tip)], fill=rgba(colour, a))
        im.alpha_composite(layer)

    count = 0
    for edge, slots in (("top", 27), ("bottom", 27), ("left", 15), ("right", 15)):
        flat = edge in ("top", "bottom")
        along, deep = (w, h) if flat else (h, w)
        slot = along / slots
        third = int(rng.integers(3))
        for k in range(slots):
            mid = (k + 0.5 + rng.uniform(-0.25, 0.25)) * slot
            long = (k + third) % 3 == 0
            length = deep * (rng.uniform(0.14, 0.186) if long else rng.uniform(0.054, 0.13))
            base = 2 * rng.uniform(10, 35) * (1 if long else 0.8)
            wall = 0 if edge in ("top", "left") else deep

            def on_edge(v):
                return np.array([v, wall] if flat else [wall, v], float)

            a, b = on_edge(mid - base / 2), on_edge(mid + base / 2)
            aim = centre - on_edge(mid)
            inward = abs(aim[1] if flat else aim[0])

            def tip(from_, depth):
                return from_ + aim * (min(depth, reach * deep) / inward)

            m = on_edge(mid)
            wedge(a, b, tip(m, length), "#FF092E", 0.76)
            wedge(a, a + (b - a) * 0.68, tip(a + (b - a) * 0.34, length * 0.64), "#CA0023", 0.50)
            s = b + (b - a) / base * 7
            wedge(s, s + (b - a) * 0.15, tip(s, length * 1.17), "#FF092E", 0.82)
            if count % 3 != 2:
                c = a + (b - a) * 0.74
                wedge(c, c + (b - a) * 0.15, tip(c, length * 0.62), "#FFADA3", 0.76)
            count += 1

    out = np.array(im.resize((width, height), Image.LANCZOS))
    out[..., 3] = np.minimum(out[..., 3], round(255 * 0.9))
    out[round(height * 0.2) : round(height * 0.8), round(width * 0.2) : round(width * 0.8), 3] = 0
    out[out[..., 3] == 0] = (*rgba("#FF092E", 1)[:3], 0)  # red under the clear pixels, so scaling makes no dark rim
    return Image.fromarray(out, "RGBA")


if __name__ == "__main__":
    folder = Path(sys.argv[1])
    folder.mkdir(parents=True, exist_ok=True)
    for name, picture in {
        "hp_heart": heart(),
        "hp_burst": starburst(),
        "hp_dots": dots(),
        "hurt_edge": hurt_edge(),
    }.items():
        picture.save(folder / f"{name}.png")
        print(name, picture.size)
