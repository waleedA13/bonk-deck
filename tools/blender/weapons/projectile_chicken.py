"""Rubber chicken projectile (Bonk Deck issue #8). Origin = centre, flies beak first along -Y."""
import math

from mathutils import Matrix

import weapon_lib as wl

NAME = "ProjectileChicken"
SCALE = 0.78
HEAD_UP = 0.22   # same short neck as the Blaster's chicken


def build():
    """A cheaper copy of the Blaster's chicken: same neck, comb, white eyes and beak, plus dangling legs."""
    b = wl.Builder()
    m = Matrix.Scale(SCALE, 4) @ Matrix.Translation((0, 0.30, -1.30))
    body = wl.underside("rubber", "rubber_dark", 0.15)
    seg = 10
    hz = HEAD_UP
    st = [((0, 1.05, 1.30), 0, 0), ((0, 0.75, 1.20), 0.42, 0.40), ((0, 0.10, 1.12), 0.60, 0.54),
          ((0, -0.60, 1.18), 0.52, 0.50), ((0, -0.98, 1.42), 0.30, 0.36), ((0, -1.10, 1.52), 0, 0)]
    b.loft(st, seg, body, mat=m, tangent=(0, 1, 0))
    b.ellipsoid((0, -1.14, 1.54 + hz), (0.44, 0.44, 0.44), seg, 4, "rubber", mat=m)
    b.lathe([(-1.34, 0.0), (-1.34, 0.22), (-1.82, 0.30), (-1.82, 0.20), (-1.60, 0.0)], 6,
            lambda i, k, mid: "ink" if i >= 3 else "beak", mat=m @ Matrix.Translation((0, 0, 1.46 + hz)))
    # comb: the Blaster's three bumps, as one flat slab with fewer points
    bumps = [(-1.34, 2.05 + hz, 0.19), (-1.12, 2.20 + hz, 0.24), (-0.90, 2.05 + hz, 0.19)]
    comb = [(-0.74, 1.80 + hz)]
    n = 6
    for i in range(n + 1):
        y = -0.745 - (1.495 - 0.745) * i / n
        z = max([1.84 + hz] + [z0 + math.sqrt(r * r - (y - c) ** 2) for c, z0, r in bumps if abs(y - c) < r])
        comb.append((y, z))
    comb.append((-1.50, 1.80 + hz))
    b.prism(comb, 0.10, 0.03, "danger", mat=m)
    # tail: one upturned feather
    tm = m @ Matrix.Translation((0, 1.00, 1.52)) @ Matrix.Rotation(math.radians(-52), 4, "X")
    b.ellipsoid((0, 0, 0), (0.20, 0.40, 0.20), 4, 2, "rubber", mat=tm)
    for sx in (-1, 1):
        b.ellipsoid((sx * 0.32, -1.34, 1.68 + hz), (0.11, 0.18, 0.18), 6, 2, "white", mat=m)
        b.ellipsoid((sx * 0.40, -1.42, 1.68 + hz), (0.06, 0.085, 0.085), 4, 2, "ink", mat=m)
        # dangling legs trail behind and below
        leg = [((sx * 0.24, 0.50, 0.80), 0, 0), ((sx * 0.24, 0.60, 0.70), 0.13, 0.13),
               ((sx * 0.24, 1.20, 0.38), 0.11, 0.11), ((sx * 0.24, 1.36, 0.32), 0.24, 0.13),
               ((sx * 0.24, 1.66, 0.24), 0, 0)]
        b.loft(leg, 3, "beak", mat=m)
    ob = b.to_object(NAME)
    return ob, {"class_budget": 340}
