"""Shared numbers for the pack machine: textures.py (plain Python) and build.py (Blender) both read them.

Everything is in pixels of source/model_sheet.png, per view. 100 px = 1 stud.
"""

FRONT_X0 = 0      # sheet x of the front view
SIDE_X0 = 780     # sheet x of the side view (the machine's front is on the right)
BACK_X0 = 1044
FLOOR_Y = 632     # bottom of the feet, same in every view

# Cabinet rings, top to bottom: (y, left, front-left, front-right, right, side front x, side back x)
RINGS = [
    (140, 55, 61, 373, 377, 173, 52),
    (192, 18, 62, 376, 393, 216, 15),
    (290, 48, 75, 357, 363, 208, 42),
    (368, 56, 72, 356, 361, 202, 46),
    (415, 28, 50, 366, 386, 214, 55),
    (480, 47, 68, 352, 358, 210, 42),
    (553, 25, 58, 350, 375, 207, 22),
]
BASE_FRONT = [(17, 552), (380, 552), (382, 603), (13, 603)]
BASE_SIDE = [(14, 552), (240, 552), (245, 603), (13, 603)]
FEET_FRONT = [((31, 96), (34, 90)), ((301, 363), (306, 359))]  # (top x range), (bottom x range)
FEET_SIDE = [((26, 79), (29, 73)), ((185, 237), (190, 233))]

WINDOW = (88, 211, 345, 374)          # x0, y0, x1, y1 of the hole
WINDOW_WALL = (101, 230, 333, 370)    # the part of the art used for the back wall
TRAY = [(109, 477), (302, 477), (318, 539), (92, 539)]
TRAY_FRAME = [(99, 466), (314, 466), (334, 555), (77, 555)]
PACK_X = (131, 187, 243, 299)         # the four hanging packs
PACK_SX, PACK_Y, RAIL_Y = 165, 312, 244   # their depth, their middle, and the rail they hang from
PACK_SCALE = 0.2
SHINE = [[(90, 270), (90, 258), (134, 213), (146, 213)], [(322, 372), (343, 351), (343, 372)]]
BUTTON = (143, 391, 284, 455)
MARQUEE = [(111, 93), (366, 53), (340, 187), (83, 189)]
BULBS = [(122, 107), (167, 97), (211, 86), (257, 78), (301, 71), (344, 66), (338, 99), (331, 133),
         (321, 165), (265, 168), (221, 170), (177, 172), (136, 174), (99, 175), (109, 139)]

# Where each crop lands: name -> (source crop x0, y0, x1, y1), (atlas x, y), scale
CABINET_SIZE = (1024, 1024)
CABINET = {
    "front": ((8, 132, 398, 640), (0, 0), 1.55),
    "side": ((8, 132, 252, 640), (620, 0), 1.55),
    "back": ((0, 132, 395, 640), (0, 800), 0.44),
    "wall": (WINDOW_WALL, (184, 800), 1.5),
}
# Flat inked swatches, name -> atlas rect
CABINET_SWATCH = {
    "mint_side": (548, 800, 100, 100), "mint_floor": (548, 912, 100, 100), "mint_top": (660, 800, 100, 100),
    "tray_side": (660, 912, 100, 100), "tray_floor": (772, 800, 100, 100), "tray_back": (772, 912, 100, 100),
    "teal": (884, 800, 130, 100), "pink": (884, 912, 130, 100),
}
DETAIL_SIZE = (1024, 512)
DETAIL = {
    "marquee": ((76, 46, 374, 196), (0, 0), 2.2),
    "button": (BUTTON, (0, 350), 2.2),
}
DETAIL_SWATCH = {
    "straw": (680, 0, 330, 240), "pink": (680, 260, 150, 110), "bulb": (850, 260, 60, 60), "gold": (850, 340, 110, 80),
    "ink": (680, 390, 60, 60), "rail": (760, 390, 60, 60), "shine": (950, 440, 50, 50),
}
PACK_SIZE = (1024, 1024)
PACK = {"front": ((376, 664, 642, 1062), (2, 0), 1.9), "back": ((806, 664, 1072, 1062), (514, 0), 1.9)}


def uv(layout, size, name, x, y):
    """Source pixel (view coordinates) to a UV with v up."""
    (x0, y0, _, _), (ax, ay), s = layout[name]
    return (ax + (x - x0) * s) / size[0], 1 - (ay + (y - y0) * s) / size[1]


def swatch_uv(layout, size, name, u, v):
    """u, v in 0..1 inside a swatch, kept 4 px off its edge."""
    x, y, w, h = layout[name]
    return (x + 4 + u * (w - 8)) / size[0], 1 - (y + 4 + v * (h - 8)) / size[1]
