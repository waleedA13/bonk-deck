"""Draws the marks of a Curse thrown from the hand (#109), one 512 x 256 sheet of 128 px cells for ui/CurseArt.

    python tools/art/hud/curse_marks.py <out folder>

Top row: ready (hollow arrow), hit (green arrow), cant (dark X), back (the card came back).
Second row: cursed (slime skull on ink), immune (the same skull, dull and crossed out in a white ring).
The arrows point right; the game turns them round. Each reads by its shape alone, at 28 to 44 px, on a light and on a
dark wall: every one has an ink line inside a white edge. Style sheet colours. Original art, drawn from shapes here.
Needs Pillow.
"""

import math
import sys
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

CELL = 128
SMOOTH = 4  # drawn this much larger, then shrunk
INK = (0x1A, 0x1A, 0x2E)
GREEN = (0x8B, 0xE3, 0x3B)  # UiStyle.Colors.Curse
LIGHT = (0xC4, 0xF5, 0x7A)
DEEP = (0x4F, 0x9E, 0x22)
WHITE = (0xFF, 0xFF, 0xFF)
FULL = CELL * SMOOTH


def mask(paint):
    """A cell's mask, painted at the large size: `paint` gets the pen and a function that scales points."""
    image = Image.new("L", (FULL, FULL), 0)
    paint(ImageDraw.Draw(image), lambda points: [(x * SMOOTH, y * SMOOTH) for x, y in points])
    return image


def grow(shape, px):
    """The mask, `px` wider all round, with round corners."""
    # a blur and a threshold: a true round brush this wide would take minutes
    soft = shape
    left = px * SMOOTH
    while left > 0:
        step = min(left, 10)
        soft = soft.filter(ImageFilter.MaxFilter(3)) if step < 2 else round_grow(soft, step)
        left -= step
    return soft


def round_grow(shape, radius):
    radius = int(radius)
    out = shape
    for i in range(16):
        angle = i * math.pi / 8
        moved = ImageChops.offset(shape, round(radius * math.cos(angle)), round(radius * math.sin(angle)))
        out = ImageChops.lighter(out, moved)
    return out


def stack(*layers):
    """Paints (mask, colour) from the back to the front. Ink under all of it, so soft edges never turn white."""
    image = Image.new("RGBA", (FULL, FULL), WHITE + (0,))
    for shape, colour in layers:
        flat = Image.new("RGBA", (FULL, FULL), colour + (255,))
        image = Image.composite(flat, image, shape)
    return image


def shrunk(image):
    return image.resize((CELL, CELL), Image.LANCZOS)


ARROW = [(108, 64), (24, 22), (46, 64), (24, 106)]


def arrow(pen, at):
    pen.polygon(at(ARROW), fill=255)


def ready():
    # The hole keeps a veil of ink, so the white line also shows in front of a white wall.
    whole = mask(arrow)
    hole = mask(lambda pen, at: pen.polygon(at([(86, 64), (42, 42), (56, 64), (42, 86)]), fill=255))
    line = ImageChops.subtract(whole, hole)
    image = stack((grow(line, 8), INK), (line, WHITE))
    # as far in as the ink line reaches
    veil = ImageChops.subtract(hole, grow(line, 5))
    return Image.composite(Image.new("RGBA", image.size, INK + (110,)), image, veil)


def hit():
    whole = mask(arrow)
    lit = mask(lambda pen, at: pen.polygon(at([(108, 64), (24, 22), (46, 64)]), fill=255))
    return stack((grow(whole, 12), WHITE), (grow(whole, 7), INK), (whole, GREEN), (lit, LIGHT))


def cross(pen, at):
    for a, b in (((36, 36), (92, 92)), ((92, 36), (36, 92))):
        pen.line(at([a, b]), fill=255, width=20 * SMOOTH)
        for x, y in at([a, b]):
            r = 10 * SMOOTH
            pen.ellipse((x - r, y - r, x + r, y + r), fill=255)


def cant():
    whole = mask(cross)
    return stack((grow(whole, 15), WHITE), (grow(whole, 9), GREEN), (whole, INK))


def back():
    # A turn to the left: the head of an arrow on a bent tail.
    def paint(pen, at):
        pen.polygon(at([(14, 56), (60, 18), (60, 94)]), fill=255)
        box = at([(16, 40), (112, 136)])
        pen.arc((*box[0], *box[1]), 268, 350, fill=255, width=32 * SMOOTH)
        pen.rectangle((*at([(56, 40)])[0], *at([(68, 72)])[0]), fill=255)

    whole = mask(paint)
    return stack((grow(whole, 9), INK), (whole, GREEN))


def disc(radius):
    return mask(lambda pen, at: pen.ellipse([v for p in at([(64 - radius, 64 - radius), (64 + radius, 64 + radius)]) for v in p], fill=255))


def skull():
    """The whole skull and its holes: a round head, a jaw of three drips, two eyes and a nose."""

    def paint(pen, at):
        def oval(x, y, rx, ry):
            pen.ellipse([v for p in at([(x - rx, y - ry), (x + rx, y + ry)]) for v in p], fill=255)

        oval(64, 54, 35, 31)
        pen.rectangle([v for p in at([(43, 66), (85, 88)]) for v in p], fill=255)
        for x, y in ((49, 90), (64, 96), (79, 88)):
            oval(x, y, 7, 9)

    def holes(pen, at):
        for x in (50, 78):
            pen.ellipse([v for p in at([(x - 11, 47), (x + 11, 71)]) for v in p], fill=255)
        pen.polygon(at([(64, 70), (57, 81), (71, 81)]), fill=255)

    return mask(paint), mask(holes)


def cursed():
    head, holes = skull()
    shine = ImageChops.multiply(head, mask(lambda pen, at: pen.ellipse([v for p in at([(38, 26), (66, 44)]) for v in p], fill=255)))
    return stack((disc(62), WHITE), (disc(55), INK), (head, GREEN), (shine, LIGHT), (holes, INK))


def immune():
    head, holes = skull()
    bar = mask(lambda pen, at: pen.line(at([(24, 104), (104, 24)]), fill=255, width=13 * SMOOTH))
    bar = ImageChops.multiply(bar, disc(55))
    line = ImageChops.multiply(grow(bar, 6), disc(55))
    return stack(
        (disc(62), INK), (disc(56), WHITE), (disc(46), INK), (head, DEEP), (holes, INK), (line, INK), (bar, WHITE)
    )


SHEET = (("ready", ready), ("hit", hit), ("cant", cant), ("back", back), ("cursed", cursed), ("immune", immune))


def draw():
    sheet = Image.new("RGBA", (CELL * 4, CELL * 2), INK + (0,))
    for i, (_, make) in enumerate(SHEET):
        sheet.paste(shrunk(make()), (i % 4 * CELL, i // 4 * CELL))
    return sheet


if __name__ == "__main__":
    out = Path(sys.argv[1])
    out.mkdir(parents=True, exist_ok=True)
    draw().save(out / "curse_marks.png")
