"""Rubber chicken projectile (Bonk Deck issue #8). Origin = centre, flies beak first along -Y."""
from mathutils import Matrix

import weapon_lib as wl

NAME = "ProjectileChicken"
SCALE = 0.78


def build():
    b = wl.Builder()
    m = Matrix.Scale(SCALE, 4) @ Matrix.Translation((0, 0.30, -1.30))
    body = wl.underside("rubber", "rubber_dark", -0.2)
    seg = 10
    st = [((0, 1.05, 1.24), 0, 0), ((0, 0.75, 1.18), 0.42, 0.40), ((0, 0.10, 1.12), 0.62, 0.56),
          ((0, -0.60, 1.16), 0.54, 0.50), ((0, -0.98, 1.30), 0.28, 0.30), ((0, -1.10, 1.36), 0, 0)]
    b.loft(st, seg, body, mat=m, tangent=(0, 1, 0))
    b.ellipsoid((0, -1.14, 1.52), (0.42, 0.42, 0.42), seg, 4, "rubber", mat=m)
    b.lathe([(-1.34, 0.0), (-1.34, 0.22), (-1.82, 0.30), (-1.82, 0.20), (-1.60, 0.0)], 6,
            lambda i, k, mid: "ink" if i >= 3 else "beak", mat=m @ Matrix.Translation((0, 0, 1.44)))
    b.ellipsoid((0, -1.10, 1.98), (0.13, 0.34, 0.26), 6, 3, "danger", mat=m)   # comb: one fat crest
    for sx in (-1, 1):
        b.ellipsoid((sx * 0.36, -1.34, 1.62), (0.08, 0.11, 0.11), 4, 2, "ink", mat=m)
        # dangling legs trail behind and below
        leg = [((sx * 0.24, 0.50, 0.80), 0, 0), ((sx * 0.24, 0.60, 0.70), 0.13, 0.13),
               ((sx * 0.24, 1.20, 0.38), 0.11, 0.11), ((sx * 0.24, 1.36, 0.32), 0.24, 0.13),
               ((sx * 0.24, 1.66, 0.24), 0, 0)]
        b.loft(leg, 4, "beak", mat=m)
    ob = b.to_object(NAME)
    return ob, {"class_budget": 300}
