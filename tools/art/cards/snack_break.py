"""Snack Break's pieces: a thick cross-shaped biscuit with pink filling, the same one with a bite out of it, a fat heart,
a glint and a crumb. Our own drawing, after the biscuit on the card's picture.

python tools/art/cards/snack_break.py  ->  export/Biscuit.glb, Bitten.glb, Heart.glb, Glint.glb, Crumb.glb
One mesh each, ink outline included, no picture: the colours, light and shade are vertex colours (sRGB numbers stored as
they are, like the weapons). Every piece is one wide, its front looks along +z. Both biscuits share one middle and one
size; `middle` in the output is what SnackBreakFx.MIDDLE needs. The crumb is white: the game colours it.
"""

import sys
from pathlib import Path

import numpy as np

sys.path.insert(0, str(Path(__file__).parents[2] / "map-meshes"))
from glb import write_glb  # noqa: E402

OUT = Path(__file__).parent / "export"


def rgb(code):
    return np.array([int(code[i : i + 2], 16) for i in (0, 2, 4)]) / 255


INK, WHITE, CREAM = rgb("1A1A2E"), rgb("FFFFFF"), rgb("FFF6DF")
RIM, TOP, GROOVE, SIDE, UNDER, HOLE = map(rgb, ("FFE3A6", "FBCB7C", "CF8A3E", "EDA550", "B96F2C", "8A4E1E"))
FILLING, FILLING_LOW = rgb("FF62B4"), rgb("F54BA6")
HEART, HEART_LIGHT, HEART_LOW = rgb("FF629B"), rgb("FF9CC4"), rgb("C83770")
INK_WIDE = 0.06  # it has to be seen at 30 studs


def mix(a, b, t):
    return a + (b - a) * np.clip(np.asarray(t, float), 0, 1)[..., None]


def right_way_out(p, c, t):
    inside_out = (p[t[:, 0]] * np.cross(p[t[:, 1]], p[t[:, 2]])).sum() < 0
    return p, c, t[:, ::-1] if inside_out else t


def rings(loops, colours, ends):
    """Joins closed loops of points, and closes both ends on a point in the middle."""
    count, wide = len(loops), len(loops[0])
    p = np.vstack([*loops, *(e[None] for e in ends)])
    c = np.vstack([np.broadcast_to(x, (wide, 3)) for x in colours] + [np.broadcast_to(colours[i], (wide, 3))[:1] for i in (0, -1)])
    t = []
    for k in range(wide):
        after = (k + 1) % wide
        for i in range(count - 1):
            a, b = i * wide, (i + 1) * wide
            t += [(a + k, b + k, a + after), (a + after, b + k, b + after)]
        last = (count - 1) * wide
        t += [(count * wide, k, after), (count * wide + 1, last + after, last + k)]
    return right_way_out(p, c, np.array(t))


def inset(outline, d):
    before, behind = outline - np.roll(outline, 1, 0), np.roll(outline, -1, 0) - outline
    n = [np.stack([-e[:, 1], e[:, 0]], -1) / np.linalg.norm(e, axis=1, keepdims=True) for e in (before, behind)]
    m = n[0] + n[1]
    return outline + m / np.maximum((m * m).sum(1, keepdims=True), 0.5) * 2 * d


def slab(outline, steps):
    """A flat outline built up in steps of (how far in, z, colour)."""
    loops = [np.column_stack([inset(outline, d), np.full(len(outline), z)]) for d, z, _ in steps]
    middle = outline.mean(0)
    return rings(loops, [c for *_, c in steps], [np.array([*middle, steps[i][1]]) for i in (0, -1)])


def turned(piece):
    p, c, t = piece
    return p, c, t[:, ::-1]


def join(*pieces):
    starts = np.cumsum([0] + [len(p) for p, _, _ in pieces])
    return (
        np.vstack([p for p, _, _ in pieces]),
        np.vstack([np.broadcast_to(c, p.shape) for p, c, _ in pieces]),
        np.vstack([t + at for (_, _, t), at in zip(pieces, starts)]),
    )


def cross(reach=0.40, wide=0.155, cut=0.062):
    q = [(reach - cut, -wide), (reach, -wide + cut), (reach, wide - cut), (reach - cut, wide), (wide + 0.03, wide + 0.03)]
    out = []
    for k in range(4):
        c, s = [(1, 0), (0, 1), (-1, 0), (0, -1)][k]
        out += [(x * c - y * s, x * s + y * c) for x, y in q]
    return np.array(out)


def bitten_cross():
    """Without its upper right: three round teeth marks. Also says which points are the bite's."""
    corners, whole = [np.array(c) for c in ((0.385, 0.055), (0.225, 0.0), (0.045, 0.055), (-0.075, 0.205))], cross()
    marks = []
    for a, b in zip(corners, corners[1:]):
        n = np.array((-(b - a)[1], (b - a)[0])) / np.linalg.norm(b - a)
        marks += [a] + [a + (b - a) * (0.5 - 0.5 * np.cos(np.pi * s)) + n * 0.05 * np.sin(np.pi * s) for s in (0.33, 0.67)]
    marks.append(corners[-1])
    bite = np.zeros(2 + len(marks) + len(whole) - 9, bool)
    bite[2 : 2 + len(marks)] = True
    return np.vstack([whole[:2], marks, whole[9:]]), bite


def biscuit(outline, bite=None):
    if bite is None:
        steps = [(0.02, -0.13, UNDER), (-0.05, -0.045, FILLING_LOW), (-0.05, 0.04, FILLING), (0, 0.05, UNDER), (0, 0.125, SIDE), (0.045, 0.165, RIM), (0.088, 0.145, GROOVE), (0.11, 0.15, TOP)]
        holes = ((0, 0), (0.225, 0), (-0.225, 0), (0, 0.225), (0, -0.225))
        ink_wide = np.full((len(outline), 1), INK_WIDE)
    else:
        steps = [(0.02, -0.13, UNDER), (-0.03, -0.045, FILLING_LOW), (-0.03, 0.04, FILLING), (0, 0.05, UNDER), (0, 0.125, SIDE), (0.022, 0.16, RIM), (0.045, 0.145, GROOVE), (0.06, 0.15, TOP)]
        holes = ((0, -0.13), (-0.225, 0), (0, -0.27))
        ink_wide = np.where(bite, 0.45, 1.0)[:, None] * INK_WIDE  # thin along the bite, or the teeth fill up
    p, c, t = slab(outline, [(-ink_wide, -0.15, INK), (-ink_wide, 0.15, INK)])
    ink = (p, c, t[p[t][:, :, 2].min(1) < 0.1])  # open at the front
    e = 0.026
    dots = [(np.array([(x + e, y, 0.156), (x, y + e, 0.156), (x - e, y, 0.156), (x, y - e, 0.156)]), HOLE, np.array([(0, 1, 2), (0, 2, 3)])) for x, y in holes]
    return join(slab(outline, steps), turned(ink), *dots)


def heart():
    a = np.linspace(0, 2 * np.pi, 23)[:-1]
    y = (13 * np.cos(a) - 5 * np.cos(2 * a) - 2 * np.cos(3 * a) - np.cos(4 * a)) / 32 + 0.05
    outline = np.stack([0.5 * np.sin(a) ** 3, y], -1)[::-1]
    middle, thick = np.array((0, 0.04)), 0.42

    def loop(size, side):
        z = side * thick / 2 * np.sqrt(max(0, 1 - size**2.4))
        return np.column_stack([middle + (outline - middle) * size, np.full(len(outline), z)])

    def paint(p):
        light = mix(HEART, HEART_LIGHT, (p[:, 1] - 0.02) * 1.9 - p[:, 0] * 0.5)
        return mix(light, HEART_LOW, (-p[:, 1] - 0.05) * 2.2)

    loops = [loop(0.5, 1), loop(0.84, 1), loop(1, 1), loop(0.84, -1), loop(0.5, -1)]
    p, _, t = rings(loops, [HEART] * 5, [np.array([*middle, s * thick / 2]) for s in (1, -1)])
    edge = slab(outline * 1.13, [(0, -0.07, CREAM), (0, 0.07, CREAM)])
    ink = slab(outline * 1.27, [(0, -0.075, INK), (0, 0.075, INK)])
    b = np.arange(7) * 2 * np.pi / 7
    dot = [np.column_stack([-0.23 + r * np.cos(b), 0.24 + r * np.sin(b), np.full(7, 0.17 + z)]) for r, z in ((0.075, 0), (0.05, 0.03))]
    shine = rings(dot, [WHITE] * 2, [np.array((-0.23, 0.24, z)) for z in (0.17, 0.2)])
    return join((p, paint(p), t), edge, turned(ink), shine)


def glint():
    a = np.arange(8) * np.pi / 4
    long = np.where(np.arange(8) % 2, 0.13, 1.0)
    p = np.vstack([np.column_stack([np.cos(a) * long, np.sin(a) * long, 0 * a]), [(0, 0, 0.1), (0, 0, -0.1)]])
    t = [x for k in range(8) for x in ((k, (k + 1) % 8, 8), ((k + 1) % 8, k, 9))]
    return p, WHITE, np.array(t)


def crumb():
    """A white chip, dark below, with an ink foot."""
    b = np.arange(5) * 2 * np.pi / 5
    loops = [np.column_stack([r * np.cos(b), r * np.sin(b), np.full(5, z)]) for r, z in ((0.03, -0.035), (0.065, 0), (0.02, 0.05))]
    p, _, t = rings(loops, [WHITE] * 3, [np.array((0, 0, z)) for z in (-0.035, 0.05)])
    q = p[t]  # hard facets
    n = np.cross(q[:, 1] - q[:, 0], q[:, 2] - q[:, 0])
    shade = np.where((n[:, 1] / np.linalg.norm(n, axis=1)) < -0.2, 0.72, 1.0)
    return q.reshape(-1, 3), np.repeat(shade[:, None] * WHITE, 3, 0), np.arange(len(q) * 3).reshape(-1, 3)


def normals(p, t):
    face = np.cross(p[t[:, 1]] - p[t[:, 0]], p[t[:, 2]] - p[t[:, 0]])
    _, weld = np.unique(np.round(p, 5), axis=0, return_inverse=True)
    weld = weld.reshape(-1)
    total = np.zeros((weld.max() + 1, 3))
    for corner in range(3):
        np.add.at(total, weld[t[:, corner]], face)
    return total[weld], face


if __name__ == "__main__":
    OUT.mkdir(exist_ok=True)
    whole = biscuit(cross())
    one = np.ptp(whole[0][:, 0])
    pieces = {"Biscuit": whole, "Bitten": biscuit(*bitten_cross()), "Heart": heart(), "Glint": glint(), "Crumb": crumb()}
    for name, (p, c, t) in pieces.items():
        p = p / (one if name == "Bitten" else np.ptp(p[:, 0]))
        c = np.broadcast_to(c, p.shape)
        n, face = normals(p, t)
        t = t[np.linalg.norm(face, axis=1) > 1e-9]
        if name == "Crumb":
            n = np.repeat(face, 3, 0)
        # glb.py turns every mesh half round for a whole model's import; the game takes these by their mesh
        back = np.array((-1, 1, -1))
        corners = t.reshape(-1).tolist()
        write_glb(OUT / f"{name}.glb", [(name, {"V": p * back, "N": n * back, "C": c.tolist(), "PI": corners, "NI": corners, "CI": corners})])
        middle = (p.max(0) + p.min(0)) / 2
        print(f"{name}: {len(t)} triangles, size {np.round(np.ptp(p, axis=0), 3)}, middle {np.round(middle, 3)}")
