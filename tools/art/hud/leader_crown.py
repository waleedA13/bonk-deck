"""Draws the Leader's crown (#266): the picture over the gold name in CardIcons.

    python tools/art/hud/leader_crown.py <out folder>

Three tall points that still read as a crown at 60 px wide, on a base that sits behind the name's tag. Style sheet
colours, flat: one fill, one highlight, the ink outline. Original art, drawn from shapes here.
Needs Pillow.
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw

SIZE = (256, 176)  # drawn at 64 x 44 px in the game, so 4 to 1
SMOOTH = 8  # drawn this much larger, then shrunk
INK = (0x1A, 0x1A, 0x2E)
GOLD = (0xFF, 0xB0, 0x20)  # Aura Farmer, the name's colour
LIGHT = (0xFF, 0xDC, 0x5A)
OUTLINE = 13  # 3.25 px in the game

TIP, VALLEY, SIDE, BASE = (128, 16), (84, 100), (17, 46), (44, 160)


def curve(a, b, c, steps=24):
    """A bend from a to c, pulled toward b."""
    points = []
    for i in range(steps + 1):
        t = i / steps
        points.append(tuple((1 - t) ** 2 * p + 2 * t * (1 - t) * q + t * t * r for p, q, r in zip(a, b, c)))
    return points


def left_half():
    """The outline from the middle point down to the base's left corner."""
    bend = curve(TIP, (114, 84), VALLEY) + curve(VALLEY, (60, 104), SIDE)
    return bend + [BASE]


def mirror(points):
    return [(SIZE[0] - x, y) for x, y in points]


def scaled(points):
    return [(x * SMOOTH, y * SMOOTH) for x, y in points]


def draw():
    left = left_half()
    shape = left + mirror(left)[::-1]
    # Ink under everything, so the see-through edge fades to ink and never to white.
    image = Image.new("RGBA", (SIZE[0] * SMOOTH, SIZE[1] * SMOOTH), INK + (0,))
    pen = ImageDraw.Draw(image)
    ring = scaled(shape + shape[:1])
    pen.line(ring, fill=INK + (255,), width=2 * OUTLINE * SMOOTH)
    for x, y in ring:  # round joins
        r = OUTLINE * SMOOTH
        pen.ellipse((x - r, y - r, x + r, y + r), fill=INK + (255,))
    pen.polygon(scaled(shape), fill=GOLD + (255,))
    # The light side of the middle point and of each outer one.
    pen.polygon(scaled(curve(TIP, (114, 84), VALLEY) + [(100, BASE[1]), (128, BASE[1])]), fill=LIGHT + (255,))
    pen.polygon(scaled([SIDE, BASE, (66, BASE[1])]), fill=LIGHT + (255,))
    pen.polygon(scaled([(SIZE[0] - SIDE[0], SIDE[1])] + mirror(curve(VALLEY, (60, 104), SIDE))[::-1] + [(178, BASE[1]), (192, BASE[1])]), fill=LIGHT + (255,))
    return image.resize(SIZE, Image.LANCZOS)


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    draw().save(out / "leader_crown.png")
