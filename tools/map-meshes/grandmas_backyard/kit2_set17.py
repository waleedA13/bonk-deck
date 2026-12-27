# Grandma's Backyard kit 2, set 17: the four playable pieces of #101 as models (#368) (trampoline, sprinkler, gnome turret).
#   blender -b --factory-startup --python tools/map-meshes/grandmas_backyard/kit2_set17.py -- <out dir> [--render]
#       builds and checks the set 17 meshes and, with --render, writes qa17/<view>.jpg
#   ... kit2_set17.py -- <upload dir> --export17 [--render]
#       also writes grandmas_backyard_map_meshes_17.glb and manifest_17.json
# Looks picked by the owner on 2026-12-26: classic trampoline, pot whale, flowerpot gnome.
# The parts are split the way the pieces' scripts want them (HANDOFF section 6, the Interactive row; #101 and #102):
#   TrampolineFrame + TrampolineMat    the mat is the highest point and its own mesh, with 0.5 studs free under it to dip
#   SprinklerWhale                     its box is centred on the blowhole, because the ring is drawn round the box middle
#   GnomeTurretBase + GnomeTurretBody  the body turns about its box middle, so that is the pot's axis; front = -Z
#   GnomeTurretPlateTrim               stone rim and footprints; the pink plate itself is a plain part, its colour pulses
# Earlier modules are not changed: set 16 is loaded as a module. Roblox axes in every call (x east, y up, z south,
# studs), origin at bottom centre, flat sRGB vertex colours, no random module.
import bpy, sys, os, json, math, importlib.util
from mathutils import Vector
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.dont_write_bytecode = True
_spec = importlib.util.spec_from_file_location('kit2_set16', os.path.join(HERE, 'kit2_set16.py'))
S16 = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(S16)
K2 = S16.K2; K = S16.K
B, ci, R3, Build = K2.B, K2.ci, S16.R3, K2.Build
loft, hring, lathe2, sweep, oval, obox, oprism = K2.loft, K2.hring, K2.lathe2, K2.sweep, K2.oval, K2.obox, K2.oprism

ARGV = K.argv; OUT = K.OUT; RENDER = '--render' in ARGV; EXPORT17 = '--export17' in ARGV
QA = os.path.join(OUT, 'qa17')
pi = math.pi; X = Vector((1, 0, 0)); Y = Vector((0, 1, 0)); Z = Vector((0, 0, 1))
FRF = 1.5 * pi - pi / 10                                                    # a flat side of a ten-sided ring faces -Z

MAT_TOP = 1.04; MAT_R = 3.0; DIP = 0.5                                      # studs
PLATE_R = 2.3; PLATE_TOP = 0.11; TRIM_R = 2.5                               # the pink part and the stone rim round it
NOZZLE = (2.1, -1.55)                                                       # y and z of the cannon's mouth

# =============================================================== helpers
def star(k, r0, r1, a0=0.0):
    return [((r1 if i % 2 == 0 else r0) * math.cos(a0 + pi * i / k), (r1 if i % 2 == 0 else r0) * math.sin(a0 + pi * i / k)) for i in range(2 * k)]

def flat_faces(p, y, polys):
    """Flat faces side by side at one height, facing up: polys = [(points (x, z), colour)]. Nothing overlaps."""
    t = p._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
    for pts, col in polys:
        f = t.faces.new([t.verts.new(B((x, y, z))) for x, z in pts]); f[c] = ci(col); f[s] = 0
        f.normal_update()
        if R3(f.normal)[1] < 0: f.normal_flip()
    p._merge(t)

def slab(p, y, pts, col, th):
    loft(p, [[(x, y - th, z) for x, z in pts], [(x, y, z) for x, z in pts]], col, caps=(None, col))

def seat(p, start, way):
    """Where a ray meets piece p, and the surface normal there (Roblox axes)."""
    bm = p.bm; bm.normal_update(); tree = BVHTree.FromBMesh(bm)
    o = B(start); d = (B(tuple(Vector(start) + Vector(way))) - o).normalized()
    loc, nrm, _, _ = tree.ray_cast(o, d); assert loc is not None, (start, way)
    if nrm.dot(d) > 0: nrm = -nrm
    return Vector(R3(loc)), Vector(R3(nrm))

def badge(p, at, n, outline, th, col, sink=0.03):
    """A flat shape lying on a surface: at, normal n, outline (right, up)."""
    t = n.cross(Y).normalized(); oprism(p, at - n * sink, t, t.cross(n), n, outline, th + sink, col)

# =============================================================== trampoline
def trampoline_frame():
    """Striped pad sloping down from the mat, steel ring, springs and six feet. Nothing is higher than the mat."""
    b = Build('GrandmasBackyardTrampolineFrame'); n = 48; third = lambda i: (i // 3) % 2
    lathe = [(3.06, 1.0), (3.5, 0.97), (3.9, 0.84), (4.0, 0.7), (3.97, 0.58), (3.8, 0.55)]
    loft(b.piece('Pad'), [hring(0, y, 0, r, r, n) for r, y in lathe],
         lambda k, i: ('LavS' if k > 2 else 'Lav') if third(i) else ('DaisyS' if k > 2 else 'Daisy'))
    w = b.piece('Well')                                                     # what shows when the mat dips
    loft(w, [hring(0, y, 0, 3.06, 3.06, n) for y in (1.0, 0.36)], 'SlateD', inward=True)
    lathe2(w, 0, 0, [(3.06, 0.36), (3.8, 0.55)], n, 'SlateD')
    flat_faces(b.piece('Shade'), 0.04, [([(3.6 * math.cos(2 * pi * i / 24), 3.6 * math.sin(2 * pi * i / 24)) for i in range(24)], 'SageD')])
    f = b.piece('Frame'); f.torus(3.72, 0.13, 0, 0.44, 0, ('SteelL', 'Steel', 'SteelS'), seg=48, sides=6)
    for i in range(6):
        a = 2 * pi * (i + 0.5) / 6; c, s = math.cos(a), math.sin(a)
        f.limb((3.72 * c, 0.37, 3.72 * s), (3.72 * c, 0.07, 3.72 * s), 0.11, 0.15, 'SlateD', sides=8)
        lathe2(f, 3.72 * c, 3.72 * s, [(0.24, 0.0), (0.24, 0.08), (0.17, 0.12)], 8, 'SlateD', caps=(None, 'SlateD'))
    return b

def trampoline_mat():
    """The mat, all one flat face set: a light star and ring laid into the dark cloth, so nothing sits on it."""
    b = Build('GrandmasBackyardTrampolineMat'); n = 40; p = b.piece('Mat'); y = MAT_TOP
    ring = lambda r: [(r * math.cos(2 * pi * i / n - pi / 2), r * math.sin(2 * pi * i / n - pi / 2)) for i in range(n)]
    st = star(5, 0.66, 1.55, -pi / 2); R = [ring(r) for r in (2.2, 2.42, MAT_R)]; polys = []
    for i in range(10):
        j = (i + 1) % 10
        polys.append(([(0.0, 0.0), st[i], st[j]], 'SkyL'))
        polys.append(([st[i], st[j]] + [R[0][(4 * i + k) % n] for k in (4, 3, 2, 1, 0)], 'S16CasingS'))
    for k, col in ((0, 'SkyL'), (1, 'S16CasingS')):
        polys += [([R[k][i], R[k][(i + 1) % n], R[k + 1][(i + 1) % n], R[k + 1][i]], col) for i in range(n)]
    flat_faces(p, y, polys)
    loft(p, [[(x, h, z) for x, z in R[2]] for h in (y - 0.08, y)], 'S16DoorSeam', caps=('S16DoorSeam', None))
    return b

# =============================================================== sprinkler
def sprinkler_whale():
    """A glazed pot whale in a coil of garden hose: the water comes out of its brass blowhole. Faces -Z."""
    b = Build('GrandmasBackyardSprinklerWhale'); p = b.piece('Body'); n = 16
    # z, half width, half height, middle height
    st = [(-1.5, 0.2, 0.17, 0.6), (-1.44, 0.42, 0.35, 0.61), (-1.28, 0.66, 0.54, 0.65), (-1.0, 0.88, 0.74, 0.76), (-0.5, 1.02, 0.88, 0.86), (0.0, 1.0, 0.88, 0.88),
          (0.45, 0.82, 0.74, 0.82), (0.85, 0.52, 0.5, 0.8), (1.15, 0.3, 0.29, 0.98), (1.32, 0.19, 0.17, 1.24), (1.38, 0.13, 0.1, 1.42)]
    rings = [[(rx * math.cos(2 * pi * i / n), max(0.04, cy + ry * math.sin(2 * pi * i / n)), z) for i in range(n)] for z, rx, ry, cy in st]
    loft(p, rings, lambda k, i: 'Daisy' if 9 <= i <= 14 and k < 8 else ('Sky' if 1 <= i <= 6 else 'SkyS'), caps=('Sky', 'Sky'), smooth=True)
    f = b.piece('Fins')
    for sx in (-1, 1):
        tail = [(0.0, 1.4, 1.5), (0.0, 1.38, 1.14), (0.42, 1.44, 1.16), (0.8, 1.54, 1.34), (1.02, 1.64, 1.68), (0.5, 1.5, 1.62)]
        loft(f, [[(sx * x, y + d, z) for x, y, z in tail] for d in (0.0, 0.13)], 'SkyS', caps=('SkyS', 'Sky'))
        fin = [(0.86, 0.52, -0.5), (0.9, 0.52, 0.05), (1.42, 0.34, 0.42), (1.5, 0.32, 0.12)]
        loft(f, [[(sx * x, y + d, z) for x, y, z in fin] for d in (0.0, 0.12)], 'SkyS', caps=('SkyS', 'Sky'))
    e = b.piece('Face')
    for sx in (-1, 1):
        at, nn = seat(p, (sx * 2.2, 1.0, -2.2), (-sx * 1.6, -0.08, 1.15)); badge(e, at, nn, oval(0.14, 0.18, 10), 0.03, 'Ink')
        up = nn.cross(Y).normalized().cross(nn); badge(e, at + up * 0.07 + nn * 0.03, nn, oval(0.05, 0.06, 6), 0.03, 'White', sink=0.0)
        at, nn = seat(p, (sx * 2.2, 0.68, -2.4), (-sx * 1.6, 0.0, 1.25)); badge(e, at, nn, oval(0.15, 0.09, 8), 0.03, 'Blush')
    smile = []
    for a in (-52, -36, -18, 0, 18, 36, 52):
        q = math.radians(a); at, nn = seat(p, (2.6 * math.sin(q), 0.55 + (a / 52) ** 2 * 0.14, -1.0 - 2.6 * math.cos(q)), (-math.sin(q), 0, math.cos(q))); smile.append(tuple(at + nn * 0.01))
    e.tube(smile, 0.03, 'S16HoseD', sides=5)
    h = b.piece('Blowhole'); lathe2(h, 0, 0, [(0.38, 1.5), (0.42, 1.8), (0.4, 1.86), (0.3, 1.92), (0.22, 1.92), (0.2, 1.82)], 12, ['BambooS', 'Bamboo', 'Bamboo', 'HoneyL', 'BambooD'], caps=(None, 'Ink'))
    # hose: one and a half turns on the lawn, the inner end up into the tail; the outer turn is closed so the box is square
    c = b.piece('Hose'); c.torus(1.75, 0.12, 0, 0.12, 0, ('S16Hose', 'S16HoseM', 'S16HoseD'), seg=28, sides=6)
    pts = [(1.73 * math.cos(a), 0.2 + 0.13 * min(1, i / 3), 1.73 * math.sin(a)) for i, a in enumerate([math.radians(d) for d in range(-70, 71, 20)])]
    pts += [(0.32, 0.36, 1.5), (0.1, 0.62, 1.26), (0.0, 0.82, 1.0)]
    c.tube(pts, 0.11, 'S16HoseM', sides=6)
    return b

# =============================================================== gnome turret
def gnome_base():
    b = Build('GrandmasBackyardGnomeTurretBase'); p = b.piece('Base')
    lathe2(p, 0, 0, [(1.3, 0.0), (1.3, 0.16), (1.2, 0.24)], 16, ['PlinthStoneS', 'PlinthStoneL'], caps=(None, 'PlinthStone'))
    lathe2(b.piece('Bearing'), 0, 0, [(0.97, 0.2), (0.97, 0.36)], 16, 'SteelS', caps=(None, 'SteelL'))
    return b

def gnome_body():
    """A gnome in a flowerpot: teacup helmet, goggles, a foam cannon over the rim and a foam tank clamped behind."""
    b = Build('GrandmasBackyardGnomeTurretBody'); p = b.piece('Pot')
    lathe2(p, 0, 0, [(0.84, 0.36), (1.12, 1.45), (1.26, 1.45), (1.3, 1.52), (1.3, 1.84), (1.25, 1.9), (1.14, 1.9), (1.08, 1.62)], 16,
           ['Terra', 'TerraS', 'TerraL', 'TerraL', 'TerraL', 'TerraL', 'TerraS'], caps=('TerraS', 'Soil'))
    for i in range(6):
        a = 2 * pi * (i + 0.5) / 6; at, nn = seat(p, (3 * math.cos(a), 0.94, 3 * math.sin(a)), (-math.cos(a), 0, -math.sin(a)))
        badge(p, at, nn, [(q[1], q[0]) for q in star(5, 0.12, 0.25)], 0.04, 'Daisy', sink=0.06)
    t = b.piece('Tunic')
    loft(t, [hring(0, y, 0.1, rx, rz, 10, FRF) for rx, rz, y in ((0.75, 0.68, 1.58), (0.7, 0.62, 1.95), (0.48, 0.44, 2.24))],
         lambda k, i: 'LavS' if i in (2, 7) else 'Lav', caps=(None, 'Lav'))
    ny, nz = NOZZLE; g = b.piece('Cannon'); a = Vector((0, 2.0, -0.5)); e = Vector((0, ny, nz + 0.1)); d = (e - a).normalized(); L = (e - a).length
    sweep(g, [tuple(a + d * L * q) for q in (0.0, 0.3, 0.6, 1.0)], [0.34, 0.33, 0.32, 0.31], lambda k, i: 'Berry' if k == 1 else 'Daisy', sides=12, up=(1, 0, 0))
    sweep(g, [tuple(e + d * q) for q in (-0.2, -0.04, 0.08)], [0.42, 0.49, 0.45], lambda k, i: ('Berry', 'BerryL')[k], sides=12, up=(1, 0, 0))
    sweep(g, [tuple(e + d * q) for q in (0.05, 0.115)], [0.31, 0.31], 'BerryD', sides=12, up=(1, 0, 0))      # the dark bore
    front = max(v.co.y for v in g.bm.verts)                                # Blender y = -z: how far the mouth sticks out
    obox(g, tuple(a + d * 0.42 - Y * 0.32), X, Y, Z, 0.24, 0.3, 0.34, 'SlateD')
    for sx, nm in ((-1, 'ArmL'), (1, 'ArmR')):
        r = b.piece(nm); s = Vector((sx * 0.55, 2.05, 0.05)); el = Vector((sx * 0.94, 2.08, -0.36)); w = Vector((sx * 0.56, 2.06, -0.82)); q = (w - el).normalized()
        sweep(r, [tuple(s), tuple(el), tuple(w)], [0.21, 0.2, 0.17], lambda k, i: 'LavS' if i in (4, 5, 6) else 'Lav', sides=8, up=(0.1, 0.2, 1))
        sweep(r, [tuple(w - q * 0.02), tuple(w + q * 0.1)], [0.21, 0.21], 'Daisy', sides=8, up=(0.1, 0.2, 1)); r.blob(0.17, 0.17, 0.17, *(w + q * 0.2), 'Skin', sub=1)
    cy, cz, hr = 2.7, 0.1, 0.58; hd = b.piece('Head')
    loft(hd, [hring(0, cy + y, cz, rr, rr, 10, 1.5 * pi) for rr, y in ((0.7 * hr, -0.42), (0.95 * hr, -0.22), (1.03 * hr, 0.0), (0.98 * hr, 0.2))],
         lambda k, i: 'Blush' if k == 1 and i in (1, 9) else 'Skin', caps=(None, 'Skin'))
    fc = b.piece('Face'); fc.blob(0.2, 0.15, 0.18, 0, cy - 0.06, cz - hr - 0.1, 'SkinS', sub=1)
    for sx in (-1, 1):
        sweep(fc, [(sx * 0.03, cy - 0.17, cz - hr - 0.06), (sx * 0.24, cy - 0.22, cz - hr - 0.06), (sx * 0.5, cy - 0.13, cz - hr + 0.14)], [0.09, 0.11, 0.02], 'Daisy', sides=6, up=(0, 0, 1))
        c = Vector((sx * 0.24, cy + 0.13, cz - hr)); nn = Vector((sx * 0.25, 0.05, -1)).normalized(); u = nn.cross(Y).normalized(); v = u.cross(nn)
        oprism(fc, c - nn * 0.12, u, v, nn, oval(0.235, 0.215, 10), 0.2, 'SteelL', side='SlateD')
        oprism(fc, c + nn * 0.06, u, v, nn, oval(0.165, 0.15, 10), 0.06, 'SkyL'); oprism(fc, c + nn * 0.1, u, v, nn, oval(0.065, 0.08, 6), 0.05, 'Ink')
    bd = b.piece('Beard')
    for j in range(-3, 4):
        th = math.radians(j * 21); ln = (0.44, 0.4, 0.32, 0.22)[abs(j)]; s, c = math.sin(th), math.cos(th)
        root = Vector((0.5 * s, 2.47, 0.05 - 0.5 * c)); out = Vector((s, 0, -c)); lat = Vector((c, 0, s)); tip = root - Y * ln + out * 0.12
        sweep(bd, [tuple(q) for q in (root + Y * 0.1 - out * 0.1, root.lerp(tip, 0.25) + out * 0.1, root.lerp(tip, 0.6) + out * 0.1, tip)],
              [(0.13, 0.16), (0.18, 0.21), (0.15, 0.18), (0.07, 0.09)], (lambda k, i, j=j: ('Ivory', 'DaisyS')[i % 2] if j % 2 else 'Daisy'), sides=6, up=tuple(lat))
    h = b.piece('Teacup')                                                   # upside down: the saucer foot is the top
    lathe2(h, 0, 0.12, [(0.62, 2.9), (0.75, 2.86), (0.77, 2.92), (0.67, 3.16), (0.44, 3.36), (0.3, 3.39), (0.3, 3.47)], 14,
           ['TeaBlueS', 'Daisy', 'TeaBlueL', 'TeaBlueL', 'TeaBlue', 'Daisy'], caps=('TeaBlueS', 'Daisy'))
    h.tube([(0.64, 3.14, 0.12), (0.98, 3.2, 0.12), (1.04, 3.05, 0.12), (0.96, 2.94, 0.12), (0.7, 2.96, 0.12)], 0.07, 'TeaBlue', sides=6)
    # the tank's back is as far behind the pot's axis as the mouth is in front: the body turns about its box middle
    r = 0.36; z = front - r; k = b.piece('Tank')
    lathe2(k, 0, z, [(r * 0.75, 1.92), (r, 2.04), (r, 2.3), (r, 2.56), (r, 2.8), (r * 0.5, 2.96)], 12, ['BerryS', 'Berry', 'Daisy', 'Berry', 'BerryL'], caps=('BerryS', 'BerryL'))
    lathe2(k, 0, z, [(0.1, 2.93), (0.1, 3.06), (0.17, 3.07), (0.17, 3.16)], 8, 'SteelS', caps=(None, 'SteelL'))
    obox(k, (0, 1.88, z - 0.02), X, Y, Z, 0.3, 0.16, 0.5, 'SlateD'); obox(k, (0, 1.72, 1.4), X, Y, Z, 0.3, 0.36, 0.14, 'SlateD')
    k.tube([(0.1, 3.1, z), (0.5, 3.0, 1.0), (0.86, 2.62, 0.62), (0.95, 2.36, 0.2), (0.72, 2.34, -0.35), (0.22, 2.2, -0.72)], 0.08, 'SlateD', sides=6)
    return b

def plate_trim():
    """Goes round and on the pink plate part (radius PLATE_R, top at PLATE_TOP): a stone rim and two footprints."""
    b = Build('GrandmasBackyardGnomeTurretPlateTrim'); p = b.piece('Rim')
    lathe2(p, 0, 0, [(TRIM_R, 0.0), (TRIM_R, 0.04), (TRIM_R - 0.06, 0.07), (PLATE_R - 0.02, 0.07)], 24, ['PlinthStoneS', 'PlinthStoneL', 'PlinthStoneL'])
    q = b.piece('Feet')
    for sx in (-1, 1):
        for pts in ([(-0.22, 0.12), (-0.28, -0.42), (-0.17, -0.84), (0.17, -0.84), (0.28, -0.42), (0.22, 0.12)], [(-0.2, 0.28), (0.2, 0.28), (0.2, 0.5), (0.1, 0.64), (-0.1, 0.64), (-0.2, 0.5)]):
            slab(q, PLATE_TOP + 0.035, [(sx * 0.46 + u, v) for u, v in pts], 'BerryL', 0.05)
    return b

for _n, _h in (('S16Hose', 'B49AE6'), ('S16HoseM', 'A387DB'), ('S16HoseD', '6774AE')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

BUILDERS = {'TrampolineFrame': trampoline_frame, 'TrampolineMat': trampoline_mat, 'SprinklerWhale': sprinkler_whale,
            'GnomeTurretBase': gnome_base, 'GnomeTurretBody': gnome_body, 'GnomeTurretPlateTrim': plate_trim}
# the pieces' spots (HANDOFF section 6, Week2Reserved); gnome and plate share one 8-stud circle
SPOT = {'Trampoline_A': (-24.0, -5.0), 'Trampoline_B': (25.0, 6.0), 'Sprinkler': (0.0, 15.0), 'GnomeTurret': (-36.0, -4.0)}
GNOME_DX = -2.35; PLATE_DX = 1.5

# =============================================================== checks
def check(name, b):
    """Returns (problems, numbers). Sizes are the rules the pieces' scripts measure by."""
    bad = []; lo, hi = b.lo, b.hi; top = hi.z; low = lo.z; cx, _, cz = b.centre
    reach = max(math.hypot(v.co.x, v.co.y) for p in b.pieces.values() for v in p.bm.verts)
    def want(ok, what):
        if not ok: bad.append(what)
    res = S16.nearest_reserved(b); want(res[0] >= 70, f'colour near a reserved one {res}')
    pairs = S16.pair_faces(b, 0.02); want(not pairs, f'{len(pairs)} faces nearly in one plane: {pairs[:3]}')
    want(b.tris < 12000, 'over 12,000 triangles'); want(abs(cx) < 0.01 and abs(cz) < 0.01, f'box middle off the axis: {cx}, {cz}')
    if name in ('TrampolineFrame', 'TrampolineMat', 'SprinklerWhale'): want(reach <= 4.001, f'reaches {reach:.2f}, over the 8-stud circle')
    if name == 'TrampolineFrame':
        want(top <= MAT_TOP - 0.03, f'top {top:.3f} is not under the mat'); want(abs(hi.x - lo.x - 8) < 0.05, 'not 8 across')
        inside = [v.co.z for p in b.pieces.values() for v in p.bm.verts if math.hypot(v.co.x, v.co.y) < MAT_R]
        inside += [0.04]; want(max(inside) <= MAT_TOP - 0.08 - DIP, f'something under the mat at {max(inside):.2f}')
    if name == 'TrampolineMat': want(abs(top - MAT_TOP) < 1e-4 and MAT_TOP - low <= 0.081, 'mat height')
    if name.startswith('GnomeTurretB'): want(top <= 3.5, f'{top:.3f} tall, over 3.5')
    if name == 'GnomeTurretBody': want(reach + abs(GNOME_DX) <= 4.0, f'turning, it reaches {reach + abs(GNOME_DX):.2f} from its spot')
    if name == 'GnomeTurretBase': want(reach + TRIM_R <= PLATE_DX - GNOME_DX, 'the plate rim runs into the base')
    if name == 'GnomeTurretPlateTrim': want(PLATE_DX + reach <= 4.001 and top <= 0.16, f'plate rim reaches {PLATE_DX + reach:.2f}, top {top:.2f}')
    if name in ('TrampolineFrame', 'SprinklerWhale', 'GnomeTurretBase', 'GnomeTurretPlateTrim'): want(abs(low) < 0.005, f'base at {low:.3f}, not on the floor')
    return bad, {'nearest_reserved': res, 'reach': round(reach, 3), 'bottom': round(low, 3), 'top': round(top, 3), 'near_pairs': len(pairs)}

def shots(done):
    K2.setup_render(); S16.QA = QA; S16.set_look(S16.SKY, S16.LAWN); L = S16.LSW
    plate = Build('Plate'); lathe2(plate.piece('Plate'), 0, 0, [(PLATE_R, 0.0), (PLATE_R, PLATE_TOP)], 32, 'Berry', caps=(None, 'Berry')); plate.finish()
    pv = lambda b, at: S16.placed(b, at, name=b.name)
    tr = [pv(done['TrampolineFrame'], (0, 0, 0)), pv(done['TrampolineMat'], (0, 0, 0))]; dip = [tr[0], pv(done['TrampolineMat'], (0, -DIP, 0))]
    S16.render16(tr, [('tramp_front', (-7, 5.5, 8), (0, 0.5, 0), 40, S16.RES, L), ('tramp_low', (-7.5, 1.6, 6), (0, 0.6, 0), 45, S16.RES, L)])
    S16.render16(dip, [('tramp_dip', (-5.5, 5.5, 6.5), (0, 0.5, 0), 40, S16.RES, L)])
    S16.render16([pv(done['SprinklerWhale'], (0, 0, 0))], [('whale_front', (-3.2, 2.8, -4.2), (0, 0.8, 0), 45, S16.RES, (0.45, -0.75, 0.6)),
                 ('whale_side', (5.2, 2.4, 0.6), (0, 0.8, 0), 45, S16.RES, (-0.6, -0.75, 0.1)), ('whale_back', (2.6, 3.4, 4.6), (0, 0.8, 0), 45, S16.RES, (-0.45, -0.75, -0.5))])
    g = [pv(done['GnomeTurretBase'], (0, 0, 0)), pv(done['GnomeTurretBody'], (0, 0, 0)), pv(done['GnomeTurretPlateTrim'], (3.85, 0, 0)), pv(plate, (3.85, 0, 0))]
    S16.render16(g, [('gnome_front', (-1.6, 4.4, -8.2), (0.8, 1.6, 0), 45, S16.RES, (0.35, -0.75, 0.6)), ('gnome_side', (-7, 3.4, 0.8), (0, 1.75, 0), 50, S16.RES, (0.6, -0.75, 0.1)),
                     ('gnome_back', (3.0, 4.6, 7.0), (0.6, 1.7, 0), 45, S16.RES, (-0.35, -0.75, -0.6)), ('gnome_plate', (3.85, 6.5, 4.5), (3.0, 0.4, 0), 40, S16.RES, L)])

def run():
    done = {}; bad = False; manifest = {'set': 17, 'meshes': []}; items = []
    for name, fn in BUILDERS.items():
        b = fn(); b.finish(); done[name] = b; problems, nums = check(name, b); bad = bad or bool(problems)
        print(f'S17 {name}: {b.tris} tris, size {b.size}, centre {b.centre}, {nums}', 'OK' if not problems else 'FAIL')
        for q in problems: print('   FAIL', name, q)
        m = K2.merged(b); items.append((m.name, m.pieces[m.name].arrays()))
        manifest['meshes'].append({'name': m.name, 'triangles': m.tris, 'size': m.size, 'centre_from_origin': m.centre, 'checks': nums})
    print('S17 total', sum(b.tris for b in done.values()), 'tris')
    if RENDER: shots(done)
    if EXPORT17:
        assert not bad, 'a set 17 check failed: nothing written'
        import glb
        path = os.path.join(OUT, 'grandmas_backyard_map_meshes_17.glb'); glb.write_glb(path, items)
        manifest.update({'glb': os.path.basename(path), 'glb_bytes': os.path.getsize(path), 'total_triangles': sum(b.tris for b in done.values()), 'spots': SPOT,
                         'gnome': {'gnome_dx': GNOME_DX, 'plate_dx': PLATE_DX, 'plate_radius': PLATE_R, 'plate_top': PLATE_TOP}, 'mat_top': MAT_TOP})
        json.dump(manifest, open(os.path.join(OUT, 'manifest_17.json'), 'w'), indent=1); print('S17 export', manifest['glb_bytes'], 'bytes')
    print('KIT2 set17', 'PROBLEMS FOUND' if bad else 'ok')
    if bad: sys.exit(1)

if __name__ == '__main__':
    run()
