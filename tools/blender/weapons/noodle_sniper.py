"""Pool Noodle Sniper (Bonk Deck issues #8, #184 and #462). Origin = grip point, barrel along -Y, up +Z.

The barrel IS a pool noodle and the gun reads as a sniper.
- primary: a straight foam noodle with eight shallow ridges that opens into a wide wavy mouth with a white rim;
  one chunky light-blue receiver with an open skeleton stock; a long white scope on tall mounts;
- secondary: a bipod on a clamp round the noodle, a bolt with a yellow knob, a pink butt pad;
- tertiary: the lens, the scope bells and mounts, the collar where the noodle enters the receiver.
Version 8 (#462): version 7's noodle drooped at the tip, which invited a rude joke, so it is straight now, shorter, and
ends in a wide mouth. The knob and the bipod's feet went from orange to yellow: orange on blue looked like a toy brand.
The spec is in the vault note Design/Bonk Deck Weapon Models.md.
"""
import math

from mathutils import Matrix, Vector

import weapon_lib as wl

NAME = "NoodleSniper"
BZ = 0.77                           # height of the barrel axis above the grip point
R = 0.31                            # noodle ridge radius
RV = 0.275                         # noodle groove radius: shallow, so it reads as one foam tube
FLUTES = 8
TIP = -3.70                         # open end of the noodle
FLARE = 0.42                        # the mouth opens over this length (its middle rings in noodle() are drawn for it)
MOUTH_R, MOUTH_RV = 0.43, 0.365     # ridge and groove radius at the open end: a wavy edge
BORE = 0.27
CLAMP_Y = -2.30                     # bipod clamp round the noodle
MUZZLE = (0.0, TIP, BZ)             # centre of the open end


def noodle(b, back):
    """A straight ridged foam tube along -Y on the barrel axis: wide light ridges with a narrow dark groove between
    them. Its front opens into a wavy mouth with a white rim round a wide ink bore."""
    n = FLUTES * 3
    straight = (0.0, 0.70, 0.85)    # share of one flute's arc: ridge start, ridge end, groove
    wavy = (0.08, 0.57, 0.825)      # at the mouth: even waves instead of notches

    def ring(y, ridge, groove, shares=straight):
        pts = []
        for k in range(n):
            a = math.pi / 2 + 2 * math.pi * (k // 3 + shares[k % 3]) / FLUTES
            r = groove if k % 3 == 2 else ridge
            pts.append(b._v(Vector((r * math.cos(a), y, BZ + r * math.sin(a)))))
        return pts

    def band(r0, r1, rim=False, flat=False):
        for k in range(n):
            k2 = (k + 1) % n
            colour = "white" if rim else "berry" if k % 3 == 0 else "berry_dark"
            b._face([r0[k], r1[k], r1[k2], r0[k2]], colour, flat=flat)

    outside = [ring(back, R, RV), ring(TIP + FLARE, R, RV), ring(TIP + 0.17, 0.355, 0.310),
               ring(TIP + 0.07, MOUTH_R, MOUTH_RV, wavy), ring(TIP, MOUTH_R, MOUTH_RV, wavy)]
    pole = b._v(Vector((0, back, BZ)))
    for k in range(n):
        b._face([pole, outside[0][(k + 1) % n], outside[0][k]], "berry_dark")
    for i, (r0, r1) in enumerate(zip(outside, outside[1:])):
        band(r0, r1, rim=i == 3, flat=i > 0)            # flat, or the flare shows dark smudges
    hole = ring(TIP + 0.03, BORE, BORE, wavy)
    band(outside[-1], hole, rim=True, flat=True)
    floor = b._v(Vector((0, TIP + 0.60, BZ)))
    for k in range(n):
        b._face([floor, hole[k], hole[(k + 1) % n]], "ink", flat=True)


def build():
    b = wl.Builder()
    PALE = "sniper_blue"
    noodle(b, -0.70)                # its back end is hidden inside the receiver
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
    # bolt on the shooter's right (-X): a short arm and a chunky yellow knob
    a, z = Vector((-0.28, 0.12, BZ + 0.18)), Vector((-0.50, 0.20, BZ + 0.02))
    b.loft([(a, 0, 0), (a, 0.05, 0.05), (z, 0.05, 0.05), (z, 0, 0)], 6, "sky_deep")
    wl.stud(b, -0.53, 0.21, BZ - 0.01, 0.11, "hud", n=8, depth=0.10)
    # bipod: a clamp round the noodle and two short, chunky splayed legs with big yellow feet
    b.lathe([(CLAMP_Y - 0.12, 0.0), (CLAMP_Y - 0.12, 0.31), (CLAMP_Y - 0.10, 0.35), (CLAMP_Y + 0.10, 0.35),
             (CLAMP_Y + 0.12, 0.31), (CLAMP_Y + 0.12, 0.0)], 10, "sky_deep", mat=Matrix.Translation((0, 0, BZ)))
    for sx in (-1, 1):
        top = Vector((sx * 0.16, CLAMP_Y, BZ - 0.28))
        foot = Vector((sx * 0.40, CLAMP_Y - 0.36, BZ - 0.96))
        b.loft([(top, 0, 0), (top, 0.085, 0.085), (foot, 0.075, 0.075), (foot, 0, 0)], 6, "sky_deep")
        b.ellipsoid(tuple(foot), (0.14, 0.14, 0.10), 8, 3, "hud")
    wl.toy_grip(b, "sky_dark", "sky_deep")
    ob = b.to_object(NAME)
    return ob, {"muzzle_blender": MUZZLE, "class_budget": 1500}
