"""Mint skin of the Pool Noodle Sniper (Bonk Deck issue #270). Origin = grip point, barrel along -Y, up +Z.

A second look for the same weapon, next to the pink one (noodle_sniper.py): same handle, stock and hold, so it sits in
the hands the same way. What differs, as the owner picked it on 2026-12-23 and 2026-12-31:
- a straight, thick mint foam tube with a clear hole, and no legs;
- one big googly eye with a slanted blue lid in the front of the scope;
- a side panel, screws and a scope dial.
The numbers are in the vault note Design/Bonk Deck Weapon Models.md.
"""
import math

from mathutils import Matrix, Vector

import weapon_lib as wl

NAME = "NoodleSniperMint"
BZ = 0.77                           # height of the barrel axis above the grip point
R, RV = 0.38, 0.342                 # tube: ridge and groove radius
FLUTES = 8
TIP = -3.80                         # open end of the tube: at -4.30 it came nearer the middle of the view than the pink gun
EDGE = 0.05                         # the open end is rounded off by this much, like cut foam
BORE = 0.23                         # a thick foam wall round a clear hole
SZ = BZ + 1.10                      # scope axis
EYE_Y = -1.42                       # front of the scope's rim, where the eye sits
EYE = (0.435, 0.33, 0.435)          # the eye bulges 0.33 out of the scope
SIDES = 16                          # of the scope, the eye and the lid, so their edges line up
MUZZLE = (0.0, TIP, BZ)             # centre of the open end


def foam_tube(b, back, tip, light, dark, rim):
    """A straight ridged foam tube along -Y with a rounded-off end, a pale cut face and a dark hole."""
    n = FLUTES * 3
    angle = (0.05, 0.62, 0.835)     # share of one flute's arc: ridge start, ridge end, groove. The same all along,
                                    # so the ridges run straight to the end

    def ring(y, ridge, groove):
        pts = []
        for k in range(n):
            f, j = divmod(k, 3)
            a = math.pi / 2 + 2 * math.pi * (f + angle[j]) / FLUTES
            r = groove if j == 2 else ridge
            pts.append(b._v(Vector((r * math.cos(a), y, BZ + r * math.sin(a)))))
        return pts

    def band(r0, r1, colour, flat=False):
        for k in range(n):
            k2 = (k + 1) % n
            b._face([r0[k], r1[k], r1[k2], r0[k2]], colour(k) if callable(colour) else colour, flat=flat)

    def foam(k):
        return dark if k % 3 in (1, 2) else light

    outside = [ring(back, R, RV), ring(tip + EDGE, R, RV), ring(tip, R - EDGE, RV - EDGE)]
    pole = b._v(Vector((0, back, BZ)))
    for k in range(n):
        b._face([pole, outside[0][(k + 1) % n], outside[0][k]], dark)
    for i, (r0, r1) in enumerate(zip(outside, outside[1:])):
        band(r0, r1, foam, flat=i > 0)
    hole = ring(tip, BORE, BORE)
    band(outside[-1], hole, rim, flat=True)
    deep = ring(tip + 0.14, BORE * 0.92, BORE * 0.92)
    band(hole, deep, dark)                              # the foam wall inside the hole, so it looks hollow
    floor = b._v(Vector((0, tip + 0.16, BZ)))
    for k in range(n):
        b._face([floor, deep[k], deep[(k + 1) % n]], "ink")


def cap(b, axis, half_angle, grow, n, rings, colour):
    """A closed piece of a shell round the eye: everything within half_angle degrees of `axis`, `grow` times the
    eye's size. The pupil and the glint are such pieces, so they follow the eye's curve."""
    turn = Vector((0, 1, 0)).rotation_difference(Vector(axis).normalized()).to_matrix().to_4x4()
    m = (Matrix.Translation((0, EYE_Y, SZ)) @ Matrix.Diagonal((EYE[0] * grow, EYE[1] * grow, EYE[2] * grow, 1.0))
         @ turn)
    edge = math.radians(half_angle)
    stations = [(math.cos(edge * i / rings), math.sin(edge * i / rings)) for i in range(rings + 1)]
    b.lathe(stations + [(math.cos(edge), 0.0)], n, colour, mat=m)


def lid(b, roll, drop, grow, n, steps, colour):
    """The eyelid: a slice of a slightly larger eye, hinged left to right like a visor. It starts just over
    the scope's ring, so that edge is one clean line, and comes `drop` degrees down over the eye. `roll` slants it."""
    turn = Matrix.Translation((0, EYE_Y + 0.06, SZ)) @ Matrix.Rotation(math.radians(roll), 4, "Y")
    rx, ry, rz = (e * grow for e in EYE)

    def point(across, down):
        return b._v(turn @ Vector((-rx * math.cos(across), -ry * math.sin(across) * math.sin(down),
                                   rz * math.sin(across) * math.cos(down))))

    left, right = point(0, 0), point(math.pi, 0)
    arcs = [[point(math.pi * k / n, math.radians(drop * i / steps)) for k in range(1, n)] for i in range(steps + 1)]
    for a0, a1 in zip(arcs, arcs[1:]):
        b._face([left, a1[0], a0[0]], colour)
        for k in range(n - 2):
            b._face([a0[k], a1[k], a1[k + 1], a0[k + 1]], colour)
        b._face([right, a0[-1], a1[-1]], colour)
    for arc, front in ((arcs[0], False), (arcs[-1], True)):
        fan = [left, *arc, right]
        for k in range(1, len(fan) - 1):
            tri = [fan[0], fan[k], fan[k + 1]]
            b._face(tri if front else tri[::-1], colour, flat=True)


def build():
    b = wl.Builder()
    BODY = "sniper_blue"
    foam_tube(b, -1.00, TIP, "mint", "mint_dark", "mint_rim")
    # receiver and forend: the pink gun's block with a shorter front, so more of the tube shows
    b.prism([(-2.00, BZ - 0.23), (-2.00, BZ - 0.46), (-1.92, BZ - 0.54), (-1.18, BZ - 0.54), (-1.08, BZ - 0.44),
             (0.50, BZ - 0.44), (0.50, BZ + 0.34), (-0.92, BZ + 0.34), (-1.04, BZ + 0.22), (-1.04, BZ - 0.23)],
            0.32, 0.10, BODY)
    # side panel with two screws on each side
    b.prism([(-0.80, BZ - 0.24), (0.34, BZ - 0.24), (0.34, BZ + 0.18), (-0.80, BZ + 0.18)], 0.345, 0.02, "sky_dark")
    for sx in (-1, 1):
        for y in (-0.60, 0.16):
            wl.stud(b, sx * 0.345, y, BZ - 0.03, 0.065, "steel", depth=0.035)
        wl.stud(b, sx * 0.435, -1.00, BZ, 0.065, "steel", depth=0.04)
    # open skeleton stock and foam pad, the same shapes as the pink gun's
    b.prism([(0.40, BZ - 0.02), (0.40, BZ + 0.34), (1.02, BZ + 0.31), (1.02, BZ - 0.07)], 0.29, 0.09, BODY)
    b.prism([(0.40, BZ - 0.44), (1.02, BZ - 0.74), (1.02, BZ - 0.36), (0.40, BZ - 0.20)], 0.28, 0.09, "sky_dark")
    b.prism([(0.96, BZ - 0.84), (1.10, BZ - 0.80), (1.18, BZ - 0.68), (1.18, BZ + 0.30), (1.10, BZ + 0.40),
             (0.96, BZ + 0.42)], 0.34, 0.08, "mint")
    # collar where the tube goes into the receiver
    b.lathe([(-1.16, 0.0), (-1.16, 0.39), (-1.12, 0.43), (-0.88, 0.43), (-0.86, 0.0)], 10, "sky_deep",
            mat=Matrix.Translation((0, 0, BZ)))
    # scope on tall mounts: a white tube that widens into the ring round the eye
    axis = Matrix.Translation((0, 0, SZ))
    scols = ["sky_deep", "sky_deep", "sky_deep", "sky_deep", "white", "white", "sky_deep", "sky_deep", "sky_deep", "ink"]
    b.lathe([(EYE_Y + 0.05, 0.0), (EYE_Y, 0.475), (EYE_Y + 0.06, 0.515), (-1.12, 0.515), (-1.06, 0.40),
             (-0.45, 0.17), (0.10, 0.17), (0.18, 0.22), (0.42, 0.22), (0.44, 0.15), (0.44, 0.0)],
            SIDES, lambda i, k, mid: scols[i], mat=axis, flat=True)
    for y in (-0.72, 0.02):
        b.prism([(y - 0.14, BZ + 0.30), (y + 0.14, BZ + 0.30), (y + 0.08, SZ - 0.10), (y - 0.08, SZ - 0.10)],
                0.11, 0.035, "sky_deep")
    # the eye: a white bulge, a big pupil with a glint, and a slanted lid
    cap(b, (0, -1, 0), 95, 1.0, SIDES, 3, "white")    # past 90, so its edge sits inside the scope
    cap(b, (0.10, -1, -0.16), 28, 1.015, 12, 2, "ink")
    cap(b, (0.26, -1, 0.06), 8.5, 1.035, 6, 1, "white")
    lid(b, 360 / SIDES, 62, 1.235, SIDES // 2, 3, BODY)
    # dial on top of the scope
    b.lathe([(0.0, 0.0), (0.0, 0.07), (0.12, 0.07), (0.12, 0.13), (0.24, 0.13), (0.24, 0.0)], 6, "sky_dark",
            mat=Matrix.Translation((0, -0.20, SZ + 0.12)) @ Matrix.Rotation(math.pi / 2, 4, "X"))
    # bolt on the shooter's right (-X): the pink gun's short arm and chunky knob, in the trigger's yellow
    a, z = Vector((-0.28, 0.12, BZ + 0.18)), Vector((-0.50, 0.20, BZ + 0.02))
    b.loft([(a, 0, 0), (a, 0.05, 0.05), (z, 0.05, 0.05), (z, 0, 0)], 6, "steel")
    wl.stud(b, -0.53, 0.21, BZ - 0.01, 0.12, "hud", n=8, depth=0.11)
    wl.toy_grip(b, "sky_dark", "sky_deep")
    ob = b.to_object(NAME)
    return ob, {"muzzle_blender": MUZZLE, "class_budget": 1500}
