"""Microwave Kitchen final art (I-100, task 4): every mesh and where it stands. Run through build.py.

Positions come from plan/layout.py; nothing here moves cover, pads, storm centres or hooks. Loose bits keep 1.2 studs from every bot
link (check_kit.py); marks on the floor stay at or under 0.07."""
import math, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, 'plan')]
from layout import ALCOVE, COVER, PLATE, SPAWNS, TO  # noqa: E402
from kit_lib import hx  # noqa: E402
from kit_bake import Item, Place  # noqa: E402
import kit_cover, kit_ground, kit_microwave, kit_room  # noqa: E402

# Neon sends about fifteen times its colour to the camera (kit_bake.LOOK_FIT), so these are much darker than what you see in the game: warm
# lamp light, apricot coils, pale blue windows. A bright value turns pure white with a wide halo, as on the graybox.
NEON = dict(MicrowaveLamp='#8E7D5D', MicrowaveWindow='#8E7D5D', ToasterGlow='#8C4F44', FridgeLight='#6F8088', CabinetLight='#8A7E66', WindowSky='#7A8C92', PendantBulb='#96865F')
BUILD = {**kit_cover.COVER_MESH, **kit_microwave.PARTS, **kit_room.PARTS, **kit_ground.PARTS}
C = {c['name']: c for c in COVER}
P = Place


def items(only=None):
    out = []

    def put(name, places=None, group='Dressing', **k):
        if only and name not in only:
            return
        m = BUILD[name]().triangulate()
        if group == 'Room' and name not in NEON:
            kit_room.far(m)
        out.append(Item(name, m, places, group, neon=hx(NEON[name]) if name in NEON else None, **k))
    # ---- cover, one mesh in its box
    for c in COVER:
        if c['name'] in kit_cover.COVER_MESH:
            put(c['name'], [P(c['cx'], c['cz'], c['yaw'], c['y0'])], 'Cover', cover=c['name'])
    put('MicrowaveBody', group='Microwave', cover='Microwave', refine=(.10, 2.2, 1))
    for n in ('MicrowaveLamp', 'MicrowaveWindow'):
        put(n, group='Microwave', cast=False)
    put('MicrowaveTray', group='Microwave'), put('MicrowaveTowel', group='Microwave', cast=False)
    put('Plate', [P(PLATE['cx'], PLATE['cz'])], 'Plate', cast=False, refine=(.07, 1.2, 2))
    put('Toaster', [P(TO['cx'], TO['cz'])], 'Toaster', cover='Toaster')
    put('ToasterGlow', [P(TO['cx'], TO['cz'])], 'Toaster', cast=False)
    put('ToasterTray', [P(TO['tray'][0], TO['tray'][1])], 'Toaster', cast=False)
    d = C['Fridge_Door']
    put('FridgeDoor', [P(d['cx'], d['cz'], 0)], 'Fridge', cover='Fridge_Door', refine=(.09, 1.8, 2))
    put('FridgeRoom', group='Fridge', cast=False), put('FridgeLight', group='Fridge', cast=False), put('ColdLine', group='Fridge', cast=False)
    # ---- floor
    for n in ('FloorNW', 'FloorSW', 'FloorE', 'FloorN', 'FloorS'):
        put(n, group='Ground', cast=False, refine=(.055, 1.8, 3), lit=.168)
    put('CavityFloor', group='Ground', cast=False, refine=(.05, 1.5, 3))
    put('Cloth', [P(*kit_ground.CLOTH)], 'Ground', cast=False, refine=(.05, 1.5, 3), lit=.168)
    # ---- walls: 13 columns north, 10 east; larder fronts on the shaded west wall
    tiles = {n: [] for n in ('TileA', 'TileB', 'TileC')}
    for i in range(13):
        tiles['TileC' if i in (3, 9) else 'TileA' if i % 2 else 'TileB'].append(P(-60 + 10 * i, -50))
    for i in range(10):
        tiles['TileC' if i in (2, 7) else 'TileA' if i % 2 else 'TileB'].append(P(65, -45 + 10 * i, 90))
    for n, pl in tiles.items():
        put(n, pl, 'Walls', cast=False, solo='ground', refine=(.08, 3, 1))
    put('TileCap', [P(-52 + 26 * i, -50) for i in range(5)] + [P(65, -36.25 + 26 * i, 90) for i in range(4)], 'Walls', cast=False, solo=True)
    w = ALCOVE['z0'] - 3
    put('LarderA', [P(-65, z, -90) for z in (w - 7.73, w - 38.57, 43.13)], 'Walls', cast=False, solo='ground')
    put('LarderB', [P(-65, z, -90) for z in (w - 23.15, 27.71)], 'Walls', cast=False, solo='ground')
    put('LarderTop', [P(-65, ALCOVE['z0'] + 8.47, -90)], 'Walls', cast=False, solo=True), put('Drawing', [P(-64.62, -11, -90, 10.6)], 'Walls', cast=False, solo=True)
    put('Cabinet', [P(-52 + 26 * i, -50) for i in range(5)] + [P(-65, -21.0 + 26.02 * i, -90) for i in range(3)], 'Walls', cast=False, solo=True)
    put('CabinetLight', [P(-52 + 26 * i, -50) for i in range(5)], 'Walls', cast=False)
    put('PotShelf', [P(65, 5.2, 90)], 'Walls', cast=False, refine=(.12, 3, 1))
    put('Utensils', [P(-26, -49.7)], 'Walls', cast=False), put('Pans', [P(64.7, -16, 90)], 'Walls', cast=False)
    put('HangingCloth', [P(-54, -49.7), P(64.7, 24, 90)], 'Walls', cast=False, solo=True)
    put('BlownPanel', [P(52.6, -49.7)], 'Walls', cast=False), put('Socket', [P(39.4, -49.67)], 'Walls', cast=False)
    put('GuardRail', [P(-48.24 + 32.27 * i, 50) for i in range(4)], 'Guard', solo='ground'), put('GuardPost', [P(x, 50) for x in (-62.9, -32.1, .16, 32.43, 63.28)], 'Guard', solo='ground')
    # ---- the kitchen behind the glass
    wx = (-235, -95, 45)
    put('RoomBox', group='Room', cast=False, ao=0), put('RoomUnits', group='Room', cast=False, refine=(.12, 8, 1)), put('RoomTable', group='Room', cast=False, refine=(.12, 6, 1))
    put('WindowFrame', [P(x, 328, 0) for x in wx], 'Room', cast=False, solo=True, ao=.35, refine=(.3, 9, 0)), put('WindowSky', [P(x, 328, 0) for x in wx], 'Room', cast=False)
    put('Plant', [P(-139, 297, 20, .3, s=1.3), P(-47, 299, 140, .3, s=.85), P(198, 298, 250, .3, s=1.35)], 'Room', cast=False, solo=True)
    put('RoomChair', [P(-118, 250, 0, -89.7), P(-60, 251, 5, -89.7), P(-2, 249, -4, -89.7)], 'Room', cast=False, solo=True)
    lamps = [P(x, z, 0, 180, s=1.35) for x, z in ((-150, 190), (30, 190), (190, 230), (-240, 130))]
    put('Pendant', lamps, 'Room', cast=False, solo=True), put('PendantBulb', lamps, 'Room', cast=False)
    put('PotRack', [P(-60, 200, 0, 180, s=.72)], 'Room', cast=False, solo=True), put('Pictures', [P(264, 329, 0, 128, s=.8), P(-309, 118, 90, 78)], 'Room', cast=False, solo=True)
    put('RoomFridge', [P(269.5, 296, 0, -89.7)], 'Room', cast=False, solo=True), put('RoomShelf', [P(170, 329, 0, 62), P(-309, 220, 90, 40)], 'Room', cast=False, solo=True, refine=(.15, 6, 1))
    put('RoomClock', [P(170, 329, 0, 142, s=.8)], 'Room', cast=False), put('RoomDoor', [P(309, 170, 90, -90)], 'Room', cast=False)
    # ---- loose bits
    for name, pl in LOOSE.items():
        put(name, [P(*q) for q in pl], 'Loose', solo='ground', cast=True, refine=(.12, .6, 1))
    return out


# x, z, yaw. Each spot is the nearest legal one to where the picture wanted it: 1.2 from bot links, off pads, plate, tray and cold line.
LOOSE = dict(
    PopcornA=[(-1.1, -34.06, 20), (28.85, -20.5, 60), (10.08, 34.23, 200), (59.95, -17.0, 10), (-43.25, -20.92, 40), (28.33, 34.26, 120), (-49.18, 39.33, 10)],
    PopcornB=[(0.73, -18.64, 40), (8.56, -11.07, 0), (10.39, 42.07, 60), (38.46, 12.11, 100), (-16.13, 28.55, 20), (62.58, -28.81, 45), (32.74, 47.58, 0)],
    PopcornC=[(22.49, -12.35, 60), (-12.0, 12.2, 90), (46.86, -13.45, 10), (-52.05, -19.63, 0), (1.37, -42.35, 90)],
    PopcornClump=[(-22.36, -27.18, 0), (27.23, -27.99, 110), (-38.96, -19.34, 40), (39.11, -4.26, 200)],
    Kernels=[(-16.52, -34.35, 40), (-29.48, -13.2, 135), (15.63, 20.44, 335), (3.48, -37.65, 60)],
    BottleCap=[(42.58, 38.04, 20), (-22.5, 10.5, 80)],
    Button=[(-39.05, -11.7, 0), (57.0, 25.0, 30)],
    CutterStar=[(-53.5, -23.83, 135)],
    CutterHeart=[(-44.15, -16.71, 45)],
    Dough=[(-58.04, -17.04, 85)],
    Teaspoon=[(42.58, 47.2, 4)],
    Fork=[(-40.0, 34.5, 10, 0, 0, 0, .86)],
    Bubbles=[(13.06, 39.2, 110)],
    CookieBits=[(-51.0, 46.6, 0), (-48.15, 12.4, 75), (27.15, 45.6, 0)],
    CarrotBits=[(58.44, -19.94, 340), (41.0, -36.8, 130)],
    TeaBag=[(12.62, 44.73, 110)])
