"""Starter pistol, working name "Foam Popper" (Bonk Deck issue #176). Origin = grip point, barrel along -Y, up +Z.

The weapon every player spawns with: a compact foam dart pistol, the smallest shape in the kit (2.0 studs long
against 3.3 and 4.85). Concept E from the #176 ChatGPT sheets, picked by the owner for a more realistic look:
a real compact handgun's parts (slide, frame, rail, raked grip, magazine base) in chunky toy proportions.
Reference sheet: vault Assets/refs/bonk-deck/bonk-deck-i176-concept-pistol-e-sheet.jpg. Numbers were measured
from its side view at 335 px a stud, then checked against the spec ChatGPT wrote from the same sheet.

Three levels of detail:
- primary: teal slide, long white shroud, oversized orange muzzle cap, dark blue frame, blue raked grip;
- secondary: a dart in the shroud window, three darts in the grip window, chunky trigger guard, ink magazine base;
- tertiary: orange priming knob, deep slide serrations, two vent slots, notched rear sight, front sight, rail teeth.

Round 2 (2026-12-21), from screenshots of guns in other Roblox shooters: fewer hues with more contrast (dark
frame), deeper and bolder cuts, and a longer front so the shape reads at an angle.

Owner call (2026-12-20): its own angled grip instead of the upright `weapon_lib.toy_grip`, keeping the kit's
blue grip colours, yellow trigger and ink foot so the three still read as one toy line.
"""
from mathutils import Matrix

import projectile_dart as pd
import weapon_lib as wl

NAME = "StarterPistol"
BZ = 0.75                      # barrel axis height above the grip point
MUZZLE = (0.0, -1.80, BZ)      # centre of the muzzle opening, studs from the grip point
FRONT = -0.20                  # the front half is 0.2 studs longer than the concept: a long front reads at an angle
HW_SLIDE = 0.29
HW_SHROUD = 0.31


def grip_edges(z):
    """Back and front edge of the raked grip at height z (about 12 degrees of rake: the sheet's side view measures
    9, the spec ChatGPT wrote says 24; 12 reads more like a real handgun and still fits the hand)."""
    t = (0.36 - z) / 0.74
    return 0.34 + 0.15 * t, -0.37 + 0.16 * t


def build():
    b = wl.Builder()

    # slide: teal rear block, its front edge slanted where the shroud sleeves over it
    b.prism([(0.454, 0.70), (0.36, 0.98), (0.24, 1.06), (-0.31, 1.06), (-0.15, 0.53), (0.33, 0.53),
             (0.454, 0.62)], HW_SLIDE, 0.05, "teal")
    for i in range(3):   # grip serrations, leaning forward like the concept, through the slide so both sides show
        d = -0.134 * i
        b.prism([(0.270 + d, 0.62), (0.190 + d, 0.62), (0.074 + d, 0.97), (0.154 + d, 0.97)], HW_SLIDE + 0.012,
                0.01, "teal_dark")

    # shroud: four pieces round a real window, so the chambered dart sits inside it, not on top of it
    win_back, win_front, win_top, win_bot = -0.36, -1.15, 0.90, 0.63
    b.prism([(-0.31, 1.06), (-0.15, 0.53), (win_back, 0.53), (win_back, 1.06)], HW_SHROUD, 0.04, "white")
    b.prism([(win_back + 0.01, 1.06), (win_front - 0.01, 1.06), (win_front - 0.01, win_top),
             (win_back + 0.01, win_top)], HW_SHROUD, 0.04, "white")
    b.prism([(win_back + 0.01, win_bot), (-0.72, win_bot), (-0.72, 0.52), (win_back + 0.01, 0.52)], HW_SHROUD,
            0.03, "white")
    b.prism([(-0.72, win_bot), (win_front - 0.01, win_bot), (win_front - 0.01, 0.43), (-0.78, 0.43),
             (-0.72, 0.52)], HW_SHROUD, 0.04, "white")
    b.prism([(win_front, 1.06), (-1.20 + FRONT, 1.06), (-1.26 + FRONT, 1.00), (-1.26 + FRONT, 0.47),
             (-1.20 + FRONT, 0.43), (win_front, 0.43)], HW_SHROUD, 0.05, "white")   # ends where the cap begins
    for y in (-1.24, -1.37):   # two bold vent slots on the long front, big enough to read from across the map
        b.prism([(y, 0.95), (y - 0.07, 0.95), (y - 0.07, 0.56), (y, 0.56)], HW_SHROUD + 0.012, 0.01, "ink")
    b.prism([(win_back, win_top), (win_front, win_top), (win_front, win_bot), (win_back, win_bot)], 0.05, 0.01,
            "ink")   # the dark inside of the window
    pd.dart(b, mat=Matrix.Translation((0, (win_back + win_front) / 2, BZ + 0.01)), scale=0.66, seg=8, lite=True,
            radius=0.098)

    # muzzle: an oversized, flared orange cap that sticks out past the slide on every side, so the toy cue survives
    # in black at 64 px from the side, front and three-quarter (first blind review); dark bore sized to the dart
    cols = ["beak", "beak", "beak", "beak", "beak", "beak_dark", "ink", "ink"]
    b.lathe([(-1.26, 0.0), (-1.26, 0.27), (-1.32, 0.36), (-1.36, 0.40), (-1.56, 0.40), (-1.60, 0.36),
             (-1.60, 0.19), (-1.50, 0.19), (-1.50, 0.0)], 8, lambda i, k, mid: cols[i],
            mat=Matrix.Translation((0, FRONT, BZ)))

    # priming knob: a chunky orange pull knob out of the back of the slide, the second toy cue in silhouette.
    # Orange like the muzzle cap, so yellow stays on the trigger only (palette: kit blue, white, teal, orange)
    b.lathe([(0.43, 0.0), (0.43, 0.075), (0.57, 0.075), (0.60, 0.15), (0.63, 0.17), (0.70, 0.17), (0.73, 0.13),
             (0.73, 0.0)], 8, lambda i, k, mid: "beak", mat=Matrix.Translation((0, 0, 0.66)))

    # sights: a notched rear sight (two blades) and one front blade
    for sx in (-1, 1):
        b.prism([(0.19, 1.03), (0.14, 1.19), (-0.10, 1.19), (-0.16, 1.03)], 0.05, 0.015, "teal", x_centre=sx * 0.09)
    b.prism([(-0.99 + FRONT, 1.03), (-1.04 + FRONT, 1.18), (-1.16 + FRONT, 1.18), (-1.22 + FRONT, 1.03)], 0.06,
            0.015, "teal")   # seated on the shroud, clear of the cap

    # frame with the accessory rail under the front (three teeth). The frame is the darkest blue, one step below
    # the grip, so the teal and white top reads as one bright block over a dark base (two-tone like the bright
    # Roblox shooter pistols in vault Assets/refs/bonk-deck/roblox-gun-refs)
    r = -0.10
    b.prism([(0.37, 0.56), (-1.30 + FRONT, 0.56), (-1.30 + FRONT, 0.36), (-0.36, 0.36), (-0.36, 0.30), (0.35, 0.30)],
            0.25, 0.04, "sky_deep")
    b.prism([(-0.84 + r, 0.37), (-0.84 + r, 0.27), (-0.94 + r, 0.27), (-0.94 + r, 0.32), (-1.00 + r, 0.32),
             (-1.00 + r, 0.27), (-1.10 + r, 0.27), (-1.10 + r, 0.32), (-1.16 + r, 0.32), (-1.16 + r, 0.27),
             (-1.28 + r, 0.27), (-1.28 + r, 0.37)], 0.20, 0.015, "sky_dark")

    # trigger guard (one chunky L) and the oversized yellow trigger
    b.prism([(-0.27, 0.17), (-0.29, 0.08), (-0.80, 0.08), (-0.87, 0.14), (-0.87, 0.37), (-0.77, 0.37),
             (-0.77, 0.17)], 0.12, 0.03, "sky_deep")
    # the blade hangs from the frame and its tip curls forward toward the muzzle, like the concept and a real
    # trigger (the finger sits in the curve behind it)
    b.prism([(-0.63, 0.37), (-0.45, 0.37), (-0.44, 0.29), (-0.48, 0.21), (-0.55, 0.17), (-0.61, 0.19),
             (-0.58, 0.25), (-0.58, 0.31)], 0.08, 0.02, "hud")   # tip stays clear of the guard bar

    # grip: back strap, front strap and bottom bar round a window with three darts in a dark magazine
    b_top, f_top = grip_edges(0.30)
    b_low, f_low = grip_edges(-0.30)
    b_bot, f_bot = grip_edges(-0.39)
    b.prism([(b_top, 0.31), (b_low, -0.30), (0.32, -0.30), (0.20, 0.31)], 0.22, 0.05, "sky_dark")
    b.prism([(f_top, 0.31), (f_low, -0.30), (-0.16, -0.30), (-0.29, 0.31)], 0.22, 0.04, "sky_dark")
    b.prism([(b_low, -0.29), (b_bot, -0.39), (f_bot, -0.39), (f_low, -0.29)], 0.22, 0.04, "sky_dark")
    b.prism([(0.21, 0.31), (0.33, -0.30), (-0.17, -0.30), (-0.30, 0.31)], 0.035, 0.01, "sky_deep")
    for z in (0.17, -0.01, -0.19):
        y = -0.04 + 0.12 * (0.17 - z) / 0.36
        pd.dart(b, mat=Matrix.Translation((0, y, z)), scale=0.40, seg=6, lite=True, radius=0.066)

    # magazine base: the ink foot every weapon in the kit has
    b.prism([(0.50, -0.37), (0.51, -0.49), (0.46, -0.52), (-0.19, -0.52), (-0.23, -0.49), (-0.22, -0.37)], 0.24,
            0.04, "ink")

    ob = b.to_object(NAME)
    return ob, {"muzzle_blender": MUZZLE, "class_budget": 1500}
