# The food launcher of Cafeteria Clash (#156): a crate with a big spring, a dish for the jelly and two pull levers, the
# floor plate, the collar round it and the mark on its landing spot. Headless:
#   blender -b --factory-startup --python tools/map-meshes/cafeteria_clash/launcher.py -- <out dir>
# Writes <out dir>/cafeteria_map_launcher.glb, one mesh each: CafeLauncherBase, CafeLauncherArm, CafeLauncherPlate,
# CafeLauncherPlateTrim, CafeLauncherTargetMark. Stops with an error when a check fails. place_launchers.luau puts them
# on the map.
# Built with the Backyard kit's helpers: Roblox axes in every call (x east, y up, z south, studs), front = -Z, origin on
# the floor in the middle, flat sRGB vertex colours. The numbers place_launchers.luau repeats are marked PLACE.
import sys, os, math
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [os.path.join(HERE, '..'), os.path.join(HERE, '..', 'grandmas_backyard')]
sys.argv.append('nothing')  # kit2.py builds the props named here as soon as it is imported: none
import bmesh
from mathutils import Vector, Matrix
import kit as K, kit2 as K2, glb
from kit2 import Build, loft, lathe2, sweep_rings, obox

for name, h in (('Cream', 'F3E3C3'),):
    if name not in K.PAL: K.PAL[name] = h; K.NAMES.append(name); K.RGB.append(K.hx(h))
COLOURS = {'Cream', 'Slate', 'Butter', 'Sky', 'Steel', 'Ink'}  # no pink: on this map pink means "this hurts"
PI = math.pi; Y = Vector((0, 1, 0))

HINGE_Y = 0.8      # PLACE: the levers turn round the x axis at this height
LEAN = 25          # degrees the resting levers lean toward the landing, so the dish shows from the side; the game pulls them 50 back
CRANK = 50         # LauncherFx.CRANK_DEGREES
KNOB_X = 2.95
TOP = 3.0          # the jelly's underside: the top of the launcher part in 03_Hooks
INK_EDGE = 0.06    # the black outline: the same shape this much bigger and inside out, so only its far side shows, like the jelly's
PLATE_R = 3.0      # Config.FoodLauncher.PlateRadius
PLATE_H = 0.5      # thick, so no gap shows under it when it rises 0.3
TRIM_TOP = 0.14
MARK_H = 0.14      # PLACE: half of it lies in the rug

def octagon(h, c, y, g=0.0):
    h += g; c += g * 0.4
    return [(x, y, z) for x, z in ((h, -h + c), (h, h - c), (h - c, h), (-h + c, h), (-h, h - c), (-h, -h + c), (-h + c, -h), (h - c, -h))]

def xcyl(p, x0, x1, y, r, col, caps, inward=False, smooth=False):
    loft(p, [[(x, y + r * math.cos(2 * PI * i / 12), r * math.sin(2 * PI * i / 12)) for i in range(12)] for x in (x0, x1)], col, caps=caps,
         inward=inward, smooth=smooth)

def slab(p, pts, y0, y1, col):
    """A flat shape, pts = [(x, z)], from y0 to y1; its underside is open because nobody sees it."""
    loft(p, [[(x, y, z) for x, z in pts] for y in (y0, y1)], col, caps=(None, col))

def base():
    b = Build('CafeLauncherBase')
    rows = [(0.0, 0.05, 'Ink'), (0.2, 0.05, 'Ink'), (0.2, 0.0, 'Slate'), (1.15, 0.0, 'Ink'), (1.15, 0.05, 'Ink'), (1.27, 0.05, 'Ink'), (1.27, -0.02, 'Slate'),
            (1.3, -0.06, 'Slate')]
    loft(b.piece('Crate'), [octagon(1.0, 0.26, y, g) for y, g, _ in rows], lambda k, i: rows[k][2], caps=(None, 'Slate'))
    panels, arrows = b.piece('Panels'), b.piece('Arrows')
    for side in (-1, 1):                                       # front and back: "this goes up", without a word
        n = Vector((0, 0, side)); t = n.cross(Y)
        obox(panels, tuple(n + Y * 0.72), t, Y, n, 1.24, 0.82, 0.08, 'Ink')
        obox(panels, tuple(n + Y * 0.72), t, Y, n, 1.1, 0.68, 0.16, 'Cream')
        shape = [(-0.27, 0.70), (0.0, 0.98), (0.27, 0.70), (0.1, 0.70), (0.1, 0.46), (-0.1, 0.46), (-0.1, 0.70)]
        loft(arrows, [[tuple(t * u + Y * v + n * d) for u, v in shape] for d in (1.06, 1.12)], 'Ink', caps=(None, 'Ink'))
    lathe2(b.piece('Core'), 0, 0, [(0.8, 1.28), (0.8, 2.7)], 16, 'Ink')
    # Closed coils, tilted a little: a spiral shows a cut end and is lopsided. Their outlines touch neither each other nor
    # the crate or the dish, or slivers show.
    for i, y in enumerate((1.545, 1.945, 2.345)):
        half = [math.radians(a) for a in range(-90, 91, 45)]
        coil = [(0.94 + 0.12 * math.cos(a), 0.12 * math.sin(a)) for a in half] + [(0.79, 0.12)]
        edge = [(0.79, -0.18), (0.94, -0.18), (1.1, -0.1), (1.1, 0.1), (0.94, 0.18), (0.79, 0.18)]
        tilt = Matrix.Rotation(math.radians(3), 3, 'X')
        for name, rows, n, ink in (('Coil', coil, 16, False), ('CoilInk', edge, 16, True)):
            rings = [[tuple(tilt @ Vector(q) + Y * y) for q in K2.hring(0, h, 0, r, r, n)] for r, h in rows]
            loft(b.piece(f'{name}{i}'), rings, 'Ink' if ink else 'Steel', inward=ink, smooth=True)
    lathe2(b.piece('Dish'), 0, 0, [(0.78, 2.62), (1.28, 2.68), (1.35, 2.73), (1.35, 2.89), (1.29, 2.95), (1.14, 2.95), (1.06, 2.95), (1.06, 2.86)], 18,
           ['Cream', 'Cream', 'Cream', 'Cream', 'Butter', 'Ink', 'Ink'], caps=(None, 'Ink'))
    edge = [(0.78, 2.55), (1.3, 2.61), (1.42, 2.7), (1.42, 2.93), (1.33, TOP)]
    loft(b.piece('DishInk'), [K2.hring(0, y, 0, r, r, 18) for r, y in edge], 'Ink', inward=True)
    return b

def arm():
    """Drawn upright, then leaned forward into the pose the levers rest in. A black cuff closes every joint."""
    b = Build('CafeLauncherArm')
    bar = [(1.38, 0.8, 0.27), (1.43, 1.3, 0.25), (1.66, 1.85, 0.23), (2.2, 2.4, 0.21), (2.68, 2.92, 0.195), (2.91, 3.55, 0.18), (KNOB_X, 4.6, 0.17)]
    knob = [(0.34, 4.56), (0.58, 4.72), (0.68, 4.98), (0.62, 5.26), (0.38, 5.46)]
    for s, side in ((-1, 'L'), (1, 'R')):
        xcyl(b.piece('Hub' + side), s * 0.98, s * 1.84, HINGE_Y, 0.36, 'Sky', (None, 'Sky'), smooth=True)
        xcyl(b.piece('HubInk' + side), s * 0.98, s * (1.84 + INK_EDGE), HINGE_Y, 0.36 + INK_EDGE, 'Ink', (None, 'Ink'), inward=True)
        xcyl(b.piece('Bolt' + side), s * 1.82, s * 1.88, HINGE_Y, 0.17, 'Ink', (None, 'Ink'))
        for name, g, cols in (('', 0.0, ('Sky', 'Butter')), ('Ink', INK_EDGE, ('Ink', 'Ink'))):
            rings, _ = sweep_rings([(s * x, y, 0) for x, y, _ in bar], [r + g for _, _, r in bar], 8, (0, 0, 1))
            loft(b.piece('Bar' + name + side), rings, cols[0], inward=g > 0, smooth=True)
            mid = (knob[0][1] + knob[-1][1]) / 2
            loft(b.piece('Knob' + name + side), [K2.hring(s * KNOB_X, y + g * (1 if y > mid else -1), 0, r + g, r + g, 14, 0.0) for r, y in knob],
                 cols[1], caps=(cols[1], cols[1]), inward=g > 0, smooth=True)
        for x, y0, y1, r in ((1.42, 1.05, 1.27, 0.33), (KNOB_X, 4.42, 4.6, 0.27)):
            loft(b.piece(f'Cuff{y0}{side}'), [K2.hring(s * x, y, 0, r, r, 12) for y in (y0, y1)], 'Ink', caps=('Ink', 'Ink'))
    turn = Matrix.Translation((0, 0, HINGE_Y)) @ Matrix.Rotation(math.radians(-LEAN), 4, 'X') @ Matrix.Translation((0, 0, -HINGE_Y))
    for p in b.pieces.values(): bmesh.ops.transform(p.bm, matrix=turn, verts=p.bm.verts)  # Blender axes: +y = front
    return b

def plate():
    """What you step on. White with a black rim: the part's pink shines through the white, and the game darkens it while
    the launcher reloads; black stays black.
    When it is down its edge is still above the lamps' light pools, whose top lies 0.036 over the floor."""
    b = Build('CafeLauncherPlate')
    lathe2(b.piece('Plate'), 0, 0, [(PLATE_R, 0.0), (PLATE_R, PLATE_H - 0.06), (PLATE_R - 0.01, PLATE_H), (PLATE_R - 0.07, PLATE_H)], 32, ['White', 'Ink', 'Ink'],
           caps=(None, 'White'))
    return b

def plate_trim():
    """A low collar with a flat black line on both sides (on a slope, black shines brown in the map's light). Its inner
    edge has the plate's own 32 corners and reaches 0.02 into it, so no floor shows between them, and its foot leans in,
    out of the light pools. Nothing lies on the plate, so the code can sink and raise it. The arrows say: step in."""
    b = Build('CafeLauncherPlateTrim'); r = PLATE_R + 0.76; lip = PLATE_R + 0.1
    lathe2(b.piece('Collar'), 0, 0, [(r - 0.06, 0.0), (r + 0.06, TRIM_TOP - 0.04), (r - 0.06, TRIM_TOP - 0.04), (r - 0.1, TRIM_TOP), (lip, TRIM_TOP),
                                     (PLATE_R - 0.02, TRIM_TOP), (PLATE_R - 0.02, 0.0)], 32, ['Ink', 'Ink', 'Slate', 'Slate', 'Ink', 'Ink'])
    arrows = b.piece('Arrows'); r0, r1 = lip + 0.06, r - 0.2
    for i in range(8):
        a = 2 * PI * (i + 0.5) / 8; ox, oz = math.cos(a), math.sin(a)
        pts = [(-0.46, r1), (0.0, r0 + 0.19), (0.46, r1), (0.46, r1 - 0.2), (0.0, r0), (-0.46, r1 - 0.2)]  # (along the rim, out)
        slab(arrows, [(ox * v - oz * u, oz * v + ox * u) for u, v in pts], TRIM_TOP - 0.01, TRIM_TOP + 0.035, 'Butter')
    return b

def target_mark():
    """Eight dashes in a ring, 5 across, and a diamond, each on a black edge like the floor splats of this map: small and
    blue, so nobody takes it for the pink danger ring. The edge leans in below: the rug's lilac tiles are 0.07 higher
    than the cream floor between them, and an upright edge looks thicker over the cream."""
    b = Build('CafeLauncherTargetMark')
    def dash(i, g):
        ro, ri, e = 2.42 + g, 1.9 - g, g / 2.16; a0, a1 = 2 * PI * (i + 0.2) / 8 - e, 2 * PI * (i + 0.8) / 8 + e
        arc = [a0 + (a1 - a0) * j / 3 for j in range(4)]
        return [(ro * math.cos(q), ro * math.sin(q)) for q in arc] + [(ri * math.cos(q), ri * math.sin(q)) for q in reversed(arc)]
    def diamond(g): d = 0.66 + g * 1.414; return [(d, 0), (0, d), (-d, 0), (0, -d)]
    for name, low, foot, g, top, col in (('Edge', 0.0, -0.06, 0.08, MARK_H - 0.035, 'Ink'), ('Mark', MARK_H - 0.05, 0.0, 0.0, MARK_H, 'Sky')):
        p = b.piece(name)
        for shape in [lambda g, i=i: dash(i, g) for i in range(8)] + [diamond]:
            loft(p, [[(x, low, z) for x, z in shape(foot)], [(x, top, z) for x, z in shape(g)]], col, caps=(None, col))
    return b

def arrays(b):
    """The finished mesh. Black gets its light from below only: lit from above it shines brown on this map."""
    m = K2.merged(b).pieces[b.name].arrays(); ink = K.NAMES.index('Ink'); m['N'].append((0.0, -1.0, 0.0))
    m['NI'] = [len(m['N']) - 1 if c == ink else n for c, n in zip(m['CI'], m['NI'])]
    return m

# ------------------------------------------------------------------ checks
def points(b):
    """Roblox points on a build: corners, edge middles and face middles."""
    for p in b.pieces.values():
        for q in [v.co for v in p.bm.verts] + [(e.verts[0].co + e.verts[1].co) / 2 for e in p.bm.edges] + [f.calc_center_median() for f in p.bm.faces]:
            yield Vector((q.x, q.z, -q.y))

def check(b, a, plate, trim, mark):
    assert {K.NAMES[f[p.col]] for p in plate.pieces.values() for f in p.bm.faces} == {'White', 'Ink'}, 'the plate must be white and black'
    for x in (b, a, trim, mark):
        used = {K.NAMES[f[p.col]] for p in x.pieces.values() for f in p.bm.faces}
        assert used <= COLOURS, f'{x.name}: colours outside the palette: {used - COLOURS}'
    assert max(b.tris, a.tris) <= 2000, f'a mesh is over 2,000 triangles: {b.tris} and {a.tris}'
    ys = [q.y for q in points(b)]
    assert abs(min(ys)) < 1e-4 and abs(max(ys) - TOP) < 1e-4, f'the crate runs from {min(ys)} to {max(ys)}, the jelly needs 0 to {TOP}'
    # The jelly while it is pressed, from LauncherGooModel's WIND_UP: its widest up to each part of the wind-up, and at most
    # 0.22 further back. Its mesh is 3.5 % wider than its part. The levers must stay outside it all the way.
    widest = ((0.29, 3.55), (0.59, 3.95), (0.82, 4.2), (1.0, 4.45))
    hinge = Vector((0, HINGE_Y, 0)); inner = low = 99.0
    for k in range(51):
        turn = Matrix.Rotation(math.radians(CRANK * k / 50), 3, 'X')       # +x: the top moves back, to +z
        turned = [turn @ (q - hinge) + hinge for q in points(a)]; low = min(low, min(q.y for q in turned))
        radius = next(w for end, w in widest if k / 50 <= end) * 1.035 / 2
        room = min(math.hypot(q.x, q.z - 0.22) for q in turned if q.y > TOP) - radius
        assert room > 0, f'at {k / 50:.2f} of the wind-up a lever is {-room:.2f} inside the jelly'
        inner = min(inner, room)
    assert max(points(a), key=lambda q: q.y).z < -0.5, 'the resting levers must lean toward the landing (-z)'
    assert low > 0.3, f'a lever dips to {low:.2f}'
    return inner

parts = [base(), arm(), plate(), plate_trim(), target_mark()]
for b in parts: b.finish()
inner = check(*parts)
path = os.path.join(K.OUT, 'cafeteria_map_launcher.glb')
glb.write_glb(path, [(b.name, arrays(b)) for b in parts])
for b in parts: print(f'{b.name}: {b.tris} triangles, size {b.size}, centre {b.centre}')  # PLACE: the centre of the arm
print(f'levers stay {inner:.2f} outside the pressed jelly, wrote {path}')
