"""Foam dart projectile for the starter pistol (Bonk Deck issue #176). Origin = centre, flies tip first along -Y.

Concept: dart 1 from the #176 ChatGPT sheet (vault Assets/refs/bonk-deck/bonk-deck-i176-concept-dart-123.jpg),
picked by the owner: a plain teal foam tube, a soft orange rubber head, a white tail band.
Teal and orange are the pistol's colours, so a dart traces back to the gun that fired it.
`dart()` is shared with the pistol, which shows the same dart in its windows.
"""
from mathutils import Matrix

import weapon_lib as wl

NAME = "ProjectileDart"
LENGTH = 1.15   # studs: oversized like every Bonk Deck toy, so it still reads in flight
RADIUS = 0.15   # about 4:1, a slim foam tube; fits the pistol's bore


def dart(b, mat=None, scale=1.0, seg=10, lite=False, radius=None):
    """A dart along Y centred on the origin of `mat`, tip towards -Y. `lite` is the cheap version the pistol
    shows in its windows: fewer bands, same shape and colours. `radius` overrides the scaled radius.

    Shape rules from the blind reviews: a soft rubber cap (flat face, evenly rounded shoulder, 1.28x the tube),
    a tube that tapers a little, a tail flush with it and a clear hollow at the back (the view seen in flight).
    Never a pointed or bullet-round nose and never a flared base, so it can't read as a bullet or a cartridge.
    Flat shaded."""
    s = scale
    h = LENGTH / 2 * s
    r = radius or RADIUS * s
    rh = r * 1.28    # soft rubber cap, clearly wider than the tube from every angle
    rt = r * 0.95    # the tube tapers a touch toward the tail
    # head: a flat soft face and an evenly rounded shoulder (regular rings, so flat shading stays even), then a
    # rounded step back to the tube. No ball, no point, no dimple.
    c = 0.08 * s
    head = [(-h, 0.0), (-h, rh - c), (-h + c * 0.29, rh - c * 0.29), (-h + c, rh), (-h + 0.19 * s, rh),
            (-h + 0.23 * s, rh - 0.04 * s), (-h + 0.25 * s, r)]
    if lite:   # the same head as the fired dart, a plain tail: what the pistol shows in its windows
        prof = head + [(h - 0.18 * s, rt), (h, rt), (h, 0.0)]
        cols = ["beak", "beak", "beak", "beak", "beak_dark", "beak_dark", "teal", "white", "white"]
        b.lathe(prof, seg, lambda i, k, mid: cols[i], mat=mat, flat=True)
        return
    prof = head + [(h - 0.20 * s, rt), (h - 0.03 * s, rt), (h, rt * 0.85), (h, rt * 0.64), (h - 0.08 * s, rt * 0.64),
                   (h - 0.08 * s, 0.0)]
    # one colour per band: face, 2 shoulder, side, back rounding, step (darker orange), tube, tail band, tail
    # chamfer, tail face, ink hollow wall and floor (the kit's ink accent, like the pistol's bore)
    cols = ["beak", "beak", "beak", "beak", "beak_dark", "beak_dark", "teal", "white", "white", "white", "ink", "ink"]
    foam = wl.underside("teal", "teal_dark", -0.80)   # only the bottom facets, so it reads as shade, not a stripe

    def col(i, k, mid):
        c = cols[i]
        return foam(i, k, mid) if c == "teal" else c

    b.lathe(prof, seg, col, mat=mat, flat=True)


def build():
    b = wl.Builder()
    dart(b)
    ob = b.to_object(NAME)
    return ob, {"class_budget": 300}
