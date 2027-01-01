"""Toasted on the "bonked by" card (#451): toasted.py's shop models as one sheet of flat pictures, which the game moves.

python tools/art/shop/toasted_card.py  ->  export/toasted/ToastedCard.png (1024 x 512, see-through) and, printed, the
cells for src/client/ui/Knockouts/KnockoutToast.luau: px on the sheet, then the middle and the size in studs, x to the
right and y up from the floor under the toaster's middle. Slice: from the middle of its own lower edge.

Every part is seen by the same camera, a little from the right and above. The toaster is cut in two along the slice:
Back goes behind it, Front before it. The window of the slice is open, the player's face is behind it in the game.
"""

import math

import numpy as np
from PIL import Image

import toasted as model

PX, SMOOTH, PAD = 110, 3, 3  # px per stud; drawn this much bigger; room round each picture, or the cells bleed
YAW, PITCH, AWAY = 8, 5, 16  # degrees, studs to the camera
WARM = (1, 0.7, 0.27)  # the heat at rest
SUN = np.array((-0.45, 0.75, 0.62)) / np.linalg.norm((-0.45, 0.75, 0.62))
VIEW = 5.0  # studs seen


def turn(axis, degrees):
    c, s = math.cos(math.radians(degrees)), math.sin(math.radians(degrees))
    return np.array({"x": ((1, 0, 0), (0, c, -s), (0, s, c)), "y": ((c, 0, s), (0, 1, 0), (-s, 0, c))}[axis])


def draw(parts, middle, wall=None):
    """The parts [(name, at, tint)] in a square picture VIEW studs wide round `middle`. `wall`: hides all behind this z."""
    size = round(VIEW * PX * SMOOTH)
    view = turn("x", PITCH) @ turn("y", -YAW)
    img, near = np.zeros((size, size, 3), np.float32), np.full((size, size), -np.inf, np.float32)
    shown = np.zeros((size, size), bool)
    shapes = []
    for name, at, tint in parts:
        p, n, colour, faces = model.PARTS[name](False).made()
        shapes.append((p + at, n, colour[:, :3] * tint, faces, True))
    if wall is not None:
        p = np.array([(x, y, wall) for x, y in ((-9, -9), (9, -9), (9, 9), (-9, 9))], float)
        shapes.append((p, np.tile((0.0, 0, 1), (4, 1)), np.ones((4, 3)), np.array(((0, 1, 2), (0, 2, 3))), False))
    for p, n, colour, faces, real in shapes:
        q = (p - middle) @ view.T
        k = AWAY / (AWAY - q[:, 2]) * size / VIEW
        x, y, depth = size / 2 + q[:, 0] * k, size / 2 - q[:, 1] * k, 1 / (AWAY - q[:, 2])
        light = np.where(colour.sum(1) < 0.4, 1, 0.84 + 0.3 * np.clip(n @ SUN, 0, 1))  # the ink has no light side
        for a, b, c in faces:
            area = (x[b] - x[a]) * (y[c] - y[a]) - (y[b] - y[a]) * (x[c] - x[a])
            x0, x1 = max(int(min(x[a], x[b], x[c])), 0), min(int(max(x[a], x[b], x[c])) + 2, size)
            y0, y1 = max(int(min(y[a], y[b], y[c])), 0), min(int(max(y[a], y[b], y[c])) + 2, size)
            if area >= -1e-6 or x0 >= x1 or y0 >= y1:
                continue
            px, py = np.arange(x0, x1) + 0.5, (np.arange(y0, y1) + 0.5)[:, None]
            u = ((x[b] - px) * (y[c] - py) - (y[b] - py) * (x[c] - px)) / area
            v = ((x[c] - px) * (y[a] - py) - (y[c] - py) * (x[a] - px)) / area
            t = 1 - u - v
            z, box = u * depth[a] + v * depth[b] + t * depth[c], np.s_[y0:y1, x0:x1]
            hit = (u >= 0) & (v >= 0) & (t >= 0) & (z > near[box])
            u, v, t = u[hit][:, None], v[hit][:, None], t[hit][:, None]
            lit = u * light[a] + v * light[b] + t * light[c]
            img[box][hit] = np.clip((u * colour[a] + v * colour[b] + t * colour[c]) * lit, 0, 1)
            near[box][hit], shown[box][hit] = z[hit], real
    rgba = np.dstack((img * shown[..., None], shown)).astype(np.float32)  # colour times alpha, or the edges go dark
    small = rgba.reshape(size // SMOOTH, SMOOTH, size // SMOOTH, SMOOTH, 4).mean((1, 3))
    small[..., :3] /= np.maximum(small[..., 3:], 1e-6)
    return Image.fromarray((small * 255).round().astype(np.uint8), "RGBA")


def main():
    plain, floor = (1, 1, 1), np.zeros(3)
    body = [("Toaster", floor, plain), ("Heat", floor, WARM)]
    middle = np.array((0, 1.0, 0))
    alone = lambda name, at: ([(name, np.array(at, float), plain)], np.array(at, float), None)
    pictures = {
        "Back": (body, middle, None),
        "Front": (body, middle, model.THICK / 2),
        "Lever": ([("Lever", floor, plain)], middle, None),
        "Goggles": alone("Goggles", model.GOGGLES_AT),
        "Laugh": alone("Laugh", model.LAUGH_AT),
        "Bite": alone("Bite", model.BITE_AT),
        "Slice": ([("Toast", floor, plain)], np.array((0, model.S / 2, 0)), None),
        "Crumb": alone("Crumb", (0, 0, 0)),
        "Puff": alone("Puff", (0, 0, 0)),
    }
    look = turn("x", PITCH) @ turn("y", -YAW)
    cut = {name: (draw(parts, at, wall), at) for name, (parts, at, wall) in pictures.items()}
    sheet, x, y, tall = Image.new("RGBA", (1024, 512)), 0, 0, 0
    for name, (im, at) in sorted(cut.items(), key=lambda item: -(item[1][0].getbbox()[3] - item[1][0].getbbox()[1])):
        box = im.getbbox()
        w, h = box[2] - box[0] + 2 * PAD, box[3] - box[1] + 2 * PAD
        if x + w > sheet.width:
            x, y, tall = 0, y + tall, 0
        assert y + h <= sheet.height
        sheet.paste(im.crop((box[0] - PAD, box[1] - PAD, box[2] + PAD, box[3] + PAD)), (x, y))
        seen = look @ (at - middle)  # where its camera looks, as the toaster's camera sees it
        k = AWAY / (AWAY - seen[2])
        mid = ((box[0] + box[2]) / 2 - im.width / 2) / PX, (im.height / 2 - (box[1] + box[3]) / 2) / PX
        if name == "Slice":
            at_x, at_y = mid[0], mid[1] + model.S / 2
        elif name in ("Crumb", "Puff"):
            at_x, at_y = 0, 0
        else:
            at_x, at_y = mid[0] + seen[0] * k, mid[1] + seen[1] * k + middle[1]
        print(f"\t{name} = cell({x}, {y}, {w}, {h}, {at_x:.3f}, {at_y:.3f}),")
        x, tall = x + w, max(tall, h)
    model.OUT.mkdir(parents=True, exist_ok=True)
    sheet.save(model.OUT / "ToastedCard.png")
    slot = look @ (np.array(model.TOAST_AT) - middle)
    print(f"the slot: {slot[0]:.3f}, {slot[1] + middle[1]:.3f}")


if __name__ == "__main__":
    main()
