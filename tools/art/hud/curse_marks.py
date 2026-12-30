"""Draws the marks of a Curse thrown from the hand (#109), one 512 x 256 sheet of 128 px cells for ui/CurseArt.

    python tools/art/hud/curse_marks.py <out folder>

Top row: ready (hollow arrow), hit (green arrow), cant (dark X), back (the card came back).
Second row: cursed (dripping slime skull), immune (the skull behind a white ring and slash).
The arrows point right; the game turns them round. Each reads by its shape alone, at 28 to 44 px, on a light and on a
dark wall: every one has both an ink and a white edge. Style sheet colours. Original art, drawn from shapes here.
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


def outlined(shape, *face):
    """The family's edge: a white rim outside a thick ink line, round `shape`."""
    return stack((grow(shape, 13), WHITE), (grow(shape, 8), INK), *face)


ARROW = [(106, 64), (22, 22), (42, 64), (22, 106)]


def arrow(pen, at):
    pen.polygon(at(ARROW), fill=255)


def ready():
    # The hole keeps a veil of ink, so the white line also shows in front of a white wall.
    whole = mask(arrow)
    hole = ImageChops.invert(grow(ImageChops.invert(whole), 10))
    line = ImageChops.subtract(whole, hole)
    image = stack((grow(line, 7), INK), (line, WHITE))
    # as far in as the ink line reaches
    veil = ImageChops.subtract(hole, grow(line, 4))
    return Image.composite(Image.new("RGBA", image.size, INK + (110,)), image, veil)


def hit():
    whole = mask(arrow)
    lit = mask(lambda pen, at: pen.polygon(at([(106, 64), (22, 22), (42, 64)]), fill=255))
    return stack((grow(whole, 12), WHITE), (grow(whole, 7), INK), (whole, GREEN), (lit, LIGHT))


def cant():
    # The dark core leads, so it reads as blocked beside the green arrows.
    bar = mask(lambda pen, at: pen.rounded_rectangle([v for p in at([(20, 54), (108, 74)]) for v in p], 5 * SMOOTH, fill=255))
    whole = ImageChops.lighter(bar.rotate(45, Image.BICUBIC), bar.rotate(-45, Image.BICUBIC))
    return stack((grow(whole, 18), INK), (grow(whole, 13), WHITE), (grow(whole, 8), GREEN), (whole, INK))


def back():
    # A turn to the left: the head of an arrow on a tail bent down.
    def paint(pen, at):
        pen.polygon(at([(20, 58), (68, 27), (68, 89)]), fill=255)
        pen.rectangle([v for p in at([(66, 46), (72, 70)]) for v in p], fill=255)
        pen.arc([v for p in at([(34, 46), (106, 118)]) for v in p], 268, 361, fill=255, width=24 * SMOOTH)
        pen.rectangle([v for p in at([(82, 81), (106, 100)]) for v in p], fill=255)

    whole = mask(paint)
    return outlined(whole, (whole, GREEN))


def disc(radius):
    return mask(lambda pen, at: pen.ellipse([v for p in at([(64 - radius, 64 - radius), (64 + radius, 64 + radius)]) for v in p], fill=255))


def oval(pen, at, x, y, rx, ry):
    pen.ellipse([v for p in at([(x - rx, y - ry), (x + rx, y + ry)]) for v in p], fill=255)


def skull(drips, eye):
    """A round head on a jaw that drips: `drips` px long from left to right, eyes `eye` px wide and high."""

    def paint(pen, at):
        oval(pen, at, 64, 51, 40, 31)
        pen.rectangle([v for p in at([(38, 62), (90, 80)]) for v in p], fill=255)
        for x, long in zip((45, 64, 83), drips):
            pen.rounded_rectangle([v for p in at([(x - 7, 70), (x + 7, 84 + long)]) for v in p], 7 * SMOOTH, fill=255)

    def holes(pen, at):
        for x in (46, 82):
            oval(pen, at, x, 57, eye[0] / 2, eye[1] / 2)
        pen.polygon(at([(64, 68), (58, 78), (70, 78)]), fill=255)

    return mask(paint), mask(holes)


def cursed():
    # no disc: the bare skull has another outline than the ring of `immune`, also far away
    head, holes = skull((12, 23, 8), (23, 26))
    shine = mask(lambda pen, at: oval(pen, at, 46, 33, 12, 6)).rotate(18, Image.BICUBIC, center=(46 * SMOOTH, 33 * SMOOTH))
    return outlined(head, (head, GREEN), (ImageChops.multiply(head, shine), LIGHT), (holes, INK))


def immune():
    head, holes = (m.transform(m.size, Image.AFFINE, (1 / 0.95, 0, 0, 0, 1 / 0.95, -10 * SMOOTH), Image.BICUBIC) for m in skull((4, 9, 4), (19, 20)))
    head = ImageChops.multiply(ImageChops.offset(head, 13, 0), disc(45))
    holes = ImageChops.offset(holes, 13, 0)
    bar = mask(lambda pen, at: pen.rectangle([v for p in at([(0, 59), (128, 69)]) for v in p], fill=255)).rotate(50, Image.BICUBIC)
    bar = ImageChops.multiply(bar, disc(52))
    line = ImageChops.multiply(grow(bar, 3), disc(52))
    return stack(
        (disc(59), INK), (disc(54), WHITE), (disc(46), INK), (head, GREEN), (holes, INK), (line, INK), (bar, WHITE)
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
