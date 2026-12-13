"""Rubber Chicken Blaster (Bonk Deck issue #8). Origin = grip point, barrel along -Y, up +Z."""
import math

from mathutils import Matrix, Vector

import weapon_lib as wl

NAME = "ChickenBlaster"
MUZZLE = (0.0, -1.84, 1.46)   # centre of the open beak, Blender axes, studs from the grip point


def chicken(b, seg=16, eyes=True):
    """The rubber chicken itself, beak pointing along -Y."""
    body_col = wl.underside("rubber", "rubber_dark", -0.2)
    st = [((0, 1.10, 1.24), 0, 0), ((0, 0.98, 1.22), 0.24, 0.22), ((0, 0.70, 1.17), 0.46, 0.42),
          ((0, 0.28, 1.13), 0.60, 0.53), ((0, -0.18, 1.12), 0.63, 0.56), ((0, -0.58, 1.16), 0.56, 0.52),
          ((0, -0.86, 1.24), 0.42, 0.44), ((0, -1.02, 1.32), 0.26, 0.30), ((0, -1.10, 1.36), 0, 0)]
    b.loft(st, seg, body_col, tangent=(0, 1, 0))
    b.ellipsoid((0, -1.14, 1.54), (0.47, 0.46, 0.47), seg, 6, "rubber")          # head
    # open beak: a flared funnel with a dark bore, the muzzle
    beak = Matrix.Translation((0, 0, 1.46))
    b.lathe([(-1.36, 0.0), (-1.36, 0.22), (-1.78, 0.33), (-1.84, 0.30), (-1.84, 0.22), (-1.56, 0.13), (-1.56, 0.0)],
            seg, lambda i, k, m: "ink" if i >= 4 else "beak", mat=beak)
    # comb: three round bumps, one flat chamfered slab
    bumps = [(-1.34, 1.99, 0.16), (-1.12, 2.10, 0.20), (-0.90, 1.99, 0.16)]
    comb = [(-0.74, 1.80)]
    n = 16
    for i in range(n + 1):
        y = -0.745 - (1.495 - 0.745) * i / n
        z = max([1.84] + [z0 + math.sqrt(r * r - (y - c) ** 2) for c, z0, r in bumps if abs(y - c) < r])
        comb.append((y, z))
    comb.append((-1.50, 1.80))
    b.prism(comb, 0.10, 0.03, "danger")
    b.ellipsoid((0, -1.42, 1.08), (0.11, 0.11, 0.18), 6, 4, "danger")                             # wattle
    for sx in (-1, 1):
        if eyes:
            b.ellipsoid((sx * 0.34, -1.34, 1.68), (0.11, 0.18, 0.18), 8, 4, "white")
            b.ellipsoid((sx * 0.42, -1.42, 1.68), (0.06, 0.085, 0.085), 6, 4, "ink")
        # wing: flat pad on the flank, darker tone
        b.ellipsoid((sx * 0.57, 0.06, 1.22), (0.13, 0.46, 0.26), 8, 5, "rubber_dark")
    # stubby tail: three upturned bumps
    for sx, dz in ((0, 0.0), (-1, -0.08), (1, -0.08)):
        m = Matrix.Translation((sx * 0.20, 1.00, 1.42 + dz)) @ Matrix.Rotation(math.radians(-35), 4, "X")
        b.ellipsoid((0, 0, 0), (0.15, 0.26, 0.17), 6, 4, "rubber", mat=m)


def build():
    b = wl.Builder()
    chicken(b)
    wl.add_grip(b)
    receiver = [(-1.15, 0.52), (-1.05, 0.40), (0.50, 0.40), (0.62, 0.52), (0.62, 0.80), (-1.15, 0.80)]
    b.prism(receiver, 0.30, 0.08, "ink")
    for y in (-0.88, 0.34):
        m = Matrix.Translation((0, y, 0.60)) @ Matrix.Rotation(-math.pi / 2, 4, "Z")
        b.lathe([(-0.335, 0.0), (-0.335, 0.075), (0.335, 0.075), (0.335, 0.0)], 6, "steel", mat=m)
    ob = b.to_object(NAME)
    return ob, {"muzzle_blender": MUZZLE, "class_budget": 1500}
