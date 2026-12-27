"""Microwave Kitchen (I-100): the one layout data file. Every check and the build read this.
Roblox space: X east, Y up, Z south, 1 unit = 1 stud = 1 cm of kitchen. Floor top y = 0. 0 degrees = north (-Z), 90 = east.
yaw = degrees the piece is turned, clockwise seen from above (0 = sx along X, sz along Z)."""
import math

X0, X1, Z0, Z1 = -65.0, 65.0, -50.0, 50.0
EYE, EYE_LOW = 4.7, 8.2
FOV_V, ASPECT = 70.0, 16 / 9

COVER = []
def add(name, area, cx, cz, sx, sy, sz, kind, shape='box', yaw=0.0, y0=0.0, real='', becomes='', group=None, col='enamel'):
    COVER.append(dict(name=name, area=area, cx=cx, cz=cz, sx=sx, sy=sy, sz=sz, kind=kind, shape=shape, yaw=yaw, y0=y0,
                      real=real, becomes=becomes, group=group or name, col=col))

def hinged(hx, hz, length, thick, deg):
    """A door panel: hinge at (hx, hz), running out at compass angle deg. Returns centre and yaw (sx = length)."""
    r = math.radians(deg); dx, dz = math.sin(r), -math.cos(r)
    return hx + dx * length / 2, hz + dz * length / 2, deg - 90.0

# ---- Microwave (hero): a straight tunnel north to south. Its front faces south, its blown-out back faces north ----------
MW = dict(cx=9, cz=6.5, front='south', x0=-9.5, x1=36.5, z0=-10.5, z1=23.5, wall_x=-8, controls_x=30.5, side=-1, roof0=22.0, roof1=32.0)
CAV = (-6.5, 24.5, -10.5, 23.5)   # open floor inside: x0, x1, z0, z1
MOUTHS = (('north', (-6.5, -10.5), (24.5, -10.5), (0, -1)), ('south', (-6.5, 23.5), (24.5, 23.5), (0, 1)))
PLATE = dict(cx=9, cz=6.5, r=12.5, y=0.15, rpm=4)
add('Microwave_Wall', 'Microwave', -8, 6.5, 3, 32, 34, 'Full', group='Microwave')
add('Microwave_Controls', 'Microwave', 30.5, 6.5, 12, 32, 34, 'Full', group='Microwave')
add('Microwave_Roof', 'Microwave', 13.5, 6.5, 46, 10, 34, 'Roof', y0=22, group='Microwave')

# ---- Fridge: built into the west wall, so its room is an alcove past x = -65 and its door stands out into the map ---
# blast = the cold zone (x0, x1, z0, z1): the room and 20 studs of floor in front of it
FR = dict(z=9.0, front=-65.0, back=-74.0, inw=18.0, inh=24.0, blast=(-74.0, -45.0, 0.0, 18.0), door=1)
add('Fridge_Door', 'Fridge corner', -54.0, FR['z'] + 12.5 * FR['door'], 22, 32, 3, 'Full', group='Fridge')
ALCOVE = dict(x0=-74.0, x1=-65.0, z0=FR['z'] - 9, z1=FR['z'] + 9)

# ---- Toaster: against the north wall, throws through the microwave's north mouth onto the plate -----------------------------
TO = dict(cx=19, cz=-41.5, tray=(19.5, -28.0), trayw=8.0, target=(PLATE['cx'], PLATE['cz']), rise=14.0)
LANDINGS = [(PLATE['cx'] + dx, PLATE['cz'] + dz) for dx, dz in ((0, 0), (6, 0), (-6, 0), (0, 6), (0, -6))]   # first free one is used
add('Toaster', 'Toast', 19, -41.5, 27, 19, 17, 'Full')

# ---- Cover --------------------------------------------------------------------------------------------------------
add('Tins', 'Breakfast', 50.5, 16.5, 8, 10, 16, 'Full', yaw=6)
add('PopcornBag', 'Baking', -32, -35.78, 12, 10, 28, 'Full', yaw=-2)
add('Loaf', 'West lane', -32, 23.5, 11, 10, 18, 'Full', yaw=14)
add('MilkCarton', 'West lane', -21.75, -5.25, 10, 10, 23, 'Full', yaw=2)
add('TeaBox', 'South edge', 19.5, 42.92, 9, 10, 14, 'Full', yaw=-1)
add('CerealBox', 'South edge', -16, 40.68, 8, 33, 18, 'Full', yaw=5)
add('BowlStack', 'Breakfast', 57.5, -8, 15, 10, 15, 'Full', shape='cyl')
add('JamJar', 'Baking', -6, -21.25, 11, 12.2, 11, 'Full', shape='cyl')   # low, so pad 2 sees the microwave over it; it keeps pads 2 and 5 apart
add('SaltShaker', 'Breakfast', 60.5, 33, 9, 10, 9, 'Full', shape='cyl')
add('SaltShakerWest', 'Fridge corner', -36.75, -1.25, 9, 10, 9, 'Full', shape='cyl')

add('Sponge', 'South edge', 0, 36, 11, 2.5, 7, 'Low', yaw=4)
add('Butter', 'Breakfast', 36, 34.25, 10, 3.5, 7, 'Low', yaw=74)
add('TunaTin', 'Fridge corner', -55.5, -6.5, 8.5, 3.5, 8.5, 'Low', shape='cyl')
add('CookieStack', 'Fridge corner', -53, 6.5, 7, 3.5, 7, 'Low', shape='cyl')
add('RollingPin', 'Baking', -48.5, -27.5, 26, 3.5, 3.5, 'Low', yaw=89)
add('Brownie', 'South edge', -40.5, 47, 10, 3, 6, 'Low', yaw=0)
add('ChoppingBoard', 'Toast', 46, -25, 20, 2.5, 14, 'Low', yaw=-45)
add('SugarCubes', 'Baking', -10.5, -37, 7, 3.5, 7, 'Low', yaw=0)
add('PopcornDrift', 'Toast', 8.25, -22, 7, 3, 7, 'Low', shape='cyl')

SPAWNS = [  # index, x, z, facing
    (1, -59, -28, 136), (2, -4, -45, 193), (3, 56.5, -35, 206), (4, 54, 44, 276), (5, -4, 45, 22), (6, -59, 44, 99)]
# the main menu's camera (MenuCamera): eye and target. Within 64 studs of the centre, so it is always streamed in
MENU_CAMERA = ((36, 24, 45), (2, 11, -4))
STORMS = [('StormCenter_Main', -43, 8.5, True), ('StormCenter_E', 45.5, -3.5, False), ('StormCenter_SW', -18, 15, False)]

# ---- Interactive pieces (placed and tagged here, scripted in #244) ---------------------------------------------------
KINDS = dict(plate='SpinningPlate', toaster='Toaster', fridge='FridgeDoor')
BARRIER_TOP = 40.0
BLOCKED = ('Toaster', 'JamJar')   # tops nobody may stand on: an invisible part fills the air over them, up to BARRIER_TOP
MAX_JUMP_RISE, BASE_JUMP, WALK, GRAVITY = 18.0, 7.2, 16.0, 196.2

# ---- Look -----------------------------------------------------------------------------------------------------------
LOOK = dict(ClockTime=14.0, GeographicLatitude=50.0)
def sun_dir(ct=None, lat=None):
    """Roblox sun: the day circle, tilted by 23.5 minus the latitude. Checked against two sun readings in the Backyard note."""
    ct = LOOK['ClockTime'] if ct is None else ct; lat = LOOK['GeographicLatitude'] if lat is None else lat
    a = 2 * math.pi * ct / 24; s = (math.sin(a), -math.cos(a), 0.0); t = math.radians(23.5 - lat)
    return (s[0] * math.cos(t), s[1] * math.cos(t), s[2] * math.cos(t) - math.sin(t))
