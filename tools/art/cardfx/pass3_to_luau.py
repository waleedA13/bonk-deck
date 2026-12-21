"""Writes src/client/vfx/CardFxPass3.luau: the pass 3 card play moments (#138) laid out from the approved timing guide
(vault Design/Bonk Deck Card Effects Pass 3 Timing (Astra).md) over its ten sprite sheets, each a 4 x 4 grid of
256 px cells. Frames here count from 0 (the guide's frame n is n - 1).  Usage: python pass3_to_luau.py out.luau"""
import math
import sys

WHITE, SMOKE = "FFFFFF", "D8D8E0"
CARD = (-0.04, -0.24)  # the held card's centre from the off hand, screen heights (CardFxModel.heldCard)
PALM, CUFF = (0, -0.02), (-0.03, 0.17)
SHARED = dict(lift=0, glint=3, impact=6, hit=7, sweep=9, edge=12)
rows = []


def add(pos, by):
    return (pos[0] + by[0], pos[1] + by[1])


def L(name, sheet, cell, a, f0, f1, size, pos, tint, size1=None, pos1=None, r=0, r1=None, o=1, o1=None,
      ease="quad_out", own=True, other=False, z=30, **more):
    rows.append(dict(
        id=name, tex="p3_" + sheet, a=a, clock="event", f0=f0, f1=f1, s0=[size, size], s1=[size1 or size] * 2,
        r0=r, r1=r if r1 is None else r1, o0=o, o1=o if o1 is None else o1, p0=list(pos), p1=list(pos1 or pos),
        ease=ease, tint=tint, other=other, own=own, z=z,
        rect=[cell % 4 * 256, cell // 4 * 256, 256, 256], **more))


def seq(name, sheet, cells, a, start, size, pos, tint, hold=1, **kw):
    """Consecutive sheet cells, each held `hold` frames (a list gives each its own)."""
    f = start
    for i, cell in enumerate(cells):
        n = hold[i] if isinstance(hold, list) else hold
        L(f"{name}_{i + 1}", sheet, cell, a, f, f + n - 1, size, pos, tint, **kw)
        f += n


def sh(name, kind, i, *args, **kw):
    L(name, "shared", SHARED[kind] + i, *args, **kw)


def opening(tint):
    sh("pull_1", "lift", 0, "off_hand", 1, 1, 0.3, (0.02, 0.26), WHITE)
    sh("pull_2", "lift", 1, "off_hand", 2, 2, 0.5, (0, 0.08), WHITE, other=True)
    sh("pull_3", "lift", 2, "off_hand", 3, 3, 0.4, (-0.08, -0.04), WHITE)
    sh("face_glint_1", "glint", 0, "off_hand", 4, 4, 0.22, add(CARD, (0.05, -0.23)), WHITE, other=True, z=47)
    sh("face_glint_2", "glint", 1, "off_hand", 5, 5, 0.18, add(CARD, (0.05, -0.23)), WHITE, z=47)
    # The impact frame: one rendered frame (`once`), your own screen only; `flash` and the screen anchor are what Reduce Motion drops.
    L("impact_black", "shared", 15, "screen_centre", 6, 6, 1, (0, 0), "000000", z=2, full=True, solid=True, once=True)
    sh("impact_burst", "impact", 0, "off_hand", 6, 6, 0.9, CARD, WHITE, z=3, flash=True, once=True)
    for i in range(3):
        sh(f"edge_{i + 1}", "edge", i, "screen_centre", 7 + i, 7 + i, 1.0, (-0.72, 0.02), tint, z=20)


def sweep(tint, start):
    for i in range(3):
        sh(f"sweep_{i + 1}", "sweep", i, "off_hand", start + i, start + i, 0.5, (0, 0), tint,
           b="gun_body", line="travel", bend=[0, 0.07], progress=[0.2 + 0.3 * i] * 2, face=True, other=True)


def zoomies(T="16EBD4"):
    s = "zoomies"
    seq("tear", s, [0, 1, 2], "off_hand", 7, 0.62, CARD, WHITE, hold=[1, 1, 2], other=True, size1=0.72, r=TILT)
    L("split_bolt", s, 3, "off_hand", 9, 10, 0.5, CARD, T, other=True, z=35)
    for i, (cell, a, pos) in enumerate([(4, "off_hand", (0, -0.06)), (5, "off_hand", (0, 0.02)),
                                        (3, "off_hand", (0.2, 0.2)), (4, "off_hand", (0.45, 0.22)), (5, "off_hand", (0.7, 0.2)),
                                        (3, "gun_body", (0, 0)), (4, "gun_muzzle", (0.04, 0.04))]):
        L(f"bolt_{i + 1}", s, cell, a, 11 + i, 11 + i, 0.42, pos, T, other=i % 2 == 0, z=35)
    for side, a, flip in (("left", "off_hand", True), ("right", "gun_body", False)):
        x = -0.2 if flip else 0.2
        L(f"wake_in_{side}", s, 6, a, 18, 19, 0.6, (x, 0.04), T, other=True, flipX=flip, z=20)
        L(f"wake_set_{side}", s, 7, a, 20, 23, 0.6, (x, 0.04), T, size1=0.4, o1=0.45, other=True, flipX=flip, z=20)


def zoomies_held(T="16EBD4"):
    for side, a, flip in (("left", "off_hand", True), ("right", "gun_body", False)):
        x = -0.2 if flip else 0.2
        L(f"wake_a_{side}", "zoomies", 6, a, 0, 3, 0.4, (x, 0.04), T, o=0.45, other=True, flipX=flip, z=20)
        L(f"wake_b_{side}", "zoomies", 7, a, 4, 7, 0.4, (x * 1.3, 0.04), T, o=0.3, other=True, flipX=flip, z=20)


def moon(P="AD62FF"):
    s = "moon_shoes"
    for i, x in enumerate((-0.14, 0.02, 0.13)):
        L(f"pebble_{i + 1}", s, 3, "off_hand", 9, 23, 0.07, (x, 0.08), P, pos1=(x * 1.3, -0.5 - 0.06 * i), r1=90,
          ease="linear")
    L("lift_ring", s, 1, "off_hand", 10, 13, 0.32, PALM, P, size1=0.5, other=True)
    L("moon_flash", s, 0, "off_hand", 12, 13, 0.74, CARD, P, size1=0.64, other=True, z=10)
    L("moon", s, 0, "off_hand", 14, 19, 0.64, CARD, P, other=True, z=10)
    L("moon_leave", s, 0, "off_hand", 20, 23, 0.64, CARD, P, size1=0.26, pos1=CUFF, other=True, z=10)
    L("sleeve_ring", s, 2, "off_hand", 13, 16, 0.45, PALM, P, size1=0.7, pos1=CUFF, o1=0.2, other=True)
    seq("card_glint", "shared", [3, 4], "off_hand", 15, 0.3, CARD, WHITE, hold=[1, 2], z=47)
    for i, (a, pos) in enumerate([("off_hand", (-0.12, -0.1)), ("off_hand", (0.1, -0.02)), ("off_hand", (-0.02, 0.14)),
                                  ("gun_body", (-0.06, -0.12)), ("gun_body", (0.1, -0.04))]):
        seq(f"glove_glint_{i + 1}", "shared", [3, 4, 5], a, 19 + i // 2, 0.14, pos, P, other=i == 0, z=47)


def moon_held(P="AD62FF"):
    for i, (a, pos) in enumerate([("off_hand", (-0.12, -0.1)), ("gun_body", (0.1, -0.06)),
                                  ("off_hand", (0.1, -0.02)), ("gun_body", (-0.06, -0.12))]):
        seq(f"sparkle_{i + 1}", "shared", [3, 4, 5], a, i * 8, 0.14, pos, P, hold=2, other=i < 2, z=47)
    L("pebble", "moon_shoes", 3, "off_hand", 0, 31, 0.06, (-0.18, 0.2), P, pos1=(-0.22, -0.5), r1=120, ease="linear")
    L("moon", "moon_shoes", 0, "off_hand", 0, 31, 0.26, CUFF, P, other=True, z=10)
    L("ring_up", "moon_shoes", 1, "off_hand", 0, 15, 0.2, add(CUFF, (0, 0.1)), P, size1=0.34, o1=0, z=9)
    L("ring_up_2", "moon_shoes", 2, "off_hand", 16, 31, 0.2, add(CUFF, (0, 0.1)), P, size1=0.34, o1=0, other=True, z=9)


def triple(Y="FFE135"):
    s = "triple_jump"
    for i, dy in enumerate((-0.2, 0, 0.2)):
        f, at, big = 7 + 4 * i, add(CARD, (0, dy)), 1 + 0.2 * i
        sh(f"slam_smear_{i + 1}", "lift", 1, "off_hand", f + 1, f + 1, 0.4 * big, add(at, (0, -0.16)), WHITE, r=120)
        L(f"digit_{i + 1}", s, i, "off_hand", f, f + 3, 0.26 * big, at, Y, other=True, z=47)
        sh(f"slam_hit_{i + 1}", "hit", 0, "off_hand", f + 2, f + 2, 0.45 * big, at, Y, other=True, z=40)
        sh(f"slam_ring_{i + 1}", "hit", 1, "off_hand", f + 3, f + 3, 0.55 * big, at, Y, z=40)
        L(f"pip_lit_{i + 1}", s, 3, "off_hand", f + 3, 23, 0.09, add(CUFF, (-0.09 + 0.09 * i, 0)), Y, other=True, z=46)
    L("orbit_back_in", s, 4, "off_hand", 20, 23, 0.36, CUFF, Y, z=12)
    L("orbit_front_in", s, 5, "off_hand", 21, 23, 0.36, CUFF, Y, z=45)


def triple_held(Y="FFE135", turn=48):
    s = "triple_jump"
    L("orbit_back", s, 4, "off_hand", 0, turn - 1, 0.36, CUFF, Y, o=0.7, other=True, z=12)
    L("orbit_front", s, 5, "off_hand", 0, turn - 1, 0.36, CUFF, Y, o=0.7, other=True, z=45)
    for p in range(3):  # three pips a third of a turn apart, drawn in eight-frame straight steps round the cuff
        for k in range(6):
            a0 = 2 * math.pi * (p / 3 + k / 6)
            a1 = a0 + 2 * math.pi / 6
            at = lambda a: add(CUFF, (0.15 * math.cos(a), 0.035 * math.sin(a)))  # noqa: E731
            L(f"pip_{p + 1}_{k + 1}", s, 3, "off_hand", k * 8, k * 8 + 7, 0.09, at(a0), Y, pos1=at(a1), ease="linear",
              other=True, z=46 if math.sin((a0 + a1) / 2) > 0 else 11)


def vampire(R="FF2768"):
    s = "vampire_fangs"
    seq("bite", s, [0, 1], "off_hand", 7, 0.62, CARD, WHITE, hold=[1, 2], other=True, r=TILT)
    L("bite_3", s, 2, "off_hand", 10, 13, 0.62, CARD, WHITE, pos1=add(CARD, (0.02, 0.1)), size1=0.5, other=True, r=TILT, r1=0)
    sh("bite_hit", "hit", 0, "off_hand", 10, 10, 0.3, PALM, R, other=True, z=40)
    seq("arm_vein", s, [3, 4], "off_hand", 11, 0.34, (0, 0.06), R, z=40)
    L("arm_vein_3", s, 5, "off_hand", 13, 23, 0.36, (-0.01, 0.1), R, other=True, z=40)
    sweep(R, 14)
    L("gun_arm_vein", s, 5, "wrist", 16, 23, 0.36, (0, 0), R, flipX=True, z=40)
    L("gun_vein_1", s, 6, "gun_body", 17, 17, 0.3, (0, 0), R, z=40)
    L("gun_vein_2", s, 7, "gun_body", 18, 23, 0.34, (0, 0), R, other=True, z=40)
    L("fangs_grow", s, 8, "gun_muzzle", 19, 20, 0.1, (0, 0.05), WHITE, size1=0.2, z=46)
    L("fangs", s, 8, "gun_muzzle", 21, 23, 0.2, (0, 0.05), WHITE, other=True, z=46)
    seq("syrup", s, [9, 10], "gun_muzzle", 21, 0.11, (0.03, 0.15), R, hold=[1, 2], z=46)


def vampire_held(R="FF2768"):
    s = "vampire_fangs"
    for name, cell, a, pos, size, flip in (("arm", 5, "off_hand", (-0.01, 0.1), 0.36, False),
                                           ("gun_arm", 5, "wrist", (0, 0), 0.36, True),
                                           ("gun", 7, "gun_body", (0, 0), 0.34, False)):
        extra = dict(flipX=True) if flip else {}
        L(f"{name}_vein", s, cell, a, 0, 23, size, pos, R, o=0.55, other=name != "gun_arm", z=40, **extra)
        L(f"{name}_beat_1", s, cell, a, 0, 3, size, pos, R, o=0.45, o1=0, z=41, **extra)
        L(f"{name}_beat_2", s, cell, a, 8, 10, size, pos, R, o=0.45, o1=0, z=41, **extra)
    L("fangs", s, 8, "gun_muzzle", 0, 23, 0.2, (0, 0.05), WHITE, other=True, z=46)
    seq("syrup", s, [9, 10, 11], "gun_muzzle", 0, 0.11, (0.03, 0.15), R, hold=[12, 7, 3], z=46)


def crispy(O="FF761C"):
    s = "extra_crispy"
    seq("burn", s, [0, 1], "off_hand", 7, 0.7, CARD, O, other=True, r=TILT)
    L("burn_3", s, 2, "off_hand", 9, 10, 0.74, CARD, O, size1=0.5, other=True)
    for i, x in enumerate((-0.12, 0.1)):
        L(f"cinder_{i + 1}", s, 11, "off_hand", 8, 12, 0.09, CARD, O, pos1=add(CARD, (x, -0.3)), r1=140, arc=0.08)
    seq("hand_coil", s, [3, 4], "off_hand", 10, 0.42, PALM, O, other=True)
    L("hand_coil_3", s, 5, "off_hand", 12, 13, 0.42, PALM, O, pos1=CUFF, size1=0.34, other=True)
    sweep(O, 13)
    L("gun_coil_1", s, 3, "wrist", 16, 16, 0.4, (0, 0), O, flipX=True)
    L("gun_coil_2", s, 4, "gun_body", 17, 17, 0.46, (0, 0), O, other=True)
    L("gun_coil_3", s, 5, "gun_body", 18, 20, 0.5, (0, 0), O, o1=0.2, other=True)
    L("ember_shell_in", s, 6, "gun_body", 18, 20, 0.3, (0, 0), O, size1=0.36, other=True, z=40)
    L("ember_shell", s, 6, "gun_body", 21, 23, 0.34, (0, 0), O, other=True, z=40)
    L("tail_cinder", s, 11, "gun_body", 19, 22, 0.08, (0.08, -0.02), O, pos1=(0.3, -0.16), r1=160)
    L("cuff_band", s, 5, "off_hand", 14, 23, 0.3, CUFF, O, o=0.8, z=40)
    seq("smoke", s, [7, 8], "gun_body", 21, 0.2, (0.02, -0.16), SMOKE, hold=[1, 2], z=42)


def crispy_held(O="FF761C"):
    s = "extra_crispy"
    L("ember_shell", s, 6, "gun_body", 0, 15, 0.34, (0, 0), O, other=True, z=40)
    L("ember_pulse", s, 6, "gun_body", 0, 7, 0.34, (0, 0), "FFE9B8", o=0.5, o1=0, z=41)
    L("cuff_band", s, 5, "off_hand", 0, 15, 0.3, CUFF, O, o=0.6, z=40)
    for name, cells, pos, size in (("smoke", [7, 8, 9, 10], (0.02, -0.16), 0.2),
                                   ("smoke_b", [9, 10, 7, 8], (0.1, -0.12), 0.14)):  # the second plume, 8 frames behind
        f = 0
        for i, cell in enumerate(cells):
            rise = -0.03 * ((cell - 7))
            L(f"{name}_{i + 1}", s, cell, "gun_body", f, f + 3, size, add(pos, (0, rise)), SMOKE,
              pos1=add(pos, (0, rise - 0.03)), ease="linear", other=name == "smoke", z=42)
            f += 4


TILT = -14  # the held card's angle: the drawings that replace its face lean with it
TILES = [(-0.02, 0.1), (-0.11, 0.15), (0.07, 0.15), (-0.06, 0.24), (0.03, 0.25), (-0.02, 0.34)]


def thicc(B="17B7FF"):
    s = "thicc_skin"
    seq("crack", s, [0, 1, 2], "off_hand", 7, 0.62, CARD, WHITE, other=True, r=TILT)
    for i, (x, y) in enumerate(((-0.16, -0.1), (0.14, -0.14), (0, 0.06))):
        L(f"shard_tile_{i + 1}", s, 3, "off_hand", 10, 12, 0.2, CARD, B, pos1=add(CARD, (x, y)), r1=60 * (i - 1),
          other=i == 0)
        L(f"chip_{i + 1}", s, 5, "off_hand", 10, 13, 0.1, CARD, B, pos1=add(CARD, (x * 1.8, y - 0.2)), r1=200, arc=0.06)
    sh("seat_hit", "hit", 0, "off_hand", 12, 12, 0.2, TILES[0], B, z=44)
    for i, (pos, f) in enumerate(zip(TILES, (12, 14, 14, 17, 17, 19))):
        L(f"plate_flip_{i + 1}", s, 3, "off_hand", f - 1, f - 1, 0.17, pos, B, z=41)
        L(f"plate_{i + 1}", s, 4, "off_hand", f, 23, 0.17, pos, B, other=i < 3, z=42)
    for i, x in enumerate((-0.05, 0.05)):
        L(f"gun_plate_{i + 1}", s, 4, "wrist", 20, 23, 0.12, (x, 0.02), B, z=42)
    seq("bevel_glint", "shared", [3, 4, 5], "off_hand", 21, 0.16, add(TILES[1], (-0.03, -0.04)), WHITE, z=47)


def thicc_held(B="17B7FF"):
    for i, pos in enumerate(TILES):
        L(f"plate_{i + 1}", "thicc_skin", 4, "off_hand", 0, 47, 0.17, pos, B, other=i < 3, z=42)
    for i, x in enumerate((-0.05, 0.05)):
        L(f"gun_plate_{i + 1}", "thicc_skin", 4, "wrist", 0, 47, 0.12, (x, 0.02), B, z=42)
    seq("bevel_glint", "shared", [3, 4, 5], "off_hand", 0, 0.16, add(TILES[1], (-0.03, -0.04)), WHITE, hold=2, z=47)


def rocket(G="8CF31B"):
    s = "rocket_noodles"
    seq("roll", s, [0, 1, 2], "off_hand", 7, 0.62, CARD, WHITE, other=True, r=TILT)
    L("rocket_ready", s, 3, "off_hand", 10, 12, 0.4, CARD, G, pos1=PALM, r=-20, r1=10, other=True, z=40)
    L("pilot", s, 8, "off_hand", 12, 12, 0.2, add(PALM, (-0.16, -0.03)), G, flipX=False, z=39)
    L("rocket_fly", s, 3, "off_hand", 13, 16, 0.4, (0, 0), G, b="gun_body", line="travel", bend=[0, 0.16], face=True,
      **{"from": list(PALM)}, ease="quad_in", other=True, z=40)
    L("rocket_jet", s, 10, "off_hand", 13, 16, 0.34, (0, 0), G, b="gun_body", line="travel", bend=[0, 0.16], face=True,
      progress=[-0.12, 0.86], **{"from": list(PALM)}, ease="quad_in", z=39)
    seq("smoke_ring", s, [4, 5, 6], "off_hand", 13, 0.3, PALM, SMOKE, size1=0.42, other=True, z=30)
    sh("dock_hit", "hit", 0, "gun_body", 16, 17, 0.4, (0, 0), G, other=True, z=44)
    L("booster", s, 7, "gun_body", 18, 23, 0.18, (0.13, 0.01), G, other=True, z=42)
    L("chevron", s, 11, "off_hand", 19, 23, 0.2, CUFF, G, r=-90, z=42)
    seq("exhaust", s, [8, 10, 9, 8], "gun_body", 20, 0.3, (0.3, 0.01), G, other=True, z=41)


def rocket_held(G="8CF31B"):
    s = "rocket_noodles"
    L("booster", s, 7, "gun_body", 0, 5, 0.18, (0.13, 0.01), G, other=True, z=42)
    L("chevron", s, 11, "off_hand", 0, 5, 0.2, CUFF, G, r=-90, z=42)
    seq("exhaust", s, [8, 9, 10, 9, 8, 9], "gun_body", 0, 0.26, (0.28, 0.01), G, other=True, z=41)


def spam(S="FFBF16"):
    s = "spam_clicker"
    waves = [(8, (90, 250)), (10, (30, 200)), (12, (150, 320)), (14, (0, 45, 90, 135, 180, 225, 270, 315))]
    for w, (f, angles) in enumerate(waves):
        last = w == len(waves) - 1
        for i, deg in enumerate(angles):
            a = math.radians(deg)
            far = add(CARD, (0.34 * math.cos(a), 0.4 * math.sin(a)))
            near = add(CARD, (0.2 * math.cos(a), 0.27 * math.sin(a)))
            turn = deg - 90  # the cursor's finger points up in the sheet: turn it to point at the card
            L(f"cursor_in_{w + 1}_{i + 1}", s, 0, "off_hand", f, f, 0.2, far, WHITE, pos1=near, r=turn, other=i == 0, z=46)
            L(f"cursor_press_{w + 1}_{i + 1}", s, 1, "off_hand", f + 1, f + (2 if last else 1), 0.2, near, WHITE, r=turn,
              other=i == 0, z=46)
        sh(f"click_hit_{w + 1}", "hit", 0, "off_hand", f + 1, f + 1, 0.3 if last else 0.18,
           CARD if last else add(CARD, (0, -0.2 + 0.13 * w)), S, other=True, z=45)
    sh("trigger_glint", "glint", 0, "gun_body", 17, 17, 0.2, (-0.02, 0.05), S, z=47)
    seq("finger", s, [2, 3, 4, 2, 3, 4], "gun_body", 18, 0.32, (-0.02, 0.06), S, other=True, z=44)
    seq("finger_trail", s, [5, 6], "gun_body", 20, 0.32, (-0.06, 0.11), S, hold=2, z=43)


def spam_held(S="FFBF16"):
    s = "spam_clicker"
    seq("finger", s, [2, 3, 4, 3], "gun_body", 0, 0.32, (-0.02, 0.06), S, other=True, z=44)
    seq("finger_trail", s, [5, 6], "gun_body", 0, 0.32, (-0.06, 0.11), S, hold=2, o=0.6, z=43)
    sh("click", "hit", 0, "gun_body", 2, 2, 0.16, (0.08, 0.02), S, other=True, z=45)


MAG = (0, 0.07)  # the magazine under the gun


def mag_pair(name, a, f0, f1, size, pos, **kw):
    L(name + "_body", "bigger_mag", 3, a, f0, f1, size, pos, WHITE, z=40, **kw)
    L(name + "_trim", "bigger_mag", 4, a, f0, f1, size, pos, "FFCE39", z=41, **kw)


def mag(M="FFCE39"):
    seq("inflate", "bigger_mag", [0, 1, 2], "off_hand", 7, 0.62, CARD, WHITE, other=True, r=TILT)
    mag_pair("mag_pop", "off_hand", 10, 11, 0.5, CARD, size1=0.7, other=True)
    mag_pair("mag_set", "off_hand", 12, 13, 0.7, CARD, size1=0.5, pos1=add(CARD, (0, 0.05)), other=True)
    mag_pair("mag_swing", "off_hand", 14, 17, 0.5, (0, 0), size1=0.4, b="gun_body", line="travel", bend=[0, 0.3],
             **{"from": list(add(CARD, (0, 0.05)))}, ease="quad_in", other=True)
    sweep(M, 14)
    sh("slam_hit", "hit", 0, "gun_body", 17, 18, 0.4, MAG, M, other=True, z=44)
    seq("latch", "bigger_mag", [5, 6], "gun_body", 17, 0.14, (0.09, 0.05), M, hold=[1, 6], z=45)
    mag_pair("mag_in", "gun_body", 18, 23, 0.4, MAG, other=True)
    L("rib_flash", "bigger_mag", 4, "gun_body", 19, 20, 0.4, MAG, WHITE, o1=0, z=42)
    seq("mag_glint", "shared", [3, 4, 5], "gun_body", 21, 0.16, add(MAG, (0.03, -0.1)), WHITE,
        pos1=add(MAG, (0.03, 0.02)), z=47)


def mag_held():
    mag_pair("mag", "gun_body", 0, 35, 0.4, MAG, other=True)
    seq("mag_glint", "shared", [3, 4, 5], "gun_body", 0, 0.16, add(MAG, (0.03, -0.1)), WHITE, hold=2,
        pos1=add(MAG, (0.03, 0.04)), z=47)


# card id: its colour, the frame the real card face leaves (a sprite takes over), activation, held loop, loop length
CARDS = {
    "Zoomies": ("16EBD4", 7, zoomies, zoomies_held, 8),
    "MoonShoes": ("AD62FF", 16, moon, moon_held, 32),
    "TripleJump": ("FFE135", 20, triple, triple_held, 48),
    "VampireFangs": ("FF2768", 7, vampire, vampire_held, 24),
    "ExtraCrispy": ("FF761C", 7, crispy, crispy_held, 16),
    "ThiccSkin": ("17B7FF", 7, thicc, thicc_held, 48),
    "RocketNoodles": ("8CF31B", 7, rocket, rocket_held, 6),
    "SpamClicker": ("FFBF16", 17, spam, spam_held, 4),
    "BiggerMag": ("FFCE39", 7, mag, mag_held, 36),
}
SHEETS = ["shared", "zoomies", "moon_shoes", "triple_jump", "vampire_fangs", "extra_crispy", "thicc_skin",
          "rocket_noodles", "spam_clicker", "bigger_mag"]


def lua(v):
    if isinstance(v, bool):
        return "true" if v else "false"
    if isinstance(v, int):
        return str(v)
    if isinstance(v, float):
        return repr(round(v, 4)).rstrip("0").rstrip(".") if "." in repr(round(v, 4)) else repr(round(v, 4))
    if isinstance(v, str):
        return '"' + v + '"'
    return "{ " + ", ".join(lua(x) for x in v) + " }"


def main(out):
    global rows
    lines = [
        "--!strict",
        "-- Generated by tools/art/cardfx/pass3_to_luau.py (#138, pass 3). Do not edit by hand.",
        "-- Same layer format as CardFxTiming, frames from 0 at CardFxModel.FPS; every `rect` is one 256 px cell of a",
        "-- 1024 px sheet. `P3<card>` is the play moment, `P3<card>Held` the look that repeats while the card is held.",
        "local CardFxPass3 = {}",
        "",
        "-- stylua: ignore start",
        "CardFxPass3.textures = {",
    ]
    lines += [f"\tp3_{s} = {{ 1024, 1024 }}," for s in SHEETS] + ["} :: { [string]: { number } }", ""]
    lines.append("-- gone: the frame the real card face leaves the hand. loop: the held look's length in frames.")
    lines.append("CardFxPass3.cards = {")
    lines += [f"\t{c} = {{ gone = {v[1]}, loop = {v[4]} }}," for c, v in CARDS.items()]
    lines += ["} :: { [string]: { gone: number, loop: number } }", "", "CardFxPass3.effects = {"]
    worst = 0
    for card, (tint, _, play, held, loop) in CARDS.items():
        for name, build, last in ((f"P3{card}", lambda: (opening(tint), play()), 23), (f"P3{card}Held", held, loop - 1)):
            rows = []
            build()
            assert rows and all(0 <= r["f0"] <= r["f1"] <= last for r in rows), name
            assert len({r["id"] for r in rows}) == len(rows), name
            for own in (True, False):  # how many sprites are on screen at once, for the pool
                busiest = max(sum(1 for r in rows if r["own" if own else "other"] and r["f0"] <= f <= r["f1"])
                              for f in range(last + 1))
                worst = max(worst, busiest)
                assert busiest <= (16 if own else 8), (name, own, busiest)  # 8: CardActiveLook.WORLD_AT_ONCE
            lines.append(f"\t{name} = {{")
            lines += ["\t\t{ " + ", ".join(f"{k} = {lua(v)}" for k, v in r.items()) + " }," for r in rows]
            lines.append("\t},")
    lines += ["} :: { [string]: { any } }", "", "return CardFxPass3", ""]
    open(out, "w", encoding="utf-8", newline="\n").write("\n".join(lines))
    print("effects", len(CARDS) * 2, "most sprites at once", worst)


if __name__ == "__main__":
    main(sys.argv[1])
