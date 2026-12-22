"""Cuts the pass 3 sheets (several white drawings per sheet) into pictures a ParticleEmitter can play (CardBurst.luau).
A flipbook is 1024 x 1024 with 16 frames of 256 px (Roblox plays no other size with this grid); a still is 256 px.
Drawings are coloured here (`heat`: cool rim, hot core), so the game shows them untinted; `light` ones are white, for
additive glow. A book that repeats as a lasting mark has a period of 8 frames, because CardBurst overlaps two of them half
a life apart.  Run: python -I flipbooks.py <sheets dir> <out dir>"""
import math
import sys

import cv2
import numpy as np
from PIL import Image

CELL = 256
MID = CELL / 2


def rgb(color):
    return np.array([int(color[i:i + 2], 16) for i in (0, 2, 4)], float)


def ramp(tint):
    """Share of the way from the ink to the core: colour."""
    c = rgb(tint)
    return [(0, c * 0.62), (0.3, c), (0.65, c + (255 - c) * 0.5), (1, c + (255 - c) * 0.88)]


FIRE = [(0, rgb("E8330A")), (0.3, rgb("FF761C")), (0.62, rgb("FFC21A")), (1, rgb("FFF6B8"))]
TEAL, PURPLE, YELLOW, PINK = ramp("16EBD4"), ramp("AD62FF"), ramp("FFD21C"), ramp("FF2768")
BLUE, GREEN, GOLD, WHITE = ramp("17B7FF"), ramp("7FE31B"), ramp("FFBE1E"), [(0, rgb("FFFFFF")), (1, rgb("FFFFFF"))]
STONE, STEAM = ramp("9A86C9"), ramp("C9F2A0")
SHEETS = ""


def cut(sheet, cell):
    x, y = cell % 4 * CELL, cell // 4 * CELL
    picture = Image.open(f"{SHEETS}/BonkDeck_P3_{sheet}.png").convert("RGBA").crop((x, y, x + CELL, y + CELL))
    return np.array(picture)


def fill_of(px):
    return ((px[..., 0] > 128) & (px[..., 3] > 128)).astype(np.uint8)


def heat(px, colors, core=9):
    """White fill to `colors` by distance from the ink (hottest `core` px in); the ink and the alpha stay."""
    far = cv2.GaussianBlur(cv2.distanceTransform(fill_of(px), cv2.DIST_L2, 5), (0, 0), 1.5)
    share, ink, out = np.clip(far / core, 0, 1), px[..., 0].astype(float) / 255, px.copy()
    for c in range(3):
        hue = np.interp(share, [at for at, _ in colors], [color[c] for _, color in colors])
        out[..., c] = np.clip(hue * ink + px[..., c] * (1 - ink), 0, 255)
    return out


def light(mask, blur=5):
    """White, `mask` as its alpha, with a soft edge."""
    mask = mask.astype(np.uint8)
    out = np.full((CELL, CELL, 4), 255, np.uint8)
    out[..., 3] = np.maximum(mask, cv2.GaussianBlur(mask, (0, 0), blur))
    return out


def ink_lines(px):
    """The lines drawn inside a shape, without its outline."""
    inside = cv2.erode(px[..., 3], np.ones((17, 17), np.uint8))
    return (255 - px[..., 0].astype(int)) * inside // 255


def tint_flat(px, color):
    """One flat colour, no ink."""
    out = light(fill_of(px) * 255, 1)
    out[..., :3] = rgb(color)
    return out


def round_fade(px):
    y, x = np.mgrid[0:CELL, 0:CELL]
    px[..., 3] = px[..., 3] * np.clip((1.05 - np.hypot(x - MID, y - MID) / 105) * 3, 0, 1)
    return px


def without_card(px, point):
    """Cuts out the blank card round `point` with its border and ink; what is drawn on it keeps its own."""
    fill, out = fill_of(px), px.copy()
    _, labels, stats, _ = cv2.connectedComponentsWithStats(fill, connectivity=4)
    middle = labels[point[1], point[0]]
    assert middle, point
    card = labels == middle
    x, y, w, h = stats[middle][:4]
    for i in range(1, len(stats)):  # the border: a thin ring round the card's middle
        bx, by, bw, bh, area = stats[i]
        if bx <= x and bx + bw >= x + w and by + bh >= y + h and area < bw * bh * 0.5:
            card |= labels == i
    kept = (fill > 0) & ~card
    near = lambda mask, d: cv2.dilate(mask.astype(np.uint8), cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (d, d))) > 0
    out[(near(card, 25) & ~near(kept, 11)) | card] = 0
    return out


def put(frame, px, x=MID, y=MID, size=1.0, angle=0.0, alpha=1.0, flip=False):
    """Draws `px` on `frame` centred at x, y (px), `size` times its own, turned `angle` degrees clockwise."""
    picture = Image.fromarray(px[:, ::-1] if flip else px)
    n = max(1, round(CELL * size))
    picture = picture.resize((n, n), Image.LANCZOS).rotate(-angle, Image.BICUBIC, expand=True)
    if alpha < 1:
        picture.putalpha(picture.getchannel("A").point(lambda a: round(a * alpha)))
    layer = Image.new("RGBA", frame.size)
    layer.paste(picture, (round(x - picture.width / 2), round(y - picture.height / 2)))
    frame.alpha_composite(layer)


def frames(draw):
    out = []
    for i in range(16):
        frame = Image.new("RGBA", (CELL, CELL))
        draw(frame, i)
        out.append(frame)
    return out


def held(*holds):
    """Drawings each held for a number of frames; None = nothing."""
    order = [px for px, n in holds for _ in range(n)]
    assert len(order) == 16
    return frames(lambda frame, i: order[i] is not None and put(frame, order[i]))


def arc(t, a, b, c):
    """Where a curve from a to c past b is at t, and its direction (degrees clockwise)."""
    at = [(1 - t) ** 2 * a[k] + 2 * t * (1 - t) * b[k] + t * t * c[k] for k in (0, 1)]
    way = [2 * (1 - t) * (b[k] - a[k]) + 2 * t * (c[k] - b[k]) for k in (0, 1)]
    return at[0], at[1], math.degrees(math.atan2(way[1], way[0]))


def crispy():
    s = "extra_crispy"
    last = cut(s, 2)  # melts away at the bottom: under it is the last of the card
    last[..., 3] = last[..., 3] * np.interp(np.arange(CELL), (190, 228), (1, 0))[:, None]
    yield "ec_sweep", held(*((heat(cut("shared", cell), FIRE), n) for cell, n in ((9, 5), (10, 6), (11, 5))))
    yield "ec_burn", held((heat(without_card(cut(s, 0), (130, 170)), FIRE), 2),
                          (heat(without_card(cut(s, 1), (128, 200)), FIRE), 6), (heat(last, FIRE), 6), (None, 2))
    yield "ec_coil", held(*((heat(cut(s, cell), FIRE), n) for cell, n in ((3, 4), (4, 4), (5, 8))))
    yield "ec_smoke", held(*((cut(s, cell), 4) for cell in (7, 8, 9, 10)))
    yield "ec_cinder", cut(s, 11)
    yield "ec_cracks", light(ink_lines(cut(s, 6)))


def zoomies():
    s = "zoomies"
    small, fork, burst = (heat(cut(s, cell), TEAL, 7) for cell in (3, 4, 5))
    yield "zo_bolt", held((small, 2), (fork, 3), (burst, 5), (fork, 2), (small, 2), (None, 2))
    thin, thick = (light(fill_of(cut(s, cell))[:, ::-1] * 255, 3) for cell in (6, 7))  # turned to run along the gun
    yield "zo_wake", held((thin, 4), (thick, 4), (thin, 4), (thick, 4))


def moon_shoes():
    s = "moon_shoes"
    yield "ms_moon", heat(cut(s, 0), PURPLE, 26)
    yield "ms_rock", heat(cut(s, 3), STONE, 26)
    whole, broken = heat(cut(s, 1), PURPLE), heat(cut(s, 2), PURPLE)

    def rings(frame, i):
        t = i / 15  # off the palm, growing as it rises
        put(frame, whole if t < 0.6 else broken, y=205 - 150 * t, size=0.5 + 0.5 * t, alpha=min(1, 3 - 3 * t))
    yield "ms_ring", frames(rings)
    moon, stone = heat(cut(s, 0), PURPLE, 26), heat(cut(s, 3), STONE, 26)

    def fly(frame, i):  # out of the card, round under the aim, into the gun
        if i < 14:
            t = i / 13
            x, y, _ = arc(t ** 1.3, (66, 112), (125, 150), (196, 104))
            put(frame, moon, x, y, 0.48 - 0.12 * t, -18 - 360 * t)
    yield "ms_fly", frames(fly)

    def float_(frame, i):  # eight frames are a third of a turn: one stone takes the next one's place
        at = [2 * math.pi * (k / 3 + i / 24) for k in range(3)]
        rock = lambda a: put(frame, stone, MID + 92 * math.cos(a), MID + 26 * math.sin(a), 0.2 + 0.05 * math.sin(a), math.degrees(a))
        for a in at:
            if math.sin(a) <= 0:
                rock(a)
        put(frame, moon, y=MID + 5 * math.sin(2 * math.pi * i / 8), size=0.52, angle=-18)
        for a in at:
            if math.sin(a) > 0:
                rock(a)
    yield "ms_float", frames(float_)


def triple_jump():
    s = "triple_jump"
    digits = [heat(cut(s, cell), YELLOW, 22) for cell in (0, 1, 2)]
    pip, back, front = heat(cut(s, 3), YELLOW, 40), heat(cut(s, 4), YELLOW), heat(cut(s, 5), YELLOW)

    def count(frame, i):  # each lands bigger: in the air, squashed on the slam, set
        n = (i >= 5) + (i >= 9)
        pop = (1.25, 1.1, 1)[min(i - (0, 5, 9)[n], 2)]
        put(frame, digits[n], size=(0.45, 0.6, 0.85)[n] * pop, angle=(-8, 6, -4)[n])

    def orbit(frame, i):  # eight frames are a third of a turn: one ball takes the next one's place
        at = [2 * math.pi * (k / 3 + i / 24) for k in range(3)]
        ball = lambda a: put(frame, pip, MID + 100 * math.cos(a), MID + 30 * math.sin(a), 0.24 + 0.05 * math.sin(a))
        put(frame, back)
        for a in at:
            if math.sin(a) <= 0:
                ball(a)
        put(frame, front)
        for a in at:
            if math.sin(a) > 0:
                ball(a)
    yield "tj_count", frames(count)
    yield "tj_slam", heat(cut("shared", 8), YELLOW)
    yield "tj_orbit", frames(orbit)


def vampire_fangs():
    s = "vampire_fangs"
    smile, open_, shut = (heat(without_card(cut(s, cell), point), PINK, 16)
                          for cell, point in ((0, (70, 40)), (1, (62, 200)), (2, (60, 50))))
    yield "vf_bite", held((smile, 2), (open_, 5), (shut, 7), (None, 2))
    yield "vf_vein", light(fill_of(cut(s, 7)) * 255, 4)
    yield "vf_run", held(*((heat(cut(s, cell), PINK), n) for cell, n in ((3, 3), (4, 4), (5, 7))), (None, 2))
    fangs, drops = heat(cut(s, 8), ramp("FFD9E4"), 20), [heat(cut(s, cell), PINK, 14) for cell in (9, 10, 11)]

    def drip(frame, i):
        k = i % 8
        put(frame, drops[(0, 0, 0, 1, 1, 1, 2, 2)[k]], 168, (165, 168, 171, 180, 184, 188, 200, 226)[k], 0.36)
        put(frame, fangs, y=88, size=0.62)
    yield "vf_fangs", frames(drip)


def thicc_skin():
    s = "thicc_skin"
    tile, chip = heat(cut(s, 4), BLUE, 60), heat(cut(s, 5), BLUE, 16)
    yield "ts_tile", tile
    yield "ts_chip", chip
    yield "ts_hex", round_fade(light(ink_lines(cut(s, 1)), 4))
    seats = [(MID + x * 62, MID + y * 54) for x, y in ((0, 0), (-1, 0), (1, 0), (-0.5, -1), (0.5, 1), (0.5, -1), (-0.5, 1))]

    def armor(frame, i):  # plates fly in and lock, the middle one first
        for k, (x, y) in enumerate(seats):
            t = min((i - k) / 4, 1)
            if t > 0:
                out = (1 - t) ** 2
                a = math.radians(50 * k - 60)
                far_x, far_y = np.clip((x + 110 * out * math.cos(a), y + 110 * out * math.sin(a)), 44, CELL - 44)
                put(frame, tile, far_x, far_y, 0.34 + 0.06 * out, 160 * out)
    yield "ts_armor", frames(armor)


def rocket_noodles():
    s = "rocket_noodles"
    rocket, booster = heat(cut(s, 3), GREEN, 34), heat(cut(s, 7), GREEN, 30)
    flame = [GREEN[0], GREEN[1], (0.6, rgb("FFF07A")), (1, rgb("FFFFE8"))]  # hot core: green on green did not read
    jets = [heat(cut(s, cell), flame) for cell in (8, 9, 10)]
    yield "rn_puff", held(*((heat(cut(s, cell), STEAM, 30), n) for cell, n in ((4, 4), (5, 5), (6, 5))), (None, 2))

    def fly(frame, i):
        x, y, way = arc((i / 13) ** 1.4 if i < 14 else 1, (66, 112), (128, 176), (212, 108))
        if i < 14:
            back = math.radians(way + 180)
            put(frame, jets[1 + i % 2], x + 46 * math.cos(back), y + 46 * math.sin(back), 0.34, way + 180)
            put(frame, rocket, x, y, 0.42, way)

    def jet(frame, i):  # the flame points back, out of the booster's mouth
        put(frame, jets[(0, 1, 2, 1)[i % 4]], 168, 134, 0.66)
        put(frame, booster, 72, MID, 0.5)
    yield "rn_fly", frames(fly)
    yield "rn_jet", frames(jet)


def spam_clicker():
    s = "spam_clicker"
    up, down = heat(cut(s, 0), WHITE), heat(cut(s, 1), WHITE)
    trails = [heat(cut(s, cell), GOLD) for cell in (5, 6)]

    def hands(frame, i):  # each punches on its own click (CardBurst's 0.03, 0.15 and 0.27 s of 0.42)
        for a, hit in ((-90, 1), (150, 6), (30, 10)):
            press = hit <= i < hit + 3
            r, a = 40 if press else 76, math.radians(a)
            put(frame, down if press else up, MID + r * math.cos(a), MID + r * math.sin(a), 0.54 if press else 0.36,
                math.degrees(a) - 90)

    def tap(frame, i):  # one cursor keeps clicking, pointing along the gun (straight up reads as a rude sign)
        pressed = i % 4 >= 2
        put(frame, trails[pressed], 186, 160, 0.6, angle=-90, alpha=0.9)
        put(frame, down if pressed else up, 136 if pressed else 118, size=0.72, angle=-75)
    yield "sc_hands", frames(hands)
    yield "sc_click", heat(cut("shared", 7), GOLD, 26)
    yield "sc_tap", frames(tap)


def bigger_mag():
    s = "bigger_mag"
    whole = Image.fromarray(heat(cut(s, 3), WHITE))
    whole.alpha_composite(Image.fromarray(heat(cut(s, 4), GOLD, 12)))
    whole = np.array(whole)
    puff = [heat(cut(s, cell), WHITE) for cell in (0, 1, 2)]
    rays = tint_flat(cut("shared", 6), "FFBE1E")
    small = Image.new("RGBA", (CELL, CELL))  # high in its cell: the gun's magazine place is near the screen's edge
    put(small, whole, y=84, size=0.56)
    yield "bm_mag", np.array(small)

    def grow(frame, i):  # the card puffs up into the magazine
        put(frame, (puff + [whole])[min(i // 3, 3)], size=(0.62, 0.72, 0.8, 0.78)[min(i // 3, 3)])

    def fly(frame, i):  # out of the card, round under the aim, into the gun
        if i < 14:
            t = i / 13
            x, y, _ = arc(t ** 1.3, (66, 112), (125, 130), (196, 104))
            put(frame, whole, x, y, 0.4 - 0.06 * t, 360 * t - 20)

    def slam(frame, i):  # the big moment: hits huge, bounces, holds, then shrinks to the small one's size
        if i < 5:
            put(frame, rays, size=0.95 + 0.05 * min(i, 1), alpha=1 - i * 0.2)
        size = (0.9, 0.62, 0.8, 0.72)[i] if i < 4 else 0.74 if i < 11 else 0.74 - 0.075 * (i - 10)
        put(frame, whole, y=MID + (0 if i < 11 else 8 * (i - 10)), size=size, angle=(10, -6, 4, 0)[min(i, 3)])
    yield "bm_grow", frames(grow)
    yield "bm_fly", frames(fly)
    yield "bm_slam", frames(slam)


def shared():
    yield "glint", light(fill_of(cut("shared", 3)) * 255, 3)
    yield "burst", light(fill_of(cut("shared", 6)) * 255, 1)
    y, x = np.mgrid[0:CELL, 0:CELL]
    glow = np.full((CELL, CELL, 4), 255, np.uint8)
    glow[..., 3] = np.round(255 * np.clip(1 - np.hypot(x - MID + 0.5, y - MID + 0.5) / MID, 0, 1) ** 2)
    yield "glow", glow


def main(sheets, out):
    global SHEETS
    SHEETS = sheets
    for card in (shared, crispy, zoomies, moon_shoes, triple_jump, vampire_fangs, thicc_skin, rocket_noodles,
                 spam_clicker, bigger_mag):
        for name, made in card():
            if isinstance(made, list):
                book = Image.new("RGBA", (CELL * 4, CELL * 4))
                for i, frame in enumerate(made):
                    book.paste(frame, (i % 4 * CELL, i // 4 * CELL))
            else:
                book = Image.fromarray(made)
            book.save(f"{out}/fb_{name}.png")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])
