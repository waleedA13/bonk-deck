"""Banana Drop's floor peel: the banana of its card picture, made to be read from every side of a first person view.
And the star that circles the head of whoever slips on it.

python tools/art/cards/banana_peel.py  ->  export/BananaPeel.glb, DizzyStar.glb (one mesh each, ink outline included)
and BananaPeel.png, the picture of both. 1 unit = 1 stud. The peel's feet are at y = 0 and its face looks along +z; its
strips reach 1.3 studs out, as far as the server's trigger box (2.5 studs across). The star's middle is at 0.
"""

import json
import math
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).parent / "export"
SIZE = 512
YELLOW, DEEP, LIGHT = (255, 208, 22), (238, 150, 8), (255, 236, 92)
CREAM, CREAM_DIM = (255, 244, 196), (240, 208, 130)
BROWN, BROWN_DARK, INK = (122, 66, 38), (78, 40, 28), (24, 20, 34)
# Cells of the picture, in px: left, top, right, bottom
BODY, FLAP, STEM, BLACK = (0, 0, 512, 288), (0, 296, 384, 504), (392, 296, 504, 400), (408, 416, 488, 496)
OUTLINE = 0.05

verts, norms, uvs, faces = [], [], [], []


def uv(cell, u, v):
    left, top, right, bottom = cell
    return ((left + 2 + u * (right - left - 4)) / SIZE, (top + 2 + v * (bottom - top - 4)) / SIZE)


def add(points, coords, tris, inside_out=0.0):
    """One smooth shell. `inside_out`: a black copy this much bigger, turned round, so only its far side shows."""
    p, t = np.array(points, float), np.array(tris, int)
    key = np.round(p, 5)
    _, weld = np.unique(key, axis=0, return_inverse=True)
    weld = weld.reshape(-1)
    face = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
    if np.einsum("ij,ij->", p[t[:, 0]] - p.mean(0), face) < -1e-6:  # a single facet keeps its own way round
        t, face = t[:, ::-1], -face
    total = np.zeros((weld.max() + 1, 3))
    for corner in range(3):
        np.add.at(total, weld[t[:, corner]], face)
    n = total[weld]
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    if inside_out:
        p, t, n = p + n * inside_out, t[:, ::-1], -n
        coords = [uv(BLACK, 0.5, 0.5)] * len(p)
    start = sum(len(v) for v in verts)
    verts.append(p), norms.append(n), uvs.append(np.array(coords)), faces.append(t + start)


def rings(loops, cell, closed_top=True, closed_bottom=True, rows=None):
    """Joins loops of points. The last point of a loop repeats the first, so the picture's seam has two sides."""
    points, coords, tris = [], [], []
    wide = len(loops[0])
    for j, loop in enumerate(loops):
        v = rows[j] if rows else j / (len(loops) - 1)
        for i, point in enumerate(loop):
            points.append(point), coords.append(uv(cell, i / (wide - 1), v))
    for j in range(len(loops) - 1):
        for i in range(wide - 1):
            a, b = j * wide + i, (j + 1) * wide + i
            tris += [(a, b, a + 1), (a + 1, b, b + 1)]
    for close, j in ((closed_bottom, 0), (closed_top, len(loops) - 1)):
        if close:
            middle = len(points)
            points.append(np.mean(loops[j][:-1], axis=0))
            coords.append(uv(cell, 0.5, rows[j] if rows else j / (len(loops) - 1)))
            for i in range(wide - 1):
                a = j * wide + i
                tris.append((middle, a, a + 1) if j == 0 else (middle, a + 1, a))
    return points, coords, tris


def spline(keys, t):
    """Catmull-Rom through rows of numbers, `t` 0 to 1."""
    k = np.array(keys, float)
    x = t * (len(k) - 1)
    i = min(int(x), len(k) - 2)
    f = x - i
    a, b, c, d = k[max(i - 1, 0)], k[i], k[i + 1], k[min(i + 2, len(k) - 1)]
    return 0.5 * (2 * b + (c - a) * f + (2 * a - 5 * b + 4 * c - d) * f**2 + (3 * b - a - 3 * c + d) * f**3)


# x, y, z of the middle, half width: a banana that leans over and gets thin at the neck
TRUNK = [(0, 0.2, 0, 0.36), (0, 0.42, 0.01, 0.47), (0.02, 0.72, 0.02, 0.455), (0.09, 1.02, 0.01, 0.35), (0.2, 1.3, -0.02, 0.23), (0.31, 1.5, -0.04, 0.165)]
NECK = [(0.295, 1.47, -0.037, 0.185), (0.33, 1.55, -0.045, 0.2), (0.385, 1.68, -0.055, 0.215), (0.42, 1.755, -0.06, 0.17)]


def tube(keys, count, wide, ridge):
    loops = []
    for j in range(count):
        t = j / (count - 1)
        x, y, z, r = spline(keys, t)
        ahead, behind = spline(keys, min(t + 0.02, 1)), spline(keys, max(t - 0.02, 0))
        up = (ahead - behind)[:3]
        up /= np.linalg.norm(up)
        right = np.cross(up, (0, 0, 1))
        right /= np.linalg.norm(right)
        front = np.cross(right, up)
        loop = []
        for i in range(wide + 1):
            a = 2 * math.pi * i / wide
            out = r * (1 + ridge * math.cos(5 * (a - math.pi)))
            loop.append(np.array((x, y, z)) - right * out * math.sin(a) - front * out * math.cos(a))
        loops.append(loop)
    return loops


# How far out, how high, half width, thickness, for the four strips
STRIP = [(0.2, 0.7, 0.2, 0.05), (0.4, 0.52, 0.33, 0.07), (0.62, 0.27, 0.38, 0.075), (0.86, 0.12, 0.35, 0.07), (1.07, 0.12, 0.26, 0.06), (1.2, 0.19, 0.18, 0.055), (1.26, 0.27, 0.1, 0.045)]
STRIPS = [(47, 1.0, 0.0), (133, 0.95, 0.05), (222, 1.0, -0.02), (314, 0.96, 0.07)]  # degrees, length, curl
# Round the strip: across (-1 to 1), up (-1 to 1). Starts under it; the cream lies between the two rims
SHAPE = [(0, -1), (-0.85, -0.6), (-1, 0.3), (-0.84, 1), (0, 0.35), (0.84, 1), (1, 0.3), (0.85, -0.6)]
INK_SHAPE = [(0, -1), (-0.85, -0.6), (-0.95, 1), (0, 1), (0.95, 1), (0.85, -0.6)]
STATIONS = [0, 0.16, 0.32, 0.48, 0.62, 0.75, 0.87, 0.95, 1]


def strip(angle, long, curl, shape):
    a = math.radians(angle)
    out, side = np.array((math.sin(a), 0, math.cos(a))), np.array((math.cos(a), 0, -math.sin(a)))
    loops = []
    for t in STATIONS:
        r, y, w, h = spline(STRIP, t)
        d = spline(STRIP, min(t + 0.03, 1)) - spline(STRIP, max(t - 0.03, 0))
        along = out * d[0] + np.array((0, d[1], 0))
        along /= np.linalg.norm(along)
        up = np.cross(along, side) * 1.0
        if up[1] < 0:
            up = -up
        middle = out * r * long + np.array((0, y + curl * t**3, 0))
        loop = [middle + side * w * x + up * h * u for x, u in shape]
        loops.append(loop + [loop[0]])
    return loops


def ellipse(draw, x, y, w, h, color, turn=0.0):
    pts = []
    for i in range(48):
        a = 2 * math.pi * i / 48
        px, py = w * math.cos(a), h * math.sin(a)
        pts.append((x + px * math.cos(turn) - py * math.sin(turn), y + px * math.sin(turn) + py * math.cos(turn)))
    draw.polygon(pts, color)


def blend(a, b, t):
    t = np.clip(t, 0, 1)[..., None]
    return np.array(a) * (1 - t) + np.array(b) * t


def picture():
    s = 4
    big = np.zeros((SIZE * s, SIZE * s, 3))
    big[:] = YELLOW

    def cell(c):
        left, top, right, bottom = (q * s for q in c)
        v, u = np.mgrid[0 : bottom - top, 0 : right - left]
        return (slice(top, bottom), slice(left, right)), u / (right - left), v / (bottom - top)

    where, u, v = cell(BODY)  # v 0 is the foot; the face is at u 0.5
    skin = blend(DEEP, YELLOW, v / 0.42)
    ridge = 0.5 + 0.5 * np.cos((u - 0.5) * 2 * math.pi * 5)
    skin = blend_over(skin, DEEP, 0.34 * (1 - ridge) ** 3)
    skin = blend_over(skin, LIGHT, 0.6 * ridge**4 * np.clip((v - 0.2) / 0.3, 0, 1))
    skin = blend_over(skin, (150, 176, 40), 0.55 * np.clip((v - 0.86) / 0.14, 0, 1))  # a little green at the neck
    big[where] = skin
    where, u, v = cell(FLAP)  # u goes round the strip, v out to its tip
    skin = blend(YELLOW, DEEP, np.abs(v - 0.45) * 0.9 + 0.1)
    cream = blend(CREAM_DIM, CREAM, v / 0.3)
    cream = blend_over(cream, CREAM_DIM, 0.75 * (0.5 + 0.5 * np.cos((u - 0.5) * 2 * math.pi * 14)) ** 6 * (1 - v))
    cream = blend_over(cream, CREAM_DIM, np.clip((v - 0.86) / 0.1, 0, 1))
    edge = 0.114
    off = np.abs(u - 0.5)
    skin = np.where((off < edge)[..., None], cream, skin)
    skin = np.where(((off >= edge) & (off < edge + 0.014))[..., None], np.array(DEEP) * 0.86, skin)
    skin = np.where((v > 0.95)[..., None], np.array(BROWN), skin)
    big[where] = skin
    where, u, v = cell(STEM)
    big[where] = blend_over(blend(BROWN, BROWN_DARK, 1 - v), (160, 96, 56), 0.7 * np.clip(np.cos((u - 0.42) * 2 * math.pi), 0, 1) ** 3)
    where, _, _ = cell(BLACK)
    big[where] = INK

    image = Image.fromarray(np.clip(big, 0, 255).astype(np.uint8))
    draw = ImageDraw.Draw(image)
    w, h = (BODY[2] - BODY[0]) * s, (BODY[3] - BODY[1]) * s
    # The face of the card picture: two eyes and an open smile
    for side in (-1, 1):
        ellipse(draw, w * (0.5 + side * 0.066), h * 0.52, w * 0.019, h * 0.066, INK, side * 0.12)
        ellipse(draw, w * (0.5 + side * 0.066) - w * 0.006, h * 0.553, w * 0.0065, h * 0.019, (255, 255, 255))
    mouth = [(0.5 - 0.05, 0.41), (0.5 + 0.05, 0.41), (0.5 + 0.034, 0.325), (0.5 + 0.012, 0.295), (0.5 - 0.012, 0.295), (0.5 - 0.034, 0.325)]
    draw.polygon([(w * x, h * y) for x, y in mouth], INK)
    ellipse(draw, w * 0.5, h * 0.325, w * 0.02, h * 0.024, (232, 84, 70))
    # One wet highlight and a few ripe freckles
    ellipse(draw, w * 0.418, h * 0.66, w * 0.0085, h * 0.075, (255, 252, 226), -0.1)
    for x, y, r in ((0.27, 0.5, 5), (0.3, 0.62, 3.2), (0.72, 0.45, 4.4), (0.76, 0.58, 3), (0.12, 0.55, 5), (0.93, 0.42, 4)):
        ellipse(draw, w * x, h * y, r * s, r * s * 0.7, (176, 104, 20))
    return image.resize((SIZE, SIZE), Image.LANCZOS)


def blend_over(base, color, t):
    t = np.clip(t, 0, 1)[..., None]
    return base * (1 - t) + np.array(color) * t


def peel():
    add(*rings(tube(TRUNK, 9, 15, 0.035), BODY, closed_top=False))
    add(*rings(tube(NECK, 4, 10, 0.05), STEM, closed_bottom=False))
    add(*rings(tube(TRUNK, 6, 10, 0.03), BODY, closed_top=False), inside_out=OUTLINE)
    add(*rings(tube(NECK, 3, 8, 0), STEM, closed_bottom=False), inside_out=OUTLINE)
    for angle, long, curl in STRIPS:
        add(*rings(strip(angle, long, curl, SHAPE), FLAP, rows=STATIONS))
        add(*rings(strip(angle, long, curl, INK_SHAPE), FLAP), inside_out=OUTLINE)
    p, n, t, f = take()
    p[:, 1] -= p[:, 1].min()
    return p, n, t, f


def star():
    """A fat five pointed star, flat facets on both sides."""

    def corners(tip, notch):
        turns = [math.pi * i / 5 for i in range(10)]
        return [((notch if i % 2 else tip) * math.sin(a), (notch if i % 2 else tip) * math.cos(a), 0) for i, a in enumerate(turns)]

    gold = [uv(BODY, 0.9, v) for v in (0.6, 0.12, 0.34)]  # middle, tip, notch
    for tip, notch, thick, ink in ((0.44, 0.23, 0.15, False), (0.55, 0.28, 0.1, True)):
        loop = corners(tip, notch)
        for z in (thick, -thick):
            for i in range(10):
                tri = [(0, 0, z), loop[(i + 1) % 10], loop[i]]
                colors = [gold[0], gold[1 + (i + 1) % 2], gold[1 + i % 2]]
                order = [(0, 1, 2)] if (z > 0) != ink else [(0, 2, 1)]
                add(tri, [uv(BLACK, 0.5, 0.5)] * 3 if ink else colors, order)
    return take()


def take():
    """Everything added since the last time, as one mesh."""
    p, n, t, f = (np.concatenate(x) for x in (verts, norms, uvs, faces))
    for made in (verts, norms, uvs, faces):
        made.clear()
    area = np.linalg.norm(np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]), axis=1)
    return p, n, t, f[area > 1e-7]


def write_glb(path, p, n, t, f):
    chunks = [p.astype("<f4").tobytes(), n.astype("<f4").tobytes(), t.astype("<f4").tobytes(), f.astype("<u2").tobytes()]
    views, at = [], 0
    for i, chunk in enumerate(chunks):
        views.append({"buffer": 0, "byteOffset": at, "byteLength": len(chunk), "target": 34963 if i == 3 else 34962})
        at += len(chunk)
    data = b"".join(chunks)
    data += b"\0" * (-len(data) % 4)
    doc = {
        "asset": {"version": "2.0"},
        "scene": 0,
        "scenes": [{"nodes": [0]}],
        "nodes": [{"mesh": 0, "name": path.stem}],
        "meshes": [{"name": path.stem, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
        "buffers": [{"byteLength": len(data)}],
        "bufferViews": views,
        "accessors": [
            {"bufferView": 0, "componentType": 5126, "count": len(p), "type": "VEC3", "min": p.min(0).tolist(), "max": p.max(0).tolist()},
            {"bufferView": 1, "componentType": 5126, "count": len(n), "type": "VEC3"},
            {"bufferView": 2, "componentType": 5126, "count": len(t), "type": "VEC2"},
            {"bufferView": 3, "componentType": 5123, "count": int(f.size), "type": "SCALAR"},
        ],
    }
    text = json.dumps(doc).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(data)))
        out.write(struct.pack("<I4s", len(text), b"JSON") + text)
        out.write(struct.pack("<I4s", len(data), b"BIN\0") + data)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    for name, make in (("BananaPeel", peel), ("DizzyStar", star)):
        p, n, t, f = make()
        write_glb(OUT / f"{name}.glb", p, n, t, f)
        middle = (p.max(0) + p.min(0)) / 2
        print(f"{name}: {len(f)} triangles, size {np.round(np.ptp(p, axis=0), 2)}, middle {np.round(middle, 3)}")
    picture().save(OUT / "BananaPeel.png", optimize=True)
