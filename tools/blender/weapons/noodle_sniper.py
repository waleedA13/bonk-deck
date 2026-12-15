"""Pool Noodle Sniper (Bonk Deck issue #8). Origin = grip point, barrel along -Y, up +Z.

Version 6: a pool toy, 4.85 studs long. The extra length is all in front of the hand. Three levels of detail:
- primary: long pink noodle that droops at the front like real foam, chunky blue receiver, scope, solid stock;
- secondary: a lifebuoy ring round the noodle, a collar where the receiver swallows the foam, wave panel;
- tertiary: bubbles, starfish, air valve, scope knob, white stripe and thick-walled hollow at the muzzle.
The spec is in the vault note Design/Bonk Deck Weapon Models.md.
"""
import math

from mathutils import Matrix

import weapon_lib as wl

NAME = "NoodleSniper"
BZ = 0.77                          # height of the barrel axis above the grip point
DROOP = 0.13                      # the noodle sags by DROOP * (distance in front of the lifebuoy) squared
TIP = -3.75
BUOY_Y = -2.40
MUZZLE = (0.0, TIP, BZ - DROOP * (TIP - BUOY_Y) ** 2)   # centre of the open end, studs from the grip point


def build():
    b = wl.Builder()
    seg = 12
    foam = wl.underside("berry", "berry_dark", -0.6)
    m = Matrix.Translation((0, 0, BZ))

    def droop(co):
        if co.y < BUOY_Y:
            co = co.copy()
            co.z -= DROOP * (co.y - BUOY_Y) ** 2
        return co

    # noodle and lifebuoy as one shell: thick-walled hollow muzzle, rounded lip, white stripe, striped buoy
    R = 0.36
    prof = [(-3.45, 0.0), (-3.45, 0.16), (TIP, 0.17), (TIP + 0.01, 0.27), (TIP + 0.10, R), (-3.45, R), (-3.30, R),
            (-3.02, R), (-2.80, R), (BUOY_Y - 0.24, R), (BUOY_Y - 0.19, 0.52), (BUOY_Y - 0.08, 0.63),
            (BUOY_Y + 0.08, 0.63), (BUOY_Y + 0.19, 0.52), (BUOY_Y + 0.24, R),
            (-0.60, R), (-0.60, 0.0)]
    cols = ["ink", "berry_dark", "berry", "berry", "foam", "white", "foam", "foam", "foam", "buoy", "buoy", "buoy", "buoy", "buoy", "foam",
            "berry"]

    def noodle_col(i, k, mid):
        if cols[i] == "foam":
            return foam(i, k, mid)
        if cols[i] == "buoy":
            return "danger" if (k // 2) % 2 else "white"
        return cols[i]

    b.warp = droop
    b.lathe(prof, seg, noodle_col, mat=m)
    b.warp = None
    # receiver: a chunky shell that swallows the back of the noodle through a bevelled collar
    b.lathe([(-1.14, 0.0), (-1.14, 0.41), (-1.10, 0.47), (-0.96, 0.47), (-0.92, 0.41), (-0.92, 0.0)], seg,
            "sky_dark", mat=m)
    b.prism([(-1.00, BZ - 0.30), (-0.90, BZ - 0.42), (0.32, BZ - 0.42), (0.42, BZ - 0.32), (0.42, BZ + 0.34),
             (0.32, BZ + 0.44), (-0.90, BZ + 0.44), (-1.00, BZ + 0.32)], 0.40, 0.08, "sky_deep")
    b.prism([(-1.50, BZ - 0.36), (-1.42, BZ - 0.46), (-0.95, BZ - 0.46), (-0.95, BZ - 0.26), (-1.50, BZ - 0.26)],
            0.20, 0.05, "sky_dark")                                                   # forend
    wave = [(-0.92, BZ - 0.34), (0.34, BZ - 0.34), (0.34, BZ - 0.12)]
    for c in (0.14, -0.28, -0.70):       # 3 rounded crests
        wave += [(c + 0.12, BZ - 0.02), (c - 0.04, BZ - 0.01), (c - 0.20, BZ - 0.12)]
    star = []
    for i in range(10):
        a = math.pi / 2 + i * math.pi / 5
        r = 0.14 if i % 2 == 0 else 0.06
        star.append((0.14 + r * math.cos(a), BZ + 0.20 + r * math.sin(a)))
    for sx in (-1, 1):
        b.prism(wave, 0.025, 0.01, "sky", x_centre=sx * 0.405)
        b.prism(star, 0.03, 0.012, "beak", x_centre=sx * 0.405)
        for y, z, r in ((-0.42, BZ + 0.16, 0.07), (-0.27, BZ + 0.27, 0.05)):
            wl.stud(b, sx * 0.40, y, z, r, "white")
    # scope: tapered, bevelled lens rim, small eyepiece, one chunky saddle mount, a knob on top
    sm = Matrix.Translation((0, 0, BZ + 0.82))
    scols = ["sky", "white", "sky_dark", "sky_deep", "sky_deep", "sky_dark", "sky_dark", "sky_dark", "ink"]
    b.lathe([(-0.95, 0.0), (-0.95, 0.24), (-0.99, 0.29), (-0.80, 0.30), (-0.66, 0.18), (0.08, 0.18), (0.16, 0.22),
             (0.36, 0.22), (0.40, 0.18), (0.40, 0.0)], 10, lambda i, k, mid: scols[i], mat=sm)
    b.prism([(-0.48, BZ + 0.40), (0.16, BZ + 0.40), (0.08, BZ + 0.70), (-0.40, BZ + 0.70)], 0.13, 0.04, "sky_dark")
    km = Matrix.Translation((0, -0.20, BZ + 0.96)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    b.lathe([(0.0, 0.0), (0.0, 0.10), (0.14, 0.08), (0.14, 0.0)], 6, "white", mat=km)
    # stock: one chunky moulded wedge with a raised panel on each side, rounded pink pad, air valve on top
    b.prism([(0.36, BZ - 0.38), (0.96, BZ - 0.58), (0.96, BZ + 0.36), (0.36, BZ + 0.36)], 0.25, 0.07, "sky_deep")
    for sx in (-1, 1):
        b.prism([(0.50, BZ - 0.26), (0.84, BZ - 0.37), (0.84, BZ + 0.20), (0.50, BZ + 0.20)], 0.03, 0.012, "sky_dark",
                x_centre=sx * 0.255)
    b.prism([(0.90, BZ - 0.64), (1.02, BZ - 0.64), (1.10, BZ - 0.54), (1.10, BZ + 0.32), (1.02, BZ + 0.42),
             (0.90, BZ + 0.42)], 0.29, 0.06, "berry")
    vm = Matrix.Translation((0, 0.66, BZ + 0.34)) @ Matrix.Rotation(math.pi / 2, 4, "X")
    b.lathe([(0.0, 0.0), (0.0, 0.10), (0.12, 0.08), (0.12, 0.0)], 6, "white", mat=vm)
    wl.toy_grip(b, "sky_dark", "sky_deep")
    ob = b.to_object(NAME)
    return ob, {"muzzle_blender": MUZZLE, "class_budget": 1500}
