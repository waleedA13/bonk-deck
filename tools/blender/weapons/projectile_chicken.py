"""Rubber chicken projectile (Bonk Deck issue #8). Origin = centre, flies beak first along -Y.

A cheaper copy of the Blaster's version 6 chicken, in the Blaster's own coordinates and then scaled and
centred: one shell for head, neck and body, the open duckbill, big eyes, three comb lobes, the wattle,
one wing feather a side and a fanned tail. The collar is a coloured band of the shell. No nostrils,
blush or eyelid: they cost more triangles than a shot in flight can show.
"""
import math

from mathutils import Matrix, Vector

import weapon_lib as wl

NAME = "ProjectileChicken"
SCALE = 0.78
CENTRE = (0.0, -0.72, 1.48)    # middle of the chicken in the Blaster's coordinates
ROOT = (0.36, 1.18)            # where the tail feathers leave the body (y, z)


def build():
    b = wl.Builder()
    m = Matrix.Scale(SCALE, 4) @ Matrix.Translation([-c for c in CENTRE])
    b.warp = lambda co: m @ Vector(co)
    seg = 8
    belly = wl.underside("rubber", "rubber_dark", 0.0)

    def shell_col(i, k, mid):
        if i == 4:                       # the gun's blue collar, as a band of the shell
            return "sky_deep"
        return belly(i, k, mid) if i > 4 else "rubber"

    # head (raised above the body), neck, egg body, pointed tail root
    st = [((0, -1.92, 1.42), 0, 0), ((0, -1.72, 1.44), 0.41, 0.45), ((0, -1.43, 1.45), 0.49, 0.54),
          ((0, -1.18, 1.40), 0.43, 0.46), ((0, -1.04, 1.30), 0.31, 0.33), ((0, -0.80, 1.14), 0.45, 0.45),
          ((0, -0.28, 1.08), 0.57, 0.55), ((0, 0.18, 1.12), 0.38, 0.37), ((0, 0.52, 1.22), 0, 0)]
    b.loft(st, seg, shell_col, tangent=(0, 1, 0))
    # duckbill, open: the underside of the upper half is ink, so the mouth reads dark
    b.loft([((0, -1.64, 1.44), 0, 0), ((0, -1.78, 1.44), 0.33, 0.15), ((0, -2.12, 1.41), 0.26, 0.10),
            ((0, -2.38, 1.33), 0, 0)], 6, wl.underside("beak", "ink", -0.3), tangent=(0, 1, 0))
    b.loft([((0, -1.64, 1.18), 0, 0), ((0, -1.78, 1.12), 0.28, 0.11), ((0, -2.04, 0.99), 0.22, 0.08),
            ((0, -2.20, 0.91), 0, 0)], 4, "beak_dark", tangent=(0, 1, 0))
    for sx in (-1, 1):
        b.ellipsoid((sx * 0.29, -1.76, 1.67), (0.20, 0.14, 0.22), 6, 3, "white")
        b.ellipsoid((sx * 0.35, -1.89, 1.65), (0.125, 0.06, 0.14), 4, 2, "ink")
        wl.lens(b, sx * 0.50, -0.40, 1.24, 0.33, 0.20, 0.19, "beak", deg=10, n=6)      # wing
    for y, z, ry, rz in ((-1.68, 1.98, 0.16, 0.24), (-1.43, 2.07, 0.17, 0.31), (-1.18, 1.94, 0.16, 0.23)):
        wl.lens(b, 0, y, z, ry, rz, 0.26, "danger")                                    # comb lobes
    wl.lens(b, 0, -1.60, 0.94, 0.11, 0.14, 0.10, "danger")                             # wattle
    for deg, half, col in ((14, 0.25, "beak_dark"), (48, 0.31, "beak"), (82, 0.25, "beak_dark")):
        a = math.radians(deg)
        wl.lens(b, 0, ROOT[0] + half * math.cos(a), ROOT[1] + half * math.sin(a), half, 0.14, 0.18, col, deg=deg,
                n=6)
    b.warp = None
    ob = b.to_object(NAME)
    return ob, {"class_budget": 340}
