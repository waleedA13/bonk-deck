"""Rubber Chicken Blaster (Bonk Deck issue #8). Origin = grip point, barrel along -Y, up +Z.

Version 6: the chicken is one sculpted rubber shell (head, neck, body, squeaker folds and tail root in a
single loft), so no part reads as a ball stuck on a box. Three levels of detail:
- primary: big raised head, open duckbill beak, plump body, fanned tail, small blue toy handle underneath;
- secondary: thick wing feathers, three comb lobes, drooping eyelid, bevelled collar, squeaker folds;
- tertiary: nostrils, cheek blush, egg charm, saddle studs and egg badge, grip panel.
About 3.2 studs long. The spec is in the vault note Design/Bonk Deck Weapon Models.md.
"""
import math

from mathutils import Matrix

import weapon_lib as wl

NAME = "ChickenBlaster"
MUZZLE = (0.0, -2.16, 1.22)    # inside the open beak, Blender axes, studs from the grip point
ROOT = (0.48, 1.20)            # where the tail feathers leave the body (y, z)


def build():
    b = wl.Builder()
    seg = 14
    belly = wl.underside("rubber", "rubber_dark", -0.25)

    def shell_col(i, k, mid):
        if i >= 9:                       # squeaker folds and tail root: orange, alternating so the ribs read
            return "beak_dark" if i % 2 else "beak"
        if i >= 5:
            return belly(i, k, mid)
        return "rubber"

    # one shell: head (raised 0.35 above the body), neck, egg body widest at the back, one soft squeaker fold
    st = [((0, -1.92, 1.42), 0, 0), ((0, -1.85, 1.42), 0.25, 0.28), ((0, -1.66, 1.44), 0.44, 0.48),
          ((0, -1.43, 1.45), 0.49, 0.54), ((0, -1.20, 1.41), 0.45, 0.48), ((0, -1.04, 1.30), 0.31, 0.33),
          ((0, -0.90, 1.18), 0.38, 0.40), ((0, -0.62, 1.10), 0.52, 0.51), ((0, -0.28, 1.08), 0.57, 0.55),
          ((0, 0.04, 1.10), 0.50, 0.48), ((0, 0.16, 1.12), 0.36, 0.35), ((0, 0.27, 1.15), 0.41, 0.40),
          ((0, 0.38, 1.18), 0.30, 0.29), ((0, 0.49, 1.21), 0.22, 0.22),
          ((0, 0.58, 1.24), 0, 0)]
    b.loft(st, seg, shell_col, tangent=(0, 1, 0))
    # duckbill, open: fat upper beak hooked down at the tip, lower beak dropped, ink mouth showing between
    b.loft([((0, -1.64, 1.44), 0, 0), ((0, -1.78, 1.44), 0.33, 0.15), ((0, -2.08, 1.42), 0.29, 0.11),
            ((0, -2.30, 1.37), 0.18, 0.06), ((0, -2.38, 1.33), 0, 0)], 8, "beak", tangent=(0, 1, 0))
    b.loft([((0, -1.64, 1.18), 0, 0), ((0, -1.78, 1.12), 0.28, 0.11), ((0, -2.04, 0.99), 0.22, 0.08),
            ((0, -2.20, 0.91), 0, 0)], 6, "beak_dark", tangent=(0, 1, 0))
    b.ellipsoid((0, -1.88, 1.26), (0.24, 0.18, 0.14), 6, 3, "ink")
    for sx in (-1, 1):
        b.ellipsoid((sx * 0.10, -2.02, 1.53), (0.03, 0.04, 0.02), 4, 2, "ink")          # nostrils
        wl.lens(b, sx * 0.455, -1.58, 1.28, 0.09, 0.07, 0.03, "berry", n=6)             # cheek blush
        b.ellipsoid((sx * 0.29, -1.76, 1.67), (0.20, 0.14, 0.22), 8, 4, "white")        # eyes
        b.ellipsoid((sx * 0.35, -1.89, 1.65), (0.125, 0.06, 0.14), 6, 2, "ink")
    # one drooping eyelid, so the face is a little lopsided
    b.ellipsoid((-0.29, -1.75, 1.78), (0.21, 0.15, 0.13), 8, 3, "rubber_dark")
    # comb: one thick scalloped crest of 3 lobes, the middle one tallest. One wattle under the chin.
    for y, z, ry, rz in ((-1.68, 1.98, 0.16, 0.24), (-1.43, 2.07, 0.17, 0.31), (-1.18, 1.94, 0.16, 0.23)):
        wl.lens(b, 0, y, z, ry, rz, 0.16, "danger", n=10, rings=3)
    wl.lens(b, 0, -1.60, 0.94, 0.11, 0.14, 0.10, "danger", rings=3)
    # pet collar: a bevelled band that hugs the neck, with an egg charm
    b.lathe([(-1.19, 0.0), (-1.19, 0.32), (-1.15, 0.36), (-0.97, 0.36), (-0.93, 0.32), (-0.93, 0.0)], 10,
            "sky_deep", mat=Matrix.Translation((0, 0, 1.30)))
    b.ellipsoid((0, -1.07, 0.89), (0.07, 0.06, 0.10), 6, 3, "hud")
    # wings: a thick main feather and a smaller one tucked under it, hugging the body
    for sx in (-1, 1):
        wl.lens(b, sx * 0.50, -0.40, 1.24, 0.33, 0.20, 0.19, "beak", deg=10, n=10, rings=3)
        wl.lens(b, sx * 0.51, -0.20, 1.09, 0.24, 0.12, 0.16, "beak_dark", deg=-4, rings=3)
    # tail: 3 fat feathers fanned wide from the tail root
    for deg, half, col in ((14, 0.25, "beak_dark"), (48, 0.31, "beak"), (82, 0.25, "beak_dark")):
        a = math.radians(deg)
        wl.lens(b, 0, ROOT[0] + half * math.cos(a), ROOT[1] + half * math.sin(a), half, 0.14, 0.18, col, deg=deg,
                n=10, rings=3)
    # toy frame: a blue saddle the belly sits in, the shared handle, white studs and an egg badge
    b.prism([(-0.96, 0.84), (-1.04, 0.70), (-0.88, 0.50), (0.18, 0.50), (0.34, 0.62), (0.30, 0.82)], 0.50, 0.09,
            "sky_deep")
    wl.toy_grip(b, "sky_dark", "sky_dark")
    for sx in (-1, 1):
        for y in (-0.70, 0.10):
            wl.stud(b, sx * 0.50, y, 0.66, 0.06, "white")
        m = Matrix.Translation((sx * 0.50, -0.30, 0.66)) @ Matrix.Rotation(math.radians(90), 4, "X")
        b.ellipsoid((0, 0, 0), (0.04, 0.07, 0.10), 6, 2, "white", mat=m)
    ob = b.to_object(NAME)
    return ob, {"muzzle_blender": MUZZLE, "class_budget": 1500}
