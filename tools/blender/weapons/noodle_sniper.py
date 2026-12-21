"""Pool Noodle Sniper (Bonk Deck issues #8 and #184). Origin = grip point, barrel along -Y, up +Z.

Version 7 (#184): the barrel IS a pool noodle and the gun reads as a sniper.
- primary: a long foam noodle with eight shallow ridges and a big round hollow end that droops a little at the tip;
  one chunky light-blue receiver with an open skeleton stock; a long white scope on tall mounts;
- secondary: a bipod on a clamp round the noodle, a bolt with an orange knob, a pink butt pad;
- tertiary: the lens, the scope bells and mounts, the collar where the noodle enters the receiver.
Version 6's lifebuoy, wave panel, starfish, bubbles, valve and knob are gone: reviewers read the lifebuoy as a
pool float or candy cane and the small blue parts as clutter. The spec is in the vault note
Design/Bonk Deck Weapon Models.md.
"""
import math

from mathutils import Matrix, Vector

import weapon_lib as wl

NAME = "NoodleSniper"
BZ = 0.77                           # height of the barrel axis above the grip point
R = 0.31                            # noodle ridge radius
RV = 0.275                         # noodle groove radius: shallow, so it reads as one foam tube
FLUTES = 8
TIP = -4.15                         # open end of the noodle
DROOP_FROM = -2.60                  # the noodle sags in front of this, by DROOP * distance squared
DROOP = 0.05
CLAMP_Y = -2.30                     # bipod clamp round the noodle
MUZZLE = (0.0, TIP, BZ - DROOP * (TIP - DROOP_FROM) ** 2)   # centre of the open end, studs from the grip point


def droop(co):
    if co.y < DROOP_FROM:
        co = co.copy()
        co.z -= DROOP * (co.y - DROOP_FROM) ** 2
    return co


def fluted_noodle(b, stations, cap_back=True):
    """A star-fluted foam tube along -Y on the barrel axis. stations: (y, scale) pairs from back to front; each ring
    has FLUTES wide light ridges with a narrow dark groove between them.
    The front ends in a flat foam face round a big round ink bore."""
    n = FLUTES * 3
    pattern = [R, R, RV]                                # ridge start, ridge end, groove: wide ridge, narrow groove
    angle = [0.0, 0.70, 0.85]                           # share of one flute's arc to each point

    def ring(y, scale, rad=None):
        pts = []
        for k in range(n):
            f, j = divmod(k, 3)
            a = math.pi / 2 + 2 * math.pi * (f + angle[j]) / FLUTES
            r = (rad[j] if rad else pattern[j]) * scale
            pts.append(b._v(Vector((r * math.cos(a), y, BZ + r * math.sin(a)))))
        return pts

    def band(r0, r1, colour):
        for k in range(n):
            k2 = (k + 1) % n
            c = colour(k) if callable(colour) else colour
            b._face([r0[k], r1[k], r1[k2], r0[k2]], c)

    def foam(k):
        return "berry_dark" if k % 3 in (1, 2) else "berry"

    rings = [ring(y, s) for y, s in stations]
    if cap_back:
        pole = b._v(Vector((0, stations[0][0], BZ)))
        r0 = rings[0]
        for k in range(n):
            b._face([pole, r0[(k + 1) % n], r0[k]], "berry_dark")
    for r0, r1 in zip(rings, rings[1:]):
        band(r0, r1, foam)
    # hollow end: a flat foam end face round a big round bore, ink inside
    lip = ring(TIP, 1.0, [p * 0.90 for p in pattern])
    hole = ring(TIP + 0.005, 1.0, [0.13, 0.13, 0.13])
    deep = ring(TIP + 0.30, 1.0, [0.13, 0.13, 0.13])
    band(rings[-1], lip, foam)
    band(lip, hole, "berry")
    band(hole, deep, "ink")
    floor = b._v(Vector((0, TIP + 0.30, BZ)))
    for k in range(n):
        b._face([floor, deep[k], deep[(k + 1) % n]], "ink")


def build():
    b = wl.Builder()
    PALE = "sniper_blue"
    # noodle: back end hidden inside the receiver, straight to the bipod, then a gentle droop to the open end
    b.warp = droop
    fluted_noodle(b, [(-0.70, 1.0), (DROOP_FROM, 1.0), (-3.05, 1.0), (-3.50, 1.0), (-3.88, 1.0),
                      (TIP + 0.06, 1.0)])
    b.warp = None
    # receiver and forend: one chunky light-blue block; the forend is a cradle under the noodle
    b.prism([(-2.00, BZ - 0.20), (-2.00, BZ - 0.46), (-1.92, BZ - 0.54), (-1.18, BZ - 0.54), (-1.08, BZ - 0.44),
             (0.50, BZ - 0.44), (0.50, BZ + 0.34), (-1.16, BZ + 0.34), (-1.28, BZ + 0.22), (-1.28, BZ - 0.20)],
            0.32, 0.10, PALE)
    # open skeleton stock, short enough that the butt clears the holder's chest: a light comb bar over a darker lower
    # strut, so the stock has a hole in its outline, ending in a chunky pink foam pad
    b.prism([(0.40, BZ - 0.02), (0.40, BZ + 0.34), (1.02, BZ + 0.31), (1.02, BZ - 0.07)], 0.29, 0.09, PALE)
    b.prism([(0.40, BZ - 0.44), (1.02, BZ - 0.74), (1.02, BZ - 0.36), (0.40, BZ - 0.20)], 0.28, 0.09, "sky_dark")
    b.prism([(0.96, BZ - 0.84), (1.10, BZ - 0.80), (1.18, BZ - 0.68), (1.18, BZ + 0.30), (1.10, BZ + 0.40),
             (0.96, BZ + 0.42)], 0.34, 0.08, "berry")
    # collar where the noodle goes into the receiver
    b.lathe([(-1.40, 0.0), (-1.40, 0.35), (-1.36, 0.40), (-1.12, 0.40), (-1.10, 0.0)], 10, "sky_deep",
            mat=Matrix.Translation((0, 0, BZ)))
    # scope on tall mounts: white tube, a big front bell with an ink-ringed sky lens, a rear eyepiece
    sz = BZ + 1.02                  # high enough to leave daylight over the receiver in a three-quarter view
    scols = ["sky", "ink", "sky_deep", "sky_deep", "white", "white", "sky_deep", "sky_deep", "sky_deep", "ink"]
    b.lathe([(-1.46, 0.0), (-1.46, 0.24), (-1.46, 0.29), (-1.42, 0.34), (-1.18, 0.34), (-0.98, 0.17),
             (0.10, 0.17), (0.18, 0.22), (0.42, 0.22), (0.44, 0.15), (0.44, 0.0)], 12, lambda i, k, mid: scols[i],
            mat=Matrix.Translation((0, 0, sz)))
    for y in (-0.80, 0.02):
        b.prism([(y - 0.14, BZ + 0.30), (y + 0.14, BZ + 0.30), (y + 0.08, sz - 0.10), (y - 0.08, sz - 0.10)],
                0.11, 0.035, "sky_deep")
    # bolt on the shooter's right (-X): a short arm and a chunky orange knob
    a, z = Vector((-0.28, 0.12, BZ + 0.18)), Vector((-0.50, 0.20, BZ + 0.02))
    b.loft([(a, 0, 0), (a, 0.05, 0.05), (z, 0.05, 0.05), (z, 0, 0)], 6, "sky_deep")
    wl.stud(b, -0.53, 0.21, BZ - 0.01, 0.11, "beak", n=8, depth=0.10)
    # bipod: a clamp round the noodle and two short, chunky splayed legs with big orange feet
    b.lathe([(CLAMP_Y - 0.12, 0.0), (CLAMP_Y - 0.12, 0.31), (CLAMP_Y - 0.10, 0.35), (CLAMP_Y + 0.10, 0.35),
             (CLAMP_Y + 0.12, 0.31), (CLAMP_Y + 0.12, 0.0)], 10, "sky_deep", mat=Matrix.Translation((0, 0, BZ)))
    for sx in (-1, 1):
        top = Vector((sx * 0.16, CLAMP_Y, BZ - 0.28))
        foot = Vector((sx * 0.40, CLAMP_Y - 0.36, BZ - 0.96))
        b.loft([(top, 0, 0), (top, 0.085, 0.085), (foot, 0.075, 0.075), (foot, 0, 0)], 6, "sky_deep")
        b.ellipsoid(tuple(foot), (0.14, 0.14, 0.10), 8, 3, "beak")
    wl.toy_grip(b, "sky_dark", "sky_deep")
    ob = b.to_object(NAME)
    return ob, {"muzzle_blender": MUZZLE, "class_budget": 1500}
