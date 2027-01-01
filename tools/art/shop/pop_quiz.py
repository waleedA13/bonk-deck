"""Pop Quiz (#451): the popcorn bucket of the shop, three popped kernels and the burst behind them (shop and knockout).

python tools/art/shop/pop_quiz.py  ->  export/PopBucket.glb, KernelA.glb, KernelB.glb (it smiles), KernelC.glb, Crumb.glb,
PopStar.glb and PopQuiz.png, their one picture. 1 unit = 1 stud. The bucket stands on y = 0, its face looks along +z. A kernel's middle
is at 0. The star is flat, its middle at 0, about 1 stud from there to its points, and looks along +z.
A kernel is round from its middle out: how far it reaches each way is the farthest of its puffs. So the shape and the paint
(light from the top left, a dark line where two puffs meet) come from the same sum, and the paint is sharp.
"""

import json
import math
import struct
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw

OUT = Path(__file__).parent / "export"
SIZE = 1024
INK = (26, 26, 46)
CORN_LIGHT, CORN, CORN_LOW, CORN_LINE = (255, 252, 226), (255, 236, 150), (255, 202, 70), (176, 92, 22)
RED, RED_LOW, WHITE, WHITE_LOW = (240, 44, 66), (190, 22, 56), (255, 248, 240), (221, 208, 232)
MOUTH, TONGUE, TONGUE_LOW = (122, 14, 50), (255, 112, 128), (224, 70, 100)
# Cells of the picture, px: left, top, size (square), and the bucket's wall as left, top, right, bottom
HEAP, K_A, K_B, K_C, EYE_L, EYE_R = (0, 0, 512), (512, 0, 256), (768, 0, 256), (512, 256, 256), (768, 256, 128), (896, 256, 128)
WALL, RIM, BLACK = (0, 520, 1024, 960), (0, 968, 1024, 1016), (776, 400, 800)
GOLD, CREAM = (820, 400, 32), (870, 400, 32)
LIGHT = np.array((-0.45, 0.78, 0.44)) / np.linalg.norm((-0.45, 0.78, 0.44))

POINTS = 11  # of the star

shells = []


def shell(p, t, uv, ink=0.0, ink_only=False):
    """One smooth shell, and round it a black one `ink` bigger, turned inside out, so only its far side shows."""
    p, t, uv = np.array(p, float), np.array(t, int), np.array(uv, float)
    _, weld = np.unique(np.round(p, 4), axis=0, return_inverse=True)
    weld = weld.reshape(-1)
    face = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
    total = np.zeros((weld.max() + 1, 3))
    for c in range(3):
        np.add.at(total, weld[t[:, c]], face)
    n = total[weld]
    n /= np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)
    if not ink_only:
        shells.append((p, n, uv, t))
    if ink:
        dot = np.array(((BLACK[0] + BLACK[2]) / 2 / SIZE, (BLACK[1] + 12) / SIZE))
        shells.append((p + n * ink, -n, np.tile(dot, (len(p), 1)), t[:, ::-1]))


def take():
    p, n, uv, f, at = [], [], [], [], 0
    for a, b, c, d in shells:
        p.append(a), n.append(b), uv.append(c), f.append(d + at)
        at += len(a)
    shells.clear()
    p, n, uv, f = (np.concatenate(x) for x in (p, n, uv, f))
    area = np.linalg.norm(np.cross(p[f[:, 1]] - p[f[:, 0]], p[f[:, 2]] - p[f[:, 0]]), axis=1)
    return p, n, uv, f[area > 1e-7]


# Eight sides folded flat into one square: the picture's way round a ball
def side(sx, sy, sz, a, b, c):
    """Point of the eight-sided ball and its place in the unit square, from the shares a (x), b (y), c (z)."""
    d = np.array((sx * a, sy * b, sz * c))
    u, v = (d[0], d[2]) if sy > 0 else (sx * (1 - abs(d[2])), sz * (1 - abs(d[0])))
    return d, ((u + 1) / 2, (v + 1) / 2)


def square_to_way(size):
    g = (np.arange(size) + 0.5) / size * 2 - 1
    u, v = np.meshgrid(g, g)
    y = 1 - np.abs(u) - np.abs(v)
    x = np.where(y >= 0, u, np.where(u < 0, -1, 1) * (1 - np.abs(v)))
    z = np.where(y >= 0, v, np.where(v < 0, -1, 1) * (1 - np.abs(u)))
    d = np.stack((x, y, z), -1)
    return d / np.linalg.norm(d, axis=-1, keepdims=True)


def reach(way, puffs):
    """How far each puff reaches along each way, -9 where it isn't met. Puffs: x, y, z, radius."""
    q = np.array(puffs, float)
    along = way @ q[:, :3].T
    inside = q[:, 3] ** 2 - (q[:, :3] ** 2).sum(1) + along**2
    return np.where(inside > 0, along + np.sqrt(np.maximum(inside, 0)), -9)


def ball(puffs, cell, n, ink, at=(0, 0, 0), lowest=-2.0, soft=0.04, turn=None):
    """n x n triangles on each of eight sides, blown out to the puffs."""
    points, coords, tris = [], [], []
    left, top, wide = cell
    for sx in (1, -1):
        for sy in (1, -1):
            for sz in (1, -1):
                index = {}
                for i in range(n + 1):
                    for j in range(n + 1 - i):
                        d, (u, v) = side(sx, sy, sz, i / n, j / n, (n - i - j) / n)
                        index[i, j] = len(points)
                        points.append(d / np.linalg.norm(d))
                        coords.append(((left + 1 + u * (wide - 2)) / SIZE, (top + 1 + v * (wide - 2)) / SIZE))
                flip = sx * sy * sz < 0
                for i in range(n):
                    for j in range(n - i):
                        for t in (((i, j), (i + 1, j), (i, j + 1)), ((i + 1, j), (i + 1, j + 1), (i, j + 1)) if j < n - i - 1 else None):
                            if t:
                                a, b, c = (index[k] for k in t)
                                tris.append((a, b, c) if not flip else (a, c, b))
    way = np.array(points)
    kept = None
    for more in (0, ink):  # the ink is the same puffs, each a little bigger: it can't poke through a crease
        r = reach(way, [(x, y, z, q + more) for x, y, z, q in puffs])
        far = r.max(1)
        far = far + soft * np.log(np.exp((r - far[:, None]) / soft).sum(1)) * 0.6  # the puffs melt into each other a little
        p = way * far[:, None]
        if kept is None:
            kept = np.array([t for t in tris if p[list(t), 1].max() > lowest])
        if turn is not None:
            p = p @ turn.T
        shell(p + np.array(at), kept, coords, ink=1e-6 * (more > 0), ink_only=more > 0)


# The three kernels: a middle and its puffs. A is a clover, B sits up (it has the face), C is wide and flat
def puffed(rows, r=0.27):
    return [(0, 0, 0, r)] + [tuple(row) for row in rows]


KERNEL_A = puffed([(0.02, 0.33, 0.04, 0.22), (-0.31, 0.12, 0.08, 0.21), (0.31, 0.1, 0.02, 0.23), (-0.17, -0.27, 0.06, 0.2), (0.2, -0.25, 0.08, 0.19), (0.03, 0.03, 0.27, 0.22), (0.0, 0.04, -0.3, 0.24)], 0.24)
KERNEL_B = puffed([(0.0, 0.04, 0.16, 0.29), (-0.24, 0.32, 0.0, 0.2), (0.1, 0.38, -0.02, 0.21), (0.36, 0.14, -0.02, 0.2), (-0.36, -0.04, 0.0, 0.18), (-0.2, -0.31, 0.02, 0.19), (0.24, -0.27, 0.02, 0.21), (0.0, 0.04, -0.27, 0.25)], 0.24)
KERNEL_C = puffed([(-0.35, 0.04, 0.06, 0.21), (0.36, -0.02, 0.04, 0.22), (-0.12, 0.25, 0.08, 0.22), (0.2, 0.24, -0.04, 0.2), (-0.13, -0.16, 0.24, 0.2), (0.17, -0.06, 0.26, 0.2), (-0.03, -0.02, -0.3, 0.23)], 0.23)


def heap():
    """The pile in the bucket, from the middle of its rim up."""
    puffs = [(0, 0.1, 0, 0.7)]
    for count, out, up, r, turn in ((10, 0.82, 0.12, 0.27, 0.0), (8, 0.66, 0.42, 0.27, 0.35), (5, 0.38, 0.68, 0.27, 0.1), (1, 0.05, 0.84, 0.26, 0.5)):
        for i in range(count):
            a = 2 * math.pi * i / count + turn
            k = 1 + 0.12 * math.sin(i * 2.6 + out * 9)
            puffs.append((out * k * math.sin(a), up + 0.08 * math.sin(i * 4.1), out * k * math.cos(a), r * (1 + 0.16 * math.sin(i * 3.7 + up * 7))))
    return puffs


HEAP_PUFFS = heap()
RIM_Y, WAVES, AROUND = 1.92, 8, 32


def bucket():
    def loop(r, y, wave=0.0, grow=0.0):
        points = []
        for i in range(AROUND + 1):
            a = 2 * math.pi * i / AROUND + math.pi  # the picture's seam is at the back
            bump = abs(math.sin(a * WAVES / 2 + math.pi / WAVES * 0))
            points.append(((r + grow + 0.03 * wave * bump) * math.sin(a), y + wave * 0.13 * bump, (r + grow + 0.03 * wave * bump) * math.cos(a)))
        return points

    def rings(loops, cell, rows, close=False):
        left, top, right, bottom = cell
        points, coords, tris = [], [], []
        w = AROUND + 1
        for row, lp in zip(rows, loops):
            for i, q in enumerate(lp):
                points.append(q)
                coords.append(((left + 1 + i / AROUND * (right - left - 2)) / SIZE, (bottom - 1 - row * (bottom - top - 2)) / SIZE))
        for j in range(len(loops) - 1):
            for i in range(AROUND):
                a, b = j * w + i, (j + 1) * w + i
                tris += [(a, a + 1, b), (a + 1, b + 1, b)]
        if close:
            points.append((0, loops[0][0][1], 0)), coords.append(coords[0])
            tris += [(len(points) - 1, i + 1, i) for i in range(AROUND)]
        return points, tris, coords

    wall = [(0.7, 0.0), (0.75, 0.05), (0.88, 0.95), (1.0, 1.8)]
    shell(*rings([loop(r, y) for r, y in wall], WALL, (0, 0.03, 0.53, 1), close=True))
    lip = [(1.0, 1.76, 0), (1.09, 1.79, 0.4), (1.12, 1.9, 1), (1.06, 1.97, 1), (0.93, 1.88, 0.6)]
    shell(*rings([loop(r, y, w) for r, y, w in lip], RIM, (0, 0.25, 0.5, 0.75, 1)))
    shell(*rings([loop(r, y) for r, y in (wall[0], wall[3])], WALL, (0, 1), close=True), ink=0.075, ink_only=True)
    shell(*rings([loop(r, y, w) for r, y, w in (lip[0], lip[2], lip[3], lip[4])], RIM, (0, 0.5, 0.75, 1)), ink=0.07, ink_only=True)
    ball(HEAP_PUFFS, HEAP, 12, 0.07, at=(0, RIM_Y, 0), lowest=-0.1)
    # The eyes sit on the rim and look different ways
    for a, y, r, cell in ((-21, 1.7, 0.43, EYE_L), (23, 1.76, 0.36, EYE_R)):
        b = math.radians(a)
        turn = np.array(((math.cos(b), 0, math.sin(b)), (0, 1, 0), (-math.sin(b), 0, math.cos(b))))
        ball([(0, 0, 0, r)], cell, 4, 0.06, at=(0.96 * math.sin(b), y, 0.96 * math.cos(b)), turn=turn)
    return take()


def kernel(puffs, cell, n=7):
    ball(puffs, cell, n, 0.05)
    return take()


def star():
    """Ink, gold and cream, one in front of the other. Lit like a floor in the sun, so the light can't grey it."""
    p, n, uv, f = [], [], [], []
    ink = (*BLACK[:2], BLACK[2] - BLACK[0])
    for z, cell, r, inner, turn in ((0.0, ink, 1.1, 0.63, 0.1), (0.03, GOLD, 1.0, 0.6, 0.1), (0.06, CREAM, 0.72, 0.6, 0.35)):
        rng, at = np.random.RandomState(5), len(p)
        p.append((0, 0, z))
        for i in range(2 * POINTS):
            far = r * (0.8 + 0.35 * rng.rand()) if i % 2 == 0 else r * inner
            a = math.pi * i / POINTS + turn
            p.append((far * math.sin(a), far * math.cos(a), z))
            f.append((at, at + 1 + (i + 1) % (2 * POINTS), at + 1 + i))
        n += [(0, 0.62, 0.785)] * (2 * POINTS + 1)
        uv += [((cell[0] + cell[2] / 2) / SIZE, (cell[1] + cell[2] / 2) / SIZE)] * (2 * POINTS + 1)
    return tuple(np.array(x, float) for x in (p, n, uv)) + (np.array(f),)


# Paint ------------------------------------------------------------------------------------------------------------------


def paint_corn(puffs, size, line=0.028, face=False, tumbles=False):
    way = square_to_way(size * 2)
    r = reach(way, puffs)
    order = np.argsort(r, -1)
    best = np.take_along_axis(r, order[..., -1:], -1)
    second = np.take_along_axis(r, order[..., -2:-1], -1)
    q = np.array(puffs, float)[order[..., -1]]
    point = way * best
    normal = (point - q[..., :3]) / q[..., 3:]
    light = normal @ LIGHT
    if tumbles:  # it is seen from every side: each puff is cream on top, gold only down in the creases
        outward = q[..., :3] / np.maximum(np.linalg.norm(q[..., :3], axis=-1, keepdims=True), 1e-9)
        light = (normal * outward).sum(-1) * 1.2 - 0.12
    c = np.zeros((*light.shape, 3))
    c[:] = CORN
    c[light < -0.05] = CORN_LOW
    c[light > 0.62] = CORN_LIGHT
    gap = (best - second)[..., 0]
    deep = np.clip((q[..., 3] + np.linalg.norm(q[..., :3], axis=-1) - best[..., 0]) / q[..., 3] * 2.2, 0, 1)
    c[(gap < line * 3.4 * deep) & (light < 0.7)] = CORN_LOW  # a shadow either side of the line
    c[gap < line * deep] = CORN_LINE
    if face:
        # Seen from the front: x right, y up, on the puff that has the face
        x, y, front = point[..., 0], point[..., 1] - 0.07, way[..., 2] > 0.55
        for s in (-1, 1):
            c[front & (((x - s * 0.108) / 0.042) ** 2 + ((y - 0.052) / 0.067) ** 2 < 1)] = INK
        c[front & ((x / 0.094) ** 2 + ((y + 0.03) / 0.094) ** 2 < 1) & (y < -0.03)] = INK
        c[front & ((x / 0.052) ** 2 + ((y + 0.105) / 0.04) ** 2 < 1) & ((x / 0.079) ** 2 + ((y + 0.03) / 0.079) ** 2 < 1) & (y < -0.03)] = TONGUE
    return shrink(c)


def shrink(c):
    return np.asarray(Image.fromarray(c.astype(np.uint8)).resize((c.shape[1] // 2, c.shape[0] // 2), Image.BOX))


def paint_eye(size, look, pupil):
    way = square_to_way(size * 2)
    c = np.zeros((*way.shape[:2], 3))
    c[:] = (255, 255, 255)
    c[way @ LIGHT < -0.12] = (200, 206, 232)
    look = np.array(look) / np.linalg.norm(look)
    c[way @ look > math.cos(pupil)] = INK
    shine = look + np.array((-0.2, 0.26, 0.1))
    c[way @ (shine / np.linalg.norm(shine)) > math.cos(pupil * 0.32)] = (255, 255, 255)
    return shrink(c)


def paint_wall():
    left, top, right, bottom = WALL
    s = 3
    w, h = (right - left) * s, (bottom - top) * s
    u = (np.arange(w) + 0.5) / w
    stripes = 10
    k = np.floor(u * stripes + 0.5).astype(int) % stripes  # the front, u 0.5, is the middle of a white one
    red = (k + stripes // 2) % 2 == 1
    turned = (u - 0.5) * 2 * math.pi
    low = np.cos(turned + 0.95) < -0.1
    row = np.where(red[:, None], np.where(low[:, None], RED_LOW, RED), np.where(low[:, None], WHITE_LOW, WHITE))
    img = np.repeat(row[None], h, 0).astype(np.uint8)
    v = 1 - (np.arange(h) + 0.5) / h
    img[v > 0.93] = np.where(red[None, :, None], RED_LOW, WHITE_LOW).astype(np.uint8)  # the rim's shadow
    edge = np.abs((u * stripes + 0.5) % 1 - 0.0)
    img[:, np.minimum(edge, 1 - edge) < 0.018] = (128, 12, 44)
    image = Image.fromarray(img)
    draw = ImageDraw.Draw(image)
    # The mouth: a wide open laugh, tipped, in studs round the front
    size_x, size_y = w / (2 * math.pi * 0.9), h / 1.8

    def spot(x, y):
        c, d = math.cos(0.1), math.sin(0.1)
        return w / 2 + (x * c - y * d) * size_x, h * (1 - 0.5) - (x * d + y * c) * size_y

    def laugh(grow):
        pts = [spot(-(0.58 + grow) + i / 20 * (1.16 + 2 * grow), 0.26 + grow - 0.05 * math.sin(math.pi * i / 20)) for i in range(21)]
        return pts + [spot((0.58 + grow) * math.cos(a), 0.26 - (0.86 + grow) * math.sin(a) ** 0.85) for a in np.linspace(0.05, math.pi - 0.05, 40)]

    draw.polygon(laugh(0.055), INK)
    draw.polygon(laugh(0), MOUTH)
    mask = Image.new("L", image.size, 0)
    ImageDraw.Draw(mask).polygon(laugh(0), 255)
    inside = image.copy()
    d2 = ImageDraw.Draw(inside)
    d2.ellipse([spot(-0.38, 0)[0], spot(0, -0.14)[1], spot(0.46, 0)[0], spot(0, -0.9)[1]], TONGUE_LOW)
    d2.ellipse([spot(-0.35, 0)[0], spot(0, -0.19)[1], spot(0.43, 0)[0], spot(0, -0.94)[1]], TONGUE)
    d2.line([spot(0.03, -0.28), spot(0.05, -0.5)], TONGUE_LOW, int(0.03 * size_x))
    d2.polygon([spot(-0.5, 0.4), spot(0.5, 0.4), spot(0.46, 0.11), spot(0.0, 0.05), spot(-0.46, 0.11)], WHITE)  # one row of teeth
    d2.line([spot(-0.46, 0.11), spot(0, 0.05), spot(0.46, 0.11)], INK, int(0.03 * size_x))
    image.paste(inside, (0, 0), mask)
    return np.asarray(image.resize((right - left, bottom - top), Image.LANCZOS))


def picture():
    img = np.zeros((SIZE, SIZE, 3), np.uint8)
    img[:] = INK

    def put(cell, part):
        left, top = cell[:2]
        img[top : top + part.shape[0], left : left + part.shape[1]] = part

    put(HEAP, paint_corn(HEAP_PUFFS, HEAP[2], line=0.03))
    put(K_A, paint_corn(KERNEL_A, K_A[2], tumbles=True))
    put(K_B, paint_corn(KERNEL_B, K_B[2], face=True))
    put(K_C, paint_corn(KERNEL_C, K_C[2], tumbles=True))
    put(EYE_L, paint_eye(EYE_L[2], (0.28, 0.5, 0.9), 0.5))
    put(EYE_R, paint_eye(EYE_R[2], (-0.3, 0.12, 0.9), 0.38))
    put(WALL, paint_wall())
    put(GOLD, np.full((GOLD[2], GOLD[2], 3), (255, 205, 50), np.uint8))
    put(CREAM, np.full((CREAM[2], CREAM[2], 3), CORN_LIGHT, np.uint8))
    left, top, right, bottom = RIM
    img[top:bottom, left:right] = WHITE
    img[bottom - 14 : bottom, left:right] = WHITE_LOW
    return Image.fromarray(img)


def write_glb(path, p, n, t, f):
    chunks = [p.astype("<f4").tobytes(), n.astype("<f4").tobytes(), t.astype("<f4").tobytes(), f.astype("<u2").tobytes()]
    views, at = [], 0
    for i, chunk in enumerate(chunks):
        views.append({"buffer": 0, "byteOffset": at, "byteLength": len(chunk), "target": 34963 if i == 3 else 34962})
        at += len(chunk)
    data = b"".join(chunks)
    data += b"\0" * (-len(data) % 4)
    kinds = [(5126, len(p), "VEC3"), (5126, len(n), "VEC3"), (5126, len(t), "VEC2"), (5123, int(f.size), "SCALAR")]
    accessors = [{"bufferView": i, "componentType": c, "count": k, "type": s} for i, (c, k, s) in enumerate(kinds)]
    accessors[0] |= {"min": p.min(0).tolist(), "max": p.max(0).tolist()}
    doc = {
        "asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": path.stem}],
        "meshes": [{"name": path.stem, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "TEXCOORD_0": 2}, "indices": 3}]}],
        "buffers": [{"byteLength": len(data)}], "bufferViews": views, "accessors": accessors,
    }
    text = json.dumps(doc).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(data)))
        out.write(struct.pack("<I4s", len(text), b"JSON") + text)
        out.write(struct.pack("<I4s", len(data), b"BIN\0") + data)


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    picture().save(OUT / "PopQuiz.png", optimize=True)
    for name, made in (("PopBucket", bucket()), ("KernelA", kernel(KERNEL_A, K_A)), ("KernelB", kernel(KERNEL_B, K_B)), ("KernelC", kernel(KERNEL_C, K_C)), ("Crumb", kernel(KERNEL_A, K_A, 4)), ("PopStar", star())):
        write_glb(OUT / f"{name}.glb", *made)
        print(f"{name}: {len(made[3])} triangles, size {np.round(np.ptp(made[0], axis=0), 2)}")
