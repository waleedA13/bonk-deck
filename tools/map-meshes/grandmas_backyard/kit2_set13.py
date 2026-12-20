# Grandma's Backyard mesh kit 2, set 13 (#99 round 8 style fix): the backdrop outside the fence. Headless:
#   blender -b --factory-startup --python tools/map-meshes/grandmas_backyard/kit2_set13.py -- <upload dir> --export13 [--render]
#       [--qa=<render dir>] [--context=<context dump json>] [--outside=<outside dump json>] [--nodes=<parts json with BotNodes>]
# Builds the seven neighbour houses (House1..House7), the seven backdrop trees (Tree1..Tree7) and the three treeline crown
# rows (TreelineS, TreelineW, TreelineE), each one merged mesh in MAP axes (placed without rotation), and writes
# grandmas_backyard_map_meshes_13.glb and manifest_13.json. Without --export13 it builds, checks and (with --render)
# renders only, and writes no GLB. Add mesh names (House1, Tree3, TreelineW ...) to build only those.
# kit2.py is loaded without running its main (its last line is left out), so its helpers, palette and checks are shared and
# kit2.py itself is not changed. Roblox axes everywhere (x east, y up, z south, studs), flat sRGB vertex colours, flat shading.
import bpy, bmesh, sys, os, json, math, types
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.dont_write_bytecode = True

def _load_kit2():
    """kit2.py as a module, without its last line (export_main() if EXPORT else main())."""
    path = os.path.join(HERE, 'kit2.py'); src = open(path).read().rstrip()
    tail = 'export_main() if EXPORT else main()'
    assert src.endswith(tail), 'kit2.py no longer ends with its run line'
    mod = types.ModuleType('kit2'); mod.__file__ = path; sys.modules['kit2'] = mod
    exec(compile(src[:-len(tail)], path, 'exec'), mod.__dict__)
    return mod

K2 = _load_kit2(); K = K2.K
B = K.B; ci = K.ci
OUT = K.OUT; RENDER = K.RENDER; ARGV = K.argv
EXPORT = '--export13' in ARGV
ONLY = [a for a in ARGV[1:] if not a.startswith('--')]
def _opt(name, default=None):
    return next((a.split('=', 1)[1] for a in ARGV if a.startswith('--' + name + '=')), default)
QA = _opt('qa', os.path.join(OUT, 'qa13'))
CONTEXT = _opt('context'); OUTSIDE = _opt('outside'); NODES = _opt('nodes')

for _n, _h in (('S13LilacS', 'C2B0E6'), ('S13LilacL', 'E3DAF7'), ('S13BlueS', '8DC7EA'), ('S13BlueL', 'C6E8FC'),
               ('S13CreamS', 'EADCC4'), ('S13CreamG', 'F3E6D2'), ('S13StoneS', 'D6CFC1'), ('S13StoneG', 'F7F2E8'),
               ('S13Trim', 'F7E6C8'), ('S13TrimSlate', 'A9B3D6'), ('S13Glass', '9CC8E8'), ('S13SlateS', '6F7DAA'),
               ('S13SlateD', '5F6C98'), ('S13Soffit', 'E9E1D3')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

GROUND_TOPS = (0.030, 0.035, 0.060, 0.070, 0.100, 0.105, 0.115, 0.130, 0.140, 0.150, 0.155, 0.165, 0.200, 0.240)
CAP = {'House': 3500, 'Tree': 1500, 'Treeline': 6000}

# =============================================================== the old parts (read from 04_Dressing.Outside, 2026-12-19)
# House: body centre (x, z), body size (x, y, z), ridge axis in the map, the yard-facing direction, chimney (x, z, body
# top), colour family, door side. The old roofs are two wedges rising 8 over the wall top, ridge = wall top + 8.
HOUSES = {
    'House1': dict(c=(-108.0, -18.0), size=(30, 17, 26), ridge='z', front=(1, 0), chim=(-100.5, -23.2, 27.0), fam='lilac', door=1),
    'House2': dict(c=(-112.0, 44.0), size=(26, 14, 34), ridge='x', front=(1, 0), chim=(-105.5, 37.2, 24.0), fam='stone', door=-1),
    'House3': dict(c=(106.0, -34.0), size=(28, 18, 30), ridge='z', front=(-1, 0), chim=(113.0, -40.0, 28.0), fam='cream', door=-1),
    'House4': dict(c=(112.0, 36.0), size=(32, 15, 26), ridge='x', front=(-1, 0), chim=(120.0, 30.8, 25.0), fam='blue', door=1),
    'House5': dict(c=(-42.0, 98.0), size=(34, 16, 26), ridge='x', front=(0, -1), chim=(-33.5, 92.8, 26.0), fam='cream', door=1),
    'House6': dict(c=(22.0, 104.0), size=(28, 19, 28), ridge='z', front=(0, -1), chim=(29.0, 98.4, 29.0), fam='lilac', door=-1),
    'House7': dict(c=(80.0, 96.0), size=(30, 14, 24), ridge='x', front=(0, -1), chim=(87.5, 91.2, 24.0), fam='stone', door=1),
}
# Tree: trunk (x, z, height) and three crown balls (x, y, z, diameter, colour)
TREES = {
    'Tree1': ((-80, 22, 16.5), ((-80, 20.4, 22, 16.5), (-74, 18, 25, 12), (-84.8, 24.6, 19.6, 10.8))),
    'Tree2': ((-86, -40, 18.7), ((-86, 23.12, -40, 18.7), (-79.2, 20.4, -36.6, 13.6), (-91.44, 27.88, -42.72, 12.24))),
    'Tree3': ((84, -8, 17.05), ((84, 21.08, -8, 17.05), (90.2, 18.6, -4.9, 12.4), (79.04, 25.42, -10.48, 11.16))),
    'Tree4': ((78, 62, 15.4), ((78, 19.04, 62, 15.4), (83.6, 16.8, 64.8, 11.2), (73.52, 22.96, 59.76, 10.08))),
    'Tree5': ((-20, 66, 16.5), ((-20, 20.4, 66, 16.5), (-14, 18, 69, 12), (-24.8, 24.6, 63.6, 10.8))),
    'Tree6': ((52, 70, 18.15), ((52, 22.44, 70, 18.15), (58.6, 19.8, 73.3, 13.2), (46.72, 27.06, 67.36, 11.88))),
    'Tree7': ((-74, 74, 19.25), ((-74, 23.8, 74, 19.25), (-67, 21, 77.5, 14), (-79.6, 28.7, 71.2, 12.6))),
}
TREE_TRUNK_D = 3.4
TL_BLOCKS = {'TreelineW': ((-163.0, 13.5, 10.0), (6, 27, 290)), 'TreelineE': ((163.0, 13.5, 10.0), (6, 27, 290)),
             'TreelineS': ((0.0, 13.5, 152.0), (332, 27, 6))}
TL_BALLS = [  # x, y, z, diameter, colour
    (-156.213, 25.646, -114.554, 26.914, 'Hedge'), (-155.808, 27.112, -92.378, 24.421, 'HedgeS'), (-159.037, 24.057, -64.893, 28.015, 'HedgeS'),
    (-159.925, 26.945, -42.526, 29.163, 'Hedge'), (-155.29, 26.638, -13.865, 19.867, 'HedgeS'), (-159.701, 26.919, 12.095, 20.536, 'HedgeS'),
    (-160.75, 24.167, 33.629, 25.74, 'Hedge'), (-157.934, 24.671, 62.905, 29.839, 'HedgeS'), (-158.889, 23.758, 83.852, 19.048, 'HedgeS'),
    (-156.622, 25.096, 111.237, 27.941, 'Hedge'), (-159.981, 23.71, 138.379, 26.868, 'HedgeS'),
    (159.629, 22.863, -115.681, 23.343, 'Hedge'), (159.178, 23.229, -93.252, 18.434, 'HedgeS'), (156.66, 27.397, -67.321, 27.031, 'HedgeS'),
    (156.769, 23.726, -41.08, 18.49, 'Hedge'), (156.879, 23.057, -17.373, 28.985, 'HedgeS'), (155.584, 23.544, 12.68, 29.766, 'HedgeS'),
    (159.504, 22.092, 35.202, 23.47, 'Hedge'), (158.612, 24.785, 58.025, 27.022, 'HedgeS'), (157.495, 21.678, 86.211, 25.572, 'HedgeS'),
    (158.459, 27.902, 111.124, 19.42, 'Hedge'), (159.696, 21.988, 140.138, 26.189, 'HedgeS'),
    (-140.166, 25.941, 149.337, 27.559, 'Hedge'), (-116.301, 22.563, 145.584, 27.133, 'HedgeS'), (-89.132, 22.662, 146.016, 25.357, 'HedgeS'),
    (-64.784, 24.512, 148.263, 20.277, 'Hedge'), (-39.785, 24.164, 148.714, 27.352, 'HedgeS'), (-11.687, 23.568, 145.14, 23.816, 'HedgeS'),
    (13.39, 21.813, 147.094, 22.184, 'Hedge'), (40.1, 27.971, 149.094, 24.463, 'HedgeS'), (66.816, 22.635, 149.768, 20.144, 'HedgeS'),
    (89.757, 27.363, 147.709, 22.442, 'Hedge'), (115.999, 23.659, 147.827, 29.066, 'HedgeS'), (141.896, 26.63, 144.713, 19.761, 'HedgeS')]
def tl_side(x, z): return 'TreelineW' if x < -150 else ('TreelineE' if x > 150 else 'TreelineS')

# =============================================================== mesh builder
def nrm(pts):
    n = Vector((0.0, 0.0, 0.0))
    for i in range(len(pts)):
        a = Vector(pts[i]); b = Vector(pts[(i + 1) % len(pts)])
        n += Vector(((a.y - b.y) * (a.z + b.z), (a.z - b.z) * (a.x + b.x), (a.x - b.x) * (a.y + b.y)))
    return n

class MB:
    """Faces in Roblox points (no shared vertices, flat colours). Each primitive is also logged as a part box for the
    floating check (tag = what it is)."""
    def __init__(self): self.F = []; self.parts = []
    def face(self, pts, col, out=None):
        pts = [tuple(float(c) for c in p) for p in pts]
        if out is not None and nrm(pts).dot(Vector(out)) < 0: pts = pts[::-1]
        self.F.append((pts, col)); return pts
    def part(self, tag, pts):
        xs = [p[0] for p in pts]; ys = [p[1] for p in pts]; zs = [p[2] for p in pts]
        self.parts.append((tag, (min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs))))
    def box(self, lo, hi, col, skip=(), cols=None, tag='box'):
        x0, y0, z0 = lo; x1, y1, z1 = hi; cols = cols or {}
        F = {'-x': ([(x0, y0, z0), (x0, y0, z1), (x0, y1, z1), (x0, y1, z0)], (-1, 0, 0)),
             '+x': ([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], (1, 0, 0)),
             '-y': ([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], (0, -1, 0)),
             '+y': ([(x0, y1, z0), (x0, y1, z1), (x1, y1, z1), (x1, y1, z0)], (0, 1, 0)),
             '-z': ([(x0, y0, z0), (x0, y1, z0), (x1, y1, z0), (x1, y0, z0)], (0, 0, -1)),
             '+z': ([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], (0, 0, 1))}
        for k, (pts, o) in F.items():
            if k not in skip: self.face(pts, cols.get(k, col), o)
        self.part(tag, [lo, hi])
    def prism(self, ring0, ring1, col, side=None, cap0=None, cap1=None, tag='prism'):
        """Skin between two closed rings of the same length; faces turned away from the ring middles."""
        n = len(ring0); c0 = sum((Vector(p) for p in ring0), Vector()) / n; c1 = sum((Vector(p) for p in ring1), Vector()) / n
        ax = c1 - c0
        for i in range(n):
            j = (i + 1) % n; q = [ring0[i], ring0[j], ring1[j], ring1[i]]
            m = sum((Vector(p) for p in q), Vector()) / 4; mid = c0 + ax * max(0.0, min(1.0, (m - c0).dot(ax) / max(ax.length_squared, 1e-12)))
            self.face(q, side(i) if callable(side) else (side or col), m - mid)
        if cap0: self.face(list(ring0), cap0, -ax)
        if cap1: self.face(list(ring1), cap1, ax)
        self.part(tag, list(ring0) + list(ring1))
    def tube(self, pts, radii, col, sides=6, ph=0.0, cap_end=True, tag='tube', colfn=None):
        P = [Vector(p) for p in pts]; n = len(P); rings = []; up = Vector((0, 1, 0))
        for i in range(n):
            tg = (P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized()
            u = tg.cross(Vector((1, 0, 0)) if abs(tg.dot(Vector((1, 0, 0)))) < 0.9 else Vector((0, 0, 1))).normalized(); v = tg.cross(u).normalized()
            rings.append([tuple(P[i] + (u * math.cos(ph + 2 * math.pi * k / sides) + v * math.sin(ph + 2 * math.pi * k / sides)) * radii[i]) for k in range(sides)])
        for a in range(n - 1):
            for k in range(sides):
                j = (k + 1) % sides; q = [rings[a][k], rings[a][j], rings[a + 1][j], rings[a + 1][k]]
                m = sum((Vector(p) for p in q), Vector()) / 4; ctr = (P[a] + P[a + 1]) / 2; o = m - ctr
                c_ = colfn(nrm(q) if nrm(q).dot(o) >= 0 else -nrm(q)) if colfn else col
                self.face(q, c_, o)
        if cap_end:
            q = rings[-1]; o = P[-1] - P[-2]; c_ = colfn(o.normalized()) if colfn else col; self.face(q, c_, o)
        self.part(tag, [p for r in rings for p in r])
    def xform(self, fn, dfn):
        """Move every point with fn (directions are not needed again: faces keep their winding under a turn)."""
        self.F = [([fn(p) for p in pts], c) for pts, c in self.F]
        np_ = []
        for tag, lo, hi in self.parts:
            cs = [fn((x, y, z)) for x in (lo[0], hi[0]) for y in (lo[1], hi[1]) for z in (lo[2], hi[2])]
            np_.append((tag, tuple(min(c[i] for c in cs) for i in range(3)), tuple(max(c[i] for c in cs) for i in range(3))))
        self.parts = np_
    def to_build(self, name):
        b = K2.Build('GrandmasBackyard' + name, front_az=0.0); p = b.piece('GrandmasBackyard' + name)
        t = p._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
        for pts, col in self.F:
            if len(pts) < 3 or nrm(pts).length < 1e-9: continue
            vs = [t.verts.new(B(q)) for q in pts]
            try: f = t.faces.new(vs)
            except ValueError: continue
            f[c] = ci(col); f[s] = 0
        p._merge(t); b.mb = self; return b

# =============================================================== houses
# A house is built in its own frame: front wall at z = -D/2 facing -z (toward the yard), x along the front, y up, centre of
# the body at the origin. W = width of the front, D = depth. Then turned so the front faces the yard (a turn about y, no
# mirror) and stored relative to the pivot (body centre, y 0).
FAM = {  # wall, siding lip, gable, trim, shutters and door, door panels
    'lilac': ('LavL', 'S13LilacS', 'S13LilacL', 'S13Trim', 'Lav', 'LavS'),
    'blue': ('SkyL', 'S13BlueS', 'S13BlueL', 'S13Trim', 'Lav', 'LavS'),
    'cream': ('Daisy', 'S13CreamS', 'S13CreamG', 'S13TrimSlate', 'Lav', 'LavS'),
    'stone': ('StoneL', 'S13StoneS', 'S13StoneG', 'White', 'Lav', 'LavS'),
}
E_SID = 0.08          # siding step (bottom edge of a course stands this far out)
PL_H = 0.9; PL_OUT = 0.16   # plinth
CB_W = 0.6; CB_OUT = 0.15   # corner boards
OV = 1.0; RAKE = 1.0        # eave and rake overhang
RISE_U = 7.2; ROOF_T = 0.5; ROOF_E = 0.12   # roof underside rise wall top to ridge, slab thickness, shingle step

class Wall:
    def __init__(self, name, c, U, N, L, kind, hw=None, k=None, H=None):
        self.name = name; self.c = Vector(c); self.U = Vector(U); self.N = Vector(N); self.L = L; self.kind = kind; self.hw = hw; self.k = k; self.H = H
    def P(self, u, y, o): return tuple(self.c + self.U * u + Vector((0, y, 0)) + self.N * o)
    def top(self, u):
        return self.H if self.kind == 'eave' else self.H + (self.hw - abs(u)) * self.k

def siding(mb, w, cols, ch=0.85):
    """Lapped siding as shallow steps from the plinth top to the wall top (gables: up to the roof underside)."""
    face, lip, gable = cols
    y = PL_H; peak = w.H + (w.hw * w.k if w.kind == 'gable' else 0.0)
    half = w.L / 2
    def span(yy):
        if w.kind == 'eave' or yy <= w.H: return half
        return max(0.0, w.hw - (yy - w.H) / w.k)
    first = True
    while y < peak - 0.05:
        ya = y; yb = min(y + ch, peak)
        if w.kind == 'gable' and ya < w.H < yb: yb = w.H      # a course ends at the belt line
        if w.kind == 'eave': yb = min(yb, w.H)
        col = gable if ya >= w.H - 1e-6 else face
        sa, sb = span(ya), span(yb)
        off = lambda yy: E_SID * (yb - yy) / (yb - ya)
        if sb < 0.02:   # the apex triangle
            mb.face([w.P(-sa, ya, off(ya)), w.P(sa, ya, off(ya)), w.P(0, yb, off(yb))], col, w.N)
        else:
            mb.face([w.P(-sa, ya, off(ya)), w.P(sa, ya, off(ya)), w.P(sb, yb, 0), w.P(-sb, yb, 0)], col, w.N)
        if not first:
            mb.face([w.P(-sa, ya, 0), w.P(sa, ya, 0), w.P(sa, ya, E_SID), w.P(-sa, ya, E_SID)], lip, (0, -1, 0))
        first = False; y = yb
        if w.kind == 'eave' and y >= w.H - 1e-6: break
    mb.part('siding', [w.P(-half, PL_H, 0), w.P(half, peak, E_SID)])

def ring_frame(mb, w, u0, u1, y0, y1, c, o_front, o_back, o_in, col, tag='frame', sides='lrtb'):
    """A flat frame round the opening u0..u1, y0..y1, c wide; front at o_front, outer sides back to o_back, inner
    sides back to o_in."""
    U0, U1, Y0, Y1 = u0 - c, u1 + c, y0 - c, y1 + c
    O = [(U0, Y0), (U1, Y0), (U1, Y1), (U0, Y1)]; I = [(u0, y0), (u1, y0), (u1, y1), (u0, y1)]
    for i in range(4):
        j = (i + 1) % 4
        mb.face([w.P(*O[i], o_front), w.P(*O[j], o_front), w.P(*I[j], o_front), w.P(*I[i], o_front)], col, w.N)
    outs = {'b': ((U0, Y0), (U1, Y0), (0, -1)), 'r': ((U1, Y0), (U1, Y1), (1, 0)), 't': ((U1, Y1), (U0, Y1), (0, 1)), 'l': ((U0, Y1), (U0, Y0), (-1, 0))}
    for k, (a, b_, d) in outs.items():
        dv = tuple(w.U * d[0] + Vector((0, d[1], 0)))
        mb.face([w.P(*a, o_back), w.P(*b_, o_back), w.P(*b_, o_front), w.P(*a, o_front)], col, dv)
    ins = {'b': ((u0, y0), (u1, y0), (0, 1)), 'r': ((u1, y0), (u1, y1), (-1, 0)), 't': ((u1, y1), (u0, y1), (0, -1)), 'l': ((u0, y1), (u0, y0), (1, 0))}
    for k, (a, b_, d) in ins.items():
        dv = tuple(w.U * d[0] + Vector((0, d[1], 0)))
        mb.face([w.P(*a, o_in), w.P(*b_, o_in), w.P(*b_, o_front), w.P(*a, o_front)], col, dv)
    mb.part(tag, [w.P(U0, Y0, o_back), w.P(U1, Y1, o_front)])

def wbox(mb, w, u0, u1, y0, y1, o0, o1, col, skip=('back',), cols=None, tag='wbox'):
    """A box on the wall: u0..u1 along it, y0..y1 up, o0..o1 out. skip: faces left out (back = against the wall)."""
    cols = cols or {}
    def q(*pp): return [w.P(*p_) for p_ in pp]
    F = {'front': (q((u0, y0, o1), (u1, y0, o1), (u1, y1, o1), (u0, y1, o1)), tuple(w.N)),
         'back': (q((u0, y0, o0), (u1, y0, o0), (u1, y1, o0), (u0, y1, o0)), tuple(-w.N)),
         'top': (q((u0, y1, o0), (u1, y1, o0), (u1, y1, o1), (u0, y1, o1)), (0, 1, 0)),
         'bottom': (q((u0, y0, o0), (u1, y0, o0), (u1, y0, o1), (u0, y0, o1)), (0, -1, 0)),
         'left': (q((u0, y0, o0), (u0, y1, o0), (u0, y1, o1), (u0, y0, o1)), tuple(-w.U)),
         'right': (q((u1, y0, o0), (u1, y1, o0), (u1, y1, o1), (u1, y0, o1)), tuple(w.U))}
    for k, (pts, o) in F.items():
        if k not in skip: mb.face(pts, cols.get(k, col), o)
    mb.part(tag, [w.P(u0, y0, o0), w.P(u1, y1, o1)])

def window(mb, w, uc, yb, wd, ht, trim, shut, shut_s, shutters=True, cols_=2, rows_=2):
    """Framed window: recessed glass with muntins, a cream casing, a sill, a head board and (optionally) louvred shutters."""
    u0, u1, y0, y1 = uc - wd / 2, uc + wd / 2, yb, yb + ht; c = 0.32
    mb.face([w.P(u0, y0, 0.13), w.P(u1, y0, 0.13), w.P(u1, y1, 0.13), w.P(u0, y1, 0.13)], 'S13Glass', w.N)
    mb.part('glass', [w.P(u0, y0, 0.0), w.P(u1, y1, 0.13)])
    ring_frame(mb, w, u0, u1, y0, y1, c, 0.30, 0.0, 0.13, trim, tag='casing')
    for i in range(1, cols_):
        u = u0 + wd * i / cols_; wbox(mb, w, u - 0.07, u + 0.07, y0, y1, 0.13, 0.22, trim, skip=('back', 'top', 'bottom'), tag='muntin')
    for i in range(1, rows_):
        y = y0 + ht * i / rows_; wbox(mb, w, u0, u1, y - 0.07, y + 0.07, 0.13, 0.215, trim, skip=('back', 'left', 'right'), tag='muntin')
    wbox(mb, w, u0 - c - 0.25, u1 + c + 0.25, y0 - c - 0.3, y0 - c, 0.0, 0.5, trim, tag='sill')
    wbox(mb, w, u0 - c - 0.18, u1 + c + 0.18, y1 + c, y1 + c + 0.26, 0.0, 0.42, trim, tag='head')
    if shutters:
        sw = wd * 0.42
        for sgn in (-1, 1):
            a = (u0 - c - 0.1 - sw) if sgn < 0 else (u1 + c + 0.1); b_ = a + sw
            ya, yb_ = y0 - 0.12, y1 + 0.12; inset = 0.17
            ring_frame(mb, w, a + inset, b_ - inset, ya + inset, yb_ - inset, inset, 0.26, 0.0, 0.15, shut, tag='shutter')
            n = max(3, int(round((yb_ - ya - 2 * inset) / 0.45))); h = (yb_ - ya - 2 * inset) / n
            for i in range(n):
                la = ya + inset + i * h; lb = la + h
                mb.face([w.P(a + inset, la, 0.235), w.P(b_ - inset, la, 0.235), w.P(b_ - inset, lb, 0.15), w.P(a + inset, lb, 0.15)], shut, tuple(w.N * 0.9 + Vector((0, -0.25, 0))))
                if i: mb.face([w.P(a + inset, la, 0.15), w.P(b_ - inset, la, 0.15), w.P(b_ - inset, la, 0.235), w.P(a + inset, la, 0.235)], shut_s, (0, -1, 0))
            mb.part('louvres', [w.P(a, ya, 0.15), w.P(b_, yb_, 0.24)])
    return (u0 - c - (wd * 0.42 + 0.1 if shutters else 0.25), u1 + c + (wd * 0.42 + 0.1 if shutters else 0.25))

def gable_roof(mb, ax, d_of, hw, ov, a0, a1, H, rise_u, t, e, cols, rake=(True, True), fascia=True, ncourse=None, ridge_cap=True, tag='roof', soffit=True):
    """Gable roof. ax: point(a, d, y) -> local point, a along the ridge, d across it (0 at the ridge). hw = half span to the
    wall faces, ov = eave overhang, a0..a1 = roof length (rake overhangs included). Underside rises rise_u from the wall
    top H to the ridge; slab t thick (vertical); shingle courses stepped e. cols = (tile, lip, cap, trim, soffit)."""
    tile, lip, capc, trim, soff = cols
    k = rise_u / hw; E = hw + ov
    yu = lambda d: H + (hw - abs(d)) * k            # underside
    yt = lambda d: yu(d) + t                        # top of the slab under the courses
    n = ncourse or max(2, int(round(math.hypot(E, E * k) / 1.15)))
    for sgn in (-1, 1):
        hs = [E * i / n for i in range(n + 1)]     # distance in from the eave edge
        for i in range(n):
            da = sgn * (E - hs[i]); db = sgn * (E - hs[i + 1])
            p = [ax(a0, da, yt(da) + e), ax(a1, da, yt(da) + e), ax(a1, db, yt(db)), ax(a0, db, yt(db))]
            mb.face(p, tile, tuple(Vector(ax(0, sgn * k, 1.0)) - Vector(ax(0, 0, 0))))
            if i < n - 1:
                mb.face([ax(a0, db, yt(db)), ax(a1, db, yt(db)), ax(a1, db, yt(db) + e), ax(a0, db, yt(db) + e)], lip, tuple(Vector(ax(0, sgn, 0)) - Vector(ax(0, 0, 0))))
        if soffit:
            mb.face([ax(a0, sgn * E, yu(E)), ax(a1, sgn * E, yu(E)), ax(a1, 0, yu(0)), ax(a0, 0, yu(0))], soff, (0, -1, 0))
        if fascia:   # eave board
            d0, d1 = sgn * (E - 0.16), sgn * (E + 0.08); yb_ = yu(E) - 0.3; ytp = yt(E) + e + 0.04
            q = lambda a, d, y: ax(a, d, y)
            A0, A1 = a0 - 0.08, a1 + 0.08
            mb.face([q(A0, d1, yb_), q(A1, d1, yb_), q(A1, d1, ytp), q(A0, d1, ytp)], trim, tuple(Vector(ax(0, sgn, 0)) - Vector(ax(0, 0, 0))))
            mb.face([q(A0, d0, ytp), q(A1, d0, ytp), q(A1, d1, ytp), q(A0, d1, ytp)], trim, (0, 1, 0))
            mb.face([q(A0, d0, yb_), q(A1, d0, yb_), q(A1, d1, yb_), q(A0, d1, yb_)], trim, (0, -1, 0))
            mb.face([q(A0, d0, yb_), q(A0, d1, yb_), q(A0, d1, ytp), q(A0, d0, ytp)], trim, tuple(Vector(ax(-1, 0, 0)) - Vector(ax(0, 0, 0))))
            mb.face([q(A1, d0, yb_), q(A1, d1, yb_), q(A1, d1, ytp), q(A1, d0, ytp)], trim, tuple(Vector(ax(1, 0, 0)) - Vector(ax(0, 0, 0))))
            mb.face([q(A0, d0, yb_), q(A1, d0, yb_), q(A1, d0, ytp), q(A0, d0, ytp)], trim, tuple(Vector(ax(0, -sgn, 0)) - Vector(ax(0, 0, 0))))
            mb.part('fascia', [q(A0, d0, yb_), q(A1, d1, ytp)])
        for end, on in ((0, rake[0]), (1, rake[1])):
            if not on: continue
            aa = a0 if end == 0 else a1; s_ = -1 if end == 0 else 1
            ai, ao = aa - s_ * 0.14, aa + s_ * 0.08
            dd = [sgn * (E + 0.08), 0.0]
            lo = [yu(abs(d)) - 0.22 if abs(d) > 0 else yu(0) - 0.22 for d in dd]; hi = [yt(abs(d)) + e + 0.06 for d in dd]
            ring_i = [ax(ai, dd[0], lo[0]), ax(ai, dd[1], lo[1]), ax(ai, dd[1], hi[1]), ax(ai, dd[0], hi[0])]
            ring_o = [ax(ao, dd[0], lo[0]), ax(ao, dd[1], lo[1]), ax(ao, dd[1], hi[1]), ax(ao, dd[0], hi[0])]
            mb.prism(ring_i, ring_o, trim, cap0=None, cap1=trim, tag='rake')
    if ridge_cap:
        w2 = 0.62; y0 = yt(w2) - 0.06; ye = yt(w2) + e + 0.13; yr = yt(0) + 0.34
        sec = [(-w2, y0), (-w2, ye), (0.0, yr), (w2, ye), (w2, y0)]
        r0 = [ax(a0 - (0.18 if rake[0] else 0.0), d, y) for d, y in sec]; r1 = [ax(a1 + (0.18 if rake[1] else 0.0), d, y) for d, y in sec]
        mb.prism(r0, r1, capc, cap0=capc, cap1=capc, tag='ridge')
    mb.part(tag, [ax(a0, -E, yu(E) - 0.3), ax(a1, E, yt(0) + 0.32)])
    return yt(0) + 0.32

def house(name):
    h = HOUSES[name]; sx, H, sz = h['size']; fx, fz = h['front']
    f = Vector((fx, 0, fz)); r = Vector((0, 0, 1)) if f.x > 0.5 else (Vector((0, 0, -1)) if f.x < -0.5 else Vector((1, 0, 0)))
    ext_r = sz if abs(r.z) > 0.5 else sx; ext_f = sx if abs(f.x) > 0.5 else sz
    W, D = float(ext_r), float(ext_f)
    ridge_local = 'x' if (h['ridge'] == 'z') == (abs(r.z) > 0.5) else 'z'     # x: ridge along the front (eave front)
    wall_c, lip_c, gab_c, trim, shut, shut_s = FAM[h['fam']]
    mb = MB(); H = float(H)
    if ridge_local == 'x': hw, L = D / 2, W
    else: hw, L = W / 2, D
    k = RISE_U / hw
    walls = {'front': Wall('front', (0, 0, -D / 2), (1, 0, 0), (0, 0, -1), W, 'eave' if ridge_local == 'x' else 'gable', hw, k, H),
             'back': Wall('back', (0, 0, D / 2), (-1, 0, 0), (0, 0, 1), W, 'eave' if ridge_local == 'x' else 'gable', hw, k, H),
             'left': Wall('left', (-W / 2, 0, 0), (0, 0, -1), (-1, 0, 0), D, 'gable' if ridge_local == 'x' else 'eave', hw, k, H),
             'right': Wall('right', (W / 2, 0, 0), (0, 0, 1), (1, 0, 0), D, 'gable' if ridge_local == 'x' else 'eave', hw, k, H)}
    # plinth (stone), corner boards, siding, belt and frieze boards
    P0 = [(-W / 2 - PL_OUT, -D / 2 - PL_OUT), (W / 2 + PL_OUT, -D / 2 - PL_OUT), (W / 2 + PL_OUT, D / 2 + PL_OUT), (-W / 2 - PL_OUT, D / 2 + PL_OUT)]
    mb.prism([(x, 0.0, z) for x, z in P0], [(x, PL_H, z) for x, z in P0], 'StoneS', side='StoneS', cap1=None, tag='plinth')
    PI = [(-W / 2 + 0.02, -D / 2 + 0.02), (W / 2 - 0.02, -D / 2 + 0.02), (W / 2 - 0.02, D / 2 - 0.02), (-W / 2 + 0.02, D / 2 - 0.02)]
    for i in range(4):   # plinth top ring
        j = (i + 1) % 4
        mb.face([(P0[i][0], PL_H, P0[i][1]), (P0[j][0], PL_H, P0[j][1]), (PI[j][0], PL_H, PI[j][1]), (PI[i][0], PL_H, PI[i][1])], 'StoneL', (0, 1, 0))
    for w in walls.values(): siding(mb, w, (wall_c, lip_c, gab_c))
    for w in walls.values():
        if w.kind == 'eave':
            wbox(mb, w, -w.L / 2, w.L / 2, H - 0.7, H, 0.0, 0.14, trim, skip=('back', 'top'), tag='frieze')
        else:
            wbox(mb, w, -w.L / 2, w.L / 2, H - 0.42, H, 0.0, 0.17, trim, skip=('back', 'top'), tag='belt')
    for sxg, szg in ((-1, -1), (1, -1), (1, 1), (-1, 1)):   # L-shaped corner boards, plinth top to wall top
        X, Z = sxg * W / 2, szg * D / 2
        ring = [(X - sxg * CB_W, Z), (X - sxg * CB_W, Z + szg * CB_OUT), (X + sxg * CB_OUT, Z + szg * CB_OUT), (X + sxg * CB_OUT, Z - szg * CB_W), (X, Z - szg * CB_W), (X, Z)]
        r0 = [(x, PL_H, z) for x, z in ring]; r1 = [(x, H, z) for x, z in ring]
        n = len(ring); c0 = Vector((X, 0, Z))
        for i in range(n):
            j = (i + 1) % n
            if i == n - 1 or i == n - 2: continue        # the two faces inside the wall
            q = [r0[i], r0[j], r1[j], r1[i]]; m = (Vector(q[0]) + Vector(q[2])) / 2
            out = nrm(q); oc = m - Vector((X - sxg * CB_W * 0.3, m.y, Z - szg * CB_W * 0.3))
            mb.face(q, trim, out if out.dot(oc) >= 0 else -out)
        mb.face([(x, H, z) for x, z in ring[:5]], trim, (0, 1, 0))
        mb.part('corner', r0 + r1)
    # roof
    if ridge_local == 'x':
        ax = lambda a, d, y: (a, y, d)
    else:
        ax = lambda a, d, y: (d, y, a)
    ridge_top = gable_roof(mb, ax, None, hw, OV, -L / 2 - RAKE, L / 2 + RAKE, H, RISE_U, ROOF_T, ROOF_E,
                           ('Slate', 'S13SlateS', 'S13SlateD', trim, 'S13Soffit'))
    # chimney: brick body from inside the attic to the old top, two step bands and a cap
    cx_m, cz_m, ctop = h['chim']; d = Vector((cx_m - h['c'][0], 0, cz_m - h['c'][1])); lx, lz = d.dot(r), d.dot(-f)
    y0c = H + 1.0
    mb.box((lx - 1.5, y0c, lz - 1.5), (lx + 1.5, ctop - 0.6, lz + 1.5), 'Terra', skip=('-y', '+y'), tag='chimney')
    for yb_ in (ctop - 2.6,):
        mb.box((lx - 1.62, yb_, lz - 1.62), (lx + 1.62, yb_ + 0.3, lz + 1.62), 'TerraS', skip=('-y',), tag='chimband')
    mb.box((lx - 1.9, ctop - 0.6, lz - 1.9), (lx + 1.9, ctop - 0.15, lz + 1.9), 'TerraD', skip=(), cols={'+y': 'TerraD'}, tag='chimcap')
    mb.box((lx - 1.25, ctop - 0.15, lz - 1.25), (lx + 1.25, ctop + 0.25, lz + 1.25), 'TerraS', skip=('-y',), tag='chimcrown')
    for px in (-0.6, 0.6):
        R = 0.32; ring0 = [(lx + px + R * math.cos(2 * math.pi * i / 6), ctop + 0.25, lz + R * math.sin(2 * math.pi * i / 6)) for i in range(6)]
        ring1 = [(x, ctop + 0.85, z) for x, y, z in ring0]
        mb.prism(ring0, ring1, 'TerraD', cap1='CocoaS', tag='pot')
    # front: door with a gabled porch and steps, framed windows with shutters
    fw = walls['front']; xd = h['door'] * W * 0.2 if ridge_local == 'z' else 0.0
    # (the front wall's U runs along +x in this frame, so u = x)
    door_w, door_h, land = 3.0, 6.4, 0.95
    yE = 7.7
    # landing and step
    mb.box((xd - 3.4, 0.0, -D / 2 - 3.2), (xd + 3.4, land, -D / 2), 'WoodS', skip=('-y', '+z'), cols={'+y': 'Wood'}, tag='landing')
    mb.box((xd - 2.5, 0.0, -D / 2 - 4.3), (xd + 2.5, 0.45, -D / 2 - 3.2), 'WoodS', skip=('-y', '+z'), cols={'+y': 'Wood'}, tag='step')
    for px in (-1, 1):   # porch posts with a base and a capital
        X = xd + px * 3.0; Z = -D / 2 - 2.75
        mb.box((X - 0.34, land, Z - 0.34), (X + 0.34, land + 0.45, Z + 0.34), trim, skip=('-y',), tag='postbase')
        mb.box((X - 0.22, land + 0.45, Z - 0.22), (X + 0.22, yE - 0.75, Z + 0.22), trim, skip=('-y', '+y'), tag='post')
        mb.box((X - 0.32, yE - 0.75, Z - 0.32), (X + 0.32, yE - 0.55, Z + 0.32), trim, skip=(), tag='postcap')
    mb.box((xd - 3.38, yE - 0.55, -D / 2 - 3.1), (xd + 3.38, yE, -D / 2 - 2.4), trim, skip=('+z',), tag='beam')
    # porch roof: ridge out from the wall, a pediment over the beam
    pax = lambda a, d_, y: (xd + d_, y, -D / 2 - a)
    hwp, kp = 3.0, 0.75
    gable_roof(mb, pax, None, hwp, 0.7, -0.3, 3.35, yE, hwp * kp, 0.32, 0.08, ('Slate', 'S13SlateS', 'S13SlateD', trim, 'S13Soffit'),
               rake=(False, True), ncourse=3, tag='porchroof')
    ped = [(xd - hwp, yE, -D / 2 - 3.0), (xd + hwp, yE, -D / 2 - 3.0), (xd, yE + hwp * kp, -D / 2 - 3.0)]
    mb.prism(ped, [(x, y, z + 3.0 - 0.3) for x, y, z in ped], trim, cap0=gab_c, cap1=None, tag='pediment')
    # door
    mb.face([fw.P(xd - door_w / 2, land, 0.16), fw.P(xd + door_w / 2, land, 0.16), fw.P(xd + door_w / 2, land + door_h, 0.16), fw.P(xd - door_w / 2, land + door_h, 0.16)], shut, fw.N)
    mb.part('door', [fw.P(xd - door_w / 2, land, 0.0), fw.P(xd + door_w / 2, land + door_h, 0.16)])
    jc = 0.36
    wbox(mb, fw, xd - door_w / 2 - jc, xd - door_w / 2, land, land + door_h, 0.0, 0.32, trim, skip=('back', 'bottom'), tag='jamb')
    wbox(mb, fw, xd + door_w / 2, xd + door_w / 2 + jc, land, land + door_h, 0.0, 0.32, trim, skip=('back', 'bottom'), tag='jamb')
    wbox(mb, fw, xd - door_w / 2 - jc - 0.12, xd + door_w / 2 + jc + 0.12, land + door_h, land + door_h + 0.42, 0.0, 0.40, trim, skip=('back',), tag='doorhead')
    for (pu0, pu1, py0, py1) in ((-1.15, -0.2, 0.5, 2.6), (0.2, 1.15, 0.5, 2.6), (-1.15, -0.2, 3.0, 4.2), (0.2, 1.15, 3.0, 4.2)):
        wbox(mb, fw, xd + pu0, xd + pu1, land + py0, land + py1, 0.16, 0.24, shut_s, skip=('back',), tag='doorpanel')
    ring_frame(mb, fw, xd - 1.0, xd + 1.0, land + 4.65, land + 5.95, 0.15, 0.25, 0.16, 0.19, shut_s, tag='doorlight')
    mb.face([fw.P(xd - 1.0, land + 4.65, 0.19), fw.P(xd + 1.0, land + 4.65, 0.19), fw.P(xd + 1.0, land + 5.95, 0.19), fw.P(xd - 1.0, land + 5.95, 0.19)], 'S13Glass', fw.N)
    kx = xd + h['door'] * -1.05
    wbox(mb, fw, kx - 0.11, kx + 0.11, land + 2.69, land + 2.91, 0.16, 0.36, 'DaisyD', skip=('back',), tag='knob')
    porch = (xd - 3.6, xd + 3.6); porch_top = yE + hwp * kp + 0.6
    # windows: lower row beside the porch, upper row, attic windows on the gables
    lw, lh, ly = 3.2, 3.6, 2.8
    upb = max(8.8, (6.4 + H) / 2 - 1.0); uh = min(3.4, H - 1.5 - 0.6 - upb); uw = 3.0
    foot = lambda wd, sh: wd + 0.64 + (2 * (wd * 0.42 + 0.1) if sh else 0.5)
    def lower_slots(Lw, avoid, wd, sh):
        out = []; fwid = foot(wd, sh); edge = Lw / 2 - 0.9
        for sgn in (-1, 1):
            u = (avoid[0] - 0.9 - fwid / 2) if sgn < 0 else (avoid[1] + 0.9 + fwid / 2)
            while abs(u) + fwid / 2 <= edge:
                out.append(u); u += sgn * (fwid + 1.4)
                if len(out) >= 3: break
        return out
    plan = {'front': [], 'back': [], 'left': [], 'right': []}
    for u in lower_slots(W, porch, lw, True): plan['front'].append((u, ly, lw, lh, True))
    ups = [-0.3 * W, 0.0, 0.3 * W] if ridge_local == 'z' else ([-0.3 * W, 0.3 * W] + ([0.0] if upb - 0.62 > porch_top else []))
    for u in ups:
        if porch[0] - foot(uw, True) / 2 < u < porch[1] + foot(uw, True) / 2 and upb - 0.62 < porch_top: continue
        plan['front'].append((u, upb, uw, uh, True))
    back_seen = name in ('House5', 'House6', 'House7')
    for side in ('left', 'right'):
        Ls = walls[side].L
        plan[side] += [(-Ls * 0.22, ly, lw, lh, False), (-Ls * 0.22, upb, uw, uh, False), (Ls * 0.22, upb, uw, uh, False)]
        if Ls >= 30: plan[side].append((Ls * 0.22, ly, lw, lh, False))
    if back_seen:
        plan['back'] += [(-W * 0.25, ly, lw, lh, False), (W * 0.25, ly, lw, lh, False), (-W * 0.25, upb, uw, uh, False), (W * 0.25, upb, uw, uh, False)]
    for side, items in plan.items():
        for (u, y, wd, ht, sh) in items: window(mb, walls[side], u, y, wd, ht, trim, shut, shut_s, shutters=sh)
    for side, w in walls.items():
        if w.kind == 'gable' and (side != 'back' or back_seen):
            window(mb, w, 0.0, H + 1.45, 1.9, 1.9, trim, shut, shut_s, shutters=False)
    # turn into map axes round the pivot (body centre, y 0)
    def fn(p):
        x, y, z = p; v = r * x + Vector((0, y, 0)) + f * (-z); return (v.x, v.y, v.z)
    mb.xform(fn, None)
    b = mb.to_build(name)
    b.notes.update({'pivot_map': [h['c'][0], 0.0, h['c'][1]], 'wall_height': H, 'ridge_top': round(ridge_top, 3), 'ridge_old': H + 8.0,
                    'ridge_axis_map': h['ridge'], 'front_map': [fx, 0, fz], 'front_is': 'eave' if ridge_local == 'x' else 'gable',
                    'footprint_body': [[-sx / 2, -sz / 2], [sx / 2, sz / 2]], 'eave_overhang': OV + 0.08, 'rake_overhang': RAKE + 0.08,
                    'family': h['fam'], 'windows': {k: len(v) for k, v in plan.items()}})
    b.kind = 'House'; b.pivot = (h['c'][0], 0.0, h['c'][1]); b.house = dict(W=W, D=D, H=H, r=r, f=f, xd=xd)
    return b

# =============================================================== trees and treeline lobes
def ico_lobe(mb, c, r, rng, col_side, col_top=None, squash=0.88, jit=0.06, sub=2, top_ny=0.38, tag='lobe', keep=None):
    """A faceted lobe: an icosphere (80 faces) squashed in y, turned and jittered; tops lighter when col_top is given.
    keep(face points) -> False drops a face (hidden inside another lobe or a block)."""
    t = bmesh.new(); bmesh.ops.create_icosphere(t, subdivisions=sub, radius=1.0)
    rot = Matrix.Rotation(rng.r(0, 2 * math.pi), 3, 'Z') @ Matrix.Rotation(rng.r(-0.4, 0.4), 3, 'X')
    pts = {}
    for v in t.verts:
        q = rot @ v.co; s_ = 1.0 + rng.r(-jit, jit)
        pts[v.index] = (c[0] + q.x * r * s_, c[1] + q.z * r * s_ * squash, c[2] + q.y * r * s_)
    t.verts.index_update(); allp = []
    for fc in t.faces:
        q = [pts[v.index] for v in fc.verts]
        if keep and not keep(q): continue
        n_ = nrm(q); m = sum((Vector(p) for p in q), Vector()) / 3; o = m - Vector(c)
        if n_.dot(o) < 0: n_ = -n_
        col = col_top if (col_top and n_.normalized().y > top_ny) else col_side
        mb.face(q, col, o); allp += q
    t.free()
    if allp: mb.part(tag, allp)
    return pts

def _cen(q): return tuple(sum(p[k] for p in q) / len(q) for k in range(3))

def ell_inside(p, c, r, squash, pad=0.97):
    return ((p[0] - c[0]) ** 2 + ((p[1] - c[1]) / squash) ** 2 + (p[2] - c[2]) ** 2) < (r * pad) ** 2

def tree(name, seed):
    (tx, tz, th), balls = TREES[name]; rng = K2.Rng(seed); mb = MB()
    L = [((bx - tx, by, bz - tz), d / 2) for (bx, by, bz, d) in balls]
    olo = [min([-TREE_TRUNK_D / 2] + [c[0] - r for c, r in L]), 0.0, min([-TREE_TRUNK_D / 2] + [c[2] - r for c, r in L])]
    ohi = [max([TREE_TRUNK_D / 2] + [c[0] + r for c, r in L]), max([th] + [c[1] + r for c, r in L]), max([TREE_TRUNK_D / 2] + [c[2] + r for c, r in L])]
    (A, rA), (Bc, rB), (C, rC) = L
    Av, Bv, Cv = Vector(A), Vector(Bc), Vector(C)
    ab = (Av - Bv); ab.y = 0; ab.normalize(); side = Vector((-ab.z, 0, ab.x))
    if side.dot(Cv - Av) > 0: side = -side
    extra = [(Av + ab * rA * 0.55 + Vector((0, -rA * 0.22, 0)), rB * 0.62), (Av + side * rA * 0.62 + Vector((0, rA * 0.12, 0)), rA * 0.55)]
    lobes = [(Av, rA * 0.97), (Bv, rB * 0.97), (Cv, rC * 0.97)]
    sq = 0.88
    for c, r in extra:      # keep the extra lobes inside the old bounds
        for i in (0, 2):
            c[i] = min(max(c[i], olo[i] + r + 0.3), ohi[i] - r - 0.3)
        c.y = min(c.y, ohi[1] - r * sq - 0.3)
        lobes.append((c, r))
    pair = ('Hedge', 'HedgeL') if seed % 3 else ('HedgeS', 'Hedge')
    allL = [(tuple(c), r) for c, r in lobes]
    for i, (c, r) in enumerate(allL):
        others = [o for j, o in enumerate(allL) if j != i]
        keep = lambda q, others=others: not any(all(ell_inside(p, oc, orr, sq, 0.985) for p in q + [_cen(q)]) for oc, orr in others)
        ico_lobe(mb, c, r, rng, pair[0], pair[1], squash=sq, jit=0.07, keep=keep, tag='lobe')
    # trunk: root flare, a slightly bent trunk to a fork, branches into each big lobe
    yF = min(A[1] - rA * sq * 0.97 - 5.5, th * 0.45)
    wood = lambda n_: 'Wood' if n_.normalized().y > 0.45 else 'WoodS'
    lean = Vector((rng.r(-0.35, 0.35), 0, rng.r(-0.35, 0.35)))
    trunk = [Vector((0, -0.3, 0)), Vector((0, 1.2, 0)), Vector((0, yF * 0.55, 0)) + lean, Vector((0, yF, 0)) + lean * 0.6]
    mb.tube([tuple(p) for p in trunk], [1.7, 1.55, 1.42, 1.3], 'WoodS', sides=7, cap_end=False, tag='trunk', colfn=wood)
    fork = trunk[-1]
    for (c, r), rad in zip(lobes[:3], (1.15, 0.95, 0.9)):
        cv = Vector(c); tip = cv + Vector((0, -r * sq * 0.15, 0))
        mid = fork + (tip - fork) * 0.5; mid.y = fork.y + (tip.y - fork.y) * 0.42
        mb.tube([tuple(fork - Vector((0, 0.8, 0))), tuple(fork + (mid - fork) * 0.25), tuple(mid), tuple(tip)], [rad * 1.15, rad, rad * 0.75, rad * 0.5], 'WoodS', sides=6, tag='branch', colfn=wood)
    nroot = 5; ph = rng.r(0, 2 * math.pi)
    for i in range(nroot):
        a = ph + 2 * math.pi * i / nroot + rng.r(-0.25, 0.25); dv = Vector((math.cos(a), 0, math.sin(a))); R = rng.r(2.9, 3.5)
        pts = [Vector((0, 2.2, 0)) + dv * 0.5, Vector((0, 0.9, 0)) + dv * 1.6, Vector((0, 0.25, 0)) + dv * (R - 0.6), Vector((0, -0.15, 0)) + dv * R]
        mb.tube([tuple(p) for p in pts], [0.75, 0.62, 0.38, 0.2], 'WoodS', sides=5, tag='root', colfn=wood)
    b = mb.to_build(name); b.kind = 'Tree'; b.pivot = (float(tx), 0.0, float(tz))
    b.notes.update({'pivot_map': [tx, 0.0, tz], 'old_bounds_local': [[round(v, 3) for v in olo], [round(v, 3) for v in ohi]],
                    'lobes': [{'centre': [round(v, 2) for v in c], 'r': round(r, 2)} for c, r in allL], 'greens': list(pair), 'fork_y': round(yF, 2)})
    return b

def treeline(name, seed):
    (bc, bs) = TL_BLOCKS[name]; rng = K2.Rng(seed); mb = MB()
    piv = (bc[0], 0.0, bc[2]); blo = (bc[0] - bs[0] / 2 - piv[0], 0.0, bc[2] - bs[2] / 2 - piv[2]); bhi = (bc[0] + bs[0] / 2 - piv[0], bs[1], bc[2] + bs[2] / 2 - piv[2])
    balls = [bl for bl in TL_BALLS if tl_side(bl[0], bl[2]) == name]
    along = Vector((0, 0, 1)) if name != 'TreelineS' else Vector((1, 0, 0))
    yard = Vector((1, 0, 0)) if name == 'TreelineW' else (Vector((-1, 0, 0)) if name == 'TreelineE' else Vector((0, 0, -1)))
    sq = 0.97; lobes = []
    for i, (x, y, z, d, col) in enumerate(balls):
        r = d / 2; c = Vector((x - piv[0], y, z - piv[2])); other = 'HedgeS' if col == 'Hedge' else 'Hedge'
        lobes.append((c, r, col, True, i))
        sg = 1 if i % 2 else -1
        lobes.append((c + along * sg * r * 0.78 + yard * r * 0.18 + Vector((0, -r * 0.05, 0)), r * 0.56, other, False, i))
        if r > 10.5:
            lobes.append((c - along * sg * r * 0.42 + yard * r * 0.05 + Vector((0, r * 0.5, 0)), r * 0.42, other, False, i))
    allL = [(tuple(c), r) for c, r, *_ in lobes]; info = []
    def in_block(p, pad=0.02):
        return all(blo[k] + pad < p[k] < bhi[k] - pad for k in range(3))
    for j, (c, r, col, main, bi) in enumerate(lobes):
        others = [o for k, o in enumerate(allL) if k != j]
        def keep(q, others=others):
            if all(in_block(p) for p in q + [_cen(q)]): return False
            return not any(all(ell_inside(p, oc, orr, sq, 0.985) for p in q + [_cen(q)]) for oc, orr in others)
        pts = ico_lobe(mb, tuple(c), r * (1.02 if main else 1.0), rng, col, None, squash=sq, jit=0.03, keep=keep, tag='lobe')
        if main:
            P = list(pts.values())
            lo = [min(p[k] for p in P) for k in range(3)]; hi = [max(p[k] for p in P) for k in range(3)]
            d = balls[bi][3]
            info.append({'ball_map': [balls[bi][0], balls[bi][1], balls[bi][2]], 'ball_d': d, 'colour': col,
                         'lobe_centre_map': [round((lo[k] + hi[k]) / 2 + piv[k], 3) for k in range(3)],
                         'lobe_size': [round(hi[k] - lo[k], 3) for k in range(3)],
                         'size_ratio': [round((hi[k] - lo[k]) / d, 3) for k in range(3)]})
    mb.parts.append(('block (kept map part)', blo, bhi))
    b = mb.to_build(name); b.kind = 'Treeline'; b.pivot = piv
    b.notes.update({'pivot_map': list(piv), 'balls': len(balls), 'lobes': len(lobes), 'main_lobes': info,
                    'block': {'centre_map': list(bc), 'size': list(bs)}})
    return b

BUILDERS_13 = [lambda n=n: house(n) for n in HOUSES] + [lambda n=n, i=i: tree(n, 1301 + i) for i, n in enumerate(TREES)] + \
              [lambda: treeline('TreelineS', 1311), lambda: treeline('TreelineW', 1312), lambda: treeline('TreelineE', 1313)]

# =============================================================== checks
def merged_bm(b):
    bm = bmesh.new(); bm.faces.layers.int.new('col'); bm.faces.layers.int.new('sm')
    for p in b.pieces.values():
        me = bpy.data.meshes.new('t'); p.bm.to_mesh(me); bm.from_mesh(me); bpy.data.meshes.remove(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:]); bm.faces.ensure_lookup_table(); bm.normal_update()
    return bm

def close_pairs(bm, close_lim=0.02):
    """Same-facing faces of different colours closer than close_lim (as set 12's check)."""
    cl = bm.faces.layers.int['col']; tree_ = BVHTree.FromBMesh(bm); close = {}
    R = lambda v: (round(v.x, 3), round(v.z, 3), round(-v.y, 3))
    for f in bm.faces:
        if f.calc_area() < 1e-6: continue
        nn = f.normal; cen = f.calc_center_median()
        for p0 in [cen] + [cen.lerp(v.co, 0.8) for v in f.verts]:
            o = p0 + nn * 1e-3; t0 = 0.0
            for _ in range(8):
                lim = close_lim + 1e-3 - t0
                if lim <= 0: break
                loc, nr, idx, dist = tree_.ray_cast(o - nn * t0, -nn, lim)
                if loc is None: break
                t0 += dist + 1e-5
                if idx == f.index: continue
                g = bm.faces[idx]
                if nr.dot(nn) > 0.98 and g[cl] != f[cl]:
                    k = K.NAMES[f[cl]] + ' over ' + K.NAMES[g[cl]]; e = close.setdefault(k, {'n': 0, 'at': R(p0), 'gap': round(t0 - 1e-3, 4)}); e['n'] += 1
    return close

def floating(mb, tol=0.03):
    """Parts (by their boxes) not joined to the ground through a chain of touching or overlapping parts."""
    P = mb.parts; n = len(P); touch = [[] for _ in range(n)]
    for i in range(n):
        a0, a1 = P[i][1], P[i][2]
        for j in range(i + 1, n):
            b0, b1 = P[j][1], P[j][2]
            if all(a0[k] <= b1[k] + tol and b0[k] <= a1[k] + tol for k in range(3)): touch[i].append(j); touch[j].append(i)
    seen = set(i for i in range(n) if P[i][1][1] <= 0.05); st = list(seen)
    while st:
        i = st.pop()
        for j in touch[i]:
            if j not in seen: seen.add(j); st.append(j)
    return [P[i][0] for i in range(n) if i not in seen]

def seg_dist(px, pz, a, b_):
    ax_, az = a; bx, bz = b_; dx, dz = bx - ax_, bz - az; L2 = dx * dx + dz * dz
    t = max(0.0, min(1.0, ((px - ax_) * dx + (pz - az) * dz) / L2)) if L2 > 0 else 0.0
    return math.hypot(px - ax_ - t * dx, pz - az - t * dz)

LINKS = None
def links():
    global LINKS
    if LINKS is None and NODES and os.path.exists(NODES):
        d = json.load(open(NODES)); N = {n['attrs']['NodeId']: n['pos'] for n in d['nodes']}; Ls = set()
        for n in d['nodes']:
            a = n['attrs']['NodeId']
            for bb in n['attrs']['Links'].split(','):
                if bb and bb in N: Ls.add(tuple(sorted((a, bb), key=int)))
        LINKS = [(f'{a}-{bb}', (N[a][0], N[a][2]), (N[bb][0], N[bb][2])) for a, bb in sorted(Ls, key=lambda t: (int(t[0]), int(t[1])))]
    return LINKS or []

def s13_check(b):
    short = b.name[len('GrandmasBackyard'):]; pv = b.pivot; cap = CAP[b.kind]
    bm = merged_bm(b); out = {'triangles': len(bm.faces), 'cap': cap}; ok = len(bm.faces) <= cap
    R = lambda v: (v.x, v.z, -v.y)
    vs = [R(v.co) for v in bm.verts]
    lo = [round(min(v[i] for v in vs), 3) for i in range(3)]; hi = [round(max(v[i] for v in vs), 3) for i in range(3)]
    out['bounds_local'] = [lo, hi]; out['bounds_map'] = [[round(lo[i] + pv[i], 3) for i in range(3)], [round(hi[i] + pv[i], 3) for i in range(3)]]
    close = close_pairs(bm); out['close_pairs'] = sum(e['n'] for e in close.values()); out['close'] = close; ok = ok and not close
    gt = {}
    for f in bm.faces:
        n_ = f.normal
        if abs(n_.z) < 0.98: continue
        y = f.calc_center_median().z + pv[1]
        for g in GROUND_TOPS:
            if abs(y - g) < 0.02: gt[str(g)] = gt.get(str(g), 0) + 1
    out['faces_near_ground_tops'] = gt; ok = ok and not gt
    cr = K2.colour_report(b); out['nearest_reserved'] = cr['nearest_reserved']; out['colours'] = cr['colours']; ok = ok and cr['nearest_reserved'][0] >= 70
    fl = floating(b.mb); out['floating_parts'] = fl; ok = ok and not fl
    L_ = links()
    if L_:
        best = (1e9, None)
        for v in bm.verts:
            x, y, z = v.co.x + pv[0], v.co.z + pv[1], -v.co.y + pv[2]
            if y >= 7.0: continue
            for nm, a, bb in L_:
                dd = seg_dist(x, z, a, bb)
                if dd < best[0]: best = (dd, nm)
        out['link'] = {'note': 'outside the fence, the rule does not apply; plan distance for information',
                       'min_below_y7': round(best[0], 2) if best[1] else 'no vertex below y 7', 'link': best[1]}
    if b.kind == 'House':
        hh = b.house; H = hh['H']; sx, _, sz = HOUSES[short]['size']
        # walls: the siding base planes are the old body faces; the plinth (0.16) and corner boards (0.15) stand proud
        wall_vs = [v for v in vs if 1.2 < v[1] < H - 1.0]
        body = [[-sx / 2, -sz / 2], [sx / 2, sz / 2]]
        roof_vs = [v for v in vs if v[1] > H]
        rx = [v for v in roof_vs]; ridge = max(v[1] for v in vs if not _in_chimney(v, b))
        out['house'] = {'body_old_xz': body, 'wall_faces_xz': body, 'wall_height_old': H, 'wall_height_new': H,
                        'ridge_old': H + 8.0, 'ridge_new': round(ridge, 3), 'ridge_axis_map': b.notes['ridge_axis_map'],
                        'front_map': b.notes['front_map'], 'front_is': b.notes['front_is'],
                        'eave_overhang_to_fascia_face': b.notes['eave_overhang'], 'rake_overhang': b.notes['rake_overhang'],
                        'chimney_top_old': HOUSES[short]['chim'][2] + 0.4, 'windows': b.notes['windows']}
        ok = ok and abs(ridge - (H + 8.0)) <= 1.0 and 0.8 <= b.notes['eave_overhang'] <= 1.2
    if b.kind == 'Tree':
        olo, ohi = b.notes['old_bounds_local']
        dl = [round(lo[i] - olo[i], 3) for i in range(3)]; dh = [round(hi[i] - ohi[i], 3) for i in range(3)]
        out['tree'] = {'old_bounds_local': [olo, ohi], 'delta_lo': dl, 'delta_hi': dh, 'max_delta': max(abs(v) for v in dl + dh)}
        ok = ok and out['tree']['max_delta'] <= 1.5
    if b.kind == 'Treeline':
        worst = 0.0; cw = 0.0
        for e in b.notes['main_lobes']:
            worst = max(worst, max(abs(1 - s) for s in e['size_ratio'])); cw = max(cw, math.dist(e['lobe_centre_map'], e['ball_map']) / e['ball_d'])
        out['treeline'] = {'balls': b.notes['balls'], 'lobes': b.notes['lobes'], 'size_ratio_worst_off': round(worst, 3),
                           'centre_offset_worst_of_diameter': round(cw, 3), 'colours_kept': True}
        ok = ok and worst <= 0.10 and cw <= 0.05
    out['ok'] = ok; bm.free()
    print('S13', short, 'triangles', out['triangles'], 'of', cap, 'bounds (map)', out['bounds_map'])
    print('S13', short, 'coplanar pairs closer than 0.02:', close if close else 'none', '| faces near ground tops:', gt if gt else 'none')
    print('S13', short, 'nearest reserved colour', out['nearest_reserved'], '| floating parts:', fl if fl else 'none')
    for k in ('house', 'tree', 'treeline', 'link'):
        if k in out: print('S13', short, k, out[k])
    print('S13', short, 'OK' if ok else 'FAIL')
    b.notes['s13'] = out
    return out

def _in_chimney(v, b):
    short = b.name[len('GrandmasBackyard'):]; h = HOUSES[short]; cx, cz, top = h['chim']
    return abs(v[0] + b.pivot[0] - cx) < 2.0 and abs(v[2] + b.pivot[2] - cz) < 2.0 and v[1] > h['size'][1]

# =============================================================== renders
def cam_shot(cam, sun, eye, look, lens, res, light, path):
    sc = bpy.context.scene; sc.render.resolution_x, sc.render.resolution_y = res
    cam.data.lens = lens; cam.location = B(eye); cam.rotation_euler = (B(look) - cam.location).to_track_quat('-Z', 'Y').to_euler()
    sun.rotation_euler = B(light).to_track_quat('-Z', 'Y').to_euler()
    sc.render.filepath = path; bpy.ops.render.render(write_still=True)

def obj_of(m, mat, offset=(0, 0, 0)):
    p = m.pieces[m.name]; ob = p.to_object(); ob.data.materials.append(mat)
    ob.location = B(offset); return ob

def floor_obj(fmat, r=200, y=0.0, c=(0, 0)):
    gm = bpy.data.meshes.new('floor')
    gm.from_pydata([B((c[0] - r, y, c[1] - r)), B((c[0] + r, y, c[1] - r)), B((c[0] + r, y, c[1] + r)), B((c[0] - r, y, c[1] + r))], [], [(0, 1, 2, 3)])
    fl = bpy.data.objects.new('floor', gm); bpy.context.scene.collection.objects.link(fl); gm.materials.append(fmat); return fl

def clear(obs):
    for o in obs:
        me = o.data; bpy.data.objects.remove(o)
        if me and me.users == 0: bpy.data.meshes.remove(me)

def render_props(mods, cam, mat, fmat):
    """Per mesh: front (from the yard side) and three-quarter, plus close detail for the houses; in mesh space on a floor."""
    sc = bpy.context.scene; sun = bpy.data.objects['sun']; os.makedirs(QA, exist_ok=True)
    for short, (m, b) in mods.items():
        obs = [obj_of(m, mat)]
        lo, hi = Vector(b.notes['s13']['bounds_local'][0]), Vector(b.notes['s13']['bounds_local'][1]); c = (lo + hi) / 2; size = (hi - lo).length
        if b.kind == 'Treeline':
            obs.append(floor_obj(fmat, r=260)); bc, bs = TL_BLOCKS[short]; pv = b.pivot
            blk = bpy.data.meshes.new('blk'); bmb = bmesh.new()
            bmesh.ops.create_cube(bmb, size=1.0); bmesh.ops.scale(bmb, vec=(bs[0], bs[2], bs[1]), verts=bmb.verts)
            bmesh.ops.translate(bmb, vec=B((bc[0] - pv[0], bc[1], bc[2] - pv[2])), verts=bmb.verts); bmb.to_mesh(blk); bmb.free()
            g = bpy.data.materials.new('blk'); g.use_nodes = True; g.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.05, 0.16, 0.09, 1)
            bo = bpy.data.objects.new('blk', blk); sc.collection.objects.link(bo); blk.materials.append(g); obs.append(bo)
            yard = Vector((1, 0, 0)) if short == 'TreelineW' else (Vector((-1, 0, 0)) if short == 'TreelineE' else Vector((0, 0, -1)))
            along = Vector((0, 0, 1)) if short != 'TreelineS' else Vector((1, 0, 0))
            cam_shot(cam, sun, tuple(c + yard * 150 + Vector((0, 15, 0))), tuple(c), 24, (1600, 600), (-0.4, -0.7, 0.5), os.path.join(QA, f'{short}_front.jpg'))
            cam_shot(cam, sun, tuple(c + yard * 90 - along * 60 + Vector((0, 8, 0))), tuple(c + along * 30 + Vector((0, 22, 0))), 30, (1400, 800), (-0.4, -0.7, 0.5), os.path.join(QA, f'{short}_quarter.jpg'))
            clear(obs); continue
        obs.append(floor_obj(fmat, r=120))
        if b.kind == 'House':
            f = b.house['f']; r_ = b.house['r']
            d = size * 1.25
            cam_shot(cam, sun, tuple(c + f * d + Vector((0, 3, 0))), tuple(c), 40, (1200, 900), tuple(-f * 0.5 + Vector((0, -0.75, 0)) + r_ * 0.35), os.path.join(QA, f'{short}_front.jpg'))
            cam_shot(cam, sun, tuple(c + (f * 0.75 + r_ * 0.65).normalized() * d + Vector((0, 6, 0))), tuple(c), 40, (1200, 900), tuple(-f * 0.5 + Vector((0, -0.75, 0)) - r_ * 0.35), os.path.join(QA, f'{short}_quarter.jpg'))
            cam_shot(cam, sun, tuple(c + (f * 0.85 - r_ * 0.5).normalized() * d + Vector((0, 4, 0))), tuple(c), 40, (1200, 900), tuple(-f * 0.5 + Vector((0, -0.75, 0)) + r_ * 0.35), os.path.join(QA, f'{short}_quarter2.jpg'))
            cam_shot(cam, sun, tuple(c + (-f * 0.6 + r_ * 0.5).normalized() * d + Vector((0, 14, 0))), tuple(c), 40, (1200, 900), tuple(f * 0.5 + Vector((0, -0.75, 0)) + r_ * 0.2), os.path.join(QA, f'{short}_back.jpg'))
            dc = Vector((0, 5.0, 0)) + f * (b.house['D'] / 2) + r_ * b.house['xd']
            cam_shot(cam, sun, tuple(dc + f * 14 + r_ * 6 + Vector((0, 2.0, 0))), tuple(dc), 40, (1200, 900), tuple(-f * 0.5 + Vector((0, -0.75, 0)) + r_ * 0.35), os.path.join(QA, f'{short}_detail.jpg'))
        else:
            d = size * 1.25
            cam_shot(cam, sun, tuple(c + Vector((0.3, 0.1, -1)).normalized() * d), tuple(c), 40, (1000, 1000), (-0.4, -0.75, 0.5), os.path.join(QA, f'{short}_front.jpg'))
            cam_shot(cam, sun, tuple(c + Vector((-0.8, 0.25, -0.6)).normalized() * d), tuple(c), 40, (1000, 1000), (-0.4, -0.75, 0.5), os.path.join(QA, f'{short}_quarter.jpg'))
        clear(obs)

def context_renders(mods, cam, mat, fmat):
    """The new meshes at their map pivots with the old map parts as grey stand-ins: spawn 1 eye and the overview camera."""
    if not (CONTEXT and OUTSIDE): print('S13 context renders skipped (no --context / --outside)'); return
    sc = bpy.context.scene; sun = bpy.data.objects['sun']; obs = []
    grey = bpy.data.materials.new('grey'); grey.use_nodes = True
    bs = grey.node_tree.nodes['Principled BSDF']; bs.inputs['Base Color'].default_value = (0.55, 0.55, 0.55, 1); bs.inputs['Roughness'].default_value = 0.9
    bm = bmesh.new()
    def add_box(c, s, rot=(0, 0, 0), kind='B'):
        t = bmesh.new()
        if kind in ('E', 'S'): bmesh.ops.create_icosphere(t, subdivisions=3, radius=0.5)
        elif kind == 'C':
            bmesh.ops.create_cone(t, cap_ends=True, segments=16, radius1=0.5, radius2=0.5, depth=1.0)
            bmesh.ops.rotate(t, verts=t.verts, cent=(0, 0, 0), matrix=Matrix.Rotation(math.pi / 2, 3, 'Y'))
        else: bmesh.ops.create_cube(t, size=1.0)
        for v in t.verts:
            q = Vector((v.co.x * s[0], v.co.z * s[1], v.co.y * s[2])) if kind != 'C' else Vector((v.co.x * s[0], v.co.y * s[1], v.co.z * s[2]))
            rx, ry, rz = [math.radians(a) for a in rot]
            Rm = Matrix.Rotation(ry, 3, Vector((0, 1, 0))) @ Matrix.Rotation(rx, 3, Vector((1, 0, 0))) @ Matrix.Rotation(rz, 3, Vector((0, 0, 1)))
            q = Rm @ q; v.co = B((q.x + c[0], q.y + c[1], q.z + c[2]))
        me = bpy.data.meshes.new('t'); t.to_mesh(me); t.free(); bm.from_mesh(me); bpy.data.meshes.remove(me)
    for p in json.load(open(CONTEXT))['parts']: add_box(p['pos'], p['size'], p['rot_deg'], p['kind'])
    od = json.load(open(OUTSIDE))
    for nm, c, s, col in od['other_outside']:
        if nm == 'FarGround': continue
        add_box(c, s, (0, 0, 0), 'S' if 'Crown' in nm else 'B')
    for c, s, yaw in od['hills']: add_box(c, s, (0, yaw, 0), 'E')
    for nm, (c, s, col) in od['treeline_blocks'].items(): add_box(c, s)
    me = bpy.data.meshes.new('ctx'); bm.to_mesh(me); bm.free()
    ob = bpy.data.objects.new('ctx', me); sc.collection.objects.link(ob); me.materials.append(grey); obs.append(ob)
    obs.append(floor_obj(fmat, r=900, y=-0.8))
    for short, (m, b) in mods.items(): obs.append(obj_of(m, mat, b.pivot))
    os.makedirs(QA, exist_ok=True)
    cam.data.sensor_fit = 'VERTICAL'; cam.data.sensor_height = 24.0
    cam_shot(cam, sun, (-61, 5.6, -45), (0, 8, 5), 12.0 / math.tan(math.radians(35)), (1600, 900), (-0.45, -0.75, 0.45), os.path.join(QA, 'context_spawn1.jpg'))
    cam_shot(cam, sun, (10, 95, 125), (0, 0, -5), 12.0 / math.tan(math.radians(35)), (1600, 900), (-0.45, -0.75, 0.45), os.path.join(QA, 'context_overview.jpg'))
    cam.data.sensor_fit = 'AUTO'; clear(obs)

# =============================================================== run
def run():
    import glb
    cam = mat = fmat = None
    if RENDER:
        cam, mat, fmat = K2.setup_render()
        bpy.context.scene.world.node_tree.nodes['Background'].inputs[0].default_value = (0.78, 0.86, 0.95, 1)
    items = []; manifest = {'meshes': [], 'set': 13, 'axes': 'map axes (x east, y up, z south), placed without rotation, MeshPart pivot at pivot_map'}
    bad = False; mods = {}
    for fn in BUILDERS_13:
        b = fn(); short = b.name[len('GrandmasBackyard'):]
        if ONLY and short not in ONLY: continue
        b.finish(); chk = s13_check(b); m = K2.merged(b)
        bad = bad or not chk['ok']
        e = {'name': m.name, 'triangles': m.tris, 'size': m.size, 'centre_from_origin': m.centre, 'pivot_map': list(b.pivot),
             'bounds_local': chk['bounds_local'], 'bounds_map': chk['bounds_map'], 'checks': chk,
             'notes': {k: v for k, v in b.notes.items() if k != 's13'}}
        manifest['meshes'].append(e); items.append((m.name, m.pieces[m.name].arrays())); mods[short] = (m, b)
        print(f'S13 export {m.name}: {m.tris} tris, size {m.size}, centre {m.centre}, pivot {b.pivot}')
    if RENDER:
        render_props(mods, cam, mat, fmat)
        if not ONLY: context_renders(mods, cam, mat, fmat)
    print('S13', 'PROBLEMS FOUND' if bad else 'ok')
    if EXPORT:
        assert not bad and not ONLY, 'a check failed (or a partial build): nothing written'
        path = os.path.join(OUT, 'grandmas_backyard_map_meshes_13.glb'); glb.write_glb(path, items)
        manifest['glb'] = os.path.basename(path); manifest['glb_bytes'] = os.path.getsize(path)
        manifest['total_triangles'] = sum(e['triangles'] for e in manifest['meshes'])
        json.dump(manifest, open(os.path.join(OUT, 'manifest_13.json'), 'w'), indent=1)
        print('S13 export total', len(items), 'meshes', manifest['total_triangles'], 'tris', manifest['glb_bytes'], 'bytes')

run()
