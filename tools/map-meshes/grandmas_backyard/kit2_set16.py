# Grandma's Backyard kit 2, set 16 (#99 round 10 style fix): the shed in pastel periwinkle, the woodpile awning to
# match, and the three box hedges as faceted 3D foliage. Headless:
#   blender -b --factory-startup --python tools/map-meshes/grandmas_backyard/kit2_set16.py -- <out dir> [--render]
#       builds and checks every set 16 mesh and, with --render, writes qa16/<view>.jpg
#   ... kit2_set16.py -- <upload dir> --export16 [--render]
#       writes grandmas_backyard_map_meshes_16.glb and manifest_16.json
# Shed16 and Woodpile16 are kit2's garden_shed() and woodpile() with the same geometry, pivot and placement, only
# recoloured (each piece's faces get new colour names added to the palette; kit2's own colours are not changed). The
# striped awning the round 9 scorers named is the woodpile tarp (Sky and SkyS flaps over the log bays at map x 34.5);
# the log store's roof is already Slate and Steel, so the log store is not rebuilt. Hedge4x22F, Hedge3x23F and
# Hedge3x16F replace the tile-leaf hedges: a faceted darker body (one-segment bevel, jittered small facets) under
# overlapping clumps of bent, folded, two-sided leaves. kit.py, kit2.py and kit2_set1*.py are not changed: set 14 is
# loaded as a module (kit2 comes with it). Roblox axes in every call (x east, y up, z south, studs), flat sRGB vertex
# colours, flat shading, no random module (Rng from kit2).
import bpy, bmesh, sys, os, json, math, importlib.util
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.dont_write_bytecode = True
_spec = importlib.util.spec_from_file_location('kit2_set14', os.path.join(HERE, 'kit2_set14.py'))
S14 = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(S14)
K2 = S14.K2; K = S14.K
B, ci, Build, Rng, Piece = K2.B, K2.ci, K2.Build, K2.Rng, K2.Piece
R3, bmesh_of, close_pairs, seg_dist = S14.R3, S14.bmesh_of, S14.close_pairs, K2.seg_dist

ARGV = K.argv; OUT = K.OUT; RENDER = '--render' in ARGV; EXPORT16 = '--export16' in ARGV
QA = os.path.join(OUT, 'qa16')

# =============================================================== colours (new names only; kit2's palette is not changed)
for _n, _h in (('S16Face', 'A6B4F0'), ('S16Alt', '9DACEA'), ('S16SeamL', 'C3CDF4'), ('S16SeamS', '8E9DDE'),
               ('S16Kick', '7E8CC4'), ('S16Door', '8391D0'), ('S16DoorSeam', '6C7AB6'), ('S16Casing', '7381BE'),
               ('S16CasingS', '6774AE'),
               ('S16HedgeD', '3E8452'), ('S16HedgeDD', '367449')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

# Shed recolour, per piece: old colour -> new colour. Siding seams split by facing (see shed16).
SHED_MAP = {'Siding': {'Sky': 'S16Face', 'ShAlt': 'S16Alt'},
            'Trim': {'ShNavy': 'S16Kick'},
            'Doors': {'ShDoor': 'S16Door', 'ShPane': 'S16DoorSeam', 'ShNavy': 'S16DoorSeam'},
            'SideDoor': {'ShNavy': 'S16Door'}}
# Woodpile awning: lilac and cream stripes like the swing seat canopy (variant L), or periwinkle and cream (variant P)
AWNING = {'L': {'TarpTop': {'Sky': 'Lav'}, 'TarpFlap': {'SkyS': 'Lav', 'Sky': 'Daisy'}, 'TarpFold': {'SkyL': 'Daisy'}},
          'P': {'TarpTop': {'Sky': 'S16Face'}, 'TarpFlap': {'SkyS': 'S16Face', 'Sky': 'Daisy'}, 'TarpFold': {'SkyL': 'Daisy'}}}
AWNING_PICK = 'L'

PIVOT = {'Shed16': (56.0, 0.0, 0.0), 'Woodpile16': (34.5, 0.0, -4.5), 'LogStore': (31.0, 0.0, 20.0)}
# the placed MeshParts (Studio, read only, 2026-12-19): size and bounds centre, no rotation
STUDIO = {'Shed16': ((20.189, 14.450, 17.775), (55.255, 7.225, 0.213)), 'Woodpile16': ((3.0, 9.0, 27.0), (34.5, 4.5, -4.5))}

# =============================================================== shed and woodpile: same geometry, new colours
def _remap(b, table, by_prefix=False):
    """Recolour the faces of b's pieces: table = {piece name (or prefix): {old: new}}."""
    for name, p in b.pieces.items():
        m = table.get(name)
        if m is None and by_prefix:
            m = next((v for k, v in table.items() if name.startswith(k)), None)
        if not m: continue
        mi = {ci(o): ci(n) for o, n in m.items()}
        for f in p.bm.faces:
            if f[p.col] in mi: f[p.col] = mi[f[p.col]]

def shed16():
    """kit2's garden_shed() with the walls in pastel periwinkle. The door casings and window frames are drawn by
    kit2's frame(); while the shed is built, frame() is wrapped so those two calls take the deeper periwinkle (the
    arguments and so the geometry are unchanged). Cream corner boards, fascia, sills, cross bars and door braces stay."""
    orig = K2.frame
    def frame16(sk, wf, u0, u1, y0, y1, w, d1, col, d0=0.0, din=None, bottom=True, wt=None, side=None):
        if col == 'Daisy' and not bottom: col, side = 'S16Casing', 'S16CasingS'          # door casings (both doors)
        elif col == 'Daisy' and din == 0.12: col, side = 'S16Casing', 'S16CasingS'       # window frames
        return orig(sk, wf, u0, u1, y0, y1, w, d1, col, d0=d0, din=din, bottom=bottom, wt=wt, side=side)
    K2.frame = frame16
    try: b = K2.garden_shed()
    finally: K2.frame = orig
    b.name = 'GrandmasBackyardShed16'
    _remap(b, SHED_MAP)
    p = b.pieces['Siding']; p.bm.normal_update(); seam = ci('ShSeam')
    for f in p.bm.faces:                                                   # a V seam: the half facing +u light, the other shade
        if f[p.col] != seam: continue
        n = f.normal; t = n.y if abs(n.x) > abs(n.y) else n.x               # Blender axes: the wall tangent component
        f[p.col] = ci('S16SeamL' if t > 0 else 'S16SeamS')
    return b

def woodpile16(variant=AWNING_PICK):
    b = K2.woodpile(); b.name = 'GrandmasBackyardWoodpile16'
    _remap(b, AWNING[variant], by_prefix=True)
    return b

# =============================================================== hedges: faceted body and leaf clumps
HEDGES = {'Hedge4x22F': (4, 22, 1603, (('CourtW', (-14.0, 11.0), False),)),
          'Hedge3x23F': (3, 23, 1605, (('CourtE', (18.5, -15.5), True),)),
          'Hedge3x16F': (3, 16, 1607, (('SW', (-29.5, 42.0), True), ('SE', (29.5, 42.0), False)))}
TODAY_HEDGE = {'Hedge4x22F': (4, 22, '4x22', 3), 'Hedge3x23F': (3, 23, '3x23', 5), 'Hedge3x16F': (3, 16, '3x16', 7)}
CAP = 12000; TRI_TARGET = 11600
G_RAMP = ('S16HedgeD', 'LeafS', 'LeafM', 'LeafL')
TOPY = 9.0; RAD = 0.25                     # cover box top; corner radius of the rounded hedge surface the leaves lie on
BODY_OUT = 0.04; BODY_RAD = 0.15; BODY_JIT = 0.012; BODY_SLIDE = 0.03; BODY_STEP = 2.0; BODY_SEG = 3
LEVELS = (0.10, 0.22, 0.34)                # leaf depth over the rounded surface: back, middle, front
CREASE = 0.06
SIDE_MAX = 0.48; END_MAX = 0.45; TOP_MAX = 9.52; Y_MIN = 0.03; Y_LINK = 7.0; NEED = 1.2
LEAF_L = (1.95, 2.35); LEAF_W = (0.58, 0.68)  # length, width as a share of the length
SLOT = 1.3                                  # leaf lattice spacing (leaves on one level sit 1.73 slots apart)
CLUMP_U = 2.6; CLUMP_V = 2.3                # clump centres: the leaves round one centre fan out from it
RIM_A = (0.15, 0.4, 0.68); RIM_W = (0.4, 0.5, 0.36)    # pointed oval: rim points along the leaf and their half widths

def hedge_links(places, w, l):
    """Bot links within 12 studs of any placement's box (map axes)."""
    out = []
    for nm, a, b_ in S14.S14_LINKS:
        for _, (px, pz), _r in places:
            if seg_dist(px, pz, a, b_) < max(w, l) / 2 + 12: out.append((nm, a, b_)); break
    return out

def to_map(q, place):
    _, (px, pz), rot = place
    return (px - q[0], q[1], pz - q[2]) if rot else (px + q[0], q[1], pz + q[2])

def link_min_local(pts, places, links):
    best = (1e9, None, None)
    for q in pts:
        if q[1] >= Y_LINK: continue
        for pl in places:
            x, y, z = to_map(q, pl)
            for nm, a, b_ in links:
                d = seg_dist(x, z, a, b_)
                if d < best[0]: best = (d, nm, (round(x, 3), round(y, 3), round(z, 3)), pl[0])
    return best

def today_hedge(name):
    w, l, tag, seed = TODAY_HEDGE[name]; b = K2.hedge(w, l, tag, seed); b.finish(); return b

def hedge_body(rng, w, l):
    """The darker body under the leaves: the cover box 0.04 out, every edge but the ground ring rounded (radius 0.19,
    three segments), cut into roughly 2 stud cells, triangulated, every vertex pushed out up to 0.012 and slid up to
    0.03 along the surface (small facets where it shows in the gaps). Returns (verts, faces) in Roblox axes."""
    t = bmesh.new()
    W2, L2, H = w + 2 * BODY_OUT, l + 2 * BODY_OUT, TOPY + BODY_OUT
    bmesh.ops.create_cube(t, size=1.0); bmesh.ops.scale(t, vec=(W2, L2, H), verts=t.verts)
    bmesh.ops.translate(t, vec=(0, 0, H / 2), verts=t.verts)
    bmesh.ops.bevel(t, geom=[e for e in t.edges if not all(v.co.z < 1e-6 for v in e.verts)], offset=BODY_RAD + BODY_OUT,
                    segments=BODY_SEG, affect='EDGES', profile=0.5)
    t.normal_update()
    bmesh.ops.delete(t, geom=[f for f in t.faces if f.normal.z < -0.99], context='FACES')
    for ax, size in ((0, W2), (1, L2), (2, H)):
        n = max(2, int(round(size / BODY_STEP)))
        for k in range(1, n):
            co = [0.0, 0.0, 0.0]; no = [0.0, 0.0, 0.0]; no[ax] = 1.0
            co[ax] = (-size / 2 if ax < 2 else 0.0) + size * k / n
            bmesh.ops.bisect_plane(t, geom=t.verts[:] + t.edges[:] + t.faces[:], plane_co=co, plane_no=no)
    bmesh.ops.triangulate(t, faces=t.faces[:]); t.normal_update()
    moves = []
    for v in t.verts:
        nrm = v.normal.copy(); r = Vector((rng.r(-1, 1), rng.r(-1, 1), rng.r(-1, 1)))
        d = nrm * rng.r(0.0, BODY_JIT) + (r - nrm * r.dot(nrm)) * BODY_SLIDE
        if v.co.z < 1e-6: d.z = 0.0
        moves.append(d)
    for v, d in zip(t.verts, moves):
        v.co += d
        if v.co.z < 0.0: v.co.z = 0.0
    t.normal_update()
    verts = [(v.co.x, v.co.z, -v.co.y) for v in t.verts]; faces = []
    for f in t.faces:
        if f.normal.z > 0.7: col = 'LeafS' if rng.f() < 0.4 else 'S16HedgeD'
        else: col = 'S16HedgeDD' if rng.f() < 0.35 else 'S16HedgeD'
        faces.append(([v.index for v in f.verts], col))
    t.free()
    return verts, faces

class HFace:
    """One face of the hedge in unfolded (u, v) coordinates: N out, U and V along it, O the point u = v = 0 on the
    cover face, u flat for |u| <= uh - RAD, v flat between v0 and v1; past those the surface turns round the edge."""
    def __init__(s, name, O, U, V, N, uh, v0, v1, vr):
        s.name, s.O, s.U, s.V, s.N, s.uh, s.v0, s.v1, s.vr = name, Vector(O), Vector(U), Vector(V), Vector(N), uh, v0, v1, vr

def hedge_faces(w, l):
    big = 1e9
    return (HFace('top', (0, TOPY, 0), (1, 0, 0), (0, 0, 1), (0, 1, 0), w / 2, -l / 2 + RAD, l / 2 - RAD, (-l / 2, l / 2)),
            HFace('west', (-w / 2, 0, 0), (0, 0, 1), (0, 1, 0), (-1, 0, 0), l / 2, -big, TOPY - RAD, (0.0, TOPY)),
            HFace('east', (w / 2, 0, 0), (0, 0, -1), (0, 1, 0), (1, 0, 0), l / 2, -big, TOPY - RAD, (0.0, TOPY)),
            HFace('north', (0, 0, -l / 2), (-1, 0, 0), (0, 1, 0), (0, 0, -1), w / 2, -big, TOPY - RAD, (0.0, TOPY)),
            HFace('south', (0, 0, l / 2), (1, 0, 0), (0, 1, 0), (0, 0, 1), w / 2, -big, TOPY - RAD, (0.0, TOPY)))

def wrap(F, u, v, d):
    """A point d out from the rounded hedge surface at unfolded (u, v) of face F: flat on the face, round the edge
    on a quarter circle of radius RAD (plus d), then on down the next face. Returns (point, turned)."""
    def bend(x, lo, hi):
        c_ = min(max(x, lo), hi); e = (x - c_) / RAD; s_ = 1.0 if e >= 0 else -1.0; e = abs(e)
        if e <= math.pi / 2: return c_, s_ * e, 0.0
        return c_, s_ * math.pi / 2, (e - math.pi / 2) * RAD
    uc, au, ru = bend(u, -F.uh + RAD, F.uh - RAD); vc, av, rv = bend(v, F.v0, F.v1)
    c_ = F.O - F.N * RAD + F.U * uc + F.V * vc
    n = (F.N * (math.cos(au) + math.cos(av) - 1.0) + F.U * math.sin(au) + F.V * math.sin(av)).normalized()
    return c_ + n * (RAD + d) - F.N * (ru + rv), (abs(au) > 1e-6 or abs(av) > 1e-6)

def leaf_shape(F, S2, ang, L, W, base, tilt, lift):
    """A pointed oval leaf in face F from its stem S2 = (u, v), pointing at ang in the face, L long, W wide, lying
    base out from the surface, the tip tilt further out than the stem, the midrib raised CREASE over the rim so the
    two halves fold. Ten points: stem, tip, three rim points a side, two on the midrib; ten faces (five a half).
    Returns (points, faces as (indices, half, outward reference), touches an edge, folds over itself)."""
    du, dv = math.cos(ang), math.sin(ang); su, sv = -dv, du
    pts = []; uv = []; turned = False
    def at(a, s_, extra):
        nonlocal turned
        u = S2[0] + du * a * L + su * s_ * W; v = S2[1] + dv * a * L + sv * s_ * W
        p, tr = wrap(F, u, v, base + tilt * (a - 0.3) + extra + lift(u, v)); turned = turned or tr
        pts.append(p); uv.append((u, v))
    at(0, 0, 0); at(1, 0, 0)
    for a, ws in zip(RIM_A, RIM_W): at(a, ws, 0)
    for a, ws in zip(RIM_A, RIM_W): at(a, -ws, 0)
    at(0.42, 0, CREASE); at(0.7, 0, CREASE * 0.8)
    T = [((0, 2, 8), 0), ((2, 3, 8), 0), ((8, 3, 9), 0), ((3, 4, 9), 0), ((9, 4, 1), 0),
         ((0, 8, 5), 1), ((5, 8, 6), 1), ((8, 9, 6), 1), ((6, 9, 7), 1), ((9, 1, 7), 1)]
    tris = []; folded = False
    for idx, half in T:
        cu = sum(uv[i][0] for i in idx) / 3; cv = sum(uv[i][1] for i in idx) / 3
        nref = wrap(F, cu, cv, 1.0)[0] - wrap(F, cu, cv, 0.0)[0]
        n = tri_normal(pts[idx[0]], pts[idx[1]], pts[idx[2]])
        a_, b_, c_ = uv[idx[0]], uv[idx[1]], uv[idx[2]]
        w2 = (b_[0] - a_[0]) * (c_[1] - a_[1]) - (b_[1] - a_[1]) * (c_[0] - a_[0])
        flat = (F.U.cross(F.V)).dot(F.N)                                   # +1 or -1: how the face's (u, v) turn against N
        if n.length < 0.5 or (n.dot(nref) > 0) != (w2 * flat > 0) or abs(n.dot(nref.normalized())) < 0.2: folded = True
        tris.append((idx if n.dot(nref) >= 0 else (idx[0], idx[2], idx[1]), half, nref))
    return pts, tris, turned, folded

def tri_normal(a, b, c):
    n = (b - a).cross(c - a); return n.normalized() if n.length > 1e-12 else n

class HedgeBuild:
    """Leaves gathered for one hedge. A leaf is kept only if it passes the bounds, ground and link rules and cuts
    no leaf kept before it (the three depth levels keep overlapping leaves apart)."""
    CELL = 3.0
    def __init__(self, w, l, places, links, need):
        self.w, self.l, self.places, self.links, self.need = w, l, places, links, need
        self.leaves = []; self.grid = {}; self.tried = 0; self.rejected = {'bounds': 0, 'ground': 0, 'link': 0, 'cross': 0, 'folded': 0}
    def ok(self, P):
        w, l = self.w, self.l
        for q in P:
            if abs(q.x) > w / 2 + SIDE_MAX or abs(q.z) > l / 2 + END_MAX or q.y > TOP_MAX: self.rejected['bounds'] += 1; return False
            if q.y < Y_MIN: self.rejected['ground'] += 1; return False
        for q in P:
            if q.y >= Y_LINK: continue
            for pl in self.places:
                x, _, z = to_map((q.x, q.y, q.z), pl)
                for nm, a, b_ in self.links:
                    if seg_dist(x, z, a, b_) < self.need: self.rejected['link'] += 1; return False
        return True
    def cells(self, lo, hi):
        c = self.CELL
        return [(i, j, k) for i in range(int(math.floor(lo.x / c)), int(math.floor(hi.x / c)) + 1)
                for j in range(int(math.floor(lo.y / c)), int(math.floor(hi.y / c)) + 1)
                for k in range(int(math.floor(lo.z / c)), int(math.floor(hi.z / c)) + 1)]
    def free(self, P, tris):
        lo = Vector([min(q[i] for q in P) - 0.01 for i in range(3)]); hi = Vector([max(q[i] for q in P) + 0.01 for i in range(3)])
        tree = BVHTree.FromPolygons([tuple(q) for q in P], [t[0] for t in tris], epsilon=0.0); seen = set()
        for cl in self.cells(lo, hi):
            for li in self.grid.get(cl, ()):
                if li in seen: continue
                seen.add(li); o = self.leaves[li]
                if any(o[4][0][i] > hi[i] or o[4][1][i] < lo[i] for i in range(3)): continue
                if tree.overlap(o[5]): return None
        return lo, hi, tree
    def bare(self, p, n, reach):
        """True when a ray from p along -n meets no leaf within reach."""
        q = p - n * reach; lo = Vector([min(p[i], q[i]) for i in range(3)]); hi = Vector([max(p[i], q[i]) for i in range(3)]); seen = set()
        for cl in self.cells(lo, hi):
            for li in self.grid.get(cl, ()):
                if li in seen: continue
                seen.add(li); o = self.leaves[li]
                if any(o[4][0][i] > hi[i] or o[4][1][i] < lo[i] for i in range(3)): continue
                if o[5].ray_cast(p, -n, reach)[0] is not None: return False
        return True
    def add(self, F, S2, ang, L, W, levels, tilt, base, lift, tries=8, shrink=0.93):
        self.tried += 1
        for k in range(tries):
            for lev in levels:
                P, tris, turned, folded = leaf_shape(F, S2, ang, L, W, LEVELS[lev], tilt, lift)
                if folded: self.rejected['folded'] += 1; continue
                if not self.ok(P): continue
                fr = self.free(P, tris)
                if fr is None: self.rejected['cross'] += 1; continue
                lo, hi, tree = fr; li = len(self.leaves)
                self.leaves.append((P, tris, base + (1 if turned else 0), lev, (lo, hi), tree))
                for cl in self.cells(lo, hi): self.grid.setdefault(cl, []).append(li)
                return True
            ang += math.radians(14) * (k // 2 + 1) * (1 if k % 2 == 0 else -1)
            if k >= 2: L *= shrink; W *= shrink
        return False

def build_hedge(name, sp):
    """Leaves on a triangular lattice on each face (spacing SLOT * sp), each lattice point on a depth level that
    differs from its six neighbours (as the rose trellis tiles), so leaves overlap like scales without cutting each
    other. Each leaf points away from its nearest clump centre: on the walls bent toward straight down, on the top
    out toward the nearer long side, so the leaves read as clumps of five to nine fanned leaves. Leaves past an edge
    bend round it, which rounds the corners."""
    w, l, seed, places = HEDGES[name]; rng = Rng(seed)
    links = hedge_links(places, w, l)
    today = today_hedge(name); tpts = [R3(v.co) for p in today.pieces.values() for v in p.bm.verts]
    tmin = link_min_local(tpts, places, links)
    need = min(NEED, tmin[0] - 1e-4)
    hb = HedgeBuild(w, l, places, links, need)
    ph = (rng.r(0, 6.28), rng.r(0, 6.28))
    top_lift = lambda u, v: 0.03 + 0.02 * math.sin(0.9 * v + ph[0]) + 0.01 * math.sin(2.1 * v + 1.3 * u + ph[1])
    no_lift = lambda u, v: 0.0
    FS = hedge_faces(w, l); clumps = 0; s_ = SLOT * sp
    body = hedge_body(rng, w, l); budget = (TRI_TARGET - sum(len(f[0]) - 2 for f in body[1])) // 20 - 30   # leaves the triangle target allows (30 spare for drops)
    for F in FS:
        top = F.name == 'top'
        if top: u0, u1, v0, v1 = -F.uh - 0.25, F.uh + 0.25, -l / 2 + 0.1, l / 2 - 0.1
        else: u0, u1, v0, v1 = -F.uh - 0.1, F.uh + 0.1, 0.9, TOPY - 0.45
        # clump centres: a hex grid (on the top one row along the middle)
        cents = []
        if top:
            n = max(1, int(round((v1 - v0) / CLUMP_V)))
            cents = [(rng.r(-0.2, 0.2), v0 + 0.6 + (v1 - v0 - 1.2) * j / n) for j in range(n + 1)]
        else:
            dv = CLUMP_V * 0.866; nv = max(1, int(round((v1 - v0) / dv))); nu = max(1, int(round((u1 - u0) / CLUMP_U)))
            for j in range(nv + 1):
                for i in range(-1, nu + 2):
                    cents.append((u0 + (u1 - u0) * (i + (0.5 if j % 2 else 0.0)) / nu + rng.r(-0.25, 0.25), v1 + 0.3 - (v1 - v0) * j / nv))
        clumps += len(cents)
        slots = []
        nj = int((v1 - v0) / (s_ * 0.866)) + 1
        for j in range(nj + 1):
            for i in range(-nj, int((u1 - u0) / s_) + nj + 2):
                cu = u0 + i * s_ + j * s_ / 2 + rng.r(-0.08, 0.08) * s_; cv = v1 - j * s_ * 0.866 + rng.r(-0.08, 0.08) * s_
                if not (u0 - 0.05 <= cu <= u1 + 0.05 and v0 - 0.05 <= cv <= v1 + 0.05): continue
                slots.append((cu, cv, (i - j) % 3))
        for cu, cv, lev in slots:
            ku, kv = min(cents, key=lambda c: (c[0] - cu) ** 2 + (c[1] - cv) ** 2)
            ru, rv = cu - ku, cv - kv; rl = math.hypot(ru, rv)
            if top:
                out = (1.0 if cu >= 0 else -1.0, 0.0)
                if abs(cv) > l / 2 - 1.0: out = (out[0] * 0.5, 0.9 if cv > 0 else -0.9)
                du, dv = (ru / rl if rl > 1e-6 else 0) + out[0] * 0.8, (rv / rl if rl > 1e-6 else 0) + out[1] * 0.8
            else:
                du, dv = (ru / rl if rl > 1e-6 else 0), (rv / rl if rl > 1e-6 else 0) - 1.1
            a = math.atan2(dv, du) + math.radians(rng.r(-10, 10))
            L = rng.r(*LEAF_L) * sp ** 0.5; W = L * rng.r(*LEAF_W)
            S2 = (cu - math.cos(a) * 0.45 * L, cv - math.sin(a) * 0.45 * L)
            if top: base = 3 if rng.f() < 0.6 else 2
            else:
                r = rng.f(); base = 1 if r < 0.15 else (2 if r < 0.75 else 3)
                if cv < 3.5 and rng.f() < 0.6: base = max(1, base - 1)
                if cv > 7.0 and rng.f() < 0.5: base = min(3, base + 1)
            order = (lev,) + tuple(x for x in (2, 1, 0) if x != lev)
            if len(hb.leaves) >= budget: break
            hb.add(F, S2, a, L, W, order, rng.r(0.02, 0.07) if top else rng.r(0.0, 0.05), base, top_lift if top else no_lift)
    # fill: wherever a ray from outside reaches the body without meeting a leaf, try a smaller leaf there
    filled = 0
    for F in FS:
        top = F.name == 'top'
        us = [-F.uh + 0.2 + 0.45 * i for i in range(int((2 * F.uh - 0.4) / 0.45) + 1)]
        vs = [F.vr[0] + 0.2 + 0.45 * j for j in range(int((F.vr[1] - F.vr[0] - 0.4) / 0.45) + 1)]
        if not top: vs = [v for v in vs if v > 0.5]
        for v in reversed(vs):
            for u in us:
                if len(hb.leaves) >= budget: break
                p_out, _t = wrap(F, u, v, 0.6); n = (p_out - wrap(F, u, v, 0.0)[0]).normalized()
                if not hb.bare(p_out, n, 0.6 - BODY_OUT - 0.02): continue
                if top: a = (0.0 if u >= 0 else math.pi) + math.radians(rng.r(-40, 40))
                else: a = -math.pi / 2 + math.radians(rng.r(-40, 40))
                L = rng.r(1.4, 1.8); W = L * rng.r(*LEAF_W)
                S2 = (u - math.cos(a) * 0.45 * L, v - math.sin(a) * 0.45 * L)
                base = (3 if rng.f() < 0.5 else 2) if top else (1 if v < 3.5 else (2 if rng.f() < 0.7 else 3))
                if hb.add(F, S2, a, L, W, (2, 1, 0), rng.r(0.0, 0.04), base, top_lift if top else no_lift, tries=6): filled += 1
    hb.filled = filled
    hb.clumps = clumps; hb.today = today; hb.today_link = tmin; hb.body = body; hb.budget = budget
    return hb

def leaf_faces(hb, drop=(), backs=True):
    """Faces of the kept leaves (minus drop): fronts toned by the leaf's green, one step darker on the far half and
    on the back level, one up when the face looks up and one down when it looks down; backs in the body green on
    their own copies of the points, so each leaf is two-sided."""
    V = []; F = []
    for li, (P, tris, base, lev, _bb, _t) in enumerate(hb.leaves):
        if li in drop: continue
        o = len(V); V.extend(tuple(q) for q in P); ob = len(V)
        if backs: V.extend(tuple(q) for q in P)
        for idx, half, nref in tris:
            n = tri_normal(P[idx[0]], P[idx[1]], P[idx[2]])
            k = base - half - (1 if lev == 0 else 0) + (1 if n.y > 0.6 else 0) - (1 if n.y < -0.3 else 0)
            F.append(([o + i for i in idx], G_RAMP[min(max(k, 0), 3)], li))
            if backs: F.append(([ob + i for i in idx[::-1]], 'S16HedgeD', li))
    return V, F

def piece_from(name, verts, faces):
    """A Piece from Roblox points and faces [(indices, colour, ...)] (winding gives the facing)."""
    p = Piece(name); t = p.bm; c = p.col
    vs = [t.verts.new(B(q)) for q in verts]
    for f in faces:
        try: g = t.faces.new([vs[i] for i in f[0]])
        except ValueError: continue
        g[c] = ci(f[1])
    t.normal_update(); return p

def hedge_close(hb, drop):
    """Same-facing faces of different colours closer than 0.02 between the leaves and the body; returns the set of
    leaves to drop (the later leaf of each pair, or the leaf when the other face is the body)."""
    bv, bf = hb.body; lv, lf = leaf_faces(hb, drop, backs=False)          # fronts only: a back twin would hide its front from the rays
    verts = [B(q) for q in bv] + [B(q) for q in lv]; polys = [f[0] for f in bf] + [[len(bv) + i for i in f[0]] for f in lf]
    cols = [f[1] for f in bf] + [f[1] for f in lf]; owner = [-1] * len(bf) + [f[2] for f in lf]
    tree = BVHTree.FromPolygons(verts, polys, epsilon=0.0); out = set()
    for fi, poly in enumerate(polys):
        pts = [verts[i] for i in poly]; n = tri_normal(pts[0], pts[1], pts[2])
        if n.length < 0.5: continue
        cen = sum(pts, Vector()) / len(pts)
        for p0 in [cen] + [cen.lerp(q, 0.8) for q in pts]:
            o = p0 + n * 1e-3; t0 = 0.0
            for _ in range(8):
                lim = 0.021 - t0
                if lim <= 0: break
                loc, nrm, idx, dist = tree.ray_cast(o - n * t0, -n, lim)
                if loc is None: break
                t0 += dist + 1e-5
                if idx == fi: continue
                if nrm.dot(n) > 0.98 and cols[idx] != cols[fi] and owner[idx] != owner[fi]:
                    a, b_ = owner[fi], owner[idx]
                    out.add(max(a, b_) if min(a, b_) >= 0 else max(a, b_))
    return out

def hedge16(name):
    """Build a hedge, widening the clump spacing until it fits the triangle target, then drop leaves that would sit
    closer than 0.02 to a same-facing face of another colour."""
    sp = 1.0
    while True:
        hb = build_hedge(name, sp)
        tris = sum(len(f[0]) - 2 for f in hb.body[1]) + 20 * len(hb.leaves)
        print('S16 build', name, round(sp, 3), tris, len(hb.leaves), hb.filled, flush=True)
        if tris <= TRI_TARGET: break
        sp *= 1.03
    drop = set()
    for _ in range(6):
        more = hedge_close(hb, drop) - drop
        if not more: break
        drop |= more
    b = Build('GrandmasBackyard' + name, front_az=-125.0)
    bp = piece_from('Body', *hb.body); b.pieces['Body'] = bp
    lv, lf = leaf_faces(hb, drop); b.pieces['Leaves'] = piece_from('Leaves', lv, lf)
    b.notes = {'cover_box': [HEDGES[name][0], 9, HEDGES[name][1]], 'clump_spacing_scale': round(sp, 3), 'clumps': hb.clumps,
               'leaves': len(hb.leaves) - len(drop), 'leaves_tried': hb.tried, 'leaves_rejected': hb.rejected,
               'leaves_dropped_close': len(drop), 'link_need': round(hb.need, 4), 'leaves_filled': hb.filled,
               'leaves_by_level': [sum(1 for i, x in enumerate(hb.leaves) if x[3] == lv_ and i not in drop) for lv_ in (0, 1, 2)]}
    b.hb = hb
    return b

# =============================================================== checks
def bounds_of(b, mat=None):
    bm = bmesh_of(b, mat); vs = [R3(v.co) for v in bm.verts]; bm.free()
    return [[round(min(v[i] for v in vs), 3) for i in range(3)], [round(max(v[i] for v in vs), 3) for i in range(3)]]

def cover16(bm, w, l, h=9.0):
    """Each visible face of the cover box (west, east, north, south, top) sampled from outside on a 0.25 grid; rays
    skip faces turned away. A spot is open if the first face is more than 0.3 inside the box face or missing."""
    tree = BVHTree.FromBMesh(bm); lo, hi = (-w / 2, 0.0, -l / 2), (w / 2, h, l / 2); res = {}
    def first_seen(o, d, lim):
        t0 = 0.0
        for _ in range(32):
            loc, nrm, idx, dist = tree.ray_cast(o + d * t0, d, lim - t0)
            if loc is None: return None
            if nrm.dot(d) < -1e-6: return t0 + dist
            t0 += dist + 1e-4
        return None
    for name, ax, sg in (('west', 0, -1), ('east', 0, 1), ('north', 2, -1), ('south', 2, 1), ('top', 1, 1)):
        o1, o2 = [k for k in range(3) if k != ax]; n = [0, 0, 0]; n[ax] = sg; dn = Vector(B(n))
        cells = lambda a, c_: [a + 0.125 + 0.25 * i for i in range(int(round((c_ - a) / 0.25)))]
        e = {'samples': 0, 'open': 0}; pr = []
        for a in cells(lo[o1], hi[o1]):
            for c_ in cells(lo[o2], hi[o2]):
                q = [0, 0, 0]; q[ax] = hi[ax] if sg > 0 else lo[ax]; q[o1] = a; q[o2] = c_
                hit = first_seen(Vector(B(q)) + dn * 20.0, -dn, 40.0); e['samples'] += 1
                if hit is None or 20.0 - hit < -0.3:
                    # a ray that meets a leaf back face exactly where the leaf passes through the body steps past the
                    # body face too: look again 0.003 to each side before calling the spot open
                    for du, dw in ((0.003, 0), (-0.003, 0), (0, 0.003), (0, -0.003)):
                        q2 = list(q); q2[o1] += du; q2[o2] += dw
                        h2 = first_seen(Vector(B(q2)) + dn * 20.0, -dn, 40.0)
                        if h2 is not None and 20.0 - h2 >= -0.3: hit = h2; e['retried'] = e.get('retried', 0) + 1; break
                proud = None if hit is None else 20.0 - hit
                if proud is None or proud < -0.3:
                    e['open'] += 1; e.setdefault('first_open', [round(v, 2) for v in q])
                else: pr.append(proud)
        e['proud_min'] = round(min(pr), 3) if pr else None; e['proud_max'] = round(max(pr), 3) if pr else None
        res[name] = e
    return res

def nearest_reserved(b):
    return K2.colour_report(b)['nearest_reserved']

def pair_faces(b, close_lim=0.02):
    """Same-facing faces of different colours closer than close_lim, with the piece and face index of both faces
    (the pieces must be finished, so their faces are triangles in a fixed order)."""
    bm = bmesh.new(); bm.faces.layers.int.new('col'); bm.faces.layers.int.new('sm'); owners = []
    for nm, p in b.pieces.items():
        n0 = len(bm.faces); me = bpy.data.meshes.new('t'); p.bm.to_mesh(me); bm.from_mesh(me); bpy.data.meshes.remove(me)
        owners.extend((nm, i) for i in range(len(bm.faces) - n0))
    bm.faces.ensure_lookup_table(); bm.normal_update(); cl = bm.faces.layers.int['col']; tree = BVHTree.FromBMesh(bm); out = {}
    for f in bm.faces:
        if f.calc_area() < 1e-6: continue
        nn = f.normal; cen = f.calc_center_median()
        for p0 in [cen] + [cen.lerp(v.co, 0.8) for v in f.verts]:
            o = p0 + nn * 1e-3; t0 = 0.0
            for _ in range(8):
                lim = close_lim + 1e-3 - t0
                if lim <= 0: break
                loc, nrm, idx, dist = tree.ray_cast(o - nn * t0, -nn, lim)
                if loc is None: break
                t0 += dist + 1e-5
                if idx == f.index: continue
                g = bm.faces[idx]
                if nrm.dot(nn) > 0.98 and g[cl] != f[cl]:
                    key = (f.index, idx)
                    if key not in out:
                        out[key] = {'over': owners[f.index], 'under': owners[idx], 'cols': (K.NAMES[f[cl]], K.NAMES[g[cl]]), 'gap': round(t0 - 1e-3, 4),
                                    'areas': (round(f.calc_area(), 4), round(g.calc_area(), 4)), 'at': [round(c, 3) for c in R3(p0)]}
    bm.free(); return list(out.values())

def fix_pairs(b, rounds=4):
    """Faces that sat on another face of a different colour (closer than 0.02, so they flicker in game): the smaller
    face of each pair takes the colour of the larger one. Returns the faces changed."""
    changed = []
    for _ in range(rounds):
        prs = pair_faces(b)
        if not prs: break
        for e in prs:
            (pa, ia), (pb, ib) = e['over'], e['under']; sa, sb = e['areas']
            (pn, i, col) = (pa, ia, e['cols'][1]) if sa <= sb else (pb, ib, e['cols'][0])
            p = b.pieces[pn]; p.bm.faces.ensure_lookup_table(); f = p.bm.faces[i]
            if K.NAMES[f[p.col]] != col: f[p.col] = ci(col); changed.append([pn, i, col])
    return changed

def woodpile_fix(b):
    """Two small moves inside today's bounds so no face sits on another: the tarp top is 0.06 narrower (its sides now
    sit inside the hanging flaps, not on their outer faces) and the straps are 0.015 thinner from the front (the
    buckle fronts stand 0.025 off them, not 0.01). The bounds do not change: the flaps and the end slats set them."""
    for nm, p in b.pieces.items():
        if nm == 'TarpTop':
            for v in p.bm.verts: v.co.x *= 2.94 / 3.0
        elif nm.startswith('Strap_'):
            for v in p.bm.verts:
                s_ = 1.0 if v.co.x > 0 else -1.0; v.co.x = s_ * (1.42 + (abs(v.co.x) - 1.42) * (0.055 / 0.07))
    b.notes['set16_moves'] = 'TarpTop x scaled 2.94/3.0; straps 0.07 -> 0.055 thick, back face kept at 1.42'

def check_recolour(name, new, old):
    """Shed16 / Woodpile16 against today's build: bounds (must match to 0.001), triangles, coplanar pairs, colours."""
    pv = PIVOT[name]; T = Matrix.Translation(B(pv))
    bn, bo = bounds_of(new, T), bounds_of(old, T)
    diff = max(abs(bn[k][i] - bo[k][i]) for k in (0, 1) for i in range(3))
    bm = bmesh_of(new); cp = close_pairs(bm); tris = len(bm.faces)
    bmo = bmesh_of(old); cpo = close_pairs(bmo); same = len(bmo.faces) == tris
    pts = [R3(v.co) for v in bm.verts]; bm.free(); bmo.free()
    lk = S14.link_min([(x + pv[0], y, z + pv[2]) for x, y, z in pts])
    st = STUDIO[name]; studio_lo = [round(st[1][i] - st[0][i] / 2, 3) for i in range(3)]; studio_hi = [round(st[1][i] + st[0][i] / 2, 3) for i in range(3)]
    sd = max(abs(bn[0][i] - studio_lo[i]) for i in range(3)); sd = max(sd, max(abs(bn[1][i] - studio_hi[i]) for i in range(3)))
    out = {'triangles': tris, 'triangles_today': len(bmo.faces) if False else None, 'bounds_map_new': bn, 'bounds_map_today': bo,
           'bounds_diff': round(diff, 4), 'bounds_match_0.001': diff <= 0.001, 'studio_bounds_map': [studio_lo, studio_hi],
           'studio_diff': round(sd, 4), 'coplanar_pairs': sum(e['n'] for e in cp.values()), 'coplanar': cp,
           'coplanar_pairs_today': sum(e['n'] for e in cpo.values()), 'same_triangle_count': same,
           'nearest_reserved': nearest_reserved(new), 'link_min': [round(lk[0], 4), lk[1], lk[2]], 'colours': K2.colour_report(new)['colours']}
    out['triangles_today'] = out['triangles'] if same else None
    out['ok'] = out['bounds_match_0.001'] and out['coplanar_pairs'] == 0 and out['nearest_reserved'][0] >= 70 and tris <= CAP
    print('S16', name, json.dumps({k: v for k, v in out.items() if k != 'coplanar'}))
    if cp:
        for e in pair_faces(new): print('S16 pair', name, e)
    out['recoloured_faces'] = getattr(new, 'fixed', [])
    return out

def check_hedge(name, b):
    w, l, seed, places = HEDGES[name]; hb = b.hb
    bm = bmesh_of(b); tris = len(bm.faces)
    cov = cover16(bm, w, l)
    bbody = Build('body'); bbody.pieces['Body'] = b.pieces['Body']; bmb = bmesh_of(bbody); body_cov = cover16(bmb, w, l); bmb.free()
    cp = close_pairs(bm)
    pts = [R3(v.co) for v in bm.verts]
    new_link = link_min_local(pts, places, hedge_links(places, w, l))
    lo = [round(min(v[i] for v in pts), 3) for i in range(3)]; hi = [round(max(v[i] for v in pts), 3) for i in range(3)]
    tb = bounds_of(hb.today)
    bdiff = max(max(abs(lo[i] - tb[0][i]), abs(hi[i] - tb[1][i])) for i in range(3))
    # leaf proud: how far leaf points stand outside each box face (sides, ends, top)
    lpts = [R3(v.co) for v in b.pieces['Leaves'].bm.verts]
    lp = {'sides_x': round(max(abs(q[0]) for q in lpts) - w / 2, 3), 'ends_z': round(max(abs(q[2]) for q in lpts) - l / 2, 3), 'top_y': round(max(q[1] for q in lpts) - 9.0, 3)}
    out = {'triangles': tris, 'cap': CAP, 'bounds_local_new': [lo, hi], 'bounds_local_today': tb, 'bounds_diff_max': round(bdiff, 3),
           'cover': cov, 'open_spots': sum(e['open'] for e in cov.values()), 'samples': sum(e['samples'] for e in cov.values()),
           'proud_all': [min(e['proud_min'] for e in cov.values()), max(e['proud_max'] for e in cov.values())],
           'proud_body': [min(e['proud_min'] for e in body_cov.values() if e['proud_min'] is not None), max(e['proud_max'] for e in body_cov.values() if e['proud_max'] is not None)],
           'body_open': sum(e['open'] for e in body_cov.values()), 'leaf_proud_max': lp,
           'coplanar_pairs': sum(e['n'] for e in cp.values()), 'coplanar': cp, 'nearest_reserved': nearest_reserved(b),
           'link_today': [round(hb.today_link[0], 4), hb.today_link[1], hb.today_link[2], hb.today_link[3]],
           'link_new': [round(new_link[0], 4), new_link[1], new_link[2], new_link[3]], 'link_need': round(hb.need, 4),
           'placements': [[p[0], list(p[1]), 'turned 180' if p[2] else 'no turn'] for p in places], 'notes': {k: v for k, v in b.notes.items()}}
    out['ok'] = (tris <= CAP and out['open_spots'] == 0 and out['coplanar_pairs'] == 0 and out['nearest_reserved'][0] >= 70
                 and new_link[0] >= min(NEED, hb.today_link[0]) - 1e-4 and bdiff <= 0.3)
    bm.free()
    print('S16', name, json.dumps({k: v for k, v in out.items() if k not in ('cover', 'coplanar')}))
    for k, e in cov.items(): print('S16 cover', name, k, e)
    if cp: print('S16', name, 'coplanar', cp)
    return out

# =============================================================== renders (render only context, never exported)
def to_piece(name, bm):
    p = Piece(name); p.bm.free(); p.bm = bm; p.col = bm.faces.layers.int['col']; p.sm = bm.faces.layers.int['sm']; return p

def placed(b, pivot, rot=False, name=None):
    M = Matrix.Translation(B(pivot)) @ (Matrix.Rotation(math.pi, 4, 'Z') if rot else Matrix.Identity(4))
    return to_piece(name or b.name, bmesh_of(b, M))

def fence_stand_in():
    p = Piece('FenceStandIn')
    p.box(0.5, 12.0, 102.0, 65.2, 0.0, 0.0, 'StoneS', bevel=0.02)
    for k in range(13): p.box(1.6, 12.98, 1.67, 65.2, 0.0, -41.04 + 8.21 * (k - 1), 'StoneD', bevel=0.04)
    p.box(130.0, 12.0, 0.5, 0.0, 0.0, 50.0, 'StoneS', bevel=0.02)
    return p

def potting_bench_placed():
    b = K2.potting_bench(); b.finish(); c = b.centre                        # Studio: centre (48, 1.675, 18), turned 180
    pv = (48.0 + c[0], 1.675 - c[1], 18.0 + c[2])
    return placed(b, pv, rot=True, name='PottingBench')

def set_look(world, floor, sun=(1.0, 0.94, 0.86)):
    sc = bpy.context.scene
    sc.world.node_tree.nodes['Background'].inputs[0].default_value = world + (1,)
    bpy.data.materials['floor'].node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = floor + (1,)
    bpy.data.objects['sun'].data.color = sun; bpy.data.objects['sun'].data.energy = 3.4
    sc.world.node_tree.nodes['Background'].inputs[1].default_value = 0.8

def render16(parts, shots, floor_y=0.0, floor_r=300):
    sc = bpy.context.scene; cam = sc.camera; sun = bpy.data.objects['sun']; mat = bpy.data.materials['vc']; fmat = bpy.data.materials['floor']; obs = []
    for p in parts:
        ob = p.to_object(); ob.data.materials.append(mat); obs.append(ob)
    gm = bpy.data.meshes.new('floor'); r = floor_r
    gm.from_pydata([B((-r, floor_y, -r)), B((r, floor_y, -r)), B((r, floor_y, r)), B((-r, floor_y, r))], [], [(0, 1, 2, 3)])
    fl = bpy.data.objects.new('floor', gm); sc.collection.objects.link(fl); gm.materials.append(fmat); obs.append(fl)
    os.makedirs(QA, exist_ok=True)
    for name, eye, look, lens, res, light in shots:
        sc.render.resolution_x, sc.render.resolution_y = res; cam.data.type = 'PERSP'; cam.data.clip_start = 0.1; cam.data.clip_end = 2000
        cam.data.lens = lens; cam.location = B(eye); cam.rotation_euler = (B(look) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sun.rotation_euler = B(light).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(QA, f'{name}.jpg'); bpy.ops.render.render(write_still=True)
    for o in obs:
        me = o.data; bpy.data.objects.remove(o)
        if me.users == 0: bpy.data.meshes.remove(me)

SKY = (0.55, 0.75, 0.95); LAWN = (0.36, 0.6, 0.33); WARM = (0.95, 0.9, 0.84); GREY = (0.42, 0.42, 0.42)
LSW = (-0.45, -0.75, 0.5)        # sun from the south-west, high
LNW = (-0.5, -0.75, -0.35)
RES = (1200, 800)

def shed_renders(shed_new, wp_new, wp_alt):
    shed_old = K2.garden_shed(); shed_old.finish(); wp_old = K2.woodpile(); wp_old.finish(); ls = K2.log_store(); ls.finish()
    ctx = [placed(ls, PIVOT['LogStore'], name='LogStore'), potting_bench_placed(), fence_stand_in()]
    set_look(SKY, LAWN)
    for tag, sh, wp in (('today', shed_old, wp_old), ('new', shed_new, wp_new), ('alt', shed_new, wp_alt)):
        S = placed(sh, PIVOT['Shed16'], name='Shed'); Wp = placed(wp, PIVOT['Woodpile16'], name='Woodpile')
        shots = [(f'shed_ctx_{tag}', (48, 6.5, 30), (57, 5, 6), 24, RES, LSW), (f'woodpile_ctx_{tag}', (14, 6.5, 26), (40, 5, -2), 26, RES, LSW)]
        if tag != 'alt':
            render16([S], [(f'shed_front_{tag}', (24, 6.5, 4), (56, 6.5, 0), 30, RES, LSW), (f'shed_quarter_{tag}', (30, 8, 30), (56, 6, 0), 30, RES, LSW),
                           (f'shed_close_{tag}', (44.5, 5.5, 10), (50, 5, 3), 30, RES, LSW)])
            render16([Wp], [(f'woodpile_quarter_{tag}', (18, 8.5, 16), (34.5, 5, -4.5), 30, RES, LSW)])
        render16([S, Wp] + ctx, shots)

def hedge_renders(news):
    set_look(SKY, LAWN)
    for name, b in news.items():
        w, l, seed, places = HEDGES[name]; today = b.hb.today
        for tag, hb_ in (('today', today), ('new', b)):
            P = placed(hb_, (0, 0, 0), name='H')
            render16([P], [(f'{name}_30_{tag}', (-w / 2 - 30, 5.6, -6), (0, 4.6, 0), 30, RES, LSW),
                           (f'{name}_5_{tag}', (-w / 2 - 5, 5.6, -2.5), (-w / 2, 5.0, 1.0), 24, RES, LSW),
                           (f'{name}_corner_{tag}', (-w / 2 - 4, 10.5, -l / 2 - 4), (0, 8.0, -l / 2 + 2), 26, RES, LSW)])
    # the hedge east of the storm centre, in the map, with the shed yard behind
    wp = woodpile16(); woodpile_fix(wp); wp.finish(); bs = K2.bin_store(); bs.finish(); la = K2.laundry_line('LaundryE', 1202); la.finish()
    ctx = [placed(wp, PIVOT['Woodpile16'], name='Woodpile'), placed(bs, (36, 0, -26.5), name='BinStore'), placed(la, (16.25, 0, 9), name='LaundryE'), fence_stand_in()]
    sh = shed16(); sh.finish(); ctx.append(placed(sh, PIVOT['Shed16'], name='Shed'))
    for tag in ('today', 'new'):
        parts = []
        for name, b in news.items():
            src = b.hb.today if tag == 'today' else b
            for _, pv, rot in HEDGES[name][3]: parts.append(placed(src, (pv[0], 0, pv[1]), rot=rot, name=name))
        render16(parts + ctx, [(f'storm_e_{tag}', (-1, 5.6, -13), (60, 5, -13), 24, RES, LSW),
                               (f'hedge_sw_{tag}', (-12, 5.6, 30), (-29.5, 4.5, 42), 26, RES, LSW)])
    tr = K2.rose_trellis(); tr.finish()
    render16([placed(tr, (0, 0, 0), name='Trellis')], [('trellis_5_ref', (5.5, 5.6, -2.5), (1.0, 5.0, 1.0), 24, RES, (0.45, -0.75, 0.5))])

# =============================================================== run
def merged_entry(name, b, chk, pivot, placement):
    m = K2.merged(b); lo, hi = m.lo, m.hi
    bl = [[round(lo.x, 3), round(lo.z, 3), round(-hi.y, 3)], [round(hi.x, 3), round(hi.z, 3), round(-lo.y, 3)]]
    e = {'name': m.name, 'triangles': m.tris, 'size': m.size, 'centre_from_origin': m.centre, 'pivot': list(pivot) if pivot else None,
         'placement': placement, 'bounds_local': bl, 'checks': chk}
    if pivot: e['bounds_map'] = [[round(bl[k][i] + pivot[i], 3) for i in range(3)] for k in (0, 1)]
    return m, e

def run():
    if RENDER: K2.setup_render()
    results = {}; bad = False
    shed = shed16(); shed.finish(); shed.fixed = fix_pairs(shed); old = K2.garden_shed(); old.finish()
    results['Shed16'] = (shed, check_recolour('Shed16', shed, old))
    wp = woodpile16(); woodpile_fix(wp); wp.finish(); wp.fixed = fix_pairs(wp); wold = K2.woodpile(); wold.finish()
    results['Woodpile16'] = (wp, check_recolour('Woodpile16', wp, wold))
    hedges = {}
    for name in HEDGES:
        b = hedge16(name); b.finish(); hedges[name] = b
        results[name] = (b, check_hedge(name, b))
    for k, (b, chk) in results.items():
        bad = bad or not chk['ok']; print('S16', k, 'OK' if chk['ok'] else 'FAIL')
    if RENDER:
        alt = woodpile16('P'); woodpile_fix(alt); alt.finish(); fix_pairs(alt)
        shed_renders(shed, wp, alt); hedge_renders(hedges)
    if EXPORT16:
        assert not bad, 'a set 16 check failed: nothing written'
        import glb
        items = []; manifest = {'set': 16, 'meshes': []}
        for name, (b, chk) in results.items():
            if name in HEDGES:
                pls = HEDGES[name][3]
                pv = None
                place = ('Local axes as today (x across the hedge, z along it), pivot at the cover box bottom centre. Place at '
                         + '; '.join(f'{p[0]}: pivot ({p[1][0]}, 0, {p[1][1]}), {"turned 180 about Y" if p[2] else "no turn"}' for p in pls)
                         + ', CFrame = pivot CFrame * centre_from_origin. Replaces ' + ', '.join(f'Hedges.Hedge_{p[0]}_Leaves' for p in pls) + '.')
                chk = dict(chk); chk['pivots_map'] = [[p[1][0], 0.0, p[1][1]] for p in pls]
            else:
                pv = PIVOT[name]
                place = (f'Map axes, pivot {pv}, no rotation, CFrame = pivot + centre_from_origin (the same CFrame as today\'s '
                         + ('Kit2.Detail3.Shed' if name == 'Shed16' else 'Kit2.ShedYard.Woodpile') + ').')
            m, e = merged_entry(name, b, {k: v for k, v in chk.items() if k != 'coplanar'}, pv, place)
            manifest['meshes'].append(e); items.append((m.name, m.pieces[m.name].arrays()))
            print(f'KIT2 set16 export {m.name}: {m.tris} tris, size {m.size}, centre {m.centre}')
        path = os.path.join(OUT, 'grandmas_backyard_map_meshes_16.glb'); glb.write_glb(path, items)
        manifest['glb'] = os.path.basename(path); manifest['glb_bytes'] = os.path.getsize(path)
        manifest['total_triangles'] = sum(e['triangles'] for e in manifest['meshes'])
        manifest['awning'] = 'lilac Lav #B49AE6 and cream Daisy #FFF7EC stripes (variant L)'
        manifest['placement'] = ('Not placed. When chosen: move Kit2.Detail3.Shed, Kit2.ShedYard.Woodpile and the four Hedges.*_Leaves '
                                 'MeshParts to ServerStorage.I99Kit2Backup with a Set16_ prefix and I99OrigParent; put the new meshes in their '
                                 'place with the same names, parents and CFrames (Hedge3x16F serves both Hedge_SW_Leaves and Hedge_SE_Leaves). '
                                 'The log store is unchanged.')
        json.dump(manifest, open(os.path.join(OUT, 'manifest_16.json'), 'w'), indent=1)
        print('KIT2 set16 export total', len(items), 'meshes', manifest['total_triangles'], 'tris', manifest['glb_bytes'], 'bytes')
    print('KIT2 set16', 'PROBLEMS FOUND' if bad else 'ok')

if __name__ == '__main__':
    run()
