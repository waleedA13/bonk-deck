"""Pool Noodle Sniper (Bonk Deck issue #8). Origin = grip point, barrel along -Y, up +Z.

Built from a numbered spec (vault: Design/Bonk Deck Weapon Models.md, "Version 3"): every part's size and
place is a share of the total length, 5.2 studs (the stock was later shortened 0.3 studs to clear the torso). Spec X runs 0 (muzzle) to 100 (butt); here
y = (X - 66) * 0.052, so the grip (X = 66) is the origin.
"""
import math

from mathutils import Matrix

import weapon_lib as wl

NAME = "NoodleSniper"
BZ = 0.77                          # height of the barrel axis above the grip point
MUZZLE = (0.0, -3.43, BZ)          # centre of the noodle's open end, Blender axes, studs from the grip point


def rivet(b, x, y, z, r=0.07):
    m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.pi / 2, 4, "Z")
    b.ellipsoid((0, 0, 0), (r, 0.05, r), 6, 2, "steel", mat=m)


def build():
    b = wl.Builder()
    seg = 12
    foam = wl.underside("berry", "berry_dark")

    def noodle_col(i, k, mid):
        if i == 0:
            return "ink"
        if i == 1:
            return "berry_dark"
        if i == 4:
            return foam(i, k, mid)
        return "berry"

    m = Matrix.Translation((0, 0, BZ))
    # foam noodle: 51% of the length. 13% thick (the spec said 8%: too thin to read at range)
    b.lathe([(-3.03, 0.0), (-3.03, 0.21), (-3.43, 0.22), (-3.43, 0.31), (-3.38, 0.35), (-0.78, 0.35), (-0.78, 0.0)],
            seg, noodle_col, mat=m)
    # exactly 2 clamp rings, at 22% and 41%
    for y in (-2.29, -1.30):
        b.lathe([(y - 0.105, 0.0), (y - 0.105, 0.43), (y + 0.105, 0.43), (y + 0.105, 0.0)], seg, "sky_deep", mat=m)
        for sx in (-1, 1):
            rivet(b, sx * 0.42, y, BZ)
    # lower support rail under the noodle, main body round its back end
    b.prism([(-1.61, BZ - 0.45), (-0.90, BZ - 0.45), (-0.90, BZ - 0.25), (-1.61, BZ - 0.25)], 0.20, 0.05, "sky_deep")
    body = [(-0.94, BZ - 0.35), (-0.80, BZ - 0.47), (0.00, BZ - 0.47), (0.14, BZ - 0.33), (0.14, BZ + 0.31),
            (0.02, BZ + 0.43), (-0.84, BZ + 0.43), (-0.94, BZ + 0.33)]
    b.prism(body, 0.39, 0.08, "sky_dark")
    for sx in (-1, 1):
        for y in (-0.68, -0.16):
            rivet(b, sx * 0.39, y, BZ + 0.10)
        rivet(b, sx * 0.20, 0.23, BZ)
    # scope: fat lens housing, tube with 2 dark bands, eyepiece, on 2 mounts
    sm = Matrix.Translation((0, 0, BZ + 0.74))
    cols = ["sky", "ink", "steel", "steel", "steel", "steel", "sky_deep", "steel", "sky_deep", "steel", "steel",
            "ink"]
    b.lathe([(-1.10, 0.0), (-1.10, 0.32), (-1.16, 0.32), (-1.16, 0.40), (-0.84, 0.40), (-0.74, 0.23),
             (-0.58, 0.23), (-0.43, 0.23), (-0.20, 0.23), (-0.05, 0.23), (0.05, 0.28), (0.22, 0.28), (0.22, 0.0)],
            10, lambda i, k, mid: cols[i], mat=sm)
    for y0 in (-0.66, -0.22):
        b.prism([(y0, BZ + 0.39), (y0 + 0.16, BZ + 0.39), (y0 + 0.16, BZ + 0.56), (y0, BZ + 0.56)], 0.12, 0.03,
                "sky_deep")
    # stock: connector, then a kickboard frame with an open middle (top bar, bottom bar, back bar)
    b.prism([(0.10, BZ - 0.30), (0.36, BZ - 0.30), (0.36, BZ + 0.25), (0.10, BZ + 0.25)], 0.20, 0.05, "sky_deep")
    b.prism([(0.30, BZ + 0.02), (1.15, BZ + 0.08), (1.15, BZ + 0.38), (0.30, BZ + 0.30)], 0.26, 0.06, "sky_dark")
    b.prism([(0.30, BZ - 0.30), (0.30, BZ - 0.06), (1.15, BZ - 0.30), (1.15, BZ - 0.62)], 0.26, 0.06, "sky_dark")
    b.prism([(0.92, BZ - 0.62), (1.22, BZ - 0.62), (1.22, BZ + 0.38), (0.92, BZ + 0.38)], 0.26, 0.06, "sky_dark")
    # air valve cap on the top bar
    vm = Matrix.Translation((0, 0.72, BZ + 0.30)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    b.lathe([(0.0, 0.0), (0.0, 0.11), (0.13, 0.09), (0.13, 0.0)], 6, "steel", mat=vm)
    # butt pad: pink, exactly 5 ridges on the back face
    pad = [(1.20, BZ + 0.44), (1.20, BZ - 0.70)]
    step = 1.14 / 5
    for k in range(5):
        z0 = BZ - 0.70 + k * step
        pad += [(1.47, z0 + 0.03), (1.47, z0 + step - 0.03)]
        if k < 4:
            pad.append((1.40, z0 + step))
    b.prism(pad, 0.29, 0.03, "berry")
    # grip with 2 finger grooves, guard, oversized trigger
    grip = [(-0.32, 0.34), (-0.25, 0.20), (-0.29, 0.12), (-0.21, -0.02), (-0.24, -0.10), (-0.16, -0.24),
            (-0.14, -0.36), (-0.08, -0.42), (0.22, -0.42), (0.28, -0.34), (0.12, 0.34)]
    b.prism(grip, 0.17, 0.05, "ink")
    guard = [(-0.30, 0.32), (-0.30, -0.10), (-0.78, -0.10), (-0.90, 0.00), (-0.90, 0.32), (-0.78, 0.32),
             (-0.78, 0.05), (-0.74, 0.02), (-0.42, 0.02), (-0.42, 0.32)]
    b.prism(guard, 0.10, 0.03, "sky_dark")
    b.prism([(-0.46, 0.30), (-0.64, 0.30), (-0.63, 0.12), (-0.55, 0.04), (-0.47, 0.08)], 0.07, 0.02, "hud")
    ob = b.to_object(NAME)
    return ob, {"muzzle_blender": MUZZLE, "class_budget": 1500}
