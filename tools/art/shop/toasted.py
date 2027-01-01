"""Toasted (#451): the toaster that took the bite, and the slice that holds the player's face.

python tools/art/shop/toasted.py  ->  export/toasted/<Part>.glb for the shop and <Part>Match.glb, the light set for a match.

1 unit = 1 stud, y is up, the face looks along +z. The toaster stands on y = 0. Each moving part has its own zero:
Toaster  the floor under its middle, so a squash scales from its feet
Heat     what glows, in place: the inside of the slot and the rods. White: its Color is the heat
Goggles, Laugh  their own middles (GOGGLES_AT, LAUGH_AT), so the face can squash and stretch by size
Lever    in place, lever up. It slides down by LEVER_TRAVEL
Toast    the middle of the slice's lower edge. At rest it stands at TOAST_AT. Its window is open: the player's
         portrait is a picture of its own behind it, so no arms and no stomach hang out
Whole    the same slice before the toaster has had it, pale bread: swap the two while they are out of sight in the toaster
Bite     the stolen corner, its own middle at BITE_AT in the laughing mouth. Hidden until the slice pops
Crumb, Puff (smoke)  flat, their own middles. They only turn like a wheel
The light set has no backs: on the knockout card it only turns a little.
Flat colours as vertex colours, written as sRGB: Studio's importer shows the stored numbers as they are.
The ink is a second, bigger shell turned inside out, so only its far side shows.
"""

import json
import math
import struct
from pathlib import Path

import numpy as np

OUT = Path(__file__).parent / "export" / "toasted"
W, H, D = 3.0, 1.86, 1.44  # the body, without lever
FLOOR, BASE_TOP = 0.16, 0.36  # under the base, on top of it
S = 2.1  # the slice's width and height
THICK = 0.3
LEVER_TRAVEL = 0.78
GOGGLES_AT, LAUGH_AT = (0, 1.35, D / 2), (0, 0.69, D / 2)
BITE_AT = (0.36, 0.74, D / 2 + 0.07)
TOAST_AT = (0, H - 0.1, 0)  # the slice all the way up, its lower edge just in the slot
INK_W, INK_S = 0.055, 0.052

C = {
    "ink": "1A1A2E", "cream": "FFF0CF", "light": "FFFCF0", "shade": "F6D3A0", "low": "DDA56C",
    "base": "777CB9", "base_light": "B4BCF5", "base_low": "474778",
    "lever": "08747C", "lever_light": "3AD2C6", "lever_low": "07434F",
    "goggle": "18BEFF", "goggle_light": "97F2FF", "goggle_edge": "0775DF", "white": "FFFFFF",
    "mouth": "5E0F2E", "tongue": "FF5481", "tongue_low": "D93A6B",
    "heat": "FF7224", "hot": "FFE995", "glow_low": "C9A79C",
    "crust_low": "BC4B16", "crust": "EB7117", "gold": "FFAA28", "bread": "FFDA87", "bread_light": "FFE9B4",
    "soft_low": "D08A45", "soft": "F0AE5E", "soft_gold": "FFDDA0", "soft_bread": "FFF3D9", "soft_light": "FFFBF0",
    "burnt_low": "7C3010", "burnt": "B34A10", "burnt_gold": "EE8A1E", "smoke": "EEF1F8", "smoke_low": "C3CADB",
    "butter": "FFE112", "butter_low": "F2A80C", "butter_pat": "FFF6A8",
}  # fmt: skip


class Part:
    """Loops run anticlockwise seen from the front (+z). Bands go from the back round the outside to the front."""

    def __init__(self):
        self.tris, self.colours, self.groups, self.group = [], [], [], 0
        self.turn, self.at, self.flip = np.eye(3), np.zeros(3), False

    def tri(self, a, b, c, colour):
        p = np.array((a, b, c), float) @ self.turn.T + self.at
        if np.linalg.norm(np.cross(p[1] - p[0], p[2] - p[0])) < 1e-7:
            return
        self.tris.append(p[::-1] if self.flip else p)
        self.colours.append(colour)
        self.groups.append(self.group)

    def band(self, a, b, colour):
        n = len(a)
        for i in range(n):
            j = (i + 1) % n
            c = colour(i, (a[i] + a[j] + b[i] + b[j]) / 4) if callable(colour) else colour
            self.tri(a[i], a[j], b[j], c)
            self.tri(a[i], b[j], b[i], c)

    def cap(self, loop, colour, back=False):
        """Fills a loop, dents and all, by cutting off ears."""
        flat, left = loop[:, :2], list(range(len(loop)))

        def cross(i, j, k):
            u, v = flat[j] - flat[i], flat[k] - flat[i]
            return u[0] * v[1] - u[1] * v[0]

        while len(left) > 2:
            best = None
            for q in range(len(left)):
                i, j, k = left[q - 1], left[q], left[(q + 1) % len(left)]
                size = cross(i, j, k)
                if size < -1e-9 or any(
                    cross(i, j, m) > 1e-9 and cross(j, k, m) > 1e-9 and cross(k, i, m) > 1e-9 for m in left if m not in (i, j, k)
                ):
                    continue
                # the fattest ear first: long thin ones shade badly
                long = max(np.sum((flat[a] - flat[b]) ** 2) for a, b in ((i, j), (j, k), (k, i)))
                if best is None or size / long > best[0]:
                    best = (size / long, q, i, j, k)
            assert best, "the loop crosses itself"
            _, q, i, j, k = best
            c = colour((loop[i] + loop[j] + loop[k]) / 3) if callable(colour) else colour
            self.tri(*((loop[i], loop[k], loop[j]) if back else (loop[i], loop[j], loop[k])), c)
            left.pop(q)

    def smooth(self):
        """New smoothing group: no soft edge between this and what comes before."""
        self.group += 1

    def made(self, limit=50):
        p, g = np.array(self.tris), np.array(self.groups)
        cut = np.cross(p[:, 1] - p[:, 0], p[:, 2] - p[:, 0])
        way = cut / np.linalg.norm(cut, axis=1, keepdims=True)
        corner = np.concatenate((np.round(p, 4), np.repeat(g[:, None, None], 3, 1)), 2).reshape(-1, 4)
        _, spot = np.unique(corner, axis=0, return_inverse=True)
        spot = spot.reshape(-1)
        meets = {}
        for c, s in enumerate(spot):
            meets.setdefault(s, []).append(c // 3)
        normal = np.zeros((len(spot), 3))
        for c, s in enumerate(spot):
            near = [f for f in set(meets[s]) if way[f] @ way[c // 3] > math.cos(math.radians(limit))]
            normal[c] = cut[near].sum(0)
        normal /= np.linalg.norm(normal, axis=1, keepdims=True)
        rgb = np.array([[int(C[c][i : i + 2], 16) / 255 for i in (0, 2, 4)] + [1] for c in self.colours])
        rows = np.concatenate((p.reshape(-1, 3), normal, np.repeat(rgb, 3, 0)), 1)
        kept, index = np.unique(np.round(rows, 5), axis=0, return_inverse=True)
        return kept[:, :3], kept[:, 3:6], kept[:, 6:], index.reshape(-1, 3)


# Loops ---------------------------------------------------------------------------------------------------------------


def arc(x, y, rx, ry, a, b, n):
    return [(x + rx * math.cos(math.radians(t)), y + ry * math.sin(math.radians(t))) for t in np.linspace(a, b, n + 1)]


def box(x0, y0, x1, y1, low, up, n_low, n_up):
    """A box with round corners: `low` and `up` are the radii of the lower and the upper two."""
    return np.array(
        arc(x0 + low, y0 + low, low, low, 180, 270, n_low) + arc(x1 - low, y0 + low, low, low, 270, 360, n_low)
        + arc(x1 - up, y1 - up, up, up, 0, 90, n_up) + arc(x0 + up, y1 - up, up, up, 90, 180, n_up)
    )  # fmt: skip


def pill(x, y, rx, ry, n):
    """A bar with round ends, lying or standing."""
    r = min(rx, ry)
    if rx > ry:
        return np.array(arc(x + rx - r, y, r, r, -90, 90, n) + arc(x - rx + r, y, r, r, 90, 270, n))
    return np.array(arc(x, y + ry - r, r, r, 0, 180, n) + arc(x, y - ry + r, r, r, 180, 360, n))


def oval(x, y, rx, ry, n, turn=0):
    return np.array(arc(x, y, rx, ry, turn, turn + 360, n)[:-1])


def grow(loop, by):
    """Moves every side of the loop out by `by` (in, if less than 0)."""
    side = np.roll(loop, -1, 0) - loop
    side /= np.linalg.norm(side, axis=1, keepdims=True)
    out = np.stack((side[:, 1], -side[:, 0]), 1)
    before = np.roll(out, 1, 0)
    mid = before + out
    mid /= np.maximum(np.linalg.norm(mid, axis=1, keepdims=True), 1e-6)
    return loop + mid * (by / np.maximum((mid * out).sum(1, keepdims=True), 0.6))


def lift(loop, z):
    return np.concatenate((loop, np.full((len(loop), 1), z)), 1)


# Turns: the loop's own x, y, z axes in the model
UP = np.array(((1, 0, 0), (0, 0, 1), (0, -1, 0)), float)  # lies flat, looks up. Its y is the model's -z
RIGHT = np.array(((0, 0, 1), (0, 1, 0), (-1, 0, 0)), float)  # looks right (+x). Its x is the model's -z
BACK = np.array(((-1, 0, 0), (0, 1, 0), (0, 0, -1)), float)


def slab(part, loop, z0, z1, colour, side=None, edge=0.0, bottom=False):
    """A flat shape with a side, its front edge cut off."""
    part.smooth()
    if edge:
        part.band(lift(loop, z0), lift(loop, z1 - edge), side or colour)
        part.band(lift(loop, z1 - edge), lift(grow(loop, -edge), z1), side or colour)
        part.smooth()
        part.cap(lift(grow(loop, -edge), z1), colour)
    else:
        part.band(lift(loop, z0), lift(loop, z1), side or colour)
        part.smooth()
        part.cap(lift(loop, z1), colour)
    if bottom:
        part.cap(lift(loop, z0), side or colour, back=True)


def sticker(part, loop, z, colour):
    part.smooth()
    part.cap(lift(loop, z), colour)


RODS = [(x, y) for x in (-0.82, 0.82) for y in (0.83, 0.68)]
SLOT = box(-1.03, -0.24, 1.03, 0.24, 0.13, 0.13, 1, 1)


# The toaster ---------------------------------------------------------------------------------------------------------


def toaster(match):
    t = Part()
    # Body. Its picture from the front, pushed through from back to front, two steps at each end
    up, low = (3, 1) if match else (7, 3)
    outline = box(-W / 2, BASE_TOP - 0.04, W / 2, H, 0.28, 0.42, low, up)
    steps = ((0, 0.17), (0.17, 0)) if match else ((0, 0.21), (0.06, 0.06), (0.21, 0))
    loops = [lift(grow(outline, -b), -D / 2 + z) for z, b in steps]
    loops += [lift(grow(outline, -b), D / 2 - z) for z, b in reversed(steps)]

    def tone(_, mid):
        x, y = abs(mid[0]) - W / 2 + 0.42, mid[1] - H + 0.42
        if mid[1] < BASE_TOP + 0.16:
            return "low"
        return "light" if y > 0 and y > x * 0.75 else ("shade" if x > 0.2 else "cream")

    # The slot is a real hole: the flat top is left out of the bands and put back as a frame round it
    n, top = len(outline), 2 * (low + 1) + up
    middle = len(steps) - 1
    for k in range(len(loops) - 1):
        for i in range(n):
            j = (i + 1) % n
            a, b = loops[k], loops[k + 1]
            if k == middle and i == top:
                continue
            c = tone(i, (a[i] + a[j] + b[i] + b[j]) / 4)
            t.tri(a[i], a[j], b[j], c), t.tri(a[i], b[j], b[i], c)
    t.cap(loops[-1], "cream")
    if not match:
        t.cap(loops[0], "cream", back=True)
    right, left = outline[top], outline[(top + 1) % n]
    zb, zf = loops[middle][0][2], loops[middle + 1][0][2]
    hole = SLOT
    t.turn, t.at = UP, np.array((0, H, 0), float)
    frame = np.array(((left[0], -zf), (right[0], -zf), (right[0], -zb), (left[0], -zb)))
    ring(t, frame, hole, "light")
    t.smooth()
    rim = grow(hole, 0.06)  # the ink round the slot
    t.band(lift(rim, 0.004), lift(hole, 0.02), "ink")
    if not match:
        t.smooth()
        t.band(lift(hole, 0.02), lift(grow(hole, -0.035), 0.012), "heat")
    t.turn, t.at = np.eye(3), np.zeros(3)

    # Base and feet
    foot = box(-W / 2 - 0.03, -D / 2 - 0.03, W / 2 + 0.03, D / 2 + 0.03, 0.2, 0.2, 1 if match else 3, 1 if match else 3)
    t.turn = UP
    t.smooth()
    if match:
        t.band(lift(foot, FLOOR), lift(foot, BASE_TOP), "base"), t.cap(lift(foot, BASE_TOP), "base_light")
    else:
        t.band(lift(grow(foot, -0.05), FLOOR), lift(foot, FLOOR + 0.06), "base_low")
        t.band(lift(foot, FLOOR + 0.06), lift(foot, BASE_TOP - 0.05), "base")
        t.smooth()
        t.band(lift(foot, BASE_TOP - 0.05), lift(grow(foot, -0.05), BASE_TOP), "base_light")
        t.cap(lift(grow(foot, -0.05), FLOOR), "base_low", back=True)
    feet = [(x, 0, 0.17, 0.56) for x in (-0.98, 0.98)] if match else [(x, z, 0.21, 0.17) for x in (-1.0, 1.0) for z in (-0.42, 0.42)]
    for x, z, rx, rz in feet:
        leg = box(x - rx, z - rz, x + rx, z + rz, 0.05, 0.05, 1, 1)
        if match:
            leg = np.array(((x - rx, z - rz), (x + rx, z - rz), (x + rx, z + rz), (x - rx, z + rz)))
        t.smooth()
        t.band(lift(grow(leg, -0.03), 0), lift(leg, FLOOR + 0.01), "base_low")

    # Ink round body, base and feet
    t.flip = True
    t.smooth()
    if match:
        t.band(lift(grow(foot, INK_W), FLOOR - INK_W), lift(grow(foot, INK_W), BASE_TOP), "ink")
        t.cap(lift(grow(foot, INK_W), FLOOR - INK_W), "ink", back=True)
    else:
        t.band(lift(grow(foot, INK_W - 0.05), FLOOR - INK_W), lift(grow(foot, INK_W), FLOOR + 0.05), "ink")
        t.band(lift(grow(foot, INK_W), FLOOR + 0.05), lift(grow(foot, INK_W), BASE_TOP + 0.02), "ink")
        t.cap(lift(grow(foot, INK_W - 0.05), FLOOR - INK_W), "ink", back=True)
        t.cap(lift(grow(foot, INK_W), BASE_TOP + 0.02), "ink")
        for x, z, rx, rz in feet:
            leg = np.array(((x - rx, z - rz), (x + rx, z - rz), (x + rx, z + rz), (x - rx, z + rz)))
            t.band(lift(grow(leg, INK_W - 0.03), -INK_W), lift(grow(leg, INK_W), FLOOR + 0.02), "ink")
            t.cap(lift(grow(leg, INK_W - 0.03), -INK_W), "ink", back=True)
    t.turn = np.eye(3)
    t.smooth()
    hull = [(0, 0.17), (0.17, 0)] if match else [(0, 0.2), (0.07, 0.055), (0.2, 0)]
    rough = outline if match else box(-W / 2, BASE_TOP - 0.04, W / 2, H, 0.28, 0.42, 2, 5)
    shell = [lift(grow(rough, INK_W - b), -D / 2 - INK_W + z) for z, b in hull]
    shell += [lift(grow(rough, INK_W - b), D / 2 + INK_W - z) for z, b in reversed(hull)]
    for a, b in zip(shell, shell[1:]):
        t.band(a, b, "ink")
    if not match:
        t.cap(shell[-1], "ink"), t.cap(shell[0], "ink", back=True)
    t.flip = False

    # The lever's track, on the right side
    t.turn, t.at = RIGHT, np.array((W / 2, 0, 0))
    track = pill(0, 1.03, 0.085, 0.47, 2 if match else 6)
    if not match:
        sticker(t, grow(track, 0.045), 0.006, "light")
    sticker(t, track, 0.012, "ink")
    t.turn, t.at = np.eye(3), np.zeros(3)
    if not match:
        for x, y in RODS:
            slab(t, pill(x, y, 0.23, 0.085, 4), D / 2 - 0.01, D / 2 + 0.03, "crust_low"), sticker(t, pill(x, y, 0.2, 0.055, 4), D / 2 + 0.036, "heat")
    if not match:  # three little slices on the back
        t.turn = BACK
        for x in (-0.46, 0, 0.46):
            pic = np.array([(x + a, 1.02 + b) for a, b in ((-0.13, -0.17), (0.13, -0.17), (0.13, 0.05), (0.18, 0.11), (0.13, 0.18), (-0.13, 0.18), (-0.18, 0.11), (-0.13, 0.05))])  # fmt: skip
            sticker(t, pic, D / 2 + 0.004, "low"), sticker(t, grow(pic, -0.045), D / 2 + 0.01, "crust_low")
    return t


def ring(part, outer, inner, colour):
    """Fills between two loops round the same middle, whatever their number of points."""
    part.smooth()
    angle = lambda q: np.arctan2(q[:, 1], q[:, 0]) % (2 * math.pi)
    o, i = (loop[np.argsort(angle(loop))] for loop in (outer, inner))
    ao, ai = angle(o), angle(i)
    a = b = 0
    while a < len(o) or b < len(i):
        if b == len(i) or (a < len(o) and ao[a] <= ai[b]):
            tri = o[a], o[(a + 1) % len(o)], i[b % len(i)] if b < len(i) else i[0]
            tri, a = (o[a - 1], o[a], i[b - 1]), a + 1
        else:
            tri, b = (o[a - 1], i[b], i[b - 1]), b + 1
        part.tri(*(np.append(q, 0) for q in tri), colour)


def goggles(match):
    t = Part()
    n = 2 if match else 4
    half = [(0, -0.17)] + ([] if match else arc(0.2, -0.17, 0.2, 0.13, 180, 270, 3)[1:-1])
    half += arc(0.64, -0.02, 0.29, 0.29, -90, 0, n) + arc(0.67, 0.05, 0.26, 0.26, 0, 90, n)
    glass = np.array(half + [(-a, b) for a, b in reversed(half[1:])])
    if match:
        sticker(t, grow(glass, 0.06), 0.03, "ink"), sticker(t, glass, 0.05, "goggle")
    else:
        slab(t, grow(glass, 0.06), -0.1, 0.11, "ink", edge=0.03)
        slab(t, grow(glass, -0.005), 0.1, 0.15, "goggle_edge", edge=0.03)
        sticker(t, grow(glass, -0.06), 0.154, "goggle")
    front = 0.06 if match else 0.158
    for x in (-0.44, 0.44):
        if match:
            sticker(t, np.array([(x - 0.3, -0.1), (x - 0.2, -0.17), (x + 0.05, 0.2), (x - 0.24, 0.2)]), front, "goggle_light")
        else:  # light falls across the glass
            shine = np.array([(x + a, b) for a, b in ((-0.38, 0.05), (-0.36, -0.1), (-0.25, -0.17), (0.12, 0.22), (-0.24, 0.22), (-0.34, 0.17))])
            sticker(t, shine, front, "goggle_light"), sticker(t, pill(x - 0.19, 0.15, 0.08, 0.028, 3), front + 0.012, "white")
        k = 5 if match else 8  # a happy, closed eye
        over, under = arc(x, -0.09, 0.2, 0.2, 0, 180, k), arc(x, -0.09, 0.105, 0.105, 0, 180, k)
        t.smooth()
        for a, b, c, d in zip(over, over[1:], under, under[1:]):
            q = [np.array((*v, front + 0.008)) for v in (a, b, c, d)]
            t.tri(q[0], q[1], q[3], "ink"), t.tri(q[0], q[3], q[2], "ink")
        if not match:
            for s in (-1, 1):
                sticker(t, oval(x + s * 0.1525, -0.09, 0.0475, 0.05, 6), front + 0.006, "ink")
    return t


def laugh(match):
    t = Part()
    dip = [] if match else [(0.15, 0.17), (-0.15, 0.17)]
    mouth = np.array(arc(0, 0.19, 0.45, 0.4, 180, 360, 5 if match else 12) + dip)
    if match:
        sticker(t, grow(mouth, 0.06), 0.012, "ink"), sticker(t, mouth, 0.024, "mouth")
        sticker(t, np.array(arc(0, -0.05, 0.28, 0.145, 180, 360, 3) + [(0, 0)]), 0.034, "tongue")
    else:
        slab(t, grow(mouth, 0.06), -0.06, 0.05, "ink", edge=0.015)
        sticker(t, mouth, 0.054, "mouth")
        lick = [(-0.22, 0.045), (-0.065, 0.025), (0, 0), (0.065, 0.025), (0.22, 0.045)]
        sticker(t, np.array(arc(0, 0.18, 0.412, 0.365, 208, 332, 8) + lick[::-1]), 0.06, "tongue")
    return t


def heat(match):
    t = Part()
    t.turn, t.at = UP, np.array((0, H, 0))
    hole = SLOT if match else grow(SLOT, -0.035)
    if match:
        t.band(lift(hole, 0.012), lift(hole, -0.3), "white")
    else:
        t.band(lift(hole, 0.012), lift(hole, -0.12), "glow_low"), t.band(lift(hole, -0.12), lift(hole, -0.3), "white")
    sticker(t, hole, -0.3, "white")
    t.turn, t.at = np.eye(3), np.zeros(3)
    for x, y in RODS:
        if match:
            sticker(t, np.array([(x + a * 0.2, y + b * 0.055) for a, b in ((-1, 0), (-0.7, -1), (0.7, -1), (1, 0), (0.7, 1), (-0.7, 1))]), D / 2 + 0.014, "white")
        else:
            sticker(t, pill(x, y, 0.168, 0.023, 4), D / 2 + 0.042, "white")
    return t


def lever(match):
    t = Part()
    x, y = W / 2, 1.5
    t.turn = RIGHT
    arm = np.array(((-0.07, y - 0.07), (0.07, y - 0.07), (0.07, y + 0.07), (-0.07, y + 0.07)))
    t.band(lift(arm, x - 0.05), lift(arm, x + 0.16), "lever_low")
    pad = box(-0.29, y - 0.13, 0.29, y + 0.13, 0.07, 0.07, 1, 1 if match else 2)
    if match:
        pad = np.array(((-0.29, y - 0.13), (0.29, y - 0.13), (0.29, y + 0.13), (-0.29, y + 0.13)))
    tone = lambda _, mid: "lever_light" if mid[1] > y + 0.07 else ("lever_low" if mid[1] < y - 0.07 else "lever")
    z0, z1, e = x + 0.12, x + 0.46, 0.0 if match else 0.045
    t.smooth()
    if e:
        t.band(lift(grow(pad, -e), z0), lift(pad, z0 + e), tone)
        t.band(lift(pad, z0 + e), lift(pad, z1 - e), tone)
        t.band(lift(pad, z1 - e), lift(grow(pad, -e), z1), tone)
    else:
        t.band(lift(pad, z0), lift(pad, z1), tone)
    t.cap(lift(grow(pad, -e), z0), "lever_low", back=True), t.cap(lift(grow(pad, -e), z1), "lever")
    if not match:
        sticker(t, pill(-0.02, y + 0.065, 0.18, 0.02, 2), z1 + 0.004, "lever_light")
    t.flip = True
    t.smooth()
    big = grow(pad, 0.045)
    t.band(lift(big, z0 - 0.045), lift(big, z1 + 0.045), "ink")
    t.cap(lift(big, z0 - 0.045), "ink", back=True), t.cap(lift(big, z1 + 0.045), "ink")
    return t


# The toast -----------------------------------------------------------------------------------------------------------

WINDOW = (0, 0.44)  # its middle, in slices
BITTEN = ((0.505, 0.775), (0.365, 0.9), (0.19, 0.992))  # the tips the teeth left


def slice_loops(match, whole):
    """The slice's outline, which of its sides are bitten, and its window with one point for each of the outline's."""
    n = 2 if match else 4
    pts = arc(-0.44 + 0.13, 0.13, 0.13, 0.13, 180, 270, 1 if match else 4) + arc(0.44 - 0.13, 0.13, 0.13, 0.13, 270, 360, 1 if match else 4)
    pts += [(0.44, 0.4)] + arc(0.29, 0.79, 0.21, 0.185, -48, -10, 1 if match else 3)
    bite = [len(pts)]
    if whole:
        pts += arc(0.29, 0.79, 0.21, 0.19, -4, 88, 2 * n)[1:-1]
    for a, b in () if whole else zip(BITTEN, BITTEN[1:]):
        a, b = np.array(a), np.array(b)
        inward = np.array((-(b - a)[1], (b - a)[0])) / np.linalg.norm(b - a)
        steps = 2 if match else 6
        pts += [tuple(a + (b - a) * k / steps + inward * 0.062 * math.sin(math.pi * k / steps) ** 0.7) for k in range(steps)]
    pts.append((0.24, 0.98) if whole else BITTEN[-1])
    bite.append(bite[0] if whole else len(pts) - 1)
    pts += [(0, 1.0)] + arc(-0.29, 0.79, 0.21, 0.19, 85, 228, 2 * n) + [(-0.44, 0.4)]
    outline = np.array(pts) * S
    # The window: from its middle, straight out through each point of the outline
    mid, half, r = np.array(WINDOW) * S, np.array((0.37, 0.34) if match else (0.35, 0.32)) * S, 0.11 * S
    window = []
    for q in outline:
        way = (q - mid) / np.linalg.norm(q - mid)
        lo, hi = 0.0, 3.0
        for _ in range(30):
            far = (lo + hi) / 2
            over = np.maximum(np.abs(way * far) - (half - r), 0)
            inside = np.linalg.norm(over) < r and (np.abs(way * far) < half).all()
            lo, hi = (far, hi) if inside else (lo, far)
        window.append(mid + way * lo)
    return outline, bite, np.array(window)


def toast(match, whole=False):
    t = Part()
    outline, (first, last), window = slice_loops(match, whole)
    n = len(outline)
    bitten = lambda i: first <= i < last
    way = window - outline
    far = np.linalg.norm(way, axis=1, keepdims=True)
    inward = lambda by: outline + way / far * np.minimum(by, far * 0.72)
    z = THICK / 2
    e = 0.05
    low, rim, gold, bread, light = ("soft_low", "soft", "soft_gold", "soft_bread", "soft_light") if whole else ("burnt_low", "burnt", "burnt_gold", "bread", "bread_light")
    side = lambda i, mid: bread if bitten(i) else (low if mid[1] < 0.8 * S else rim)
    edge = lambda i, mid: light if bitten(i) else rim
    crust = lambda i, mid: bread if bitten(i) else gold
    rows = [] if match else [(inward(0.09 * S + 0.04), -z), (inward(e * 1.5), -z)]
    rows += [(outline, -z + e), (outline, z - e)] if match else [(outline, -z + 0.07), (outline, z - 0.09), (inward(0.02), z - 0.03)]
    rows += [(inward(e * 1.5), z), (inward(0.14 if match else 0.09 * S + 0.04), z)]
    tones = [side, edge, crust] if match else [crust, edge, side, edge, edge, crust]
    if not match:
        t.band(lift(window, -z), lift(rows[0][0], rows[0][1]), bread)
    for (a, za), (b, zb), c in zip(rows, rows[1:], tones):
        if c is crust:
            t.smooth()
        t.band(lift(a, za), lift(b, zb), c)
        if c is crust:
            t.smooth()
    t.smooth()
    t.band(lift(rows[-1][0], z), lift(window, z), bread)
    t.smooth()
    t.band(lift(window, z), lift(window, -z), low)
    # Ink: round the window, and the shell behind everything
    t.smooth()
    lip = window + way / far * -0.05
    t.band(lift(lip, z + 0.006), lift(window + way / far * 0.02, z + 0.006), "ink")
    t.flip = True
    t.smooth()
    big, small = grow(outline, INK_S), inward(0.22)
    t.band(lift(small, -z - INK_S), lift(big, -z - INK_S + 0.03), "ink")
    t.band(lift(big, -z - INK_S + 0.03), lift(big, z + INK_S - 0.03), "ink")
    t.band(lift(big, z + INK_S - 0.03), lift(small, z + INK_S), "ink")
    t.flip = False
    # Butter, melting over the edge of the window
    pat = [(-0.345, 0.88), (-0.335, 0.8), (-0.285, 0.775), (-0.27, 0.69), (-0.24, 0.665), (-0.21, 0.69), (-0.2, 0.77), (-0.15, 0.775), (-0.135, 0.73), (-0.105, 0.725), (-0.085, 0.78), (-0.055, 0.86), (-0.1, 0.945), (-0.29, 0.94)]
    if match:
        pat = [pat[i] for i in (0, 1, 2, 4, 6, 7, 9, 11, 12, 13)]
    pat = np.array(pat) * S
    if match:
        sticker(t, grow(pat, 0.045), z + 0.012, "ink"), sticker(t, pat, z + 0.026, "butter")
    else:
        slab(t, grow(pat, 0.045), z - 0.01, z + 0.05, "ink")
        slab(t, pat, z + 0.04, z + 0.1, "butter", side="butter_low", edge=0.03)
        block = np.array([(-0.28, 0.835), (-0.145, 0.81), (-0.12, 0.9), (-0.255, 0.925)]) * S
        sticker(t, block, z + 0.106, "butter_pat")
    return t


def bite(match):
    """The missing corner: crust round the outside, the teeth's edge below."""
    t = Part()
    loop = np.array([(0.29, -0.27), (0.33, 0.04), (0.2, 0.26), (-0.03, 0.31), (-0.3, 0.25), (-0.23, 0.07), (-0.11, 0.06), (-0.05, -0.12), (0.08, -0.13), (0.13, -0.28)])
    if match:
        sticker(t, grow(loop, INK_S), 0, "ink"), sticker(t, loop, 0.012, "crust"), sticker(t, grow(loop, -0.075), 0.022, "bread")
        return t
    side = lambda i, _: "crust" if i < 4 else "bread"
    top = grow(loop, -0.075)
    t.band(lift(loop, 0), lift(loop, 0.09), side), t.smooth()
    t.band(lift(loop, 0.09), lift(top, 0.13), side), t.smooth()
    t.cap(lift(top, 0.13), "bread")
    t.flip = True
    t.smooth()
    big = grow(loop, INK_S)
    t.band(lift(grow(loop, -0.05), -0.01), lift(big, -0.01), "ink"), t.band(lift(big, -0.01), lift(big, 0.12), "ink")
    return t


def crumb(_):
    t = Part()
    loop = np.array([(-0.09, -0.06), (0.05, -0.09), (0.1, 0.02), (0.02, 0.1), (-0.08, 0.06)])
    sticker(t, grow(loop, 0.035), 0, "ink"), sticker(t, loop, 0.02, "burnt_gold")
    return t


def puff(match):
    """A cartoon cloud of three balls."""
    t = Part()
    n = 2 if match else 4
    loop = np.array(arc(-0.15, -0.02, 0.15, 0.13, 110, 270, n) + arc(0.16, -0.04, 0.14, 0.12, -90, 60, n) + arc(0.02, 0.12, 0.17, 0.15, 20, 160, n))
    sticker(t, grow(loop, 0.045), 0, "ink"), sticker(t, loop, 0.02, "smoke")
    if not match:
        sticker(t, np.array([(-0.24, -0.09), (-0.15, -0.14), (0.16, -0.15), (0.25, -0.08), (0.05, -0.06)]), 0.03, "smoke_low")
    return t


PARTS = {"Toaster": toaster, "Heat": heat, "Goggles": goggles, "Laugh": laugh, "Lever": lever, "Toast": toast, "Whole": lambda match: toast(match, True), "Bite": bite, "Crumb": crumb, "Puff": puff}


def write_glb(path, p, n, colour, f):
    chunks = [p.astype("<f4").tobytes(), n.astype("<f4").tobytes(), colour.astype("<f4").tobytes(), f.astype("<u2").tobytes()]
    chunks[3] += b"\0" * (-len(chunks[3]) % 4)
    views, at = [], 0
    for i, chunk in enumerate(chunks):
        views.append({"buffer": 0, "byteOffset": at, "byteLength": len(chunk), "target": 34963 if i == 3 else 34962})
        at += len(chunk)
    data = b"".join(chunks)
    kinds = [(5126, len(p), "VEC3"), (5126, len(n), "VEC3"), (5126, len(colour), "VEC4"), (5123, int(f.size), "SCALAR")]
    accessors = [{"bufferView": i, "componentType": c, "count": k, "type": s} for i, (c, k, s) in enumerate(kinds)]
    accessors[0] |= {"min": p.min(0).tolist(), "max": p.max(0).tolist()}
    doc = {
        "asset": {"version": "2.0"}, "scene": 0, "scenes": [{"nodes": [0]}], "nodes": [{"mesh": 0, "name": path.stem}],
        "meshes": [{"name": path.stem, "primitives": [{"attributes": {"POSITION": 0, "NORMAL": 1, "COLOR_0": 2}, "indices": 3, "material": 0}]}],
        "materials": [{"name": "Toasted", "pbrMetallicRoughness": {"metallicFactor": 0, "roughnessFactor": 0.8}}],
        "buffers": [{"byteLength": len(data)}], "bufferViews": views, "accessors": accessors,
    }  # fmt: skip
    text = json.dumps(doc).encode()
    text += b" " * (-len(text) % 4)
    with open(path, "wb") as out:
        out.write(struct.pack("<4sII", b"glTF", 2, 28 + len(text) + len(data)))
        out.write(struct.pack("<I4s", len(text), b"JSON") + text)
        out.write(struct.pack("<I4s", len(data), b"BIN\0") + data)


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    for match, most in ((False, 3000), (True, 800)):
        count = {}
        for name, make in PARTS.items():
            made = make(match).made()
            count[name] = len(made[3]) * {"Crumb": 3, "Puff": 2}.get(name, 1)  # so many fly
            write_glb(OUT / f"{name}{'Match' if match else ''}.glb", *made)
            print(f"{name}{'Match' if match else ''}: {len(made[3])} triangles, size {np.round(np.ptp(made[0], axis=0), 2)}")
        total = sum(count.values()) - count["Whole"]  # never on screen together with the bitten one
        assert count["Whole"] <= count["Toast"] + count["Bite"]
        print(f"together {total} of {most}")
        assert total <= most
