"""Pool Noodle Sniper (Bonk Deck issue #8). Origin = grip point, barrel along -Y, up +Z."""
import math

from mathutils import Matrix

import weapon_lib as wl

NAME = "NoodleSniper"
BARREL_Z = 0.95
MUZZLE = (0.0, -4.30, BARREL_Z)   # centre of the noodle's open end, Blender axes, studs from the grip point


def build():
    b = wl.Builder()
    seg = 16
    foam = wl.underside("berry", "berry_dark")

    def noodle_col(i, k, mid):
        if i == 0:
            return "ink"
        if i == 1:
            return "berry_dark"
        if i == 4:
            return foam(i, k, mid)
        return "berry"

    m = Matrix.Translation((0, 0, BARREL_Z))
    b.lathe([(-3.85, 0.0), (-3.85, 0.25), (-4.30, 0.27), (-4.30, 0.40), (-4.23, 0.47), (0.10, 0.47), (0.10, 0.0)],
            seg, noodle_col, mat=m)
    # plastic body clamped round the back of the noodle
    body = [(-1.25, 0.56), (-1.07, 0.38), (0.55, 0.38), (0.78, 0.60), (0.78, 1.24), (0.62, 1.40), (-1.10, 1.40),
            (-1.25, 1.25)]
    b.prism(body, 0.56, 0.10, "sky")
    b.prism([(-1.00, 0.28), (0.48, 0.28), (0.48, 0.42), (-1.00, 0.42)], 0.42, 0.05, "sky_dark")
    # front clamp ring on the foam
    b.lathe([(-1.76, 0.0), (-1.76, 0.55), (-1.50, 0.55), (-1.50, 0.0)], seg, "sky_dark", mat=m)
    # flared stock and butt pad
    stock = [(0.65, 0.74), (1.00, 0.74), (1.52, 0.34), (1.66, 0.34), (1.66, 1.40), (1.52, 1.40), (1.00, 1.20),
             (0.65, 1.20)]
    b.prism(stock, 0.34, 0.08, "sky")
    b.prism([(1.64, 0.28), (1.80, 0.28), (1.80, 1.46), (1.64, 1.46)], 0.37, 0.05, "berry")
    # scope: fat toy tube with a big front lens
    sm = Matrix.Translation((0, 0, 2.02))

    def scope_col(i, k, mid):
        if i in (0, 10):
            return "sky"
        if i in (1, 9):
            return "ink"
        return "steel"

    b.lathe([(-1.30, 0.0), (-1.30, 0.27), (-1.40, 0.27), (-1.40, 0.36), (-0.95, 0.36), (-0.80, 0.25), (0.22, 0.25),
             (0.32, 0.31), (0.60, 0.31), (0.60, 0.21), (0.54, 0.21), (0.54, 0.0)], seg, scope_col, mat=sm)
    for y0 in (-0.78, -0.02):
        b.prism([(y0, 1.34), (y0 + 0.36, 1.34), (y0 + 0.30, 1.86), (y0 + 0.06, 1.86)], 0.16, 0.03, "sky_dark")
    wl.add_grip(b)
    ob = b.to_object(NAME)
    return ob, {"muzzle_blender": MUZZLE, "class_budget": 1500}
