"""Banana Drop's floor peel: the banana of its card picture, made to be read from every side of a first person view.
And the star that circles the head of whoever slips on it.

python tools/art/cards/banana_peel.py  ->  export/BananaPeel.glb, DizzyStar.glb (one mesh each, ink outline included)
and BananaPeel.png, the picture of both: flat colours with hard edges, as on the card. 1 unit = 1 stud. The peel's feet are
at y = 0 and its face looks along +z and up; it is as wide as the server's trigger box (2.5 studs), and the game draws it
a fifth smaller (`SMALLER` in BananaPeelFx). The star's middle is at 0.
"""

import json
import math
import struct
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).parent / "export"
SIZE = 512
YELLOW, SHADOW, LIGHT, EDGE = (255, 220, 22), (239, 163, 0), (255, 243, 154), (255, 185, 22)
CREAM, CREAM_DIM = (255, 240, 166), (240, 205, 110)
BROWN, BROWN_DARK, INK = (135, 70, 47), (94, 46, 36), (26, 26, 46)
GOLD, GOLD_LOW = (255, 220, 50), (255, 171, 25)
# Cells of the picture, in px: left, top, right, bottom
BODY, FLAP, STEM, BLACK = (0, 0, 512, 288), (0, 296, 384, 504), (392, 296, 504, 400), (392, 408, 440, 504)
STAR_TOP, STAR_LOW = (448, 408, 504, 452), (448, 460, 504, 504)
OUTLINE = 0.075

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


# x, y, z of the middle, half width: a fat banana whose neck goes crooked, leaning back so its face looks up at you
TRUNK = [(-0.03, 0.2, 0.07, 0.38), (-0.05, 0.42, 0.05, 0.47), (-0.05, 0.7, -0.02, 0.45), (0.0, 0.98, -0.12, 0.35), (0.14, 1.2, -0.2, 0.24), (0.33, 1.34, -0.25, 0.17)]
NECK = [(0.3, 1.32, -0.243, 0.185), (0.4, 1.38, -0.262, 0.2), (0.55, 1.45, -0.28, 0.215), (0.64, 1.49, -0.29, 0.175)]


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
STRIP = [(0.2, 0.68, 0.22, 0.05), (0.4, 0.5, 0.34, 0.07), (0.62, 0.25, 0.4, 0.075), (0.86, 0.1, 0.38, 0.07), (1.02, 0.06, 0.3, 0.06), (1.11, 0.045, 0.21, 0.055), (1.16, 0.035, 0.1, 0.045)]
# Degrees, length, width, how high the tip curls: the card's three, and one behind
STRIPS = [(322, 1.05, 1.1, 0), (55, 1.05, 1.0, 0.24), (160, 0.98, 0.9, 0), (248, 1.05, 0.95, 0.55)]
# Round the strip: across (-1 to 1), up (-1 to 1). Starts under it; the cream lies between the two rims
SHAPE = [(0, -1), (-0.85, -0.6), (-1, 0.3), (-0.84, 1), (0, 0.35), (0.84, 1), (1, 0.3), (0.85, -0.6)]
# Its ink goes round the edge at half height: over the rim it would show from above, under it from below
INK_SHAPE = [(0, -1), (-0.88, -0.7), (-1, -0.1), (0, -0.1), (1, -0.1), (0.88, -0.7)]
STATIONS = [0, 0.18, 0.36, 0.52, 0.66, 0.78, 0.86, 0.92, 0.965, 1]


def strip(angle, long, broad, curl, shape, ink=0.0):
    a = math.radians(angle)
    out, side = np.array((math.sin(a), 0, math.cos(a))), np.array((math.cos(a), 0, -math.sin(a)))

    def middle(t):
        r, y, _, _ = spline(STRIP, t)
        return out * (r * long - 0.16 * curl * t**6) + np.array((0, y + curl * t**2.6, 0))

    loops = []
    for t in STATIONS:
        _, _, w, h = spline(STRIP, t)
        along = middle(min(t + 0.03, 1)) - middle(max(t - 0.03, 0))
        along /= np.linalg.norm(along)
        up = np.cross(along, side)
        if np.dot(up, np.array((0, 1, 0)) - out * 0.5) < 0:
            up = -up
        flat = min(max((0.95 - t) / 0.15, 0), 1)  # the hollow runs out before the tip, or it ends in a notch
        foot = middle(t) + along * ink * 0.6 * (t == 1)
        loop = [foot + side * (w * broad + ink * (t < 1)) * x + up * (h * (u if u < 0 else 0.35 + (u - 0.35) * flat) - ink * (u < -0.5)) for x, u in shape]
        loops.append(loop + [loop[0]])
    return loops


def picture():
    s = 4
    big = np.zeros((SIZE * s, SIZE * s, 3))
    big[:] = YELLOW

    def paint(c, layers):
        """Layers of (where it is, colour), the later ones on top."""
        left, top, right, bottom = (q * s for q in c)
        v, u = np.mgrid[0 : bottom - top, 0 : right - left]
        u, v = u / (right - left), v / (bottom - top)
        for mask, color in layers(u, v):
            big[top:bottom, left:right][mask] = color

    # v 0 is the foot, the face is at u 0.5. One hard shadow down its left cheek, as on the card, one broad light
    paint(BODY, lambda u, v: [
        ((u > 0.63 + 0.012 * np.sin(v * 9)) & (u < 0.86), SHADOW),
        ((u > 0.335 - 0.02 * v) & (u < 0.372 - 0.02 * v) & (v > 0.36) & (v < 0.9), LIGHT),
        (v > 0.965, SHADOW),
    ])
    # u goes round the strip, v out to its tip. The cream keeps a wide yellow rim
    inner = lambda v: 0.098 * np.sqrt(np.clip((0.95 - v) / 0.09, 0, 1))
    paint(FLAP, lambda u, v: [
        (np.abs(u - 0.5) > 0.25, EDGE),
        (np.abs(u - 0.5) < inner(v) + 0.012, SHADOW),
        (np.abs(u - 0.5) < inner(v), CREAM),
        ((np.abs(u - 0.5) < inner(v)) & (v < 0.2), CREAM_DIM),
    ])
    paint(STEM, lambda u, v: [(u >= 0, BROWN), ((u > 0.62) & (u < 0.9) | (v > 0.94), BROWN_DARK)])
    for c, color in ((BLACK, INK), (STAR_TOP, GOLD), (STAR_LOW, GOLD_LOW)):
        paint(c, lambda u, v, color=color: [(u >= 0, color)])

    image = Image.fromarray(big.astype(np.uint8))
    draw = ImageDraw.Draw(image)
    w, h = (BODY[2] - BODY[0]) * s, (BODY[3] - BODY[1]) * s
    # The face of the card: two solid eyes, a little angular and up the lean, and an open smile
    eye = [(-0.55, 1), (0.45, 1), (1, 0.4), (1, -0.45), (0.5, -1), (-0.5, -1), (-1, -0.45), (-1, 0.4)]
    for side in (-1, 1):
        draw.polygon([(w * (0.482 + side * 0.078 + x * 0.031), h * (0.6 + y * 0.095)) for x, y in eye], INK)
    draw.polygon([(w * x, h * y) for x, y in ((0.425, 0.44), (0.575, 0.44), (0.545, 0.305), (0.455, 0.305))], INK)
    return image.resize((SIZE, SIZE), Image.LANCZOS)


def peel():
    add(*rings(tube(TRUNK, 9, 15, 0.035), BODY, closed_top=False))
    add(*rings(tube(NECK, 4, 10, 0.05), STEM, closed_bottom=False))
    slim = [(x, y, z, r - 0.07 * (y < 0.6)) for x, y, z, r in TRUNK]  # no ink of the body through the flaps
    add(*rings(tube(slim, 6, 10, 0.03), BODY, closed_top=False), inside_out=OUTLINE)
    add(*rings(tube(NECK, 3, 8, 0), STEM, closed_bottom=False), inside_out=OUTLINE)
    for shape in STRIPS:
        add(*rings(strip(*shape, SHAPE), FLAP, rows=STATIONS))
        add(*rings(strip(*shape, INK_SHAPE, 0.065), FLAP), inside_out=1e-6)
    p, n, t, f = take()
    p[:, 1] -= p[:, 1].min()
    return p, n, t, f


def star():
    """A fat five pointed star, flat facets on both sides."""

    def corners(tip, notch):
        turns = [math.pi * i / 5 for i in range(10)]
        return [((notch if i % 2 else tip) * math.sin(a), (notch if i % 2 else tip) * math.cos(a), 0) for i, a in enumerate(turns)]

    for tip, notch, thick, ink in ((0.44, 0.23, 0.15, False), (0.55, 0.29, 0.1, True)):
        loop = corners(tip, notch)
        for z in (thick, -thick):
            for i in range(10):
                tri = [(0, 0, z), loop[(i + 1) % 10], loop[i]]
                color = BLACK if ink else STAR_LOW if (loop[i][1] + loop[(i + 1) % 10][1] < 0) else STAR_TOP
                order = [(0, 1, 2)] if (z > 0) != ink else [(0, 2, 1)]
                add(tri, [uv(color, 0.5, 0.5)] * 3, order)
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
