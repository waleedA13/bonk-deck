"""Rubber Chicken Blaster (Bonk Deck issue #8). Origin = grip point, barrel along -Y, up +Z.

Built from a numbered spec (vault: Design/Bonk Deck Weapon Models.md, "Version 3"): every part's size and
place is a share of a 3.0 stud length (the built model is 3.2: the bellows and tail sit 0.1 further back
to clear the body, and the top tail feather overhangs). Spec X runs 0 (beak tip) to 100 (tail tip); here
y = (X - 72) * 0.03, so the grip (X = 72) is the origin.
"""
import math

from mathutils import Matrix

import weapon_lib as wl

NAME = "ChickenBlaster"
HEAD_Z = 1.29
BEAK_Z = 1.23
MUZZLE = (0.0, -2.16, BEAK_Z)   # centre of the open beak, Blender axes, studs from the grip point


def rivet(b, x, y, z, r=0.075):
    """Six-sided steel stud pointing out along X."""
    m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.pi / 2, 4, "Z")
    b.ellipsoid((0, 0, 0), (r, 0.05, r), 6, 2, "steel", mat=m)


def comb_outline(y_front, y_back, z_base, bumps, n):
    pts = [(y_back, z_base)]
    for i in range(n + 1):
        y = y_back - (y_back - y_front) * i / n
        z = max([z_base + 0.04] + [z0 + math.sqrt(r * r - (y - c) ** 2) for c, z0, r in bumps if abs(y - c) < r])
        pts.append((y, z))
    pts.append((y_front, z_base))
    return pts


def build():
    b = wl.Builder()
    seg = 12
    # beak: flared oval cup with a dark bore (17% long, 29% tall, 25% wide)
    cup = [((0, -1.90, BEAK_Z), 0, 0), ((0, -1.90, BEAK_Z), 0.24, 0.29), ((0, -2.16, BEAK_Z), 0.37, 0.44),
           ((0, -2.16, BEAK_Z), 0.45, 0.52), ((0, -1.66, BEAK_Z), 0.24, 0.27), ((0, -1.60, BEAK_Z), 0, 0)]
    b.loft(cup, 10, lambda i, k, m: "ink" if i < 2 else "beak", tangent=(0, 1, 0))
    # head (27 x 34 x 28), eyes, pupils, comb with 3 bumps, 2 wattles
    b.ellipsoid((0, -1.47, HEAD_Z), (0.42, 0.405, 0.51), seg, 6, "rubber")
    for sx in (-1, 1):
        b.ellipsoid((sx * 0.31, -1.66, 1.59), (0.105, 0.12, 0.15), 8, 4, "white")
        b.ellipsoid((sx * 0.385, -1.75, 1.60), (0.065, 0.07, 0.095), 5, 2, "ink")
        b.ellipsoid((sx * 0.07, -1.72, 0.84), (0.07, 0.10, 0.18), 6, 3, "danger")
    bumps = [(-1.69, 1.84, 0.12), (-1.46, 1.84, 0.15), (-1.23, 1.84, 0.12)]
    b.prism(comb_outline(-1.81, -1.11, 1.48, bumps, 14), 0.14, 0.03, "danger")
    # neck and body as one shell (body 39 x 33 x 34), darker belly
    belly = wl.underside("rubber", "rubber_dark", 0.05)
    st = [((0, -1.34, 1.18), 0, 0), ((0, -1.30, 1.18), 0.28, 0.30), ((0, -1.05, 1.13), 0.33, 0.33),
          ((0, -0.85, 1.10), 0.45, 0.44), ((0, -0.55, 1.08), 0.51, 0.50), ((0, -0.30, 1.08), 0.51, 0.50),
          ((0, -0.05, 1.06), 0.44, 0.44), ((0, 0.12, 1.04), 0.30, 0.32), ((0, 0.18, 1.04), 0, 0)]
    b.loft(st, seg, belly, tangent=(0, 1, 0))
    # collar: ink band round the neck with 4 steel studs
    cm = Matrix.Translation((0, 0, 1.13))
    b.lathe([(-1.12, 0.0), (-1.12, 0.44), (-0.92, 0.44), (-0.92, 0.0)], seg, "ink", mat=cm)
    for sx in (-1, 1):
        for dz in (-0.2, 0.2):
            rivet(b, sx * 0.41, -1.02, 1.13 + dz)
    # wings: flat pads with 3 feather lobes at the back
    wing = [(-0.78, 1.18), (-0.68, 1.36), (-0.42, 1.42), (-0.16, 1.35), (-0.04, 1.26), (-0.14, 1.17),
            (-0.02, 1.08), (-0.14, 1.00), (-0.06, 0.92), (-0.50, 0.88)]
    for sx in (-1, 1):
        b.prism(wing, 0.06, 0.02, "rubber_dark", x_centre=sx * 0.52)
    # bellows: 4 ribs between two ink caps. Orange, because red is a reserved hue for small accents only.
    bm = Matrix.Translation((0, 0, 1.02))
    prof = [(0.13, 0.0), (0.13, 0.24)]
    for i in range(4):
        y0 = 0.17 + i * 0.095
        prof += [(y0 + 0.02, 0.33), (y0 + 0.07, 0.24)]
    prof += [(0.55, 0.24), (0.55, 0.0)]
    last = len(prof) - 2
    b.lathe(prof, 8, lambda i, k, m: "ink" if i in (0, last) else "beak", mat=bm)
    # tail: 3 rounded feathers fanned at 20, 45 and 70 degrees
    for deg in (20, 45, 70):
        a = math.radians(deg)
        m = (Matrix.Translation((0, 0.50 + 0.28 * math.cos(a), 1.08 + 0.28 * math.sin(a)))
             @ Matrix.Rotation(a, 4, "X"))
        b.ellipsoid((0, 0, 0), (0.20, 0.32, 0.11), 6, 4, "rubber", mat=m)
    # frame: ink cradle under the body, grip with 3 pads, guard, oversized trigger
    cradle = [(-1.14, 0.48), (-1.06, 0.38), (0.40, 0.38), (0.48, 0.48), (0.48, 0.70), (0.34, 0.70), (0.26, 0.62),
              (-0.92, 0.62), (-1.00, 0.70), (-1.14, 0.70)]
    b.prism(cradle, 0.22, 0.05, "ink")
    grip = [(-0.49, 0.46), (-0.22, -0.38), (-0.15, -0.46), (0.35, -0.46), (0.43, -0.36), (0.35, -0.16),
            (0.41, -0.10), (0.28, 0.09), (0.34, 0.16), (0.21, 0.34), (0.25, 0.46)]
    b.prism(grip, 0.17, 0.05, "ink")
    guard = [(-0.36, 0.32), (-0.36, -0.12), (-1.00, -0.12), (-1.14, 0.00), (-1.14, 0.45), (-0.98, 0.45),
             (-0.98, 0.06), (-0.94, 0.02), (-0.52, 0.02), (-0.52, 0.32)]
    b.prism(guard, 0.12, 0.04, "ink")
    b.prism([(-0.62, 0.40), (-0.84, 0.40), (-0.82, 0.16), (-0.72, 0.05), (-0.61, 0.10)], 0.09, 0.025, "hud")
    for sx in (-1, 1):
        for y in (-0.98, 0.32):
            rivet(b, sx * 0.22, y, 0.52)
    ob = b.to_object(NAME)
    return ob, {"muzzle_blender": MUZZLE, "class_budget": 1500}
