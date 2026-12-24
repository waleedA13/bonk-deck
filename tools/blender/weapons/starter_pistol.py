"""Starter pistol, working name "Foam Popper" (Bonk Deck issues #176 and #269). Origin = grip point, barrel along
-Y, up +Z.

The weapon every player spawns with: a compact foam dart pistol, the smallest shape in the kit (2.53 studs long
against 3.31 and 5.33). Concept A "long slide" from the #269 concepts, picked by the owner: the player sees this
model from behind in first person, so the triangles go to the back of the slide, the rear sight and the grooves.
Concept picture: vault Assets/refs/bonk-deck/bonk-deck-i269-concept-a-long-slide.jpg.

Three levels of detail:
- primary: one full-length teal slide over a dark blue frame with an ink gap line between them, oversized orange
  muzzle cap, blue raked grip;
- secondary: framed, sunken back plate with an orange button, two tall separate rear sights, a white side panel
  with a dart in its window, three darts in the grip window, chunky trigger guard, ink magazine base;
- tertiary: three grooves cut into each side of the slide, front sight.

Toy cues that must stay: orange cap wider than the slide, bright colours, yellow trigger, foam darts, orange button.
Size, grip place and angle, and muzzle are the #176 contract, because the arm poses fit them.
"""
from mathutils import Matrix, Vector

import weapon_lib as wl

NAME = "StarterPistol"
BZ = 0.75                      # barrel axis height above the grip point
MUZZLE = (0.0, -1.80, BZ)      # centre of the muzzle opening, studs from the grip point
FRONT = -1.38                  # front of the slide, where the muzzle cap begins
HW = 0.295                     # half width of the slide
Z_LOW, Z_MID, Z_TOP = 0.53, 0.93, 1.06   # slide: underside, where the side cuts end, top
Z_CUT = 0.67                   # the grooves start above the shooter's thumb
LEAN = -0.56                   # grooves and panel lean forward: studs along Y for each stud up


def grip_edges(z):
    """Back and front edge of the raked grip at height z (about 12 degrees of rake)."""
    t = (0.36 - z) / 0.74
    return 0.34 + 0.15 * t, -0.37 + 0.16 * t


def rings(b, loops, colors, cap=True):
    """Join loops of 3D points into one closed flat-shaded shell. colors: one per band, a key or f(seg) -> key.
    cap=False joins the last loop back to the first (a frame with a real hole)."""
    vs = [[b._v(Vector(p)) for p in loop] for loop in loops]
    n = len(vs[0])
    pairs = list(zip(vs, vs[1:])) + ([] if cap else [(vs[-1], vs[0])])
    for (r0, r1), color in zip(pairs, colors):
        for k in range(n):
            j = (k + 1) % n
            b._face([r0[k], r0[j], r1[j], r1[k]], color(k) if callable(color) else color, True)
    if cap:
        b._face(list(reversed(vs[0])), colors[0] if not callable(colors[0]) else colors[0](n // 2), True)
        b._face(vs[-1], colors[-1], True)


def section(y, low, w=HW, z_low=Z_LOW, z_top=Z_TOP, cut_low=0.0, cut_x=0.065, cut_z=0.09):
    """Slide cross-section at y: `w` wide above Z_MID, `low` wide under it, with a wide chamfer along the top."""
    mid = min(Z_MID, z_top - cut_z)
    half = [(low - cut_low, z_low), (low, z_low + cut_low), (low, mid), (w, mid), (w, z_top - cut_z),
            (w - cut_x, z_top)]
    return [(x, y, z) for x, z in half] + [(-x, y, z) for x, z in reversed(half)]


def side_block(b, back, front, low, high, lean_back=True):
    """A full-width piece of slide under Z_MID. The spaces between blocks are the grooves. `back` and `front` are
    where its edges would cross the underside, so every edge leans along the same line."""
    lean = lambda y, z: y + LEAN * (z - Z_LOW)   # noqa: E731
    outline = [(lean(back, low) if lean_back else back, low), (lean(front, low), low), (lean(front, high), high),
               (lean(back, high) if lean_back else back, high)]
    rings(b, [[(x, y, z) for y, z in outline] for x in (-HW, HW)], ["teal"])


def small_dart(b, at, length, r, seg):
    """The fired dart (projectile_dart) with fewer rings: soft flat orange cap, teal foam, white tail."""
    h, rh = length / 2, r * 1.28
    prof = [(-h, 0.0), (-h, rh * 0.72), (-h + rh * 0.35, rh), (-h + 0.17 * length, rh), (-h + 0.21 * length, r),
            (h - 0.17 * length, r), (h, r), (h, 0.0)]
    cols = ["beak", "beak", "beak", "beak_dark", "teal", "white", "white"]
    b.lathe(prof, seg, lambda i, k, mid: cols[i], mat=Matrix.Translation(at), flat=True)


def build():
    b = wl.Builder()
    e = 0.004   # parts that lie on the slide sit a hair outside it, so no two faces share a plane

    # slide: one shell from the muzzle cap to the back plate. Under Z_MID it is a narrow core, dark where the
    # window and the grooves show it. The back is a raised frame round a sunken plate: what the player looks at.
    plate = dict(low=0.21, w=0.21, z_low=0.625, z_top=0.965, cut_low=0.05, cut_x=0.06, cut_z=0.06)
    window = lambda k: "ink" if k in (0, 1, 9, 10, 11) else "teal"         # noqa: E731
    groove = lambda k: "teal_dark" if k in (0, 1, 9, 10, 11) else "teal"   # noqa: E731
    front = dict(z_top=1.00, cut_z=0.07)
    rings(b, [section(FRONT, 0.16, **front), section(-0.345, 0.16, **front), section(-0.34, 0.245, **front),
              section(-0.10, 0.245), section(0.49, 0.245),
              section(0.495, HW), section(0.61, HW),
              section(0.66, 0.255, w=0.255, z_low=0.57, z_top=1.02, cut_low=0.05, cut_x=0.08, cut_z=0.08),
              section(0.66, **plate), section(0.61, **plate)],
          [window, "teal", groove, groove, "teal", "teal", "teal", "teal", "teal_dark"])
    # three grooves, cut for real: blocks with gaps between them, over a plain strip where the thumb lies
    side_block(b, 0.50, -0.21, Z_LOW, Z_CUT, lean_back=False)
    for back, front in ((0.32, 0.26), (0.15, 0.09), (-0.02, -0.20)):
        side_block(b, back, front, Z_CUT, Z_MID)
    side_block(b, 0.505, 0.43, Z_CUT, Z_MID, lean_back=False)

    # button: orange, in the middle of the back plate, sticking out past the frame so it still shows in silhouette
    b.lathe([(0.60, 0.0), (0.60, 0.135), (0.705, 0.135), (0.73, 0.11), (0.73, 0.0)], 10, "beak",
            mat=Matrix.Translation((0, 0, 0.795)), flat=True)

    # white side panels: a frame with a real window, a dart lying in it close to the surface
    outer = [(-0.16, Z_LOW - e), (-0.16 + LEAN * (Z_MID - Z_LOW), Z_MID), (FRONT - e, Z_MID), (FRONT - e, Z_LOW - e)]
    c = 0.02
    face = [(-0.16 - c * 1.7, Z_LOW + c), (-0.16 + LEAN * (Z_MID - Z_LOW) - c * 0.6, Z_MID - c),
            (FRONT + c, Z_MID - c), (FRONT + c, Z_LOW + c)]
    hole = [(-0.47, 0.69), (-0.47 + LEAN * 0.21, 0.90), (-1.31, 0.90), (-1.31, 0.69)]
    for s in (-1, 1):
        rings(b, [[(s * x, y, z) for y, z in loop] for x, loop in
                  ((0.15, outer), (HW + e, outer), (0.317, face), (0.317, hole), (0.15, hole))],
              ["white", "white", "white", "ink", "ink"], cap=False)
        small_dart(b, (s * 0.20, -0.94, 0.795), 0.68, 0.08, 8)

    # muzzle: an oversized, flared orange cap that sticks out past the slide on every side, so the toy cue survives
    # in black at 64 px from the side, front and three-quarter; dark bore sized to the dart
    cols = ["beak", "beak", "beak", "beak", "beak", "beak_dark", "ink", "ink"]
    b.lathe([(0.0, 0.0), (0.0, 0.27), (-0.07, 0.36), (-0.11, 0.40), (-0.38, 0.40), (-0.42, 0.36), (-0.42, 0.20),
             (-0.30, 0.20), (-0.30, 0.0)], 8, lambda i, k, mid: cols[i], mat=Matrix.Translation((0, FRONT, BZ)),
            flat=True)

    # sights: two tall separate rear blocks at the slide's edges, so they show past the muzzle cap from the front,
    # and one front block to line up between them
    for sx in (-1, 1):
        b.prism([(0.47, 0.94), (0.39, 1.19), (0.21, 1.19), (0.10, 0.94)], 0.09, 0.025, "teal",
                x_centre=sx * (HW - 0.09))
    b.prism([(-1.05, 0.97), (-1.11, 1.14), (-1.23, 1.14), (-1.29, 0.97)], 0.05, 0.015, "teal")

    # the dark line between slide and frame, then the frame: darkest blue, with a lip over the hand at the back
    rings(b, [[(x, y, z) for y, z in ((0.58, 0.47), (FRONT, 0.47), (FRONT, 0.55), (0.58, 0.55))]
              for x in (-0.24, 0.24)], ["ink"])
    b.prism([(0.60, 0.49), (FRONT, 0.49), (FRONT + 0.07, 0.35), (-0.46, 0.35), (-0.36, 0.30), (0.36, 0.30),
             (0.60, 0.43)], 0.27, 0.04, "sky_deep")

    # trigger guard (one chunky L) and the oversized yellow trigger, its tip curled forward
    b.prism([(-0.23, 0.08), (-0.25, -0.04), (-0.84, -0.04), (-0.95, 0.06), (-0.95, 0.37), (-0.82, 0.37),
             (-0.82, 0.12), (-0.78, 0.08)], 0.16, 0.04, "sky_deep")
    b.prism([(-0.63, 0.37), (-0.45, 0.37), (-0.44, 0.27), (-0.48, 0.17), (-0.55, 0.10), (-0.63, 0.12),
             (-0.58, 0.21), (-0.58, 0.31)], 0.09, 0.02, "hud")

    # grip: back post and front post round a window with three darts in a dark magazine
    b_top, f_top = grip_edges(0.30)
    b_low, f_low = grip_edges(-0.42)   # the posts run down into the foot, so no notch shows above it
    b.prism([(b_top, 0.31), (b_low, -0.42), (0.345, -0.42), (0.20, 0.31)], 0.22, 0.04, "sky_dark")
    b.prism([(f_top, 0.31), (f_low, -0.42), (-0.10, -0.42), (-0.255, 0.31)], 0.22, 0.04, "sky_dark")
    b.prism([(0.21, 0.31), (0.36, -0.42), (-0.12, -0.42), (-0.27, 0.31)], 0.035, 0.01, "sky_deep")
    for z in (0.17, -0.01, -0.19):
        small_dart(b, (0, 0.001 + 0.206 * (0.17 - z), z), 0.39, 0.066, 6)   # follow the rake, clear of both posts

    # magazine base: the ink foot every weapon in the kit has
    b.prism([(0.55, -0.35), (0.59, -0.47), (0.54, -0.52), (-0.27, -0.52), (-0.32, -0.47), (-0.28, -0.35)], 0.285,
            0.04, "ink")

    ob = b.to_object(NAME)
    return ob, {"muzzle_blender": MUZZLE, "class_budget": 1500}
