# Grandma's Backyard mesh kit 2 (#99): props built as many named pieces, checked for clipping, looked at, and only
# then merged. Headless:
#   blender -b --factory-startup --python tools/map-meshes/grandmas_backyard/kit2.py -- <out dir> [--render] [name ...]
#   ... kit2.py -- <upload dir> --export [--render]   merges each approved prop of set 02 into one mesh and writes
#       grandmas_backyard_map_meshes_02.glb, manifest_02.json and (with --render) qa02/<prop>_<view>.jpg
#   ... kit2.py -- <upload dir> --export03 [--render]  the same for set 03 (the three hedges)
#   ... kit2.py -- <upload dir> --export04 [--render]  the same for set 04 (the two bean rows and the rose row)
#   ... kit2.py -- <upload dir> --export05 [--render]  the same for set 05 (the three veg beds and the picnic table)
#   ... kit2.py -- <upload dir> --export06 [--render]  the same for set 06 (the detail pass: fence props, gnome, table top, tea set, trunk)
#   ... kit2.py -- <upload dir> --export07 [--render]  the same for set 07 (detail pass 2: shed tools, wheelbarrow, bird bath, laundry basket, potting bench)
#   ... kit2.py -- <upload dir> --export08 [--render]  the same for set 08 (the garden shed and the wishing well, built in map axes over their cover boxes)
#   ... kit2.py -- <upload dir> --export09 [--render]  the same for set 09 (swing seat, bin store, patio bench, tree ring bench, each over its cover box)
#   ... kit2.py -- <upload dir> --export10 [--render]  the same for set 10 (the brick BBQ fireplace over its cover box)
#   ... kit2.py -- <upload dir> --export11 [--render]  the same for set 11 (fence and house wall modules in local axes; renders
#       the modules placed together to qa11/<view>.jpg)
#   ... kit2.py -- <upload dir> --export12 [--render]  the same for set 12 (the two laundry lines, the rose trellis and the canopy
#       blossom clusters, in map axes; renders to qa12/<prop>_<view>.jpg, the clusters shown with the canopy and lanterns)
# Writes <out dir>/kit2_report.json (pieces, triangles, sizes, clip check) and, with --render, qa2/<prop>_<view>.jpg.
# Same rules as kit.py (imported for Prop, PAL and the helpers): Roblox axes in every call (x east, y up, z south,
# studs), front = -Z, origin at bottom centre, flat sRGB vertex colours, 1-segment bevels, no random module (Rng below
# is a fixed sequence, so the same script gives the same meshes).
import bpy, bmesh, sys, os, json, math
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
sys.dont_write_bytecode = True
import kit as K
from kit import Prop, ci, B, scallop

OUT = K.OUT; RENDER = K.RENDER; ONLY = K.ONLY
EXPORT = '12' if '--export12' in K.argv else '11' if '--export11' in K.argv else '10' if '--export10' in K.argv else '09' if '--export09' in K.argv else '08' if '--export08' in K.argv else '07' if '--export07' in K.argv else '06' if '--export06' in K.argv else '05' if '--export05' in K.argv else '04' if '--export04' in K.argv else '03' if '--export03' in K.argv else '02' if '--export' in K.argv else None   # merge the approved props (APPROVED below) and write the GLB and its manifest
PROP_BUDGET = 12000   # hedges, bean rows: 5,000; veg beds: 6,000 (checked in the reports)
RESERVED = {'Curse green': (0x8B, 0xE3, 0x3B), 'HUD yellow': (0xFF, 0xDC, 0x5A), 'Danger': (0xFF, 0x55, 0x32)}

class Rng:
    def __init__(self, seed): self.s = seed * 7919 + 17
    def f(self):
        self.s = (self.s * 1103515245 + 12345) & 0x7fffffff
        return self.s / 0x7fffffff
    def r(self, a, b): return a + (b - a) * self.f()
    def pick(self, seq): return seq[min(int(self.f() * len(seq)), len(seq) - 1)]

# =============================================================== piece primitives
class Piece(Prop):
    def _faces_between(self, t, ra, rb, color, smooth, closed=True):
        c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']; n = len(ra)
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            f = t.faces.new((ra[i], ra[j], rb[j], rb[i]))
            f[c] = ci(color(i) if callable(color) else color); f[s] = 1 if smooth else 0

    def torus(self, R, r, x, y, z, tone, seg=28, sides=8, shape=None, arc=None, squash=1.0):
        """Ring lying flat, centre (x, y, z). tone = (top, side, under) by the tube angle. shape(theta) -> (dy, dR)
        bends it (a saggy air ring). arc = (a0, a1) degrees builds only that part of the ring (open ends)."""
        t = self._tmp()
        a0, a1 = (0.0, 360.0) if not arc else arc
        n = seg if not arc else max(1, int(round(seg * (a1 - a0) / 360.0)))
        rings = []
        for i in range(n + (1 if arc else 0)):
            th = math.radians(a0 + (a1 - a0) * i / n)
            dy, dR = shape(th) if shape else (0.0, 0.0)
            ring = []
            for j in range(sides):
                ph = 2 * math.pi * (j + 0.5) / sides
                rad = R + dR + r * math.cos(ph)
                ring.append(t.verts.new(B((x + rad * math.cos(th), y + dy + r * squash * math.sin(ph), z + rad * math.sin(th)))))
            rings.append(ring)
        def col(j):
            m = math.sin(2 * math.pi * (j + 1.0) / sides)
            return tone[0] if m > 0.55 else (tone[2] if m < -0.55 else tone[1])
        for i in range(len(rings) - 1 if arc else len(rings)):
            self._faces_between(t, rings[i], rings[(i + 1) % len(rings)], col, True)
        bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
        self._merge(t)

    def tube(self, pts, r, color, sides=6, radii=None, smooth=True, caps=True):
        """Swept tube through Roblox points with mitred joints (hose, handles)."""
        P = [B(p) for p in pts]; n = len(P)
        t = self._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
        tang = [(P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized() for i in range(n)]
        nrm = tang[0].cross(Vector((0, 0, 1)))
        if nrm.length < 1e-4: nrm = tang[0].cross(Vector((1, 0, 0)))
        nrm.normalize(); rings = []
        for i in range(n):
            if i: nrm = tang[i - 1].rotation_difference(tang[i]) @ nrm
            nrm = (nrm - tang[i] * nrm.dot(tang[i])).normalized()
            bi = tang[i].cross(nrm); rr = radii[i] if radii else r
            rings.append([t.verts.new(P[i] + (nrm * math.cos(2 * math.pi * k / sides) + bi * math.sin(2 * math.pi * k / sides)) * rr)
                          for k in range(sides)])
        for i in range(n - 1):
            self._faces_between(t, rings[i], rings[i + 1], color, smooth)
        if caps:
            for ring in (rings[0], rings[-1]):
                f = t.faces.new(ring); f[c] = ci(color); f[s] = 0
        bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
        self._merge(t)

    def lump(self, sx, sy, sz, x, y, z, tone, rng, bevel=0.3, jit=0.07, rot=None, clamp=None, ico=False, up=0.5, down=-0.2, boxed=0.6):
        """Chunky faceted leaf or stone mass centred on (x, y, z): a chamfered box (or a boxed icosphere) with
        nudged corners. tone = (up, side, under) by face normal. clamp = (x0, x1, y0, y1, z0, z1) in Roblox space."""
        t = self._tmp()
        if ico:
            bmesh.ops.create_icosphere(t, subdivisions=2, radius=0.6)
            for v in t.verts:
                v.co = Vector([math.copysign(min(abs(q) / 0.6, 1.0) ** boxed * 0.5, q) for q in v.co])
        else:
            bmesh.ops.create_cube(t, size=1.0)
            bmesh.ops.bevel(t, geom=t.edges[:], offset=bevel, segments=1, affect='EDGES', profile=0.5)
        for v in t.verts:
            v.co += Vector((rng.r(-jit, jit), rng.r(-jit, jit), rng.r(-jit, jit)))
        bmesh.ops.scale(t, vec=(sx, sz, sy), verts=t.verts)
        self._xf(t, rot, (x, y, z))
        if clamp:
            x0, x1, y0, y1, z0, z1 = clamp
            for v in t.verts:
                v.co.x = min(max(v.co.x, x0), x1); v.co.z = min(max(v.co.z, y0), y1); v.co.y = min(max(v.co.y, -z1), -z0)
        bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
        c = t.faces.layers.int['col']; t.normal_update()
        for f in t.faces:
            f[c] = ci(tone[0]) if f.normal.z > up else (ci(tone[2]) if f.normal.z < down else ci(tone[1]))
        self._merge(t)


    def plate(self, outline, th, x, y, z, yaw, color, side=None):
        """Upright flat shape: outline = [(u, v)] with u to the right and v up, th thick, facing yaw degrees
        (0 = faces -Z)."""
        a = math.radians(yaw); f = Vector((math.sin(a), 0, -math.cos(a))); rt = Vector((math.cos(a), 0, math.sin(a)))
        t = self._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']; o = Vector((x, y, z))
        fr = [t.verts.new(B(o + rt * u + Vector((0, v, 0)) + f * th / 2)) for (u, v) in outline]
        bk = [t.verts.new(B(o + rt * u + Vector((0, v, 0)) - f * th / 2)) for (u, v) in outline]
        g = t.faces.new(fr); g[c] = ci(color); g = t.faces.new(list(reversed(bk))); g[c] = ci(color)
        self._faces_between(t, fr, bk, side or color, False)
        bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
        self._merge(t)

    def disc(self, x, y, z, bands, sides=24, phase=0.0):
        """Flat rings facing up at height y: bands = [(outer radius, colour)] from the centre out."""
        t = self._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']; prev = None
        for (r, color) in bands:
            ring = [t.verts.new(B((x + r * math.cos(phase + 2 * math.pi * i / sides), y, z + r * math.sin(phase + 2 * math.pi * i / sides))))
                    for i in range(sides)]
            if prev is None:
                f = t.faces.new(ring); f[c] = ci(color)
            else:
                self._faces_between(t, prev, ring, color, False)
            prev = ring
        bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
        for f in t.faces:
            if f.normal.z < 0: f.normal_flip()
        self._merge(t)

    def arc_mark(self, x, y, z, r0, r1, a0, a1, color, n=8):
        """Flat ring segment facing up (a ripple line on water)."""
        t = self._tmp(); c = t.faces.layers.int['col']
        inner = []; outer = []
        for i in range(n + 1):
            a = math.radians(a0 + (a1 - a0) * i / n); k = math.sin(math.pi * i / n) * 0.5 + 0.5  # thin at the ends
            rm = (r0 + r1) / 2; hw = (r1 - r0) / 2 * k
            inner.append(t.verts.new(B((x + (rm - hw) * math.cos(a), y, z + (rm - hw) * math.sin(a)))))
            outer.append(t.verts.new(B((x + (rm + hw) * math.cos(a), y, z + (rm + hw) * math.sin(a)))))
        for i in range(n):
            f = t.faces.new((inner[i], inner[i + 1], outer[i + 1], outer[i])); f[c] = ci(color)
        bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
        for f in t.faces:
            if f.normal.z < 0: f.normal_flip()
        self._merge(t)

    def ball(self, r, x, y, z, gores, seg=12, rings=8, tilt=(0, 0, 0), cap='White'):
        """Striped ball: gores = colours round the axis, with a small cap disc on each pole."""
        t = self._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
        rows = []
        for k in range(1, rings):
            la = math.pi * k / rings
            rows.append([t.verts.new((r * math.sin(la) * math.cos(2 * math.pi * i / seg), r * math.sin(la) * math.sin(2 * math.pi * i / seg), r * math.cos(la)))
                         for i in range(seg)])
        top = t.verts.new((0, 0, r)); bot = t.verts.new((0, 0, -r))
        g = lambda i: gores[(i * len(gores)) // seg]
        for i in range(seg):
            j = (i + 1) % seg
            f = t.faces.new((top, rows[0][i], rows[0][j])); f[c] = ci(cap); f[s] = 1
            f = t.faces.new((bot, rows[-1][j], rows[-1][i])); f[c] = ci(cap); f[s] = 1
            for k in range(len(rows) - 1):
                f = t.faces.new((rows[k][i], rows[k + 1][i], rows[k + 1][j], rows[k][j])); f[c] = ci(g(i)); f[s] = 1
        bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
        self._xf(t, tilt, (x, y, z)); self._merge(t)

    def log(self, cu, cv, r, w0, w1, frame, rng, sides=8, flat=None, rings=True, bark='Cocoa', face='Wood', line='WoodS'):
        """One split log. Its cross-section sits inside the circle (cu, cv, r); it runs from w0 (open, against the
        back board) to the cut end at w1. frame(u, v, w) gives the Roblox point. flat = (angle, k): a split face."""
        t = self._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
        ph = rng.r(0, 2 * math.pi); pts = []; cutf = []
        for i in range(sides):
            a = ph + 2 * math.pi * i / sides; rr = r * rng.r(0.93, 1.0)
            p = [rr * math.cos(a), rr * math.sin(a)]; fl = False
            if flat:
                d = (math.cos(flat[0]), math.sin(flat[0])); sdist = p[0] * d[0] + p[1] * d[1] - flat[1] * r
                if sdist > 0: p = [p[0] - sdist * d[0], p[1] - sdist * d[1]]; fl = True
            pts.append(p); cutf.append(fl)
        pith = (rng.r(-0.1, 0.1) * r, rng.r(-0.1, 0.1) * r)
        if flat: pith = (pith[0] - 0.2 * r * math.cos(flat[0]), pith[1] - 0.2 * r * math.sin(flat[0]))
        sg = 1.0 if w1 > w0 else -1.0; ch = min(0.1, 0.16 * r)
        def ring(scale, w):
            return [t.verts.new(B(frame(cu + pith[0] + (p[0] - pith[0]) * scale, cv + pith[1] + (p[1] - pith[1]) * scale, w))) for p in pts]
        side_col = lambda i: 'WoodL' if (cutf[i] and cutf[(i + 1) % sides]) else bark
        r0 = ring(1.0, w0); r1 = ring(1.0, w1 - sg * ch); r2 = ring(0.86, w1)
        self._faces_between(t, r0, r1, side_col, False)
        self._faces_between(t, r1, r2, side_col, False)
        last = r2
        if rings:
            r3 = ring(0.56, w1); r4 = ring(0.46, w1)
            self._faces_between(t, r2, r3, face, False); self._faces_between(t, r3, r4, line, False); last = r4
        f = t.faces.new(last); f[c] = ci(face); f[s] = 0
        bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
        self._merge(t)

class Build:
    """One prop as named pieces. forbid() lists piece groups (by name prefix) that must never intersect."""
    def __init__(self, name, front_az=-35.0, detail=None):
        self.name = name; self.pieces = {}; self.rules = []; self.front_az = front_az; self.detail = detail; self.notes = {}
    def piece(self, name):
        assert name not in self.pieces, name
        p = Piece(name); self.pieces[name] = p; return p
    def forbid(self, a, b): self.rules.append((a, b))
    def finish(self):
        lo = Vector((1e9,) * 3); hi = Vector((-1e9,) * 3); self.tris = 0
        for p in self.pieces.values():
            p.finish(); self.tris += p.tris
            lo = Vector(map(min, lo, p.bbox[0])); hi = Vector(map(max, hi, p.bbox[1]))
        self.lo = lo; self.hi = hi
        # Roblox-space size and centre from the origin (x, y up, z)
        self.size = [round(hi.x - lo.x, 3), round(hi.z - lo.z, 3), round(hi.y - lo.y, 3)]
        self.centre = [round((lo.x + hi.x) / 2, 3), round((lo.z + hi.z) / 2, 3), round(-(lo.y + hi.y) / 2, 3)]

# =============================================================== clip check
def clip_check(b, tol=0.004):
    """BVH overlap between every pair of forbidden pieces. Each piece is shrunk by tol along its normals first, so
    faces that only rest on each other do not count. Also flags a piece whose middle lies inside the other's box."""
    trees = {}
    def tree(name):
        if name not in trees:
            bm = b.pieces[name].bm.copy(); bm.normal_update()
            for v in bm.verts: v.co -= v.normal * tol
            trees[name] = BVHTree.FromBMesh(bm, epsilon=0.0); bm.free()
        return trees[name]
    def boxes_apart(p, q):
        (a0, a1), (b0, b1) = p.bbox, q.bbox
        return any(a0[i] > b1[i] or b0[i] > a1[i] for i in range(3))
    hits = []; pairs = 0; seen = set()
    for (ga, gb) in b.rules:
        A = [n for n in b.pieces if n.startswith(ga)]; Bn = [n for n in b.pieces if n.startswith(gb)]
        for x in A:
            for y in Bn:
                if x == y or (y, x) in seen or (x, y) in seen: continue
                seen.add((x, y)); pairs += 1
                p, q = b.pieces[x], b.pieces[y]
                if boxes_apart(p, q): continue
                n = len(tree(x).overlap(tree(y)))
                mid = [(p.bbox[0][i] + p.bbox[1][i]) / 2 for i in range(3)]
                inside = all(q.bbox[0][i] + tol < mid[i] < q.bbox[1][i] - tol for i in range(3)) and q.notes.get('boxlike')
                if n or inside: hits.append([x, y, n, bool(inside)])
    return {'pairs_tested': pairs, 'hits': hits}

def pack(w, h, rng, r_lo, r_hi, gap=0.02, step=0.03):
    """Stack circles in a w x h bay as dropped logs: each goes to the lowest free spot. Returns [(x, y, r)]."""
    placed = []
    def drop(r):
        best = None; n = int((w - 2 * r - 2 * gap) / step)
        for i in range(n + 1):
            x = r + gap + i * step; y = r + gap
            for (cx, cy, cr) in placed:
                dx = abs(x - cx); sdist = r + cr + gap
                if dx < sdist: y = max(y, cy + math.sqrt(sdist * sdist - dx * dx))
            if best is None or y < best[1] - 1e-6: best = (x, y)
        return best
    fails = 0
    while fails < 6:
        r = rng.r(r_lo, r_hi); ok = False
        for k in (1.0, 0.82, 0.66):
            got = drop(r * k)
            if got and got[1] + r * k + gap <= h:
                placed.append((got[0], got[1], r * k)); ok = True; break
        fails = 0 if ok else fails + 1
    return placed

def box_piece(b, name, *a, **k):
    p = b.piece(name); p.box(*a, **k); p.notes['boxlike'] = True; return p

# =============================================================== log store (cover box 12 x 9 x 4, two open faces)
def log_store():
    b = Build('GrandmasBackyardLogStore', detail=((-2.9, 4.2, -2.0), 3.6))
    FRONT = 1.95                                      # frame face, inside the cover face at 2.0
    box_piece(b, 'Deck', 11.9, 0.75, 3.6, 0, 0, 0, 'WoodS', bevel=0.06)
    box_piece(b, 'BackBoard', 10.9, 6.75, 0.1, 0, 0.75, 0, 'CocoaD', bevel=0)
    box_piece(b, 'Partition', 0.24, 6.75, 2.9, 0, 0.75, 0, 'WoodS', bevel=0.04)
    box_piece(b, 'Shelf', 10.9, 0.45, 3.8, 0, 4.3, 0, 'WoodL', bevel=0.07)
    box_piece(b, 'TopRail', 11.9, 0.5, 3.9, 0, 7.5, 0, 'WoodL', bevel=0.08)
    for s, tag in ((-1, 'N'), (1, 'S')):
        box_piece(b, f'KickBoard_{tag}', 11.9, 0.85, 0.15, 0, 0, s * (FRONT - 0.075), 'Wood', bevel=0.05)
        for i, x in enumerate((-5.65, 0.0, 5.65)):
            box_piece(b, f'Post_{tag}{i + 1}', 0.6, 6.65, 0.5, x, 0.85, s * (FRONT - 0.25), 'WoodL', bevel=0.08)
    for s, tag in ((-1, 'W'), (1, 'E')):
        box_piece(b, f'SidePanel_{tag}', 0.2, 6.75, 2.9, s * 5.55, 0.75, 0, 'WoodS', bevel=0)
        for i in range(5):
            box_piece(b, f'SideSlat_{tag}{i + 1}', 0.3, 1.05, 2.9, s * 5.8, 0.95 + i * 1.32, 0, 'Wood' if i % 2 else 'WoodL', bevel=0.07)
    # lean-to roof: a slab that falls 0.28 to the front, five ribs, a fascia on each long edge
    tilt = -4.0
    def on_roof(z, dy):                               # height of the slab's mid plane at z, plus dy
        return 8.5 + math.tan(math.radians(4.0)) * z + dy
    box_piece(b, 'RoofBed', 11.6, 0.5, 3.6, 0, 7.95, 0, 'CocoaD', bevel=0)
    p = b.piece('RoofSlab'); p.box(12.0, 0.34, 3.94, 0, on_roof(0, 0), 0, 'Slate', bevel=0.07, rot=(tilt, 0, 0), bottom=False)
    for i, x in enumerate((-4.8, -2.4, 0.0, 2.4, 4.8)):
        p = b.piece(f'RoofRib_{i + 1}'); p.box(0.36, 0.2, 3.94, x, on_roof(0, 0.25), 0, 'Steel', bevel=0.06, rot=(tilt, 0, 0), bottom=False)
    for s, tag in ((-1, 'W'), (1, 'E')):
        p = b.piece(f'RoofEdge_{tag}'); p.box(0.3, 0.26, 3.94, s * 5.85, on_roof(0, 0.24), 0, 'Steel', bevel=0.06, rot=(tilt, 0, 0), bottom=False)
    for s, tag in ((-1, 'N'), (1, 'S')):
        box_piece(b, f'RoofFascia_{tag}', 11.9, 0.42, 0.14, 0, on_roof(s * 1.9, -0.44), s * 1.9, 'Steel', bevel=0.05)
    # logs: four bays on each open face, every log between two posts and behind the frame face
    rng = Rng(11); ends = []
    for s, tag in ((-1, 'N'), (1, 'S')):
        frame = lambda u, v, w, s=s: (u, v, s * w)
        for bi, x0 in enumerate((-5.33, 0.32)):
            for ti, (y0, hh, rlo, rhi) in enumerate(((0.75, 3.55, 0.52, 0.95), (4.75, 2.75, 0.45, 0.8))):
                for k, (px, py, r) in enumerate(pack(5.01, hh, rng, rlo, rhi)):
                    end = rng.r(1.42, 1.76)
                    flat = (rng.r(0, 6.28), rng.r(0.3, 0.55)) if rng.f() < 0.3 else None
                    p = b.piece(f'Log_{tag}{bi + 1}{"LU"[ti]}_{k + 1:02d}')
                    p.log(x0 + px, y0 + py, r, 0.05, end, frame, rng, flat=flat, rings=r > 0.5,
                          bark=rng.pick(('Cocoa', 'CocoaS', 'Cocoa', 'CocoaD')), face=rng.pick(('Wood', 'Wood', 'WoodS')), line='WoodD')
                    ends.append(end)
    b.notes['frame_face'] = FRONT; b.notes['log_end_max'] = round(max(ends), 3)
    b.notes['log_end_behind_frame_min'] = round(FRONT - 0.05 - max(ends), 3)  # behind the shelf front (1.9)
    for g in ('Post', 'Shelf', 'TopRail', 'Roof', 'Side', 'KickBoard', 'Deck', 'Partition', 'Log_'):
        b.forbid('Log_', g)
    return b

# =============================================================== woodpile (cover box 3 x 9 x 27, faces east and west)
def woodpile():
    b = Build('GrandmasBackyardWoodpile', front_az=-118.0, detail=((-1.5, 4.6, -3.3), 4.4))
    STAKE = 1.42; ZS = (-13.2, -6.6, 0.0, 6.6, 13.2)
    box_piece(b, 'Base', 2.84, 0.5, 26.9, 0, 0, 0, 'CocoaS', bevel=0.08)
    box_piece(b, 'CentreBoard', 0.1, 8.0, 26.4, 0, 0.5, 0, 'CocoaD', bevel=0)
    for s, tag in ((-1, 'W'), (1, 'E')):
        for i, z in enumerate(ZS):
            box_piece(b, f'Stake_{tag}{i + 1}', 0.32, 8.0, 0.5, s * (STAKE - 0.16), 0.5, z, 'WoodL', bevel=0.07)
        for j, y in enumerate((2.7, 5.9)):
            box_piece(b, f'Strap_{tag}{j + 1}', 0.07, 0.3, 26.8, s * (STAKE + 0.035), y, 0, 'Slate', bevel=0.02)
            for i, z in enumerate((-9.9, 3.3)):
                box_piece(b, f'Buckle_{tag}{j + 1}{i + 1}', 0.08, 0.46, 0.5, s * (STAKE + 0.04), y - 0.08, z + j * 6.6, 'Steel', bevel=0.03)
    for s, tag in ((-1, 'N'), (1, 'S')):
        box_piece(b, f'EndPanel_{tag}', 2.5, 8.0, 0.14, 0, 0.5, s * 13.38, 'WoodS', bevel=0)
        for i in range(3):
            box_piece(b, f'EndSlat_{tag}{i + 1}', 2.84, 0.7, 0.1, 0, 1.6 + i * 2.5, s * 13.45, 'Wood', bevel=0.04)
    # tarp: a slab over the top, a hanging skirt of uneven flaps on each face, fold ridges on top
    box_piece(b, 'TarpTop', 3.0, 0.44, 27.0, 0, 8.5, 0, 'Sky', bevel=0.14)
    rng = Rng(23)
    for s, tag in ((-1, 'W'), (1, 'E')):
        z = -13.4; i = 0
        while z < 13.4 - 0.01:
            ln = min(rng.r(2.4, 3.6), 13.4 - z); drop = rng.r(0.75, 1.5); i += 1
            box_piece(b, f'TarpFlap_{tag}{i}', 0.08, drop, ln - 0.06, s * 1.46, 8.72 - drop, z + ln / 2, 'SkyS' if i % 2 else 'Sky', bevel=0.03)
            z += ln
    for i, z in enumerate((-9.6, -3.1, 2.4, 8.9)):
        box_piece(b, f'TarpFold_{i + 1}', 2.7, 0.06, 0.34, 0, 8.94, z, 'SkyL', bevel=0.025, rot=(0, 6 * (-1) ** i, 0))
    rng = Rng(31); ends = []; tops = []
    for s, tag in ((-1, 'W'), (1, 'E')):
        frame = lambda u, v, w, s=s: (s * w, v, u)
        for bi in range(4):
            z0 = ZS[bi] + 0.25 + 0.02
            for k, (pu, pv, r) in enumerate(pack(6.06, 7.95, rng, 0.72, 1.2)):
                end = rng.r(0.98, 1.3)
                flat = (rng.r(0, 6.28), rng.r(0.3, 0.55)) if rng.f() < 0.3 else None
                p = b.piece(f'Log_{tag}{bi + 1}_{k + 1:02d}')
                p.log(z0 + pu, 0.5 + pv, r, 0.05, end, frame, rng, flat=flat, rings=r > 0.62,
                      bark=rng.pick(('Cocoa', 'CocoaS', 'Cocoa', 'CocoaD')), face=rng.pick(('Wood', 'Wood', 'WoodS')), line='WoodD')
                ends.append(end); tops.append(0.5 + pv + r)
    b.notes['stake_face'] = STAKE; b.notes['log_end_max'] = round(max(ends), 3)
    b.notes['log_end_behind_stake_min'] = round(STAKE - max(ends), 3); b.notes['log_top_max'] = round(max(tops), 3)
    for g in ('Stake', 'Strap', 'Buckle', 'Tarp', 'End', 'Base', 'Log_'):
        b.forbid('Log_', g)
    return b

# =============================================================== hedges (one per cover box size)
HA = ('HedgeL', 'Hedge', 'HedgeS'); HR = ('HedgeL', 'Hedge', 'HedgeS', 'HedgeD')




# Hedge greens (owner direction 2026-12-18: brighter leaves). Each is 70 or more from every reserved colour;
# the mid tone was nudged from 75BF70 (67.7 from Curse green) to 75BE74 (71.4).
for _n, _h in (('LeafL', 'ABDC7B'), ('LeafM', '75BE74'), ('LeafS', '4E995E'), ('Pod', 'D6E29A'), ('PodS', 'A9BC72'),
               ('Bamboo', 'CFA55F'), ('BambooS', 'B08A4C'), ('BambooD', '8F6C3A')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

def _hull(pts):
    pts = sorted(set(pts))
    def half(seq):
        h = []
        for q in seq:
            while len(h) >= 2 and (h[-1][0] - h[-2][0]) * (q[1] - h[-2][1]) - (h[-1][1] - h[-2][1]) * (q[0] - h[-2][0]) <= 0: h.pop()
            h.append(q)
        return h
    lo = half(pts); hi = half(reversed(pts)); return lo[:-1] + hi[:-1]

def _convex_overlap(A, Bp, pad=0.03):
    """Separating axis test for two convex 2D polygons; pad keeps a small clearance."""
    for P, Q in ((A, Bp), (Bp, A)):
        for i in range(len(P)):
            ex, ey = P[(i + 1) % len(P)][0] - P[i][0], P[(i + 1) % len(P)][1] - P[i][1]
            ln = math.hypot(ex, ey)
            if ln < 1e-9: continue
            nx, ny = ey / ln, -ex / ln
            pa = [q[0] * nx + q[1] * ny for q in P]; pb = [q[0] * nx + q[1] * ny for q in Q]
            if max(pa) + pad < min(pb) or max(pb) + pad < min(pa): return False
    return True

def hedge(w, l, tag, seed):
    """Cover box w x 9 x l. One continuous body (a bevelled core) with big leaves laid on it like roof tiles.

    Wall leaves are drawn on the four upright faces unrolled into one strip (u round the box, y up), so a leaf can
    run round a corner. On every face a leaf of level K lies in the plane depth = K - S * y; leaves of different
    levels are in parallel planes and cannot cross, and a leaf is kept only if every leaf it overlaps in the strip
    is at least GAP away in level. A leaf that crosses a corner is cut on the corner line and the cut is put on the
    mitre of its two planes, so it bends round the edge and stays in both planes.

    Crown leaves are drawn flat on the top on four levels, then every point drops by an amount that depends only on
    where it is (nothing on the flat top, 45 degrees over the lip, then steeply down the face), so they stay
    parallel, cover the lip and hang over the top row of wall leaves. Nothing is clamped; leaf_intersections()
    proves the result."""
    b = Build('GrandmasBackyardHedge' + tag, front_az=-125.0, detail=((-w / 2, 5.0, -l / 4), 5.5))
    b.eyes = [('eye', (-w / 2 - 8.0, 4.7, -l / 6), (-w / 2, 4.4, l / 12)), ('eye4', (-w / 2 - 4.0, 4.7, -l / 8), (-w / 2, 6.6, l / 10)),
              ('eye15', (-w / 2 - 15.0, 4.7, -l / 5), (-w / 2, 4.6, 0.0))]
    b.top_shot = True; b.end_shot = True; b.sun_off = 30                                   # light the long face the camera looks at
    leaf_body(b, Rng(seed), w, l)
    return b

def leaf_body(b, rng, w, l, IN=0.14, OFF=0.0, over=0.27, reach=0.2, ymin=0.06, bright=1.0, pitch=2.0, fill=True, under=True, coarse=False, crown_style='lumps'):
    """The hedge body on Build b: pieces Core, Leaves_Wall, Leaves_Crown. The defaults are the hedge. IN = how far the
    core sits inside the cover faces, OFF = added to every wall leaf's depth (negative: the leaves sit deeper, leaving
    room in front for a frame), over / reach = how far the crown lumps may pass and do reach past the cover faces,
    ymin = lowest wall leaf point, bright = share of light leaves, pitch = spacing of the long-face leaves, fill = the
    tucked-under fill rows, under = crown lumps keep their undersides on the overhang, coarse = wall leaves with
    fewer rim points (for bodies mostly hidden behind other things), crown_style 'leaves' = pointed leaves from the
    middle line out over both lips in place of the blunt lumps."""
    TOP = 8.9; FOLD = 0.07; GAP = FOLD + 0.025; DY = 2.55; S = 0.08; LIMN = 0.295; YMAX = 8.55
    T3 = (0.21 - 3.5 * S, 0.11 - 3.5 * S, 0.01 - 3.5 * S)                # three levels in a row; a row lower is S * DY (two gaps and a bit) lower
    core = b.piece('Core'); t = core._tmp(); c = t.faces.layers.int['col']
    bmesh.ops.create_cube(t, size=1.0); bmesh.ops.scale(t, vec=(w - 2 * IN, l - 2 * IN, TOP), verts=t.verts)
    bmesh.ops.bevel(t, geom=t.edges[:], offset=0.3, segments=1, affect='EDGES', profile=0.5)
    bmesh.ops.translate(t, vec=(0, 0, TOP / 2), verts=t.verts); t.normal_update()
    for f in t.faces: f[c] = ci('LeafL' if f.normal.z > 0.5 else 'LeafS')   # the body is the shade green: the recess behind the leaves
    core._merge(t)
    TS = (0.12, 0.32, 0.58, 0.82); TF = (0.25, 0.5, 0.75); FH = (0.8, 1.0, 0.7)
    def outline(stem, ang, W, L, blunt=False):
        """2D teardrop: stem, one side to the tip, the other side, the fold line. ang 0 points the tip toward -second axis.
        blunt: the crown lumps."""
        d = (math.sin(ang), -math.cos(ang)); e = (math.cos(ang), math.sin(ang))
        hw = lambda tt: 0.5 * W * math.sin(math.pi * tt ** 0.7) ** 0.8 * (1 - 0.15 * tt)
        pt = lambda tt, h: (stem[0] + d[0] * L * tt + e[0] * h, stem[1] + d[1] * L * tt + e[1] * h)
        if blunt:                                                         # full width almost to the end, then a short round cap
            rim = ((0.14, 0.34), (0.42, 0.5), (0.78, 0.47), (0.95, 0.3))
            return stem, [pt(tt, W * h) for tt, h in rim], pt(1.0, 0.0), [pt(tt, -W * h) for tt, h in rim], [pt(tt, 0.0) for tt in TF]
        return stem, [pt(tt, hw(tt)) for tt in TS], pt(1.0, 0.0), [pt(tt, -hw(tt)) for tt in TS], [pt(tt, 0.0) for tt in TF]
    def emit(t, o, K, tone, back='LeafS'):
        """A closed lobe in drawing space (first axis, second axis, fold height): a folded two-tone face, a flat back."""
        lv = t.verts.layers.float['lv']; col = t.faces.layers.int['col']; sm = t.faces.layers.int['sm']
        stem, right, tip, left, mid = o
        def V(q, up=0.0):
            v = t.verts.new((q[0], q[1], up)); v[lv] = K; return v
        vs, vt = V(stem), V(tip); vm = [V(q, FOLD * FH[i]) for i, q in enumerate(mid)]; vr = [V(q) for q in right]; vl = [V(q) for q in left]
        def face(tri, k, front=True):
            a_, b_, c_ = (v.co for v in tri); z = (b_.x - a_.x) * (c_.y - a_.y) - (b_.y - a_.y) * (c_.x - a_.x)
            if len(set(tri)) < 3 or abs(z) < 1e-9: return
            f = t.faces.new(tri if (z > 0) == front else tri[::-1]); f[col] = ci(k); f[sm] = 0; f[t.faces.layers.int['bk']] = 0 if front else 1
        tm = (0.0,) + TF + (1.0,); ta = (0.0,) + TS + (1.0,); M = [vs] + vm + [vt]
        for side, k in ((vr, tone[0]), (vl, tone[1])):
            A = [vs] + side + [vt]; i = j = 0
            while i < len(A) - 1 or j < len(M) - 1:
                if j == len(M) - 1 or (i < len(A) - 1 and ta[i + 1] <= tm[j + 1]): face([A[i], A[i + 1], M[j]], k); i += 1
                else: face([A[i], M[j + 1], M[j]], k); j += 1
        if back is None: return                                              # wall leaves lie on the body: their backs are never seen
        ring = [vs] + vr + [vt] + vl[::-1]; vc = V(mid[1])                  # the back: a flat fan round its own middle point
        for i in range(len(ring)): face([vc, ring[i], ring[(i + 1) % len(ring)]], back, front=False)
    def sheet():
        t = bmesh.new(); t.faces.layers.int.new('col'); t.faces.layers.int.new('sm'); t.verts.layers.float.new('lv'); t.faces.layers.int.new('bk'); return t
    def cut(t, co, no):
        bmesh.ops.bisect_plane(t, geom=t.verts[:] + t.edges[:] + t.faces[:], plane_co=co, plane_no=no)
    kept = 0; tried = 0

    FULL = (TS, TF, FH)
    if coarse: TS, TF, FH = (0.25, 0.62), (0.5,), (1.0,)
    # ---- wall leaves, on the strip of the four faces: west (the long face x = -w/2), south, east, north
    PER = 2 * (w + l); U = (0.0, l, l + w, 2 * l + w)
    FACES = (((-w / 2, -l / 2), (0, 1), (-1, 0)), ((-w / 2, l / 2), (1, 0), (0, 1)), ((w / 2, l / 2), (0, -1), (1, 0)), ((w / 2, -l / 2), (-1, 0), (0, -1)))
    tw = sheet(); walls = []                                             # (hull, level, crosses a corner)
    def wall_leaf(stem, spin, W, L, levels, bright_p, end=False):
        nonlocal kept, tried
        tried += 1
        for attempt in range(10):
            o = outline(stem, spin, W, L); pts = [o[0]] + o[1] + [o[2]] + o[3]
            us = [q[0] for q in pts]; lines = [uk + m * PER for uk in U for m in (-1, 0, 1)]
            cross = any(min(us) < ln < max(us) for ln in lines)
            # a long-face leaf may bend at most 0.55 onto a short end: the ends keep their room for their own smaller leaves
            clear = end or all(min(max(us), a1 + m * PER) - max(min(us), a0 + m * PER) <= 0.55 for a0, a1 in ((l, l + w), (2 * l + w, PER)) for m in (-1, 0, 1))
            if clear and all(ymin <= q[1] <= YMAX for q in pts): break
            W *= 0.93; L *= 0.93; spin *= 0.8
        else: return
        hull = _hull(pts); near = []
        for h2, k2, cr2 in walls:
            for m in (-PER, 0.0, PER):
                if _convex_overlap(hull, [(q[0] + m, q[1]) for q in h2], 0.25 if (cross or cr2) else 0.03): near.append(k2); break
        ylo = min(q[1] for q in pts)
        for K in levels:
            if all(abs(K - k) >= GAP for k in near) and K - S * ylo + FOLD <= LIMN:
                tone = ('LeafL', 'LeafM') if rng.f() < bright_p * bright else ('LeafM', 'LeafS')
                emit(tw, o, K, tone if spin >= 0 else (tone[1], tone[0]), back=None); walls.append((hull, K, cross)); kept += 1; return
    ROWS = (8.4, 8.4 - DY, 8.4 - 2 * DY); n = int(round(PER / pitch)); step = PER / n
    on_end = lambda u: l - 0.2 < u % PER < l + w + 0.2 or u % PER > 2 * l + w - 0.2 or u % PER < 0.2
    for ri, y0 in enumerate(ROWS):
        for j in range(n):
            u = (j + (0.5 if ri % 2 else 0.0)) * step + rng.r(-0.25, 0.25)
            if on_end(u): rng.f(); continue                               # the short ends get their own smaller leaves
            lv = [S * y0 + T3[i] for i in ((0, 1, 2) if j % 2 == 0 else (1, 0, 2))]
            wall_leaf((u % PER, y0 + (rng.r(-0.05, 0.1) if ri == 0 else rng.r(-0.2, 0.2))), rng.r(-0.35, 0.35), rng.r(2.4, 3.2), rng.r(3.0, 4.0), lv, (0.6, 0.5, 0.3)[ri] * (1.0 if j % 2 == 0 else 0.6))
    ne = int(round(w / 1.25))
    for u0 in (l, 2 * l + w):                                            # the short ends: smaller leaves in the same three rows, then a fill row tucked under each
        for ri, y0 in enumerate(ROWS):
            for j in range(ne + ri % 2):
                u = u0 + (j + (0.0 if ri % 2 else 0.5)) * w / ne + rng.r(-0.08, 0.08)
                wall_leaf((u % PER, y0 + (rng.r(-0.05, 0.1) if ri == 0 else rng.r(-0.15, 0.15))), rng.r(-0.25, 0.25), rng.r(1.8, 2.2), rng.r(2.9, 3.5), [S * y0 + T3[i] for i in ((0, 1, 2), (1, 0, 2))[(j + ri) % 2]], (0.6, 0.5, 0.3)[ri] * (1.0 if j % 2 == 0 else 0.6), end=True)
        for ri, y0 in enumerate(ROWS):
            for j in range(ne + 1 - ri % 2):
                u = u0 + (j + (0.5 if ri % 2 else 0.0)) * w / ne + rng.r(-0.1, 0.1); y = y0 + (0.05 if ri == 0 else 1.1) + rng.r(-0.1, 0.1)
                wall_leaf((u % PER, y), rng.r(-0.3, 0.3), rng.r(1.5, 1.9), rng.r(2.3, 2.9), [S * y0 + T3[i] for i in (2, 1, 0)], (0.35, 0.25, 0.15)[ri], end=True)
    nf = int(round(PER / 3.4)); stepf = PER / nf
    for ri, y0 in enumerate(ROWS if fill else ()):                                       # fill pass: smaller leaves tucked under, where a gap is left
        for j in range(nf):
            u = (j + 0.25) * stepf + rng.r(-0.3, 0.3)
            if on_end(u): rng.f(); continue
            y = y0 + (0.05 if ri == 0 else 1.0) + rng.r(-0.1 if ri == 0 else -0.2, 0.1 if ri == 0 else 0.2)
            wall_leaf((u % PER, y), rng.r(-0.3, 0.3), rng.r(1.9, 2.5), rng.r(2.4, 3.0), [S * y0 + T3[i] for i in (2, 1, 0)], (0.35, 0.25, 0.15)[ri])
    D = 0.8; LEN = (l, w, l, w)                                           # within D of a corner the strip is squeezed or stretched onto the mitre
    for uk in U:
        for m in (-1, 0, 1):
            for dd in (-D, 0.0, D): cut(tw, (uk + m * PER + dd, 0, 0), (1, 0, 0))
    bmesh.ops.triangulate(tw, faces=tw.faces[:]); lvl = tw.verts.layers.float['lv']
    for v in tw.verts:
        u = v.co.x % PER; y = v.co.y; h = v[lvl] - S * y + v.co.z + OFF
        k = max(i for i in range(4) if u >= U[i] - 1e-6); C, tg, nk = FACES[k]; sd = min(max(u - U[k], 0.0), LEN[k])
        if sd < D: sd = -h + sd * (D + h) / D                             # a face's plane runs on to where it meets the next face's plane
        elif sd > LEN[k] - D: sd = LEN[k] + h - (LEN[k] - sd) * (D + h) / D
        v.co = B((C[0] + tg[0] * sd + nk[0] * h, y, C[1] + tg[1] * sd + nk[1] * h))
    tw.verts.layers.float.remove(lvl); tw.faces.layers.int.remove(tw.faces.layers.int['bk']); b.piece('Leaves_Wall')._merge(tw)

    TS, TF, FH = FULL
    # ---- crown leaves, flat on the top, then folded over the lip
    tc = sheet(); tops = []; CL = (0.03, 0.03 + GAP, 0.03 + 2 * GAP, 0.03 + 3 * GAP); xe = w / 2 - 0.35; ze = l / 2 - 0.35
    def crown(stem, ang, W, L, K, light=0.7, blunt=True):
        """A blunt lump (or a pointed leaf) on level K, or on the first free level of a tuple; refused (and reported)
        if it would touch a leaf it overlaps."""
        nonlocal kept, tried
        tried += 1
        o = outline(stem, ang, W, L, blunt=blunt); pts = [o[0]] + o[1] + [o[2]] + o[3]
        if not all(abs(q[0]) <= w / 2 + over and abs(q[1]) <= l / 2 + over for q in pts): return
        hull = _hull(pts)
        if isinstance(K, tuple):
            near = [k for h2, k in tops if _convex_overlap(hull, h2)]
            K = next((c_ for c_ in K if all(abs(c_ - k) >= GAP - 1e-9 for k in near)), None)
            if K is None: return
        elif any(abs(K - k) < GAP - 1e-9 for h2, k in tops if _convex_overlap(hull, h2)): return
        tone = ('LeafL', 'LeafL') if rng.f() < light else ('LeafL', 'LeafM')
        emit(tc, o, K, tone if rng.f() < 0.5 else (tone[1], tone[0]), back='LeafM'); tops.append((hull, K)); kept += 1   # undersides stay mid green: nothing dark at the lip
    # Lumps along the two long lips: evenly spaced, each overlapping its two neighbours, levels 0 and 1 in turn. The two
    # sides do not meet (the light top of the body shows in the seam down the middle).
    CW = 2.9; zr = l / 2 + reach - CW / 2; nt = int(round(2 * zr / 1.8)) + 1; nt += nt % 2 == 0   # odd: both end lumps on level 0
    for sx in ((-1, 1) if crown_style == 'lumps' else ()):
        for j in range(nt):
            z = -zr + 2 * zr * j / (nt - 1)
            crown((sx * 0.04, z), sx * math.pi / 2 + rng.r(-0.04, 0.04), CW + rng.r(-0.08, 0.0), w / 2 + reach, CL[j % 2])
    ex = (w / 2 + reach - 1.0, 1.9) if w < 3.5 else (w / 2 + reach - 1.1, 2.1)   # lumps over the two end lips, levels 2 and 3, over the top corners too
    for sz in ((-1, 1) if crown_style == 'lumps' else ()):
        for i, sx in enumerate((-1, 1)):
            crown((sx * ex[0], sz * (l / 2 - 1.9)), (math.pi if sz > 0 else 0.0) + rng.r(-0.04, 0.04), ex[1], 1.9 + reach, CL[2 + i])
    if crown_style == 'leaves':                                         # pointed leaves from the middle line out over each lip in turn
        nl = int(round(l / 0.8)); zl = (l - 2.3) / 2
        for j in range(nl):
            sx = 1 if j % 2 else -1; x0 = -sx * rng.r(0.1, 0.3)
            crown((x0, -zl + 2 * zl * j / (nl - 1) + rng.r(-0.08, 0.08)), sx * math.pi / 2 + rng.r(-0.2, 0.2), rng.r(1.5, 1.9), w / 2 + reach - x0 * sx, CL[j % 4], light=0.5, blunt=False)
        for sz in (-1, 1):
            crown((rng.r(-0.1, 0.1), sz * (l / 2 - 1.55)), (math.pi if sz > 0 else 0.0) + rng.r(-0.1, 0.1), 1.6, 1.55 + reach, CL, light=0.5, blunt=False)
    for sgn in (-1, 1):
        for d in ((0.0, 0.4) if over > 0.051 else (0.0,)):                # a short overhang never reaches the second bend
            cut(tc, (sgn * (xe + d), 0, 0), (1, 0, 0)); cut(tc, (0, sgn * (ze + d), 0), (0, 1, 0))
        cut(tc, (sgn * xe, ze, 0), (1, -sgn, 0)); cut(tc, (sgn * xe, -ze, 0), (1, sgn, 0))     # where the two lips' folds meet
    bmesh.ops.triangulate(tc, faces=tc.faces[:]); lvl = tc.verts.layers.float['lv']
    drop = lambda a_, e1: max(a_ - e1, 0.0) + 2.0 * max(a_ - e1 - 0.4, 0.0)
    bk = tc.faces.layers.int['bk']                                       # on the flat top a lump lies on the body: only the overhang keeps its underside
    bmesh.ops.delete(tc, geom=[f for f in tc.faces if f[bk] and (not under or all(abs(v.co.x) <= xe + 1e-6 and abs(v.co.y) <= ze + 1e-6 for v in f.verts))], context='FACES')
    tc.faces.layers.int.remove(bk)
    for v in tc.verts:
        x, z = v.co.x, v.co.y
        v.co = B((x, TOP + v[lvl] + v.co.z - max(drop(abs(x), xe), drop(abs(z), ze)), z))
    bmesh.ops.reverse_faces(tc, faces=tc.faces[:])                        # the drawing plane (x, z) is mirrored against (x, y)
    tc.verts.layers.float.remove(lvl); b.piece('Leaves_Crown')._merge(tc)
    b.notes['cover'] = [w, 9, l]; b.notes['leaves'] = kept; b.notes['leaves_rejected'] = tried - kept
    b.notes['leaf_intersections'] = leaf_intersections(b)

def leaf_intersections(b, skip=('Core',), self_ok=()):
    """Triangle pairs from two different leaves (islands) that cut each other. skip = pieces left out (the core: leaves
    grow from it); self_ok = pieces whose own islands may touch (a frame's butt joints), still tested against the rest."""
    verts = []; polys = []; owner = []
    for nm, p in b.pieces.items():
        if nm in skip: continue
        bm = p.bm.copy(); bm.verts.ensure_lookup_table()
        seen = {}; lid = 0
        for f in bm.faces: f.tag = False
        for f0 in bm.faces:                                               # one island = one leaf
            if f0.tag: continue
            stack = [f0]; f0.tag = True
            while stack:
                f = stack.pop(); base = len(verts)
                verts.extend(v.co.copy() for v in f.verts); polys.append(tuple(range(base, base + len(f.verts)))); owner.append((nm, 0 if nm in self_ok else lid))
                for e in f.edges:
                    for g in e.link_faces:
                        if not g.tag: g.tag = True; stack.append(g)
            lid += 1
        bm.free()
    if not polys: return 0
    tree = BVHTree.FromPolygons(verts, polys, epsilon=0.0)
    return sum(1 for i, j in tree.overlap(tree) if i < j and owner[i] != owner[j])

# =============================================================== bean rows and the rose row (cover boxes l x 9 x 2)
# Built like the hedge, long along z and 2 thick in x (turn 90 degrees to place on the covers, which run along x).
# Depth is measured out from a cover face. Everything has its own depth zone, so nothing can cut anything else:
#   core face -0.39 | tile leaves up to 0.045 | stems 0.052 | canes, lattice, frame from 0.06 | front leaves, pods,
#   blossoms and roses 0.185 to 0.295. Front things that share a zone are kept apart in the face plane instead.
Z_STEM = 0.052; Z_FRAME = 0.06; Z_A = 0.185; Z_B = 0.245; Z_MAX = 0.295

class Wall:
    """One long face. Points are (u, y, d): u to the viewer's right, y up, d out of the face."""
    def __init__(self, w, sx): self.w = w; self.sx = sx
    def P(self, u, y, d): return B((self.sx * (self.w / 2 + d), y, -self.sx * u))

class EndWall(Wall):
    """One short end (sz = +1 south, -1 north), same coordinates."""
    def __init__(self, l, sz): self.l = l; self.sz = sz
    def P(self, u, y, d): return B((self.sz * u, y, self.sz * (self.l / 2 + d)))

def w_mesh(t, wall, pts, faces):
    """pts (u, y, d); faces (indices, colour), counter-clockwise seen from the front. One call = one island."""
    c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
    vs = [t.verts.new(wall.P(*q)) for q in pts]
    for idx, col in faces:
        f = t.faces.new([vs[i] for i in idx]); f[c] = ci(col); f[s] = 0

def w_prism(t, wall, outline, d0, d1, front, side, back=False):
    """A flat shape standing off the face from d0 to d1: its front and its edge; a back only where it can be seen."""
    a = sum(outline[i][0] * outline[(i + 1) % len(outline)][1] - outline[(i + 1) % len(outline)][0] * outline[i][1] for i in range(len(outline)))
    if a < 0: outline = outline[::-1]
    n = len(outline); pts = [(u, y, d0) for u, y in outline] + [(u, y, d1) for u, y in outline]
    faces = [(tuple(range(n, 2 * n)), front)] + [((i, (i + 1) % n, n + (i + 1) % n, n + i), side) for i in range(n)]
    if back: faces.append((tuple(range(n - 1, -1, -1)), side))
    w_mesh(t, wall, pts, faces)

def w_ribbon(t, wall, line, wd, d, col):
    """A flat stem along a polyline, lying on the leaves."""
    L = []; R = []
    for i, (u, y) in enumerate(line):
        a = line[max(i - 1, 0)]; b_ = line[min(i + 1, len(line) - 1)]; dx, dy = b_[0] - a[0], b_[1] - a[1]; m = math.hypot(dx, dy) or 1.0
        nx, ny = -dy / m * wd / 2, dx / m * wd / 2
        L.append((u + nx, y + ny, d)); R.append((u - nx, y - ny, d))
    n = len(line); w_mesh(t, wall, L + R, [((n + i, n + i + 1, i + 1, i), col) for i in range(n - 1)])

def _rot(pts, ang, at):
    c, s = math.cos(ang), math.sin(ang)
    return [(at[0] + x * c - y * s, at[1] + x * s + y * c) for x, y in pts]

class Front:
    """What already sits in the front zone of one face: hull and layer ('A', 'B', or 'X' = the whole zone)."""
    def __init__(self, ulo, uhi, ylo, yhi): self.items = []; self.box = (ulo, uhi, ylo, yhi)
    def free(self, pts, layer, pad=0.03):
        ulo, uhi, ylo, yhi = self.box
        if not all(ulo <= u <= uhi and ylo <= y <= yhi for u, y in pts): return None
        hull = _hull(pts)
        for h2, l2 in self.items:
            if (layer == 'X' or l2 == 'X' or layer == l2) and _convex_overlap(hull, h2, pad): return None
        return hull
    def add(self, hull, layer): self.items.append((hull, layer))

def heart_leaf(t, wall, fr, at, W, ang, layer, tone, fold=0.04):
    """A bean leaf: a heart hanging from its notch, raised along the middle. Returns False if there is no room."""
    H = 1.04 * W                                                          # two round lobes and a notch, a touch wider than long
    half = [(-0.13 * W, 0.24 * H), (-0.36 * W, 0.27 * H), (-0.52 * W, 0.08 * H), (-0.46 * W, -0.26 * H), (-0.22 * W, -0.56 * H)]
    rim = [(0, 0)] + half + [(0, -0.76 * H)] + [(-x, y) for x, y in half[::-1]]
    r2 = _rot(rim, ang, at); hull = fr.free(r2, layer)
    if hull is None: return False
    d = Z_A if layer == 'A' else Z_B; c2 = _rot([(0, -0.3 * H)], ang, at)[0]
    pts = [(c2[0], c2[1], d + fold)] + [(u, y, d) for u, y in r2]
    w_mesh(t, wall, pts, [((0, 1 + i, 1 + (i + 1) % 12), tone[0] if i < 6 else tone[1]) for i in range(12)])
    fr.add(hull, layer); return True

def leaflet(t, wall, fr, at, W, L, ang, layer, tone, fold=0.035, depth=None, back=None):
    """A rose leaflet: a pointed oval from its stem end. depth = (layer A, layer B) if it is not a front leaf;
    back = colour of a back face (for a leaf that stands up above the top, seen from both sides)."""
    rim = [(0, 0), (-0.5 * W, -0.32 * L), (-0.4 * W, -0.68 * L), (0, -L), (0.4 * W, -0.68 * L), (0.5 * W, -0.32 * L)]
    r2 = _rot(rim, ang, at); hull = fr.free(r2, layer, 0.02)
    if hull is None: return False
    d = (depth or (Z_A, Z_B))[layer == 'B']; c2 = _rot([(0, -0.45 * L)], ang, at)[0]
    pts = [(c2[0], c2[1], d + fold)] + [(u, y, d) for u, y in r2]
    faces = [((0, 1 + i, 1 + (i + 1) % 6), tone[0] if i < 3 else tone[1]) for i in range(6)]
    if back: faces += [((1, 6, 5, 4), back), ((1, 4, 3, 2), back)]
    w_mesh(t, wall, pts, faces)
    fr.add(hull, layer); return True

def blossom(t, wall, fr, at, r, ph, petal, centre, n=5):
    """A small open flower: one folded star of n petals and a raised middle."""
    rim = [(r * (1.0 if i % 2 == 0 else 0.66) * math.cos(ph + math.pi * i / n), r * (1.0 if i % 2 == 0 else 0.66) * math.sin(ph + math.pi * i / n)) for i in range(2 * n)]
    r2 = [(at[0] + x, at[1] + y) for x, y in rim]; hull = fr.free(r2, 'X')
    if hull is None: return False
    d = Z_A + 0.01
    w_mesh(t, wall, [(at[0], at[1], d + 0.03)] + [(u, y, d + (0.015 if i % 2 == 0 else 0.0)) for i, (u, y) in enumerate(r2)],
           [((0, 1 + i, 1 + (i + 1) % (2 * n)), petal[(i // 2 + (i % 2)) % 2 if len(petal) > 1 else 0]) for i in range(2 * n)])
    k = [(at[0] + 0.3 * r * math.cos(ph + 2 * math.pi * i / 3), at[1] + 0.3 * r * math.sin(ph + 2 * math.pi * i / 3), d + 0.045) for i in range(3)]
    w_mesh(t, wall, [(at[0], at[1], d + 0.07)] + k, [((0, 1 + i, 1 + (i + 1) % 3), centre) for i in range(3)])
    fr.add(hull, 'X'); return True

def pod(t, wall, fr, at, L, wd, ang, tone):
    """A bean pod hanging from its stalk end: tapered both ways, a ridge down the middle, a little curve."""
    prof = ((0.0, 0.0, 0.0, 0.0), (0.14, 0.42, 0.06, 0.02), (0.45, 0.5, 0.095, 0.05), (0.78, 0.4, 0.075, 0.03), (1.0, 0.0, 0.0, -0.02))   # s, half width, ridge, sideways curve
    sp = [(c * L * 2, -s_ * L) for s_, hw, rd, c in prof]
    rim = [(sp[i][0] - prof[i][1] * wd, sp[i][1]) for i in range(1, 4)] + [sp[4]] + [(sp[i][0] + prof[i][1] * wd, sp[i][1]) for i in (3, 2, 1)] + [sp[0]]
    r2 = _rot(rim, ang, at); hull = fr.free(r2, 'X', 0.02)
    if hull is None: return False
    d = Z_A + 0.005; sp2 = _rot(sp, ang, at)
    pts = [(u, y, d) for u, y in r2] + [(sp2[i][0], sp2[i][1], d + prof[i][2]) for i in (1, 2, 3)]   # 0-2 left, 3 tip, 4-6 right (low to high), 7 top, 8-10 ridge
    a, b_ = tone
    faces = [((7, 0, 8), a), ((7, 8, 6), b_), ((0, 1, 9, 8), a), ((8, 9, 5, 6), b_), ((1, 2, 10, 9), a), ((9, 10, 4, 5), b_), ((2, 3, 10), a), ((10, 3, 4), b_)]
    w_mesh(t, wall, pts, faces); fr.add(hull, 'X'); return True

def rose(t, wall, fr, at, R, ph, tones):
    """A rose in relief: three round cups of petals, one inside the other, each turned on and with a spiral step in
    its rim, round a dark bud. Every cup's rim stands higher than its middle and every inner cup starts above the
    cup under it. 36 triangles. tones = outer light, outer, middle, inner, bud."""
    rim0 = [(R * math.cos(2 * math.pi * i / 12), R * math.sin(2 * math.pi * i / 12)) for i in range(12)]
    r2 = [(at[0] + x, at[1] + y) for x, y in rim0]; hull = fr.free(r2, 'X', 0.05)
    if hull is None: return False
    def cup(n, rad, phase, d_mid, d_rim, ca, cb):
        pts = [(at[0], at[1], d_mid)]
        for i in range(n):
            rr = rad * (0.88 + 0.12 * i / (n - 1)); a_ = phase + 2 * math.pi * i / n
            pts.append((at[0] + rr * math.cos(a_), at[1] + rr * math.sin(a_), d_rim))
        w_mesh(t, wall, pts, [((0, 1 + i, 1 + (i + 1) % n), ca if (i // 2) % 2 == 0 else cb) for i in range(n)])
    cup(12, R, ph, 0.09, 0.15, tones[0], tones[1])
    cup(10, 0.7 * R, ph + 1.1, 0.142, 0.2, tones[1], tones[2])
    cup(8, 0.45 * R, ph + 2.3, 0.186, 0.24, tones[2], tones[3])
    k = [(at[0] + 0.2 * R * math.cos(ph + math.pi * i / 3), at[1] + 0.2 * R * math.sin(ph + math.pi * i / 3), 0.222) for i in range(6)]
    w_mesh(t, wall, [(at[0], at[1], 0.295)] + k, [((0, 1 + i, 1 + (i + 1) % 6), tones[4] if i % 2 else tones[3]) for i in range(6)])
    fr.add(hull, 'X'); return True

def fringe(t, wall, half, rng, n_tris=None):
    """The leafy top edge of one face: pointed leaves standing up along the lip in two layers, tips above the top
    line, each with a back face. They stand in their own depth band (0.062 to 0.142), above the canes and frames."""
    fr = Front(-half, half, 8.3, 9.292); n = max(2, int(round(2 * half / 0.62))); made = 0
    for i in range(n):
        u = -half + 0.5 + (2 * half - 1.0) * i / (n - 1) + rng.r(-0.06, 0.06); W = rng.r(0.85, 1.15); L = rng.r(0.74, 0.9)
        tone = ('LeafL', 'LeafL') if rng.f() < 0.45 else (('LeafL', 'LeafM') if rng.f() < 0.75 else ('LeafM', 'LeafL'))
        for tries in range(4):
            if leaflet(t, wall, fr, (u, 8.38), W, L, math.pi + rng.r(-0.3, 0.3), 'AB'[i % 2], tone, depth=(0.062, 0.107), back='LeafM'): made += 1; break
            W *= 0.9; L *= 0.95
    return made

def end_leaves(t, l, rng):
    """A few bean leaves on each short end, in the same two front layers."""
    made = 0
    for sz in (-1, 1):
        wall = EndWall(l, sz); fr = Front(-0.95, 0.95, 0.5, 8.3)
        for i, y in enumerate((7.6, 6.2, 4.9, 3.6, 2.3)):
            tone = ('LeafL', 'LeafM') if rng.f() < 0.7 else ('LeafM', 'LeafS')
            made += heart_leaf(t, wall, fr, (rng.r(-0.3, 0.3), y + rng.r(-0.2, 0.2)), rng.r(1.0, 1.25), rng.r(-0.5, 0.5), 'AB'[i % 2], tone if i % 2 else tone[::-1])
    return made

def _clip(poly, ulo, uhi, ylo, yhi):
    """Convex polygon cut to a rectangle."""
    for ax, lim, keep_lo in ((0, ulo, True), (0, uhi, False), (1, ylo, True), (1, yhi, False)):
        out = []
        for i in range(len(poly)):
            p, q = poly[i], poly[(i + 1) % len(poly)]; pi = (p[ax] >= lim) == keep_lo or p[ax] == lim; qi = (q[ax] >= lim) == keep_lo or q[ax] == lim
            if pi: out.append(p)
            if pi != qi:
                tt = (lim - p[ax]) / (q[ax] - p[ax]); out.append((p[0] + tt * (q[0] - p[0]), p[1] + tt * (q[1] - p[1])))
        poly = out
        if len(poly) < 3: return []
    return poly

def _row(name, l, seed, bright):
    w = 2.0
    b = Build('GrandmasBackyard' + name, front_az=-125.0, detail=((-w / 2, 5.0, -l / 5), 4.6))
    b.eyes = [('eye', (-w / 2 - 8.0, 4.7, -l / 6), (-w / 2, 4.4, l / 12))]; b.top_shot = True; b.sun_off = 30
    rng = Rng(seed)
    leaf_body(b, rng, w, l, IN=0.39, OFF=-0.25, over=0.05, reach=-0.01, ymin=0.46, bright=bright, pitch=2.6, fill=False, under=False, coarse=True, crown_style='leaves')
    box_piece(b, 'Kicker', w + 0.56, 0.35, l + 0.56, 0, 0, 0, 'Bamboo', bevel=0.06)           # honey wood board round the foot
    box_piece(b, 'Soil', w + 0.36, 0.12, l + 0.36, 0, 0.3, 0, 'Cocoa', bevel=0.03)
    return b, rng, w

def _done(b, self_ok=()):
    b.notes['leaf_intersections'] = leaf_intersections(b, skip=('Core', 'Kicker', 'Soil'), self_ok=self_ok)
    return b

def runner_bean_row():
    """Cover box 22 x 9 x 2: eight bamboo canes a face with a top rail and straw ties, bean leaves, pods and blossoms."""
    l = 22.0; b, rng, w = _row('RunnerBeanRow', l, 11, 0.45)
    canes = b.piece('Canes')._tmp(); ties = b.piece('Ties')._tmp(); stems = b.piece('Stems')._tmp(); fg = b.piece('Fringe')._tmp()
    lv = b.piece('Leaves_Front')._tmp(); pods = b.piece('Pods')._tmp(); bl = b.piece('Blossoms')._tmp(); n_leaf = n_pod = n_bl = n_fr = 0
    for sx in (-1, 1):
        wall = Wall(w, sx); fr = Front(-l / 2 + 0.25, l / 2 - 0.25, 0.5, 8.1); cu = [(k - 3.5) * 2.75 for k in range(8)]
        for ki, u in enumerate(cu):
            # a cane 0.22 wide with a chamfered front: two side facets and a face, three joint rings
            pts = [(u - 0.11, 0.4, Z_FRAME), (u - 0.055, 0.4, 0.172), (u + 0.055, 0.4, 0.172), (u + 0.11, 0.4, Z_FRAME),
                   (u - 0.1, 8.34, Z_FRAME), (u - 0.05, 8.34, 0.172), (u + 0.05, 8.34, 0.172), (u + 0.1, 8.34, Z_FRAME)]
            w_mesh(canes, wall, pts, [((0, 1, 5, 4), 'Bamboo'), ((1, 2, 6, 5), 'Bamboo'), ((2, 3, 7, 6), 'BambooS'), ((4, 5, 6, 7), 'BambooS')])
            for yk in ((2.0, 4.1, 6.2) if ki % 2 else (2.7, 4.9, 6.9)):
                w_mesh(canes, wall, [(u - 0.085, yk - 0.06, 0.177), (u + 0.085, yk - 0.06, 0.177), (u + 0.085, yk + 0.06, 0.177), (u - 0.085, yk + 0.06, 0.177)], [((0, 1, 2, 3), 'BambooD')])
            for dz, slope in ((0.25, 1), (0.272, -1)):                    # a straw tie: two crossed bands, one over the other
                o = [(u - 0.19, 8.3 - 0.19 * slope - 0.04), (u - 0.19, 8.3 - 0.19 * slope + 0.04), (u + 0.19, 8.3 + 0.19 * slope + 0.04), (u + 0.19, 8.3 + 0.19 * slope - 0.04)]
                w_mesh(ties, wall, [(q[0], q[1], dz) for q in o], [((0, 3, 2, 1), 'DaisyS' if slope > 0 else 'Daisy')])
            line = [(u + (0.0 if i in (0, 4) else 0.36 * (1 if i % 2 else -1)), 0.42 + i * (7.9 - 0.42) / 4) for i in range(5)]
            w_ribbon(stems, wall, line, 0.09, Z_STEM, 'LeafS')
        w_prism(canes, wall, [(-l / 2 + 0.3, 8.21), (l / 2 - 0.3, 8.21), (l / 2 - 0.3, 8.39), (-l / 2 + 0.3, 8.39)], 0.176, 0.245, 'Bamboo', 'BambooS')
        for g in range(7):                                                # between the canes: pods and blossoms in turn
            u0 = (g - 3) * 2.75
            for si, y0 in enumerate((6.5, 3.6)):
                y = y0 + rng.r(-0.4, 0.4); u = u0 + rng.r(-0.15, 0.15)
                if (g + si + (sx > 0)) % 2 == 0:
                    for du in (-0.26, 0.26):                              # a pair of pods
                        n_pod += pod(pods, wall, fr, (u + du, y + 0.7 + rng.r(-0.12, 0.12)), rng.r(1.6, 1.8), 0.36, du * 0.45 + rng.r(-0.06, 0.06), ('Pod', 'PodS'))
                else:
                    nfl = 4 if (g + si) % 3 else 3; a0 = rng.r(0, 1.5)    # a cluster about 1.1 across
                    for k in range(nfl):
                        a = a0 + 2 * math.pi * k / nfl
                        n_bl += blossom(bl, wall, fr, (u + 0.39 * math.cos(a), y + 0.39 * math.sin(a)), 0.265 if nfl == 4 else 0.3, rng.r(0, 1.2), ('Terra', 'TerraL'), 'TerraS')
        for ki, u in enumerate(cu):                                       # leaves up each cane, to one side and the other in turn
            for ci_, y0 in enumerate((7.7, 6.0, 4.3, 2.6)):
                side = 1 if (ki + ci_) % 2 else -1; y = y0 + rng.r(-0.25, 0.25)
                for li, (du, ang) in enumerate(((0.3 * side, 0.9 * side), (-0.25 * side, -0.5 * side))):
                    W = rng.r(1.4, 1.65); layer = 'AB'[(li + ci_ + ki) % 2]; tone = ('LeafL', 'LeafM') if rng.f() < 0.75 else ('LeafM', 'LeafS')
                    for tries in range(4):
                        if heart_leaf(lv, wall, fr, (u + du, y - 0.3 * li), W, ang + rng.r(-0.2, 0.2), layer, tone if side > 0 else tone[::-1]): n_leaf += 1; break
                        W *= 0.88; layer = 'B' if layer == 'A' else 'A'
        n_fr += fringe(fg, wall, l / 2 - 0.1, rng)
    n_leaf += end_leaves(lv, l, rng)
    for sz in (-1, 1): n_fr += fringe(fg, EndWall(l, sz), 0.95, rng)
    for nm, t in (('Canes', canes), ('Ties', ties), ('Stems', stems), ('Fringe', fg), ('Leaves_Front', lv), ('Pods', pods), ('Blossoms', bl)): b.pieces[nm]._merge(t)
    b.notes.update(cover=[w, 9, l], front_leaves=n_leaf, pods=n_pod, blossoms=n_bl, fringe=n_fr)
    return _done(b, self_ok=('Canes',))

def bean_trellis():
    """Cover box 18 x 9 x 2: a pale wood frame with a diagonal lattice, six vines a face, bean leaves, pods, cream blossoms."""
    l = 18.0; b, rng, w = _row('BeanTrellis', l, 13, 0.45)
    frame = b.piece('Frame')._tmp(); lat = b.piece('Lattice')._tmp(); stems = b.piece('Stems')._tmp(); fg = b.piece('Fringe')._tmp()
    lv = b.piece('Leaves_Front')._tmp(); pods = b.piece('Pods')._tmp(); bl = b.piece('Blossoms')._tmp(); n_leaf = n_pod = n_bl = n_fr = 0
    ui = l / 2 - 0.32; y0f, y1f = 0.72, 7.98
    for sx in (-1, 1):
        wall = Wall(w, sx); fr = Front(-ui + 0.05, ui - 0.05, y0f + 0.05, y1f - 0.05)
        for s_ in (-1, 1):
            w_prism(frame, wall, [(s_ * ui, 0.4), (s_ * l / 2, 0.4), (s_ * l / 2, 8.3), (s_ * ui, 8.3)], Z_FRAME, 0.29, 'WoodL', 'Wood', back=True)
        for ya, yb in ((0.4, y0f), (y1f, 8.3)):
            w_prism(frame, wall, [(-ui, ya), (ui, ya), (ui, yb), (-ui, yb)], Z_FRAME, 0.27, 'WoodL', 'Wood')
        e = 0.003; hw = 0.08 * math.sqrt(2)                              # strips stop a hair short of the frame
        for dirn, (d0, d1) in ((1, (Z_FRAME, 0.105)), (-1, (0.115, 0.16))):
            c = -ui - y1f
            while c < ui + y1f:
                c += 2.4; big = 40.0                                      # the strip y = dirn * u + c' as a long band, then cut to the opening
                cc = c if dirn > 0 else -c
                band = [(-big, dirn * -big + cc - hw), (big, dirn * big + cc - hw), (big, dirn * big + cc + hw), (-big, dirn * -big + cc + hw)]
                poly = _clip(band, -ui + e, ui - e, y0f + e, y1f - e)
                if len(poly) >= 3 and abs(sum(poly[i][0] * poly[(i + 1) % len(poly)][1] - poly[(i + 1) % len(poly)][0] * poly[i][1] for i in range(len(poly)))) > 0.05:
                    w_prism(lat, wall, poly, d0, d1, 'WoodL', 'Wood')
        vines = []
        for k in range(6):
            u0 = (k - 2.5) * (2 * ui - 1.6) / 5; ph = rng.r(0, 6.28); line = []
            for i in range(8):
                y = 0.42 + i * (7.85 - 0.42) / 7; line.append((u0 + 0.65 * math.sin(ph + i * 0.95) * (0 if i == 0 else 1), y))
            w_ribbon(stems, wall, line, 0.09, Z_STEM, 'LeafS'); vines.append(line)
        spots = [((k - 2.0) * (2 * ui - 1.6) / 5 + rng.r(-0.3, 0.3), y + rng.r(-0.4, 0.4)) for k in range(5) for y in (6.4, 4.3, 2.3)]
        for i, (u, y) in enumerate(spots):
            kind = (i + (sx > 0)) % 3
            if kind == 0:
                for du in (-0.2, 0.2):
                    n_pod += pod(pods, wall, fr, (u + du * 1.3, y + 0.6 + rng.r(-0.12, 0.12)), rng.r(1.6, 1.8), 0.36, du * 0.5 + rng.r(-0.06, 0.06), ('Pod', 'PodS'))
            else:
                n_bl += blossom(bl, wall, fr, (u, y), 0.42 if kind == 1 else 0.34, rng.r(0, 1.2), ('Daisy', 'DaisyS'), 'DaisyD')
        for ki, line in enumerate(vines):
            for i in range(1, 8):
                u, y = line[i]; side = 1 if (i + ki) % 2 else -1
                for li, (du, ang) in enumerate(((0.15 * side, 1.05 * side), (-0.12 * side, -0.25 * side), (-0.3 * side, -1.3 * side))):
                    if li == 2 and rng.f() < 0.4: continue
                    W = rng.r(1.3, 1.6); layer = 'AB'[(li + i + ki) % 2]; tone = ('LeafL', 'LeafM') if rng.f() < 0.75 else ('LeafM', 'LeafS')
                    for tries in range(3):
                        if heart_leaf(lv, wall, fr, (u + du, y), W, ang + rng.r(-0.2, 0.2), layer, tone if side > 0 else tone[::-1]): n_leaf += 1; break
                        W *= 0.85; layer = 'B' if layer == 'A' else 'A'
        n_fr += fringe(fg, wall, l / 2 - 0.1, rng)
    n_leaf += end_leaves(lv, l, rng)
    for sz in (-1, 1): n_fr += fringe(fg, EndWall(l, sz), 0.95, rng)
    for nm, t in (('Frame', frame), ('Lattice', lat), ('Stems', stems), ('Fringe', fg), ('Leaves_Front', lv), ('Pods', pods), ('Blossoms', bl)): b.pieces[nm]._merge(t)
    b.notes.update(cover=[w, 9, l], front_leaves=n_leaf, pods=n_pod, blossoms=n_bl, fringe=n_fr)
    return _done(b, self_ok=('Frame',))

def climbing_rose_row():
    """Cover box 12 x 9 x 2: four arching stems a face, leaflets in fives, eight roses a face (five pink, three cream)."""
    l = 12.0; b, rng, w = _row('ClimbingRoseRow', l, 17, 0.35)
    stems = b.piece('Stems')._tmp(); lv = b.piece('Leaves_Front')._tmp(); ro = b.piece('Roses')._tmp(); fg = b.piece('Fringe')._tmp(); n_leaf = n_rose = n_fr = 0
    PINK = ('BerryL', 'Berry', 'BerryS', 'BerryD', 'BerryD'); CREAM = ('Daisy', 'DaisyS', 'DaisyD', 'WoodL', 'Wood')
    for sx in (-1, 1):
        wall = Wall(w, sx); fr = Front(-l / 2 + 0.12, l / 2 - 0.12, 0.5, 8.55)
        for k in range(4):                                                # arching main stems, fanning out from the middle of the bed
            u0 = (k - 1.5) * 1.1; u1 = (k - 1.5) * 3.2; line = []
            for i in range(7):
                tt = i / 6; line.append((u0 + (u1 - u0) * tt ** 1.6 + 0.25 * math.sin(3.0 * tt + k), 0.42 + (7.9 - 0.42) * tt))
            w_ribbon(stems, wall, line, 0.12, Z_STEM, 'LeafS')
        grid = [(-3.9, 6.9), (0.2, 7.0), (4.0, 6.6), (-1.9, 5.0), (2.3, 4.7), (-4.1, 3.2), (0.1, 2.9), (3.9, 2.6)]
        for i, (u, y) in enumerate(grid):
            pink = i in ((0, 2, 3, 6, 7) if sx < 0 else (1, 2, 4, 5, 6))
            n_rose += rose(ro, wall, fr, (u * sx * -1 + rng.r(-0.35, 0.35), y + rng.r(-0.3, 0.3)), rng.r(0.68, 0.86), rng.r(0, 1.2), PINK if pink else CREAM)
        nu = 8; nyy = 6
        for iy in range(2 * nyy):                                         # leaflets in fives on a jittered grid, wherever there is room; a second pass fills the gaps
            for iu in range(nu):
                ps = iy // nyy; u = -l / 2 + 0.65 + (iu + (0.3 if iy % 2 else 0.0) + 0.35 * ps) * (l - 1.3) / (nu - 0.35) + rng.r(-0.2, 0.2)
                y = 8.45 - (iy % nyy) * 1.33 - 0.65 * ps + rng.r(-0.15, 0.15) + (0.65 if ps and iy % nyy == 0 else 0.0)
                ang = rng.r(-0.9, 0.9); ax = _rot([(0, -1)], ang, (0, 0))[0]; Ls = rng.r(1.25, 1.5); got = 0
                tone = ('LeafL', 'LeafM') if rng.f() < 0.7 else ('LeafM', 'LeafS')
                for li, (f_, da) in enumerate(((0.28, -1.05), (0.28, 1.05), (0.62, -0.85), (0.62, 0.85), (0.72, 0.0))):
                    at = (u + ax[0] * Ls * f_, y + ax[1] * Ls * f_)
                    if leaflet(lv, wall, fr, at, rng.r(0.48, 0.6), rng.r(0.8, 0.98), ang + da, 'AB'[(li + iu + iy) % 2], tone if da <= 0 else tone[::-1]): got += 1
                n_leaf += got
                if got: w_ribbon(stems, wall, [(u, y), (u + ax[0] * Ls * 0.72, y + ax[1] * Ls * 0.72)], 0.05, Z_STEM, 'LeafS')
        n_fr += fringe(fg, wall, l / 2 - 0.1, rng)
    for sz in (-1, 1):                                                    # the short ends: a few leaflet fives and the fringe
        wall = EndWall(l, sz); fr = Front(-0.95, 0.95, 0.5, 8.3)
        for i, y in enumerate((7.9, 6.4, 4.9, 3.4)):
            ang = rng.r(-0.5, 0.5); ax = _rot([(0, -1)], ang, (0, 0))[0]; u = rng.r(-0.2, 0.2); tone = ('LeafL', 'LeafM') if rng.f() < 0.7 else ('LeafM', 'LeafS')
            for li, (f_, da) in enumerate(((0.28, -1.05), (0.28, 1.05), (0.62, -0.85), (0.62, 0.85), (0.72, 0.0))):
                n_leaf += leaflet(lv, wall, fr, (u + ax[0] * 1.3 * f_, y + ax[1] * 1.3 * f_), rng.r(0.48, 0.6), rng.r(0.8, 0.98), ang + da, 'AB'[(li + i) % 2], tone if da <= 0 else tone[::-1])
        n_fr += fringe(fg, wall, 0.95, rng)
    for nm, t in (('Stems', stems), ('Leaves_Front', lv), ('Roses', ro), ('Fringe', fg)): b.pieces[nm]._merge(t)
    b.notes.update(cover=[w, 9, l], leaflets=n_leaf, roses=n_rose, fringe=n_fr)
    return _done(b)

# =============================================================== paddling pool (cover box 8 x 2.5 x 8)
def paddling_pool():
    b = Build('GrandmasBackyardPaddlingPool', front_az=-28.0)
    BLUE = ('SkyL', 'Sky', 'SkyS'); CREAM = ('White', 'Daisy', 'DaisyS')
    b.piece('RingBottom').torus(3.5, 0.47, 0, 0.47, 0, BLUE, seg=32, sides=10)
    b.piece('RingMiddle').torus(3.5, 0.45, 0, 1.27, 0, CREAM, seg=32, sides=10)
    def sag(th):                                       # two soft spots and a slow wobble: the top ring has lost some air
        d = -0.1 * max(0.0, math.cos(th - 2.2)) ** 6 - 0.07 * max(0.0, math.cos(th - 5.0)) ** 8 + 0.02 * math.sin(3 * th)
        return (d, 0.05 * math.sin(2 * th + 0.6) - d * 0.5)
    b.piece('RingTop').torus(3.44, 0.44, 0, 2.03, 0, BLUE, seg=32, sides=10, shape=sag, squash=0.94)
    for i in range(6):                                 # weld seams across the rings
        a = 20 + 60 * i
        for nm, R, r, y, tone, shp in (('Bottom', 3.5, 0.47, 0.47, 'SkyS', None), ('Middle', 3.5, 0.45, 1.27, 'DaisyD', None), ('Top', 3.44, 0.44, 2.03, 'SkyS', sag)):
            b.piece(f'Seam_{nm}{i + 1}').torus(R, r + 0.022, 0, y, 0, (tone,) * 3, seg=120, sides=10, arc=(a + (12 if nm == 'Middle' else 0), a + 3.2 + (12 if nm == 'Middle' else 0)),
                                             shape=shp, squash=0.94 if nm == 'Top' else 1.0)
    # valve on the top ring, pointing out and up, with a tethered cap
    va = math.radians(-58); vd = (math.cos(va), math.sin(va)); dy, dR = sag(va)
    vp = lambda rad, y: (vd[0] * rad, y, vd[1] * rad)
    p = b.piece('Valve'); r0 = 3.44 + dR + 0.44 * math.cos(math.radians(50)); y0 = 2.03 + dy + 0.44 * 0.94 * math.sin(math.radians(50))
    p.limb(vp(r0 - 0.08, y0 - 0.08), vp(r0 + 0.06, y0 + 0.07), 0.2, 0.17, 'DaisyS', sides=8)
    p.limb(vp(r0 + 0.06, y0 + 0.07), vp(r0 + 0.16, y0 + 0.18), 0.11, 0.11, 'White', sides=8)
    p.limb(vp(r0 + 0.16, y0 + 0.18), vp(r0 + 0.2, y0 + 0.23), 0.15, 0.15, 'Daisy', sides=8)
    # water: darker in the middle, a pale shallow band at the wall, ripple lines
    WY = 1.93
    b.piece('Water').disc(0, WY, 0, [(1.35, 'Sky'), (2.5, 'SkyL'), (2.95, 'SkyL'), (3.14, 'White')], sides=32)
    DX, DZ = 0.9, -0.5
    p = b.piece('Ripples')
    for (cx, cz, r0_, a0, a1) in ((DX, DZ, 0.95, 20, 150), (DX, DZ, 0.95, 200, 320), (DX, DZ, 1.4, 60, 170), (DX, DZ, 1.4, 250, 350),
                                  (-1.5, 1.1, 0.5, 0, 140), (-1.5, 1.1, 0.5, 190, 330), (-1.5, 1.1, 0.9, 100, 230), (-0.6, -2.0, 0.4, 30, 200)):
        p.arc_mark(cx, WY + 0.02, cz, r0_, r0_ + 0.1, a0, a1, 'White')
    # duck (generic bath toy): body, tail, head, beak, wings, eyes
    d = b.piece('Duck'); by = WY + 0.2
    d.blob(0.5, 0.36, 0.42, DX, by, DZ, tone=('White', 'Daisy', 'DaisyS'), sub=2, cut_below=WY - 0.03, cap='DaisyS')
    d.blob(0.22, 0.18, 0.2, DX + 0.5, by + 0.2, DZ, color='Daisy', sub=1, rot=(0, 0, 35))
    d.blob(0.3, 0.29, 0.29, DX - 0.3, by + 0.5, DZ, tone=('White', 'Daisy', 'DaisyS'), sub=2)
    d.box(0.26, 0.1, 0.24, DX - 0.64, by + 0.4, DZ, 'Terra', bevel=0.04)
    d.box(0.2, 0.06, 0.2, DX - 0.62, by + 0.34, DZ, 'TerraS', bevel=0.02)
    for s in (-1, 1):
        d.blob(0.3, 0.17, 0.1, DX + 0.08, by + 0.1, DZ + s * 0.4, color='DaisyS', sub=1, rot=(0, 0, 12))
        d.blob(0.05, 0.06, 0.03, DX - 0.42, by + 0.58, DZ + s * 0.25, color='Ink', sub=1)
    return b

def beach_ball():
    b = Build('GrandmasBackyardBeachBall', front_az=-28.0)
    b.piece('Ball').ball(1.0, 0, 1.0, 0, ['Berry', 'Daisy', 'Sky', 'Daisy', 'Lav', 'Daisy'], seg=12, rings=8, tilt=(28, 20, 0), cap='White')
    return b

def splash_puddle():
    b = Build('GrandmasBackyardSplashPuddle', front_az=-28.0)
    def blob2(r, lobes, wob, ph):
        return [((r * (1 + wob * math.sin(lobes * a + ph))) * math.cos(a) * 1.35, (r * (1 + wob * math.sin(lobes * a + ph))) * math.sin(a))
                for a in [2 * math.pi * i / 20 for i in range(20)]]
    p = b.piece('Puddle'); p.prism(blob2(0.95, 3, 0.2, 0.4), 0.1, 0, 0, 0, 'SkyL', side_color='Sky')
    p = b.piece('Glint'); p.prism(blob2(0.3, 2, 0.25, 1.0), 0.03, -0.35, 0.1, -0.15, 'White', side_color='White')
    p = b.piece('Drop_1'); p.prism(blob2(0.27, 2, 0.15, 2.0), 0.09, 1.75, 0, 0.45, 'SkyL', side_color='Sky')
    p = b.piece('Drop_2'); p.prism(blob2(0.16, 2, 0.12, 0.2), 0.08, -1.5, 0, 0.75, 'SkyL', side_color='Sky')
    return b

# =============================================================== small yard props (panel D)
def watering_can():
    b = Build('GrandmasBackyardWateringCan2', front_az=-25.0)
    p = b.piece('Body')
    p.lathe([(0.86, 0), (0.86, 0.14), (0.8, 0.14), (0.66, 1.5), (0.72, 1.5), (0.72, 1.66), (0.58, 1.66), (0.58, 1.5)], 0, 0, 0, 'Lav', sides=10, smooth=False,
            colors=['LavD', 'LavS', 'Lav', 'LavS', 'LavL', 'LavL', 'LavD'], cap_top=False, cap_bottom=True, phase=math.pi / 10)
    p.lathe([(0.58, 1.5)], 0, 0, 0, 'LavD', sides=10, phase=math.pi / 10)
    b.piece('Band_1').lathe([(0.775, 0.5), (0.8, 0.52), (0.785, 0.66), (0.755, 0.68)], 0, 0, 0, 'LavL', sides=10, smooth=False, cap_top=False, phase=math.pi / 10)
    b.piece('Band_2').lathe([(0.705, 1.1), (0.73, 1.12), (0.715, 1.24), (0.69, 1.26)], 0, 0, 0, 'LavL', sides=10, smooth=False, cap_top=False, phase=math.pi / 10)
    b.piece('Hood').prism([(0.6 * math.cos(a), 0.6 * math.sin(a)) for a in [math.radians(90 + 180 * i / 6) for i in range(7)]], 0.08, 0, 1.6, 0, 'LavL', side_color='LavS')
    b.piece('Spout').tube([(-0.55, 0.45, 0), (-1.2, 0.95, 0), (-1.72, 1.42, 0)], 0.2, 'LavS', sides=8, radii=[0.3, 0.24, 0.19])
    p = b.piece('Rose')
    p.limb((-1.66, 1.37, 0), (-1.98, 1.66, 0), 0.2, 0.44, 'Daisy', sides=10)
    p.limb((-1.98, 1.66, 0), (-2.04, 1.715, 0), 0.44, 0.38, 'DaisyS', sides=10)
    for i in range(6):
        a = math.radians(60 * i); u = 0.2 * math.cos(a); v = 0.2 * math.sin(a)
        p.blob(0.05, 0.05, 0.05, -2.045 + v * 0.67, 1.72 + v * 0.74, u, color='StoneD', sub=1)
    p.blob(0.05, 0.05, 0.05, -2.045, 1.72, 0, color='StoneD', sub=1)
    arc = [(0.1 + 0.98 * math.cos(math.radians(a)), 1.25 + 1.02 * math.sin(math.radians(a)), 0) for a in (150, 120, 90, 60, 30, 0, -30, -52)]
    b.piece('Handle').tube([(-0.6, 1.5, 0)] + arc + [(0.62, 0.42, 0)], 0.16, 'LavD', sides=8)
    b.piece('HandleFoot_1').blob(0.24, 0.2, 0.24, -0.62, 1.58, 0, color='LavL', sub=1)
    b.piece('HandleFoot_2').blob(0.24, 0.24, 0.24, 0.66, 0.45, 0, color='LavL', sub=1)
    return b

def plant_pot(tag, s, tone):
    b = Build('GrandmasBackyardPot' + tag, front_az=-25.0)
    L, M, S_, D = tone
    b.piece('Saucer').lathe([(0.92 * s, 0), (1.12 * s, 0.2 * s), (1.12 * s, 0.3 * s), (0.98 * s, 0.3 * s), (0.94 * s, 0.14 * s)], 0, 0, 0, M, sides=14,
                            colors=[S_, L, L, D], cap_top=True, cap_bottom=True)
    p = b.piece('Pot')
    p.lathe([(0.6 * s, 0.12 * s), (0.9 * s, 1.3 * s), (1.04 * s, 1.34 * s), (1.06 * s, 1.72 * s), (1.0 * s, 1.78 * s), (0.86 * s, 1.78 * s), (0.82 * s, 1.52 * s)], 0, 0, 0, M, sides=14,
            colors=[M, D, L, L, M, S_], cap_top=False)
    b.piece('Groove').lathe([(0.705 * s, 0.5 * s), (0.745 * s, 0.56 * s), (0.76 * s, 0.68 * s), (0.75 * s, 0.74 * s)], 0, 0, 0, S_, sides=14, colors=[S_, S_, S_], cap_top=False)
    b.piece('Soil').lathe([(0.82 * s, 1.52 * s), (0.5 * s, 1.58 * s), (0.2 * s, 1.6 * s)], 0, 0, 0, 'CocoaS', sides=14, colors=['CocoaS', 'Cocoa', 'Cocoa'])
    return b

def hose_reel():
    b = Build('GrandmasBackyardHoseReel', front_az=-35.0)
    AX = 1.55                                          # drum axle height
    for s, tag in ((-1, 'W'), (1, 'E')):
        x = s * 0.82
        p = b.piece(f'Wheel_{tag}')
        p.lathe([(1.1, 0), (1.2, 0.07), (1.2, 0.2), (1.1, 0.27), (0.72, 0.27), (0.72, 0)], x - s * 0.13, AX, 0, 'Sky', sides=16,
                colors=['SkyS', 'Sky', 'SkyL', 'Sky', 'SkyS'], rot=(0, 0, -90 * s), cap_top=False)
        for a in (0, 60, 120):
            p.box(0.16, 0.34, 1.9, x, AX, 0, 'Sky', bevel=0.06, rot=(a, 0, 0), bottom=False)
        p.lathe([(0.36, 0), (0.36, 0.2), (0.24, 0.28)], x + s * 0.1, AX, 0, 'SkyL', sides=10, colors=['SkyL', 'SkyL'], rot=(0, 0, -90 * s))
        for q, tg in ((-1, 'N'), (1, 'S')):
            b.piece(f'Leg_{tag}{tg}').tube([(x + s * 0.1, AX + 0.1, q * 0.1), (x + s * 0.1, 0.16, q * 0.95)], 0.15, 'SkyS', sides=6)
        b.piece(f'Foot_{tag}').box(0.4, 0.26, 2.6, x + s * 0.1, 0, 0, 'SkyD', bevel=0.07)
    b.piece('CrossBar').tube([(-0.92, 0.2, 0.95), (0.92, 0.2, 0.95)], 0.13, 'SkyS', sides=6)
    b.piece('CarryHandle').tube([(-0.92, AX + 0.9, 0.55), (-0.92, AX + 1.25, 0.62), (0.92, AX + 1.25, 0.62), (0.92, AX + 0.9, 0.55)], 0.15, 'SkyL', sides=8)
    for s, tag in ((-1, 'W'), (1, 'E')):
        b.piece(f'HandleArm_{tag}').tube([(s * 0.92, AX + 0.1, 0.1), (s * 0.92, AX + 0.95, 0.56)], 0.13, 'SkyS', sides=6)
    b.piece('Drum').lathe([(0.62, -0.72), (0.62, 0.72)], 0, AX, 0, 'HedgeD', sides=12, rot=(0, 0, -90), cap_top=False)
    for i in range(5):                                 # hose coils: chunky rings
        b.piece(f'Coil_{i + 1}').torus(0.76 if i % 2 else 0.8, 0.185, 0, 0, 0, ('HedgeL', 'Hedge', 'HedgeS'), seg=16, sides=6)
        t = b.pieces[f'Coil_{i + 1}']
        m = Matrix.Translation(B((-0.58 + i * 0.29, AX, 0))) @ Matrix.Rotation(math.radians(90), 4, 'Y') @ Matrix.Rotation(math.radians(8), 4, 'X')
        bmesh.ops.transform(t.bm, matrix=m, verts=t.bm.verts)
    b.piece('HoseTail').tube([(0.36, AX - 0.7, -0.36), (0.38, 0.75, -0.95), (0.3, 0.22, -1.3), (0.05, 0.13, -1.75), (-0.5, 0.16, -1.95)], 0.16, 'Hedge', sides=8)
    p = b.piece('Nozzle')
    p.limb((-0.45, 0.16, -1.93), (-0.82, 0.16, -2.02), 0.2, 0.18, 'Daisy', sides=8)
    p.limb((-0.82, 0.16, -2.02), (-1.12, 0.16, -2.09), 0.14, 0.2, 'TerraL', sides=8)
    p = b.piece('Crank')
    p.limb((0.9, AX, 0), (1.3, AX, 0), 0.13, 0.13, 'Steel', sides=6)
    p.box(0.16, 0.8, 0.28, 1.26, AX + 0.28, 0, 'Daisy', bevel=0.05, rot=(-25, 0, 0), bottom=False)
    p.limb((1.26, AX + 0.56, 0.26), (1.8, AX + 0.56, 0.26), 0.16, 0.16, 'TerraL', sides=8)
    return b

def bird_feeder():
    b = Build('GrandmasBackyardBirdFeeder', front_az=-32.0, detail=((0, 5.1, 0), 2.0))
    b.piece('Foot').lathe([(0.55, 0), (0.42, 0.16), (0.24, 0.3)], 0, 0, 0, 'StoneS', sides=8, smooth=False, colors=['StoneS', 'Stone'], phase=math.pi / 8)
    b.piece('Pole').lathe([(0.17, 0.2), (0.14, 4.25)], 0, 0, 0, 'WoodS', sides=8, smooth=False, colors=['WoodS'])
    b.piece('Collar').lathe([(0.24, 2.0), (0.24, 2.18)], 0, 0, 0, 'WoodD', sides=8, smooth=False)
    for i, (dx, dz) in enumerate(((1, 0), (-1, 0), (0, 1), (0, -1))):
        b.piece(f'Brace_{i + 1}').limb((dx * 0.12, 3.55, dz * 0.12), (dx * 0.62, 4.2, dz * 0.52), 0.07, 0.07, 'WoodD', sides=6)
    TY = 4.25
    b.piece('Tray').box(2.0, 0.16, 1.7, 0, TY, 0, 'Wood', bevel=0.05)
    for i, (sx, sz, x, z) in enumerate(((2.1, 0.14, 0, -0.84), (2.1, 0.14, 0, 0.84), (0.14, 1.54, -0.98, 0), (0.14, 1.54, 0.98, 0))):
        b.piece(f'TrayRim_{i + 1}').box(sx, 0.34, sz, x, TY + 0.02, z, 'WoodL', bevel=0.05)
    for i, (x, z) in enumerate(((-0.72, -0.58), (0.72, -0.58), (-0.72, 0.58), (0.72, 0.58))):
        b.piece(f'Post_{i + 1}').box(0.16, 1.0, 0.16, x, TY + 0.16, z, 'WoodL', bevel=0.04)
    p = b.piece('Seed'); p.blob(0.62, 0.22, 0.5, 0, TY + 0.16, 0, color='WoodL', sub=1, cut_below=TY + 0.15)
    for i in range(7):
        a = math.radians(51 * i + 10); rr = 0.18 + 0.045 * (i % 4)
        p.blob(0.11, 0.08, 0.11, rr * math.cos(a) * 1.5, TY + 0.37 - rr * 0.3, rr * math.sin(a) * 1.2, color='TerraL' if i % 2 else 'WoodD', sub=1)
    RY = TY + 1.16; ang = 36; run = 1.25; rise = run * math.tan(math.radians(ang)) * 0.5
    b.piece('RoofBeam').box(1.7, 0.14, 1.3, 0, RY - 0.02, 0, 'WoodS', bevel=0.04)
    ca, sa = math.cos(math.radians(ang)), math.sin(math.radians(ang)); hl = 0.84
    for s, tag in ((-1, 'W'), (1, 'E')):
        cx, cy = s * 0.6, RY + 0.4                       # slab middle; the eave end is hl down the slope
        b.piece(f'RoofSlab_{tag}').box(2 * hl, 0.16, 2.05, cx, cy, 0, 'Lav', bevel=0.05, rot=(0, 0, -s * ang), bottom=False)
        b.piece(f'RoofTrim_{tag}').box(0.2, 0.22, 2.09, cx + s * hl * ca, cy - hl * sa, 0, 'LavS', bevel=0.05, rot=(0, 0, -s * ang), bottom=False)
    b.piece('Ridge').box(0.34, 0.2, 2.13, 0, RY + 0.8, 0, 'LavD', bevel=0.07)
    for s, tag in ((-1, 'N'), (1, 'S')):
        b.piece(f'Gable_{tag}').plate([(-0.95, 0), (0.95, 0), (0, 0.69)], 0.1, 0, RY + 0.08, s * 0.66, 0, 'WoodL', side='Wood')
    b.piece('Finial').lathe([(0.1, 0), (0.16, 0.1), (0.12, 0.22), (0.05, 0.3)], 0, RY + 0.98, 0, 'LavL', sides=8, smooth=False)
    return b

def mossy_stone():
    b = Build('GrandmasBackyardMossyStone', front_az=-35.0)
    rng = Rng(47); ST = ('Stone', 'StoneS', 'StoneD'); G0 = (-9, 9, 0.0, 9, -9, 9)
    b.piece('Stone').lump(2.5, 1.5, 2.1, 0, 0.6, 0, ST, rng, jit=0.07, ico=True, clamp=G0, up=0.45, down=-0.25, boxed=0.75)
    b.piece('StoneStep').lump(1.3, 0.6, 1.1, 1.0, 0.25, 0.55, ('Stone', 'StoneS', 'StoneD'), rng, bevel=0.3, jit=0.07, rot=(0, 25, 0), clamp=G0)
    MO = ('SageL', 'Sage', 'SageS')
    b.piece('MossCap').lump(1.9, 0.6, 1.6, -0.2, 1.16, 0.1, MO, rng, jit=0.06, ico=True, rot=(3, 15, 4), boxed=0.75)
    b.piece('MossDrape').lump(0.8, 0.85, 1.1, -1.0, 0.82, 0.25, ('Sage', 'SageS', 'SageD'), rng, bevel=0.3, jit=0.06, rot=(0, 10, 16))
    b.piece('MossTuft_1').lump(0.6, 0.4, 0.55, 0.75, 1.08, -0.5, MO, rng, bevel=0.3, jit=0.06)
    b.piece('MossTuft_2').lump(0.5, 0.36, 0.5, 0.9, 0.16, -0.85, ('SageL', 'SageS', 'SageD'), rng, bevel=0.3, jit=0.06, clamp=G0)
    return b

def picket(wd, h):
    pts = [(-wd / 2, 0), (wd / 2, 0), (wd / 2, h - wd / 2)]
    pts += [(wd / 2 * math.cos(math.radians(a)), h - wd / 2 + wd / 2 * math.sin(math.radians(a))) for a in (30, 60, 90, 120, 150)]
    return pts + [(-wd / 2, h - wd / 2)]

def flower2(p, x, y, z, petal, centre, r, tilt=0, yaw=0):
    p.prism(scallop(r), 0.12, x, y, z, petal, rot=(tilt, yaw, 0))
    p.lathe([(r * 0.36, 0), (r * 0.3, 0.1)], x, y + 0.11, z, centre, sides=8, rot=(tilt, yaw, 0))

def flower_bed():
    b = Build('GrandmasBackyardFlowerBed', front_az=-30.0)
    RX, RZ, n = 2.1, 1.35, 16
    for i in range(n):
        a = 2 * math.pi * i / n; x = RX * math.cos(a); z = RZ * math.sin(a)
        nx, nz = math.cos(a) / RX, math.sin(a) / RZ; yaw = math.degrees(math.atan2(nx, -nz))
        b.piece(f'Picket_{i + 1:02d}').plate(picket(0.86, 0.95 + 0.06 * (i % 2)), 0.16, x, -0.05, z, yaw, 'Daisy' if i % 2 else 'DaisyS', side='DaisyD')
    b.piece('Soil').blob(RX - 0.05, 0.62, RZ - 0.05, 0, 0.1, 0, color='CocoaS', sub=2, cut_below=0.0)
    rng = Rng(59)
    for i in range(9):
        a = 2 * math.pi * i / 9 + 0.3; rr = 0.72 if i % 3 else 0.2
        b.piece(f'Leaf_{i + 1}').lump(rng.r(0.6, 0.9), rng.r(0.4, 0.6), rng.r(0.6, 0.85), RX * rr * math.cos(a), 0.72 + (0.1 if rr < 0.5 else 0), RZ * rr * math.sin(a),
                                      HA if i % 2 else ('SageL', 'HedgeL', 'Hedge'), rng, bevel=0.3, jit=0.07, rot=(rng.r(-12, 12), rng.r(0, 90), rng.r(-12, 12)))
    for i, (x, z, hgt, pc, cc, tl) in enumerate(((-1.15, -0.25, 1.3, 'Berry', 'Daisy', -38), (-0.3, 0.3, 1.6, 'Daisy', 'TerraL', -30), (0.55, -0.35, 1.42, 'Berry', 'Daisy', -40),
                                                 (1.2, 0.25, 1.36, 'Lav', 'Daisy', -34), (0.15, -0.7, 1.12, 'Daisy', 'TerraL', -42), (-0.95, 0.55, 1.55, 'Lav', 'Daisy', -30))):
        p = b.piece(f'Flower_{i + 1}')
        p.box(0.12, hgt - 0.6, 0.12, x, 0.6, z, 'HedgeS', bevel=0.03)
        flower2(p, x, hgt - 0.02, z, pc, cc, 0.48, tilt=tl)
    return b

def edging_run():
    b = Build('GrandmasBackyardEdgingRun', front_az=-30.0)
    for i in range(5):
        b.piece(f'Picket_{i + 1}').plate(picket(0.86, 0.95 + 0.06 * (i % 2)), 0.16, -1.6 + 0.8 * i, -0.05, 0.03 * (-1) ** i, 0, 'Daisy' if i % 2 else 'DaisyS', side='DaisyD')
    b.piece('Kerb').box(4.0, 0.2, 0.3, 0, 0, 0.14, 'DaisyD', bevel=0.05)
    return b

# =============================================================== veg beds (cover box 12 x 3 x 5) and the picnic table (8 x 3 x 5)
# Long along x, as their covers are, so they are placed without a turn. A cover box corner sits as close as 1.39 to
# a bot link, so nothing here reaches more than 0.1 outside the box. Crops are leaves only: every leaf lies on its
# own surface (a shell of the head, or a level of an open bowl), so leaves overlap in the view without cutting.
for _n, _h in (('BambooM', 'C49853'), ('LeafP', 'B5D991'), ('LeafW', 'D3E8B4'), ('Carrot', 'EC9456'), ('CarrotS', 'C98048'),
               ('Blush', 'F6C4C6'), ('Rose', 'E99DAA'), ('TeaBlue', '91C8D8'), ('TeaBlueS', '6FAEC2')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

BED_SOIL = 1.52

def r_mesh(t, pts, faces, up=True, away=None, tb=None, back=None):
    """One island from Roblox points. Faces are turned to face up (or away from a point); with tb and back, the
    same faces reversed go to tb as the underside."""
    c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
    vs = [t.verts.new(B(q)) for q in pts]; made = []
    for idx, col in faces:
        f = t.faces.new([vs[i] for i in idx]); f[c] = ci(col); f[s] = 0; f.normal_update()
        ref = (f.calc_center_median() - B(away)) if away is not None else Vector((0, 0, 1))
        if f.normal.dot(ref) < 0: f.normal_flip()
        made.append(f)
    if tb is not None:
        c2 = tb.faces.layers.int['col']; s2 = tb.faces.layers.int['sm']; v2 = [tb.verts.new(v.co) for v in vs]
        for f in made:
            g = tb.faces.new([v2[vs.index(v)] for v in reversed(f.verts[:])]); g[c2] = ci(back); g[s2] = 0

def bowl_leaf(t, tb, cx, y0, cz, phi, w, prof, wf, shift, tone, back, ruffle=None, fold=0.0, sc=(1.0, 1.0)):
    """A leaf on an open bowl round (cx, cz): prof = (radius, height) along the leaf, wf = width factor per row,
    shift = this leaf's level, ruffle = (left, right) lift per row, fold = how far the midrib sits below the edges."""
    pts = []; n = len(prof)
    for i, (rho, h) in enumerate(prof):
        rho += shift[0]; h += shift[1]
        for k in (-1, 0, 1):
            a = phi + k * w * wf[i]; dy = 0.0
            if k == 0: dy = -fold if 0 < i < n - 1 else 0.0
            elif ruffle: dy = ruffle[i][0 if k < 0 else 1]
            pts.append((cx + sc[0] * rho * math.cos(a), y0 + h + dy, cz + sc[1] * rho * math.sin(a)))
    faces = []
    for i in range(n - 1):
        for k in (0, 1):
            a_, b_, c_, d_ = 3 * i + k, 3 * i + k + 1, 3 * i + 3 + k + 1, 3 * i + 3 + k
            faces += [((a_, b_, c_), tone[k]), ((a_, c_, d_), tone[k])]
    r_mesh(t, pts, faces, tb=tb, back=back)

def ball_leaf(t, cx, y0, cz, Rr, Rh, s, phi, th0, th1, nth, psw, npsi, wf, tone, sc=(1.0, 1.0)):
    """A leaf on shell s of a head standing on (cx, y0, cz): from polar angle th0 (0 = the foot) to th1 (pi = the
    top, and on over it), psw wide to each side. All its points lie on the shell, so shells never meet."""
    pts = []; cp, sp = math.cos(phi), math.sin(phi)
    for i in range(nth + 1):
        th = th0 + (th1 - th0) * i / nth
        for k in range(npsi + 1):
            ps = psw * wf[i] * (2 * k / npsi - 1)
            px, py, pz = math.cos(ps) * math.sin(th), math.sin(ps), -math.cos(ps) * math.cos(th)
            pts.append((cx + sc[0] * s * Rr * (px * cp - py * sp), y0 + s * Rh * (1 + pz), cz + sc[1] * s * Rr * (px * sp + py * cp)))
    faces = []; m = npsi + 1
    for i in range(nth):
        for k in range(npsi):
            a_, b_, c_, d_ = m * i + k, m * i + k + 1, m * i + m + k + 1, m * i + m + k
            col = tone[0] if k < npsi / 2 else tone[1]
            faces += [((a_, b_, c_), col), ((a_, c_, d_), col)]
    r_mesh(t, pts, faces, away=(cx, y0 + s * Rh, cz))

CAB_BOWL = ((0.46, 0.02), (0.72, 0.22), (0.9, 0.5), (0.95, 0.72))
PLANT_SC = (0.88 / 1.04, 1.08 / 1.04)                                   # a plant's footprint: 1.76 along the bed, 2.16 across it
def cabbage(t, tb, cx, cz, rng):
    """All leaves: five dark open outer leaves, four pale ones cupped round the head, three paler still turning
    over the top (their two-tone halves make the swirl)."""
    y0 = BED_SOIL; Rr, Rh = 0.78, 0.6; a0 = rng.r(0, 6.28); sc = PLANT_SC
    for i, lv in enumerate((0, 1, 2, 0, 1)):
        bowl_leaf(t, tb, cx, y0, cz, a0 + 2 * math.pi * i / 5 + rng.r(-0.06, 0.06), 0.68, CAB_BOWL, (0.5, 1.0, 0.95, 0.5), (0.045 * lv, -0.04 * lv + 0.085),
                  ('LeafS', 'LeafM') if i % 2 else ('LeafM', 'LeafS'), 'LeafS', sc=sc)
    for i in range(4):
        ball_leaf(t, cx, y0 + 0.02, cz, Rr, Rh, 0.78 if i % 2 else 0.86, a0 + 0.6 + math.pi / 2 * i + rng.r(-0.08, 0.08), 0.75, 2.34, 3, 0.95, 4, (0.6, 1.0, 1.0, 0.55),
                  ('LeafL', 'LeafP'), sc=sc)
    for i in range(3):
        ball_leaf(t, cx, y0 + 0.02, cz, Rr, Rh, (0.52, 0.60, 0.69)[i], a0 + 1.1 + 2 * math.pi / 3 * i, 1.4, 3.3, 3, 1.1, 4, (0.9, 1.0, 0.85, 0.45),
                  ('LeafP', 'LeafW'), sc=sc)

LET_OUT = ((0.12, 0.28), (0.36, 0.36), (0.6, 0.48), (0.82, 0.61), (0.98, 0.69)); LET_IN = ((0.07, 0.4), (0.21, 0.6), (0.36, 0.82), (0.46, 1.0))
def lettuce(t, tb, cx, cz, rng):
    """An open rosette: seven broad leaves lying out, scalloped and ruffled, four upright ones round an open middle."""
    y0 = BED_SOIL; a0 = rng.r(0, 6.28); sc = PLANT_SC
    for i, lv in enumerate((0, 1, 2, 0, 1, 2, 1)):
        sg = 1 if i % 2 else -1; ruf = [(0, 0)] + [(sg * 0.04 * (-1) ** k, -sg * 0.04 * (-1) ** k) for k in range(4)]
        bowl_leaf(t, tb, cx, y0, cz, a0 + 2 * math.pi * i / 7 + rng.r(-0.05, 0.05), 0.56, LET_OUT, (0.45, 0.95, 0.7, 1.0, 0.55), (0.03 * lv, -0.13 * lv),
                  ('LeafL', 'LeafM') if i % 2 else ('LeafM', 'LeafL'), 'LeafS', ruffle=ruf, fold=0.02, sc=sc)
    for i in range(4):
        ruf = [(0, 0)] + [(0.02 * (-1) ** k, -0.02 * (-1) ** k) for k in range(3)]
        bowl_leaf(t, tb, cx, y0, cz, a0 + 0.4 + math.pi / 2 * i + rng.r(-0.08, 0.08), 0.9, LET_IN, (0.5, 1.0, 0.8, 0.6), (0.05 * (i % 2), -0.03 * (i % 2)),
                  ('LeafP', 'LeafL') if i % 2 else ('LeafL', 'LeafP'), 'LeafM', ruffle=ruf, sc=sc)

def carrot(t, tb, root, cx, cz, rng):
    """An orange shoulder out of the soil and a bushy top: six fronds, each one sheet of a stem with three pairs of
    blunt leaflets and a blunt tip. Fronds keep to their own sixth of the circle, so they never meet."""
    y0 = BED_SOIL; a0 = rng.r(0, 6.28)
    root.lathe([(0.2, -0.08), (0.275, 0.16), (0.21, 0.25)], cx, y0, cz, 'Carrot', sides=8, colors=['Carrot', 'CarrotS'], smooth=False, phase=a0)
    for i in range(6):
        phi = a0 + math.pi / 3 * i + rng.r(-0.07, 0.07); tilt = math.radians(rng.r(23, 27) if i % 2 else rng.r(11, 16)); H = rng.r(0.92, 1.05) if i % 2 else rng.r(1.12, 1.26)
        er = (math.cos(phi), math.sin(phi)); tg = (-math.sin(phi), math.cos(phi))
        def P(f, side=0.0, out=0.0):                                    # a point f of the way up the stem, side along the leaflets
            r = 0.07 + H * f * math.sin(tilt) + 0.08 * f * f + out
            return (cx + r * er[0] + side * tg[0], y0 + 0.26 + H * f * math.cos(tilt) - 0.5 * out, cz + r * er[1] + side * tg[1]), r
        fr = (0.0, 0.3, 0.5, 0.7, 0.88); pts = []; faces = []
        for f in fr: pts += [P(f, -0.035)[0], P(f, 0.035)[0]]
        cols = ('LeafM', 'LeafL') if i % 2 else ('LeafL', 'LeafM')
        for k in range(4): faces += [((2 * k, 2 * k + 1, 2 * k + 3), cols[0]), ((2 * k, 2 * k + 3, 2 * k + 2), cols[0])]
        for k in (1, 2, 3):                                              # a leaflet fills its stretch of stem but for a notch at its foot
            f0, f1 = fr[k], fr[k + 1]; ln = min(0.4, 0.45 * P((f0 + f1) / 2)[1])
            for sd in (-1, 1):
                a_ = 2 * k + (0 if sd < 0 else 1); n0 = len(pts)
                pts += [P(f0 + 0.42 * (f1 - f0), sd * (0.035 + ln), 0.05)[0], P(f1 - 0.04 * (f1 - f0), sd * (0.035 + 0.72 * ln), 0.04)[0]]
                faces += [((a_, n0, n0 + 1), cols[k % 2]), ((a_, n0 + 1, a_ + 2), cols[k % 2])]
        n0 = len(pts); pts += [P(1.06, -0.08, 0.02)[0], P(1.06, 0.08, 0.02)[0]]
        faces += [((8, n0, n0 + 1), cols[0]), ((8, n0 + 1, 9), cols[0])]
        r_mesh(t, pts, faces, away=(cx, y0 + 0.5, cz), tb=tb, back='LeafS')

def crop_icon(p, kind, x, y, z, sg, k=1.0):
    """The picture on the seed packet, in flat coloured shapes just proud of the card (sg = which face)."""
    def flat(outline, d, col):
        pts = [(x + sg * u * k, y + v * k, z - sg * d) for u, v in outline]; t = p._tmp()
        r_mesh(t, pts, [(tuple(range(len(pts))), col)], away=(x, y, z + sg * 1.0)); p._merge(t)
    oct_ = lambda r, ph=0.0: [(r * math.cos(ph + math.pi / 4 * i), r * math.sin(ph + math.pi / 4 * i)) for i in range(8)]
    if kind == 'cabbage':
        flat(oct_(0.24), 0.008, 'LeafS'); flat(oct_(0.17, 0.39), 0.016, 'LeafM'); flat(oct_(0.09), 0.024, 'LeafP')
    elif kind == 'carrot':
        flat([(-0.11, 0.06), (0.0, -0.26), (0.11, 0.06)], 0.008, 'Carrot')
        for u, w_ in ((-0.1, 0.06), (0.0, 0.07), (0.1, 0.06)): flat([(-0.02, 0.07), (0.02, 0.07), (u + w_, 0.27), (u - w_, 0.27)], 0.016, 'LeafM')
    else:
        for i, a in enumerate((-0.9, -0.45, 0.0, 0.45, 0.9)):
            tip = (0.27 * math.sin(a), -0.2 + 0.44 * math.cos(a)); sdx, sdy = 0.085 * math.cos(a), -0.085 * math.sin(a); mid = (0.6 * tip[0], -0.2 + 0.6 * (tip[1] + 0.2))
            flat([(0.0, -0.22), (mid[0] + sdx, mid[1] + sdy), tip, (mid[0] - sdx, mid[1] - sdy)], 0.008 + 0.008 * (i % 2), 'LeafL' if i % 2 else 'LeafM')

def veg_bed(name, kind, seed):
    b = Build('GrandmasBackyard' + name, front_az=-32.0, detail=((3.4, 2.0, -0.6), 2.9))
    b.eyes = [('eye', (-2.5, 4.7, -10.3), (0.3, 1.6, 0.0))]; b.top_shot = True
    rng = Rng(seed); W, D = 12.0, 5.0; PT = 0.18; PH = 0.5; GAP = 0.05
    tones = ('BambooM', 'BambooS', 'Bamboo')                             # bottom, middle, top: each row one tone, so the rows read from far off
    planks = b.piece('Planks'); shadow = b.piece('Shadow')
    for row in range(3):
        y = 0.02 + row * (PH + GAP)
        for sz in (-1, 1): planks.box(W - 0.92, PH, PT, 0, y, sz * (D / 2 - 0.06 - PT / 2), tones[row], bevel=0.035)
        for sx in (-1, 1): planks.box(PT, PH, D - 0.92, sx * (W / 2 - 0.06 - PT / 2), y, 0, tones[row], bevel=0.035)
    for sz in (-1, 1): shadow.box(W - 0.92, 1.5, 0.08, 0, 0.06, sz * (D / 2 - 0.06 - PT / 2), 'CocoaD', bevel=0)     # the dark seen through the gaps
    for sx in (-1, 1): shadow.box(0.08, 1.5, D - 0.92, sx * (W / 2 - 0.06 - PT / 2), 0.06, 0, 'CocoaD', bevel=0)
    posts = b.piece('Posts'); caps = b.piece('Caps'); pegs = b.piece('Pegs')._tmp()
    for sx in (-1, 1):
        for sz in (-1, 1):
            px, pz = sx * (W / 2 - 0.24), sz * (D / 2 - 0.24)
            posts.box(0.48, 1.8, 0.48, px, 0, pz, 'BambooM', bevel=0.035)
            caps.box(0.62, 0.16, 0.62, px, 1.8, pz, 'Bamboo', bevel=0.05)
            for row in range(3):                                         # square pegs, one per plank, on both outer faces
                y = 0.02 + row * (PH + GAP) + PH / 2; h = 0.1
                for ax in (0, 1):
                    if ax == 0: q = [(px + u, y + v, pz + sz * (0.24 + d)) for d in (0.0, 0.04) for u, v in ((-h, -h), (h, -h), (h, h), (-h, h))]
                    else: q = [(px + sx * (0.24 + d), y + v, pz + u) for d in (0.0, 0.04) for u, v in ((-h, -h), (h, -h), (h, h), (-h, h))]
                    r_mesh(pegs, q, [((4, 5, 6, 7), 'BambooD')] + [((i, (i + 1) % 4, 4 + (i + 1) % 4, 4 + i), 'CocoaD') for i in range(4)], away=(px, y, pz))
    b.pieces['Pegs']._merge(pegs)
    soil = b.piece('Soil')._tmp()
    r_mesh(soil, [(-W / 2 + 0.2, BED_SOIL, -D / 2 + 0.2), (W / 2 - 0.2, BED_SOIL, -D / 2 + 0.2), (W / 2 - 0.2, BED_SOIL, D / 2 - 0.2), (-W / 2 + 0.2, BED_SOIL, D / 2 - 0.2)], [((0, 1, 2, 3), 'CocoaS')])
    b.pieces['Soil']._merge(soil)
    clods = b.piece('Clods')
    for i, (x, z) in enumerate(((-5.42, -1.1), (-5.38, -1.95), (5.42, 0.8), (5.0, 2.05), (-0.3, 0.0), (1.5, 0.0))):
        sx_ = rng.r(0.22, 0.34)
        clods.lump(sx_, 0.2, rng.r(0.2, 0.3), x + rng.r(-0.04, 0.04), BED_SOIL + rng.r(-0.02, 0.02), z, ('Cocoa', 'CocoaS', 'CocoaD'), rng, bevel=0.3, jit=0.06,
                   rot=(0, rng.r(0, 90), 0), clamp=(-9, 9, BED_SOIL - 0.3, 9, -D / 2 + 0.26, D / 2 - 0.26))
    pk = b.piece('Packet'); kx, kz = 5.48, 2.05                          # the seed packet: a big card over the back corner post, on a stake inside it
    pk.box(0.1, 1.9, 0.08, 5.38, BED_SOIL - 0.1, kz + 0.07, 'WoodS', bevel=0.02)
    pk.box(1.1, 1.4, 0.06, kx, 2.06, kz, 'Daisy', bevel=0.03)
    for sg in (1, -1): crop_icon(pk, kind, kx, 2.06 + 0.7, kz - sg * 0.03, sg, k=1.9)
    crop = b.piece('Crop')._tmp(); backs = b.piece('Crop_Backs')._tmp(); n = 0
    if kind == 'carrot':
        roots = b.piece('Crop_Roots')
        for row, z in enumerate((-1.1, 1.1)):
            for i in range(7):
                carrot(crop, backs, roots, (i - 3) * 1.57 + (0.3 if row == 0 else -0.3), z + rng.r(-0.08, 0.08), rng); n += 1
    else:
        for row, z in enumerate((-1.15, 1.15)):                          # two rows of six, the front row a step to the right of the back one
            for i in range(6):
                (cabbage if kind == 'cabbage' else lettuce)(crop, backs, (i - 2.5) * 1.82 + (0.3 if row == 0 else -0.3), z, rng); n += 1
    b.pieces['Crop']._merge(crop); b.pieces['Crop_Backs']._merge(backs)
    for other in ('Planks', 'Posts', 'Caps', 'Packet', 'Clods', 'Pegs', 'Shadow'): b.forbid('Crop', other)
    for a_, b_ in (('Packet', 'Posts'), ('Packet', 'Caps'), ('Packet', 'Planks'), ('Clods', 'Planks'), ('Clods', 'Packet')): b.forbid(a_, b_)
    b.notes.update(cover=[W, 3, D], crop=kind, plants=n, top=None)
    b.notes['leaf_intersections'] = leaf_intersections(b, skip=tuple(nm for nm in b.pieces if nm != 'Crop'))
    return b

def picnic_table(tea=True, name=None):
    """Cover box 8 x 3 x 5: plank top and two benches on splayed legs, a gingham cloth over both long edges, a tea set."""
    b = Build(name or ('GrandmasBackyardPicnicTable' + ('' if tea else 'Bare')), front_az=-32.0, detail=((-0.2, 2.5, -0.2), 2.3))
    b.eyes = [('eye', (-2.0, 4.7, -10.3), (0.2, 1.7, 0.0))]; b.top_shot = True
    L = 8.0; TOP = 2.28; tones = ('Bamboo', 'BambooM', 'Bamboo', 'BambooS', 'Bamboo')
    top = b.piece('Top')
    for i in range(5): top.box(L, 0.2, 0.5, 0, TOP - 0.2, (i - 2) * 0.525, tones[i], bevel=0.035)
    ben = b.piece('Benches')
    for sz in (-1, 1): ben.box(L, 0.18, 0.8, 0, 0.97, sz * 2.1, 'BambooM' if sz < 0 else 'Bamboo', bevel=0.035)
    legs = b.piece('Legs'); beams = b.piece('Beams'); braces = b.piece('Braces'); sp = math.tan(math.radians(15)) * 1.78
    for sx in (-1, 1):
        for sz in (-1, 1):                                               # splayed 15 degrees, feet flat on the ground
            o = [(sz * 0.92, 1.78), (sz * 1.28, 1.78), (sz * (1.28 + sp), 0.0), (sz * (0.92 + sp), 0.0)]
            legs.plate(o if sz > 0 else o[::-1], 0.26, sx * 2.75, 0, 0, 90, 'BambooS', side='BambooM')
        beams.box(0.26, 0.3, 2.62, sx * 2.75, 1.78, 0, 'BambooM', bevel=0.03)          # under the top, on the legs
        beams.box(0.26, 0.18, 4.8, sx * 3.01, 0.79, 0, 'BambooM', bevel=0.03)          # carries the benches, outside the legs
        o = [(sx * 2.62, 0.82), (sx * 2.62, 1.12), (sx * 1.3, 2.08), (sx * 1.0, 2.08)]
        braces.plate(o if sx < 0 else o[::-1], 0.24, 0, 0, 0, 0, 'BambooS', side='BambooM')
    # the cloth: one sheet of checks, flat on the top, bent over both long edges, with a wavy hem
    cl = b.piece('Cloth')._tmp(); cb = b.piece('Cloth_Backs')._tmp(); rng = Rng(71); NX = 12; CW = 5.4; y = TOP + 0.02
    sec = [(-1.38, y - 0.5), (-1.37, y - 0.06), (-1.3, y)] + [(-1.3 + 2.6 * j / 6, y) for j in range(1, 6)] + [(1.3, y), (1.37, y - 0.06), (1.38, y - 0.5)]
    rowc = [0, 0, 1, 0, 1, 0, 1, 0, 1, 1]                                 # check row of each strip (the bend belongs to the hang)
    grid = []
    for i in range(NX + 1):
        x = -CW / 2 + CW * i / NX; col_pts = []
        for j, (z, yy) in enumerate(sec):
            if j in (0, len(sec) - 1): z += (0.045 if i % 2 else -0.03) * (1 if z > 0 else -1) + 0.0; yy += rng.r(-0.03, 0.03)
            col_pts.append((x, yy, z))
        grid.append(col_pts)
    m = len(sec); pts = [q for col_pts in grid for q in col_pts]
    for i in range(NX):
        for j in range(m - 1):
            a_ = i % 2; c_ = rowc[j]; col = 'Rose' if a_ and c_ else ('Daisy' if not a_ and not c_ else 'Blush')
            quad = [grid[i][j], grid[i + 1][j], grid[i + 1][j + 1], grid[i][j + 1]]; hang = j in (0, 1, m - 3, m - 2)
            cen = (0.0, y - 3.0, 0.0) if not hang else ((quad[0][0] + quad[1][0]) / 2, (quad[0][1] + quad[2][1]) / 2, 0.0)
            r_mesh(cl, quad, [((0, 1, 2), col), ((0, 2, 3), col)], away=cen, tb=cb if hang else None, back='DaisyS')
    for sx in (-1, 1):                                                   # the cut ends: a thin edge down to the wood
        for j in range(2, m - 3):
            q = [(sx * CW / 2, y, sec[j][0]), (sx * CW / 2, y, sec[j + 1][0]), (sx * CW / 2, TOP + 0.002, sec[j + 1][0]), (sx * CW / 2, TOP + 0.002, sec[j][0])]
            r_mesh(cl, q, [((0, 1, 2, 3), 'DaisyS')], away=(0, y, 0))
    b.pieces['Cloth']._merge(cl); b.pieces['Cloth_Backs']._merge(cb)
    # the tea set, standing on the cloth (left off the bare table of set 06)
    tp = b.piece('Teapot') if tea else Piece('unused'); tx, tz = -0.55, 0.15
    tp.lathe([(0.2, 0.0), (0.31, 0.1), (0.33, 0.3), (0.24, 0.44), (0.18, 0.47)], tx, y, tz, 'TeaBlue', sides=8, colors=['TeaBlueS', 'TeaBlue', 'TeaBlue', 'TeaBlueS'], smooth=False, cap_bottom=True)
    tp.lathe([(0.2, 0.47), (0.12, 0.55), (0.05, 0.57)], tx, y, tz, 'TeaBlue', sides=8, colors=['TeaBlue', 'TeaBlueS'], smooth=False)
    tp.lathe([(0.05, 0.57), (0.075, 0.62), (0.04, 0.68)], tx, y, tz, 'TeaBlueS', sides=6, smooth=False)
    tp.limb((tx + 0.24, y + 0.2, tz), (tx + 0.5, y + 0.43, tz), 0.075, 0.05, 'TeaBlue', sides=6, smooth=False)
    for a_, b_ in (((-0.26, 0.38), (-0.46, 0.36)), ((-0.46, 0.36), (-0.47, 0.18)), ((-0.47, 0.18), (-0.28, 0.12))):
        tp.limb((tx + a_[0], y + a_[1], tz), (tx + b_[0], y + b_[1], tz), 0.04, 0.04, 'TeaBlueS', sides=6, smooth=False)
    cups = b.piece('Cups') if tea else Piece('unused')
    for (ux, uz, hd) in ((0.75, 0.6, 1), (-1.75, -0.45, -1)):
        cups.lathe([(0.12, 0.0), (0.21, 0.32), (0.17, 0.32), (0.17, 0.25)], ux, y, uz, 'TeaBlue', sides=8, colors=['TeaBlue', 'Daisy', 'TeaBlueS'], smooth=False, cap_top=False, cap_bottom=True)
        cups.lathe([(0.17, 0.25)], ux, y, uz, 'WoodS', sides=8)
        cups.limb((ux + hd * 0.17, y + 0.24, uz), (ux + hd * 0.31, y + 0.2, uz), 0.04, 0.04, 'TeaBlueS', sides=6, smooth=False)
        cups.limb((ux + hd * 0.31, y + 0.2, uz), (ux + hd * 0.2, y + 0.08, uz), 0.04, 0.035, 'TeaBlueS', sides=6, smooth=False)
    px, pz = 0.85, -0.55
    b.piece('Plate').lathe([(0.32, 0.0), (0.5, 0.06), (0.46, 0.075), (0.32, 0.035)], px, y, pz, 'Daisy', sides=12, colors=['DaisyS', 'Daisy', 'Daisy'], smooth=False, cap_bottom=True)
    bis = b.piece('Biscuits')
    for i in range(3):
        a = 0.5 + 2 * math.pi * i / 3; o = [((0.14 if k % 2 else 0.115) * math.cos(math.pi * k / 6), (0.14 if k % 2 else 0.115) * math.sin(math.pi * k / 6)) for k in range(12)]
        bis.prism(o, 0.07, px + 0.165 * math.cos(a), y + 0.036, pz + 0.165 * math.sin(a), 'Bamboo', side_color='BambooS')
    for a_, b_ in (('Cloth', 'Top'), ('Teapot', 'Cloth'), ('Cups', 'Cloth'), ('Plate', 'Cloth'), ('Biscuits', 'Plate'), ('Teapot', 'Cups'), ('Teapot', 'Plate'), ('Cups', 'Plate'),
                   ('Cloth', 'Benches'), ('Cloth', 'Beams'), ('Cloth', 'Legs'), ('Top', 'Benches'), ('Biscuits', 'Cloth')): b.forbid(a_, b_)
    b.notes.update(cover=[L, 3, 5.0])
    b.notes['leaf_intersections'] = leaf_intersections(b, skip=tuple(nm for nm in b.pieces if nm not in ('Biscuits',)))
    return b

# =============================================================== set 06: the detail pass (fence props, gnome, patio table top, tea set, tree trunk)
# Small things the camera gets close to. Wall props are built against a fence face: (u, y, d) with u to the viewer's
# right, y up and d out of the face, the face itself at d = 0 (the mesh's +Z side), so they are placed with their
# back on the fence. Leaves are single islands that are tested against every other leaf as they are made (LeafSet).
for _n, _h in (('SlateD', '667493'), ('SteelL', 'D3DCE8'), ('SteelS', 'AAB9CE'), ('SteelD', '8595AF'), ('GripBlue', '639FCA'), ('Mint', '91CDA9'),
               ('MintS', '65AE91'), ('HatPink', 'EE80AC'), ('Skin', 'F2B9A0'), ('SkinS', 'E8A78E'), ('Ivory', 'E6CFAB'), ('TunicBlue', '69AED9'),
               ('TunicBlueS', '4F93C0'), ('Boot', '90583F'), ('PlinthStone', 'A2A7BD'), ('PlinthStoneL', 'BFC3D4'), ('PlinthStoneS', '8389A3'),
               ('TeaBlueL', 'B9DEEC'), ('TeaBlueD', '648FA9'), ('Bark', 'AD6844'), ('BarkW', 'BF7950'), ('BarkL', 'CE895C'), ('BarkG', '82472F'),
               ('BarkK', '693C2C'), ('BarkR', '925337'), ('Soil', '684735')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

def loft(p, rings, col, caps=(None, None), inward=False, smooth=False):
    """Skin over closed rings of Roblox points (all the same length). col = a name or f(band, side). caps = colour
    names (or None) for the first and last ring. Faces are turned outward from the ring centres (inward=True: in)."""
    t = p._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']; n = len(rings[0])
    vs = [[t.verts.new(B(q)) for q in ring] for ring in rings]; side = []
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            f = t.faces.new((vs[k][i], vs[k][j], vs[k + 1][j], vs[k + 1][i]))
            f[c] = ci(col(k, i) if callable(col) else col); f[s] = 1 if smooth else 0; side.append((f, k))
    if caps[0]: f = t.faces.new(list(reversed(vs[0]))); f[c] = ci(caps[0]); f[s] = 0
    if caps[1]: f = t.faces.new(vs[-1]); f[c] = ci(caps[1]); f[s] = 0
    t.normal_update()
    cen = [sum((v.co for v in r), Vector()) / n for r in vs]
    sgn = sum(f.normal.dot(f.calc_center_median() - (cen[k] + cen[k + 1]) / 2) * f.calc_area() for f, k in side)
    if (sgn < 0) != inward:
        for f in t.faces: f.normal_flip()
    p._merge(t)

def hring(x, y, z, rx, rz, n, ph=0.0):
    return [(x + rx * math.cos(ph + 2 * math.pi * i / n), y, z + rz * math.sin(ph + 2 * math.pi * i / n)) for i in range(n)]

def lathe2(p, x, z, prof, n, col, ph=0.0, caps=(None, None), ell=1.0):
    """Turned shape: prof = [(radius, y)] in the order the surface runs; ell squashes z."""
    loft(p, [hring(x, y, z, r, r * ell, n, ph) for r, y in prof], (lambda k, i: col[k]) if isinstance(col, (list, tuple)) else col, caps=caps)

def sweep_rings(pts, radii, sides=8, up=(0, 1, 0), ph=0.0, section=None):
    """Rings along a polyline of Roblox points. radii = r or (side, up) per point; up = a direction the path never
    runs along (for a path in a plane, the plane's normal), so the rings do not twist."""
    P = [Vector(q) for q in pts]; n = len(P); upv = Vector(up); rings = []; fr = []
    sec = section or [(math.cos(ph + 2 * math.pi * k / sides), math.sin(ph + 2 * math.pi * k / sides)) for k in range(sides)]
    for i in range(n):
        tg = (P[min(i + 1, n - 1)] - P[max(i - 1, 0)]).normalized()
        u = tg.cross(upv)
        if u.length < 1e-4: u = tg.cross(Vector((1, 0, 0)))
        u.normalize(); v = u.cross(tg).normalized()
        r = radii[i]; ra, rb = r if isinstance(r, tuple) else (r, r)
        rings.append([tuple(P[i] + u * (ra * a) + v * (rb * c_)) for a, c_ in sec]); fr.append((P[i], u, v, tg))
    return rings, fr

def sweep(p, pts, radii, col, sides=8, up=(0, 1, 0), ph=0.0, section=None, caps=(True, True), smooth=False):
    rings, fr = sweep_rings(pts, radii, sides, up, ph, section)
    cc = (lambda k: col(k, 0)) if callable(col) else (lambda k: col)
    loft(p, rings, col, caps=(cc(0) if caps[0] else None, cc(len(rings) - 2) if caps[1] else None), smooth=smooth)
    return rings, fr

def oprism(p, c, U, W, N, outline, th, col, side=None, base=None):
    """A flat shape standing on a plane: centre c, in-plane axes U and W, normal N, outline [(a, b)], th thick."""
    c = Vector(c); U = Vector(U); W = Vector(W); N = Vector(N)
    lo = [tuple(c + U * a + W * b_) for a, b_ in outline]; hi = [tuple(c + U * a + W * b_ + N * th) for a, b_ in outline]
    loft(p, [lo, hi], side or col, caps=(base, col))

def obox(p, c, U, W, N, su, sw, sn, col, side=None):
    """A box centred on c with its axes along U, W and N."""
    c = Vector(c); N = Vector(N)
    oprism(p, c - N * (sn / 2), U, W, N, [(-su / 2, -sw / 2), (su / 2, -sw / 2), (su / 2, sw / 2), (-su / 2, sw / 2)], sn, col, side=side, base=side or col)

def oval(ru, rw, n, ph=0.0):
    return [(ru * math.cos(ph + 2 * math.pi * i / n), rw * math.sin(ph + 2 * math.pi * i / n)) for i in range(n)]

def sheet(p, front, back, colf, colb, cole):
    """A plate with thickness from two grids of Roblox points (rows x columns): front faces, back faces, the edge."""
    t = p._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']; R = len(front); C = len(front[0])
    vf = [[t.verts.new(B(q)) for q in row] for row in front]; vb = [[t.verts.new(B(q)) for q in row] for row in back]
    for i in range(R - 1):
        for j in range(C - 1):
            f = t.faces.new((vf[i][j], vf[i][j + 1], vf[i + 1][j + 1], vf[i + 1][j])); f[c] = ci(colf(i, j) if callable(colf) else colf)
            f = t.faces.new((vb[i][j], vb[i + 1][j], vb[i + 1][j + 1], vb[i][j + 1])); f[c] = ci(colb)
    rim = [(0, j) for j in range(C)] + [(i, C - 1) for i in range(1, R)] + [(R - 1, j) for j in range(C - 2, -1, -1)] + [(i, 0) for i in range(R - 2, 0, -1)]
    for k in range(len(rim)):
        a = rim[k]; b_ = rim[(k + 1) % len(rim)]
        f = t.faces.new((vf[a[0]][a[1]], vb[a[0]][a[1]], vb[b_[0]][b_[1]], vf[b_[0]][b_[1]])); f[c] = ci(cole)
    bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
    p._merge(t)

class LeafSet:
    """Leaves made so far (and solid things they must not cut). A new leaf is kept only if it cuts none of them."""
    def __init__(self): self.trees = []
    def block(self, piece):
        bm = piece.bm.copy(); self.trees.append(BVHTree.FromBMesh(bm, epsilon=0.0)); bm.free()
    def fits(self, pts, faces):
        t = BVHTree.FromPolygons([B(q) for q in pts], [idx for idx, _ in faces], epsilon=0.0)
        if any(t.overlap(o) for o in self.trees): return None
        return t
    def put(self, t, tb, pts, faces, back, tree, away=None):
        r_mesh(t, pts, faces, up=away is None, away=away, tb=tb, back=back); self.trees.append(tree)

ROUND_RIM = [(0, 0.04), (-0.5, 0.2), (-0.47, 0.62), (0, 1.0), (0.47, 0.62), (0.5, 0.2)]     # a broad leaf: full shoulders by the stem, a short point
def leaf3(base, d, side, L, W, tone, ridge=0.045, droop=0.0, rim=None):
    """A pointed leaf from its stem end: six rim points and a raised middle. base, d (along) and side are Roblox vectors."""
    base = Vector(base); d = Vector(d).normalized(); side = Vector(side).normalized(); n = side.cross(d)
    if n.y < 0: n = -n
    rim = rim or [(0, 0), (-0.5, 0.35), (-0.4, 0.7), (0, 1.0), (0.4, 0.7), (0.5, 0.35)]
    pts = [tuple(base + d * (0.45 * L) + n * ridge - Vector((0, droop * 0.2, 0)))]
    pts += [tuple(base + side * (l * W) + d * (a * L) - Vector((0, droop * a * a, 0))) for l, a in rim]
    return pts, [((0, 1 + i, 1 + (i + 1) % 6), tone[0] if i < 3 else tone[1]) for i in range(6)]

def rect8(hu, hd, ch):
    """A rectangle with cut corners, as (u, d) offsets from its middle."""
    return [(-hu + ch, -hd), (hu - ch, -hd), (hu, -hd + ch), (hu, hd - ch), (hu - ch, hd), (-hu + ch, hd), (-hu, hd - ch), (-hu, -hd + ch)]

def fence_stage(y0, half=3.6):
    """Render only: fence boards behind a wall prop, the ground y0 below the prop's origin."""
    def make():
        p = Piece('stage'); n = int(half * 2)
        for i in range(n):
            p.box(0.94, 12.0, 0.2, -half + 0.5 + i, -y0, 0.1 + 0.004, 'Wood' if i % 2 else 'WoodL', bevel=0.03)
        return [p]
    return make

HEX = oval(1.0, 1.0, 6)

def wall_planter():
    """Fence planter 1.7 wide: tapered terracotta trough with a lip and a base trim on two steel brackets, three
    leafy plants, two lavender spikes and a stem trailing over the right corner."""
    b = Build('GrandmasBackyardWallPlanter', front_az=-26.0, detail=((0.1, 1.2, -0.35), 0.95))
    Y0 = 4.9; b.stage = fence_stage(Y0); b.floor_y = -Y0; b.eyes = [('eye', (3.4, 4.7 - Y0, -9.4), (0, 0.9, 0))]
    F = lambda u, y, d: (-u, y, -d); rng = Rng(61)
    DC = 0.28; U_, Y_, D_ = Vector((-1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, -1))
    def rr(hu, hd, y, ch=0.035): return [F(u, y, DC + d) for u, d in rect8(hu, hd, ch)]
    body = b.piece('Body')
    prof = [(0.715, 0.21, 0.42), (0.715, 0.21, 0.485), (0.7, 0.197, 0.49), (0.735, 0.208, 0.69), (0.75, 0.213, 0.695), (0.75, 0.213, 0.745),
            (0.74, 0.21, 0.75), (0.79, 0.22, 0.98), (0.85, 0.25, 0.985), (0.85, 0.25, 1.095), (0.825, 0.225, 1.12), (0.745, 0.165, 1.12), (0.745, 0.165, 1.062)]
    cols = ['TerraS', 'TerraD', 'Terra', 'TerraS', 'TerraL', 'TerraS', 'Terra', 'TerraS', 'TerraL', 'TerraL', 'TerraL', 'TerraS']
    loft(body, [rr(hu, hd, y) for hu, hd, y in prof], lambda k, i: cols[k], caps=('TerraD', 'Soil'))
    br = b.piece('Brackets'); bolts = b.piece('Bolts')
    for su in (-1, 1):
        u0 = su * 0.5
        oprism(br, F(u0 - 0.0325, 0, 0), D_, Y_, U_, [(0.0, 0.0), (0.07, 0.0), (0.4, 0.345), (0.4, 0.415), (0.0, 0.415)], 0.065, 'SlateD', side='Slate', base='SlateD')
        obox(br, F(u0, 0.21, 0.0125), U_, Y_, D_, 0.17, 0.42, 0.025, 'SlateD', side='Slate')                       # the flange on the fence
        obox(br, F(u0, 1.1, 0.015), U_, Y_, D_, 0.18, 0.34, 0.03, 'TerraS', side='TerraD')                         # the tab behind the lip
        for (du, yy, dd) in ((-0.055, 0.33, 0.025), (0.0, 1.2, 0.03)):
            oprism(bolts, F(u0 + du * su, yy, dd), U_, Y_, D_, [(0.0425 * a, 0.0425 * c_) for a, c_ in HEX], 0.028, 'Steel', side='SteelD')
    ls = LeafSet(); ls.block(body)
    # two lavender spikes behind the plants: a thin stem, three tiers of four tapered petals and a bud
    sp = b.piece('Spikes'); spt = sp._tmp(); stems = b.piece('Stems')
    for (u0, ht, lean) in ((-0.27, 0.72, -0.04), (0.24, 0.9, 0.05)):
        foot = Vector(F(u0, 1.062, 0.17)); top = Vector(F(u0 + lean, 1.062 + ht, 0.19))
        sweep(stems, [tuple(foot), tuple(top)], [0.018, 0.012], 'LeafS', sides=4, caps=(False, True))
        ax = (top - foot).normalized()
        for tier in range(3):
            at = foot + (top - foot) * (0.5 + 0.2 * tier); L = 0.15 - 0.02 * tier
            for q in range(3):
                a = math.radians(60 * tier + 120 * q + 20); h = Vector((math.cos(a), 0, math.sin(a))); d = (h * 0.8 + ax * 0.6).normalized()
                sd = d.cross(ax).normalized(); upn = sd.cross(d).normalized()
                st = at + h * 0.024; mid = st + d * (0.45 * L)
                pts = [tuple(st), tuple(mid + upn * 0.036), tuple(mid + sd * 0.03), tuple(mid - upn * 0.03), tuple(mid - sd * 0.03), tuple(st + d * L)]
                faces = [((0, 1, 2), 'LavL'), ((0, 2, 3), 'LavS'), ((0, 3, 4), 'LavS'), ((0, 4, 1), 'Lav'), ((5, 2, 1), 'LavL'), ((5, 3, 2), 'Lav'), ((5, 4, 3), 'LavS'), ((5, 1, 4), 'LavL')]
                tr = ls.fits(pts, faces)
                if tr: ls.put(spt, None, pts, faces, None, tr, away=tuple(mid))
        st = top + ax * 0.004; mid = st + ax * 0.05                                                           # the bud
        pts = [tuple(st)] + [tuple(mid + Vector((math.cos(q * math.pi / 2), 0, math.sin(q * math.pi / 2))) * 0.028) for q in range(4)] + [tuple(st + ax * 0.12)]
        faces = [((0, 1 + q, 1 + (q + 1) % 4), 'Lav') for q in range(4)] + [((5, 1 + (q + 1) % 4, 1 + q), 'LavL') for q in range(4)]
        tr = ls.fits(pts, faces)
        if tr: ls.put(spt, None, pts, faces, None, tr, away=tuple(mid))
    sp._merge(spt); b.notes['petals'] = len(ls.trees) - 1; ls.block(stems)
    # three plants of six leaves: low leaves to the front and the ends, upright ones to the back and between plants
    lv = b.piece('Leaves'); lt = lv._tmp(); lb = b.piece('Leaves_Backs'); bt = lb._tmp(); n_leaf = 0
    # three bushy plants: broad leaves in rows from the fence to the rim. Each row stands a little lower and leans a
    # little further out than the row behind it, so the rows overlap to the eye and never cut each other; in a row
    # the leaves fan out from the three plant centres.
    ROWS = [(0.135, 0.56, 0.10, ('LeafS', 'LeafM'), (-0.62, -0.2, 0.2, 0.62)), (0.205, 0.5, 0.2, ('LeafM', 'LeafS'), (-0.42, 0.0, 0.42)),
            (0.275, 0.44, 0.32, ('LeafM', 'LeafL'), (-0.64, -0.22, 0.2, 0.63)), (0.345, 0.38, 0.46, ('LeafL', 'LeafM'), (-0.43, -0.01, 0.42)),
            (0.41, 0.33, 0.66, ('LeafL', 'LeafP'), (-0.63, -0.21, 0.21, 0.62)), (0.44, 0.3, 1.0, ('LeafP', 'LeafL'), (-0.42, 0.0, 0.41))]
    for ri, (dd, L0, fw, tone, us) in enumerate(ROWS):
        for ui, u0 in enumerate(us):
            pu = min((-0.5, 0.0, 0.5), key=lambda c: abs(c - u0)); lean0 = max(-34.0, min(34.0, (u0 - pu) * 150.0))
            for tries in range(24):
                u = u0 + rng.r(-0.02, 0.02) * (1 + tries); lean = math.radians(lean0 + rng.r(-7, 7)); L = L0 * rng.r(0.94, 1.06) * (0.975 ** tries); W = L * rng.r(0.8, 0.9)
                d = (U_ * math.sin(lean) + Y_ * math.cos(lean) + D_ * fw).normalized(); sd = (U_ * math.cos(lean) - Y_ * math.sin(lean)).normalized()
                tn = tone if (ri + ui) % 2 else tone[::-1]
                pts, faces = leaf3(F(u, 1.07, dd), d, sd, L, W, tn, ridge=-0.05, droop=0.05 * fw, rim=ROUND_RIM)
                if min(-q[2] for q in pts) < 0.02 or max(abs(q[0]) for q in pts) > 0.93: continue               # never into the fence, never far past the trough ends
                tr = ls.fits(pts, faces)
                if tr: ls.put(lt, bt, pts, faces, 'LeafS', tr, away=(pts[0][0], pts[0][1], 5.0)); n_leaf += 1; break
    # the trailing stem over the right corner, four leaves getting smaller
    path = [(0.52, 1.07, 0.34), (0.6, 1.16, 0.47), (0.665, 1.15, 0.565), (0.69, 0.98, 0.585), (0.67, 0.78, 0.575), (0.7, 0.58, 0.56), (0.68, 0.46, 0.555)]
    sweep(stems, [F(*q) for q in path], [0.016] * 6 + [0.01], 'LeafS', sides=4, up=(1, 0, 0), caps=(False, True))
    for i, (k, sg) in enumerate(((3, 1), (4, -1), (5, 1), (6, -1))):
        u, y, d = path[k]; L = 0.3 - 0.045 * i; W = 0.2 - 0.03 * i
        for tries in range(10):
            ang = math.radians(sg * rng.r(35, 60)); dirn = Vector((-math.sin(ang), -math.cos(ang), -0.12)).normalized()
            pts, faces = leaf3(F(u + sg * 0.02, y, d + 0.012), dirn, Vector((-math.cos(ang), math.sin(ang), 0)), L, W, ('LeafL', 'LeafM') if i % 2 else ('LeafM', 'LeafL'), ridge=-0.04)
            tr = ls.fits(pts, faces)
            if tr: ls.put(lt, bt, pts, faces, 'LeafS', tr, away=(pts[0][0], pts[0][1], 5.0)); n_leaf += 1; break
            L *= 0.94
    lv._merge(lt); lb._merge(bt)
    b.forbid('Leaves', 'Body'); b.forbid('Spikes', 'Body'); b.forbid('Leaves', 'Spikes'); b.forbid('Bolts', 'Body'); b.forbid('Brackets', 'Body')
    b.notes.update(leaves=n_leaf, proud=None)
    b.notes['leaf_intersections'] = leaf_intersections(b, skip=('Body', 'Brackets', 'Bolts', 'Stems', 'Leaves_Backs'))
    return b

def _peg(b, y, r=0.09):
    p = b.piece('Peg'); ph = math.pi / 8
    loft(p, [[(-u, y + w, -d) for u, w in oval(rr_, rr_, 8, ph)] for rr_, d in ((r, 0.0), (r, 0.28), (r + 0.04, 0.285), (r + 0.04, 0.33), (r + 0.015, 0.35))],
         lambda k, i: ('CocoaS', 'CocoaD', 'Cocoa', 'CocoaL')[k], caps=(None, 'CocoaL'))
    return p

def _hang(yp, deg):
    """Frame of a tool hanging from a peg at height yp, swung by deg in the fence plane: (u, y, d) -> Roblox."""
    a = math.radians(deg); c, s = math.cos(a), math.sin(a)
    def F(u, y, d):
        du, dy = u, y - yp
        return (-(du * c - dy * s), yp + du * s + dy * c, -d)
    U = Vector(F(1, yp, 0)) - Vector(F(0, yp, 0)); Y = Vector(F(0, yp + 1, 0)) - Vector(F(0, yp, 0))
    return F, U, Y, Vector((0, 0, -1))

def hung_spade():
    """Spade on a fence peg: pointed steel blade with a centre ridge, folded shoulders and a pale cutting edge, a
    riveted socket, a wooden shaft and a blue D grip with a pale insert bar."""
    b = Build('GrandmasBackyardHungSpade', front_az=-24.0, detail=((0, 1.0, -0.2), 1.25))
    Y0 = 3.6; b.stage = fence_stage(Y0); b.floor_y = -Y0; b.eyes = [('eye', (3.0, 4.7 - Y0, -9.5), (0, 2.6, 0))]
    b.detail2 = ((0, 4.9, -0.2), 0.95)
    YB = 5.36; YP = YB - 0.065 - 0.09 - 0.004; DS = 0.15
    _peg(b, YP); F, U, Y, D = _hang(YP, 3.0)
    bl = b.piece('Blade'); rows = [0, 0.3, 0.55, 0.85, 1.1, 1.24, 1.3]; hw = [0.5, 0.5, 0.5, 0.43, 0.27, 0.12, 0.055]; ts = [-1, -0.5, 0, 0.5, 1]
    def fr(s_, t_, back):
        k = 1 - 0.9 * s_ / 1.3; ridge = 0.09 * k * max(0.0, 1 - abs(t_) * 2); curl = 0.06 * t_ * t_
        return F(t_ * hw[rows.index(s_)], 1.3 - s_, DS + curl + (-0.035 if back else 0.035 + ridge))
    sheet(bl, [[fr(s_, t_, False) for t_ in ts] for s_ in rows], [[fr(s_, t_, True) for t_ in ts] for s_ in rows],
          lambda i, j: 'SteelL' if i >= 4 else (('SteelS', 'Steel', 'SteelL', 'Steel')[j] if i < 4 else 'Steel'), 'SteelD', 'SteelD')
    for su in (-1, 1): obox(bl, F(su * 0.345, 1.325, DS + 0.07), U, Y, D, 0.29, 0.07, 0.15, 'SteelL', side='SteelS')   # folded shoulders
    so = b.piece('Socket')
    loft(so, [[F(a, y, DS + c_) for a, c_ in oval(r, r, 8, math.pi / 8)] for r, y in ((0.105, 1.22), (0.105, 1.7), (0.118, 1.7), (0.118, 1.76), (0.085, 1.765))],
         lambda k, i: ('SteelD', 'Slate', 'SteelS', 'SteelD')[k] if k else ('SteelD' if i % 2 else 'Slate'), caps=('SteelD', 'SteelD'))
    sweep(so, [F(0, 1.3, DS + 0.04), F(0, 1.1, DS + 0.075), F(0, 0.93, DS + 0.09)], [(0.075, 0.1), (0.05, 0.07), (0.022, 0.03)], 'SteelD', sides=6, up=(1, 0, 0))
    for yy in (1.38, 1.58): oprism(so, F(0, yy, DS + 0.098), U, Y, D, [(0.0375 * a, 0.0375 * c_) for a, c_ in HEX], 0.03, 'SteelL', side='SteelS')
    sh = b.piece('Shaft')
    sweep(sh, [F(0, 1.62, DS), F(0, 4.9, DS)], [0.075, 0.075], lambda k, i: 'BambooM' if i in (1, 5) else 'Bamboo', sides=8, up=(0, 0, 1), ph=math.pi / 8)
    g = b.piece('Grip')
    loft(g, [[F(a, y, DS + c_) for a, c_ in oval(r, r, 8, math.pi / 8)] for r, y in ((0.078, 4.8), (0.098, 4.82), (0.098, 4.93), (0.075, 4.96))], 'GripBlue', caps=(None, 'GripBlue'))
    for su in (-1, 1):
        sweep(g, [F(0, 4.9, DS), F(su * 0.12, 4.99, DS), F(su * 0.27, 5.14, DS), F(su * 0.31, YB + 0.01, DS)], [0.055, 0.0525, 0.0525, 0.058], 'GripBlue', sides=6, up=(0, 0, 1))
        sweep(g, [F(su * 0.255, YB, DS), F(su * 0.37, YB, DS)], [0.078, 0.07], 'GripBlue', sides=8, up=(0, 0, 1))
    sweep(b.piece('Insert'), [F(-0.26, YB, DS), F(0.26, YB, DS)], [0.065, 0.065], lambda k, i: 'SkyL' if i % 2 else 'TeaBlueL', sides=8, up=(0, 0, 1), caps=(False, False))
    b.forbid('Peg', 'Grip'); b.forbid('Peg', 'Insert'); b.forbid('Peg', 'Shaft'); b.forbid('Blade', 'Shaft'); b.forbid('Shaft', 'Insert')
    return b

def hung_rake():
    """Rake on a fence peg: a steel head with five tapered tines bent forward, two braces from a collar, three
    rivets, a wooden shaft and a mint rubber grip with two bands, hung by a dark loop."""
    b = Build('GrandmasBackyardHungRake', front_az=-24.0, detail=((0, 0.8, -0.2), 1.3))
    Y0 = 3.9; b.stage = fence_stage(Y0); b.floor_y = -Y0; b.eyes = [('eye', (3.0, 4.7 - Y0, -9.5), (0, 2.6, 0))]
    b.detail2 = ((0, 4.75, -0.2), 0.85)
    DS = 0.15; YL = 5.1; RL = 0.118; RT = 0.022; YP = YL + (RL - RT) - 0.085 - 0.004
    _peg(b, YP, r=0.085); F, U, Y, D = _hang(YP, -2.5)
    hd = b.piece('Head')
    sweep(hd, [F(-0.85, 0.73, DS), F(0.85, 0.73, DS)], [1.0, 1.0], lambda k, i: ('SteelS', 'Steel', 'SteelD', 'SteelD', 'SteelD', 'SteelD', 'Steel', 'SteelS')[i], up=(0, 0, 1),
          section=[(a, c_) for a, c_ in rect8(0.08, 0.075, 0.022)])
    for u0 in (-0.6, 0.0, 0.6): oprism(hd, F(u0, 0.73, DS + 0.073), U, Y, D, [(0.036 * a, 0.036 * c_) for a, c_ in HEX], 0.028, 'SteelL', side='SteelS')
    tn = b.piece('Tines'); sa, ca = math.sin(math.radians(25)), math.cos(math.radians(25))
    for u0 in (-0.72, -0.36, 0.0, 0.36, 0.72):
        sweep(tn, [F(u0, 0.7, DS), F(u0, 0.18, DS), F(u0, 0.18 - 0.18 * ca, DS + 0.18 * sa)], [(0.024, 0.05), (0.022, 0.045), (0.017, 0.035)],
              lambda k, i: ('SteelS', 'SteelD', 'SteelS', 'SteelL')[i], up=(1, 0, 0), section=[(-1, -1), (1, -1), (1, 1), (-1, 1)])
    sh = b.piece('Shaft')
    sweep(sh, [F(0, 0.78, DS), F(0, 4.3, DS)], [0.0725, 0.0725], lambda k, i: 'BambooM' if i in (2, 6) else 'Bamboo', sides=8, up=(0, 0, 1), ph=math.pi / 8)
    fe = b.piece('Fittings')
    for (ya, yb, r, cc) in ((0.8, 1.02, 0.095, 'SteelD'), (1.4, 1.52, 0.1, 'Slate')):
        loft(fe, [[F(a, y, DS + c_) for a, c_ in oval(rr_, rr_, 8, math.pi / 8)] for rr_, y in ((r, ya), (r, yb), (0.074, yb + 0.02))], cc, caps=(cc, cc))
    for su in (-1, 1):
        sweep(fe, [F(su * 0.06, 1.46, DS + 0.02), F(su * 0.62, 0.8, DS + 0.02)], [0.036, 0.036], lambda k, i: 'SteelS' if i < 2 else 'SteelD', sides=4, up=(0, 0, 1), ph=math.pi / 4)
    g = b.piece('Grip')
    prof = ((0.074, 4.24), (0.108, 4.25), (0.108, 4.305), (0.1, 4.31), (0.1025, 4.6), (0.1, 4.9), (0.108, 4.905), (0.108, 4.96), (0.07, 4.975), (0.035, 5.0))
    cols = ['MintS', 'MintS', 'MintS', 'Mint', 'Mint', 'MintS', 'MintS', 'MintS', 'Mint']
    loft(g, [[F(a, y, DS + c_) for a, c_ in oval(r, r, 8, math.pi / 8)] for r, y in prof], lambda k, i: cols[k] if cols[k] != 'Mint' or i % 4 else 'MintS', caps=(None, 'Mint'))
    lp = b.piece('Loop'); rings = []
    for k in range(9):
        th = 2 * math.pi * (k % 8) / 8 - math.pi / 2; cu, cy = math.cos(th), math.sin(th)
        rings.append([F((RL + RT * math.cos(q)) * cu, YL + (RL + RT * math.cos(q)) * cy, DS + RT * math.sin(q)) for q in [2 * math.pi * j / 5 for j in range(5)]])
    loft(lp, rings, 'CocoaD')
    b.forbid('Peg', 'Loop'); b.forbid('Peg', 'Grip'); b.forbid('Tines', 'Shaft'); b.forbid('Loop', 'Shaft')
    return b

class FenceFace:
    """A fence face for the bean row helpers: (u, y, d) with the face at the mesh's back."""
    def P(self, u, y, d): return B((-u, y, -d))

def ivy_leaf(t, wall, fr, at, W, ang, layer, tone):
    """A five-point climbing leaf hanging from its stalk end, raised along the middle. False if there is no room."""
    H = W * 1.1
    half = [(-0.17 * W, 0.12 * H), (-0.5 * W, 0.2 * H), (-0.36 * W, -0.16 * H), (-0.46 * W, -0.52 * H), (-0.16 * W, -0.55 * H)]
    rim = [(0, 0)] + half + [(0, -H)] + [(-x, y) for x, y in half[::-1]]
    r2 = _rot(rim, ang, at); hull = fr.free(r2, layer, 0.025)
    if hull is None: return False
    d = 0.11 if layer == 'A' else 0.165; c2 = _rot([(0, -0.38 * H)], ang, at)[0]
    pts = [(c2[0], c2[1], d + 0.04)] + [(u, y, d) for u, y in r2]
    w_mesh(t, wall, pts, [((0, 1 + i, 1 + (i + 1) % 12), tone[0] if i < 6 else tone[1]) for i in range(12)])
    fr.add(hull, layer); return True

def climbing_vine():
    """Fence vine 3 wide and 9 tall: two ridged stems that cross and three side shoots, five-point leaves in two
    layers kept apart in the face plane, and lilac star blossoms. The stems start and end at the same place, so
    copies stack for the tall vines on the house wall."""
    Hh = 9.0; b = Build('GrandmasBackyardClimbingVine', front_az=-22.0, detail=((0, 4.6, -0.1), 1.9))
    b.stage = fence_stage(0.0); b.floor_y = 0.0; b.eyes = [('eye', (3.5, 4.7, -9.6), (0, 4.4, 0))]
    wall = FenceFace(); rng = Rng(67); fr = Front(-1.5, 1.5, 0.02, Hh - 0.02)
    st = b.piece('Stems')._tmp(); lv = b.piece('Leaves')._tmp(); bl = b.piece('Blossoms')._tmp(); n_leaf = n_bl = 0
    def stem(line, wd, d0):
        L = []; R = []; M = []
        for i, (u, y) in enumerate(line):
            a = line[max(i - 1, 0)]; c_ = line[min(i + 1, len(line) - 1)]; dx, dy = c_[0] - a[0], c_[1] - a[1]; m = math.hypot(dx, dy) or 1.0
            nx, ny = -dy / m * wd / 2, dx / m * wd / 2
            L.append((u + nx, y + ny, d0)); R.append((u - nx, y - ny, d0)); M.append((u, y, d0 + 0.028))
        n = len(line)
        w_mesh(st, wall, L + M + R, [((n + i, n + i + 1, i + 1, i), 'LeafS') for i in range(n - 1)] + [((2 * n + i, 2 * n + i + 1, n + i + 1, n + i), 'HedgeS') for i in range(n - 1)])
    lines = []
    for si, (sg, d0) in enumerate(((1, 0.012), (-1, 0.046))):
        line = [(sg * (0.35 + 0.0 * i) * math.cos(2 * math.pi * i / 36) + sg * 0.55 * math.sin(4 * math.pi * i / 36), Hh * i / 36) for i in range(37)]
        stem(line, 0.11, d0); lines.append(line)
    for (si, i0, sg, n) in ((0, 6, 1, 7), (1, 15, -1, 8), (0, 23, -1, 7)):                                         # side shoots
        u, y = lines[si][i0]; line = [(u, y)]
        for k in range(1, n):
            u += sg * 0.2 * (1 - k / n * 0.6); y += 0.27 + 0.02 * k; line.append((max(-1.2, min(1.2, u)), y))
        stem(line, 0.075, 0.08); lines.append(line)
    for (u, y) in ((-0.95, 7.6), (1.0, 5.3), (-1.0, 3.0), (0.2, 1.3), (0.25, 6.3), (0.9, 2.2), (-0.3, 4.55), (0.75, 8.2)):
        n_bl += blossom(bl, wall, fr, (u, y), 0.23, rng.r(0, 1.2), ('LavL', 'Lav'), 'Daisy')
    for li, line in enumerate(lines):
        step = 2 if li < 2 else 1
        for i in range(1, len(line), step):
            u, y = line[i]; side = 1 if (i // step + li) % 2 else -1
            for k, (du, ang) in enumerate(((0.2 * side, 1.25 * side), (-0.16 * side, -0.7 * side))):
                if k == 1 and rng.f() < 0.25: continue
                W = rng.r(0.56, 0.8) * (1.0 if li < 2 else 0.85); layer = 'AB'[(i // step + k + li) % 2]
                tone = rng.pick((('LeafL', 'LeafM'), ('LeafM', 'LeafS'), ('LeafL', 'LeafM'), ('LeafM', 'LeafL'), ('LeafP', 'LeafM')))
                for tries in range(8):
                    if ivy_leaf(lv, wall, fr, (u + du * (1 + 0.5 * (tries // 2)), y + rng.r(-0.12, 0.12)), W, ang + rng.r(-0.35, 0.35), layer, tone): n_leaf += 1; break
                    W *= 0.92; layer = 'B' if layer == 'A' else 'A'
    for nm, t in (('Stems', st), ('Leaves', lv), ('Blossoms', bl)): b.pieces[nm]._merge(t)
    b.notes.update(leaves=n_leaf, blossoms=n_bl)
    b.notes['leaf_intersections'] = leaf_intersections(b, skip=())
    return b

def gnome():
    """Garden gnome 4.3 tall on an octagonal stone plinth 1.8 across: bent pink hat with a rolled brim and a stitched
    lavender patch, brows, eyes, nose, moustache, seven beard locks, flared blue tunic, cuffed sleeves, belt and
    buckle, boots with dark soles. The hat leans west (-x)."""
    b = Build('GrandmasBackyardGnome', front_az=-24.0, detail=((0, 2.75, -0.5), 1.25))
    b.eyes = [('eye', (3.2, 4.7, -9.4), (0, 2.0, 0))]; b.detail2 = ((0, 1.1, -0.5), 1.1)
    X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)); FR = 1.5 * math.pi; FRF = FR - math.pi / 10   # front = -z: a corner there, or a flat
    pl = b.piece('Plinth'); RP = 0.9 / math.cos(math.pi / 8)
    def oct_ring(r, y, chips=()):
        pts = hring(0, y, 0, r, r, 8, math.pi / 8)
        for i, k, dy in chips: pts[i] = (pts[i][0] * k, y - dy, pts[i][2] * k)
        return pts
    loft(pl, [oct_ring(RP, 0.0), oct_ring(RP, 0.1), oct_ring(RP - 0.02, 0.105), oct_ring(RP - 0.02, 0.305, ((6, 0.94, 0.05), (2, 0.96, 0.03))), oct_ring(RP - 0.075, 0.36, ((6, 0.9, 0.0), (2, 0.93, 0.0)))],
         lambda k, i: ('PlinthStoneS', 'PlinthStoneS', 'PlinthStone' if i % 2 else 'PlinthStoneS', 'PlinthStoneL')[k], caps=(None, 'PlinthStoneL'))
    bo = b.piece('Boots'); sl = b.piece('Soles')
    out = [(-0.3, 0.2), (-0.3, -0.3), (-0.24, -0.5), (-0.1, -0.62), (0.1, -0.62), (0.24, -0.5), (0.3, -0.3), (0.3, 0.2)]
    for sx in (-1, 1):
        cx = sx * 0.34
        loft(sl, [[(cx + x * 1.05, y, z * 1.04 - 0.005) for x, z in out] for y in (0.36, 0.45)], 'CocoaD', caps=(None, 'CocoaD'))
        rings = [[(cx + x, 0.45, z) for x, z in out], [(cx + x * 0.97, 0.63, 0.2 - (0.2 - z) * 0.95) for x, z in out],
                 [(cx + x * 0.86, 0.8, 0.2 - (0.2 - z) * 0.56) for x, z in out], [(cx + x * 0.8, 0.9, 0.2 - (0.2 - z) * 0.45) for x, z in out]]
        loft(bo, rings, lambda k, i: 'TerraD' if (k == 1 and i in (2, 3, 4)) else ('Boot' if k < 2 else 'CocoaS'), caps=(None, 'CocoaS'))
    tu = b.piece('Tunic')
    tprof = [(0.775, 0.68, 0.85), (0.765, 0.67, 0.97), (0.72, 0.63, 1.12), (0.64, 0.56, 1.55), (0.56, 0.5, 1.95), (0.44, 0.42, 2.16)]
    def trad(y):
        for (a, c_, y0), (a2, c2, y1) in zip(tprof, tprof[1:]):
            if y0 <= y <= y1: t = (y - y0) / (y1 - y0); return a + (a2 - a) * t, c_ + (c2 - c_) * t
        return tprof[-1][0], tprof[-1][1]
    loft(tu, [hring(0, y, 0, rx, rz, 10, FRF) for rx, rz, y in tprof], lambda k, i: 'TunicBlueS' if (k == 0 or i in (2, 7)) else 'TunicBlue', caps=('TunicBlueS', 'TunicBlue'))
    be = b.piece('Belt'); (a0, c0), (a1, c1) = trad(1.2), trad(1.41)
    loft(be, [hring(0, 1.2, 0, a0, c0, 10, FRF), hring(0, 1.225, 0, a0 + 0.035, c0 + 0.035, 10, FRF), hring(0, 1.385, 0, a1 + 0.035, c1 + 0.035, 10, FRF), hring(0, 1.41, 0, a1, c1, 10, FRF)],
         lambda k, i: ('CocoaS', 'Cocoa', 'CocoaL')[k])
    zb = -(trad(1.305)[1] * math.cos(math.pi / 10) + 0.035)
    bu = b.piece('Buckle')
    obox(bu, (0, 1.305, zb - 0.02), X, Y, -Z, 0.36, 0.28, 0.06, 'Bamboo', side='BambooS')
    obox(bu, (0, 1.305, zb - 0.03), X, Y, -Z, 0.21, 0.13, 0.066, 'CocoaD')
    obox(bu, (0.03, 1.305, zb - 0.04), X, Y, -Z, 0.2, 0.035, 0.07, 'BambooM', side='BambooS')
    ar = b.piece('Arms')
    for sx in (-1, 1):
        sh = Vector((sx * 0.44, 1.98, 0.0)); el = Vector((sx * 0.64, 1.7, -0.14)); wr = Vector((sx * 0.68, 1.42, -0.32)); d = (wr - el).normalized()
        sweep(ar, [tuple(sh), tuple(el), tuple(wr)], [0.2, 0.2, 0.175], lambda k, i: 'TunicBlueS' if i in (4, 5, 6) else 'TunicBlue', sides=8, up=(0, 0, 1))
        sweep(ar, [tuple(wr - d * 0.03), tuple(wr + d * 0.1)], [0.2, 0.2], 'SkyL', sides=8, up=(0, 0, 1))
        sweep(ar, [tuple(wr + d * 0.08), tuple(wr + d * 0.2), tuple(wr + d * 0.33)], [0.12, 0.145, 0.08], 'Skin', sides=6, up=(0, 0, 1))
    hd = b.piece('Head'); hprof = [(0.4, 2.1), (0.55, 2.26), (0.6, 2.46), (0.57, 2.66), (0.48, 2.84)]
    loft(hd, [hring(0, y, 0, r, r, 10, FR) for r, y in hprof], lambda k, i: 'Blush' if (k == 1 and i in (1, 8)) else 'Skin', caps=('SkinS', 'Skin'))
    fc = b.piece('Face')
    loft(fc, [[(a, 2.45 + c_, z) for a, c_ in oval(ru, rv, 6)] for ru, rv, z in ((0.15, 0.11, -0.5), (0.19, 0.14, -0.7), (0.16, 0.12, -0.81), (0.08, 0.06, -0.87))], 'SkinS', caps=(None, 'SkinS'))
    for sx in (-1, 1):
        a = FR + sx * math.pi / 10; n = Vector((math.cos(a), 0, math.sin(a))); t = Vector((-n.z, 0, n.x)); rin = 0.585 * math.cos(math.pi / 10)
        c = n * rin + Vector((0, 2.565, 0)) + t * (sx * -0.02)
        oprism(fc, c - n * 0.012, t, Y, n, oval(0.055, 0.085, 6), 0.034, 'Ink')
        obox(fc, c + n * 0.027 + t * (sx * 0.012) + Y * 0.03, t, Y, n, 0.028, 0.028, 0.01, 'White')
        tb = (t * math.cos(0.15) + Y * (-sx * math.sin(0.15)))
        obox(fc, n * (rin + 0.01) + Vector((0, 2.64, 0)) + t * (sx * 0.0), tb, tb.cross(n), n, 0.23, 0.062, 0.07, 'Daisy', side='Ivory')
        sweep(fc, [(sx * 0.03, 2.37, -0.6), (sx * 0.2, 2.325, -0.63), (sx * 0.37, 2.31, -0.56), (sx * 0.49, 2.38, -0.47)], [0.07, 0.098, 0.078, 0.02],
              lambda k, i: 'Daisy' if i < 3 else 'Ivory', sides=6, up=(0, 0, 1))
    bd = b.piece('Beard')
    for j in range(-3, 4):                                                # soft locks: full at the root, a gentle S, a blunt rounded end
        th = math.radians(j * 20); L = (0.8, 0.73, 0.58, 0.34)[abs(j)]; s_, c_ = math.sin(th), math.cos(th); wv = 0.045 * (1 if j % 2 else -1)
        root = Vector((0.47 * s_, 2.33 - 0.03 * abs(j), -0.47 * c_)); out = Vector((s_, 0, -c_)); lat = Vector((c_, 0, s_))
        tip = root + Vector((0, -L, 0)) + out * (0.2, 0.19, 0.13, 0.03)[abs(j)] + Vector((0.02 * j, 0, -0.03 * abs(j)))
        pts = [root + Vector((0, 0.1, 0)) - out * 0.1, root.lerp(tip, 0.2) + out * 0.09, root.lerp(tip, 0.5) + out * 0.1 + lat * wv, root.lerp(tip, 0.8) + out * 0.045 - lat * wv, tip]
        k_ = (1.0, 1.0, 0.78, 0.58)[abs(j)]
        sweep(bd, [tuple(q) for q in pts], [(0.12 * k_, 0.15 * k_), (0.17 * k_, 0.215 * k_), (0.155 * k_, 0.2 * k_), (0.13 * k_, 0.17 * k_), (0.075 * k_, 0.1 * k_)],
              (lambda k, i, j=j: ('Ivory', 'DaisyS')[i % 2] if j % 2 else ('Daisy', 'DaisyS')[i == 4]), sides=6, up=tuple(lat))
    hr = b.piece('Hair')
    for j in range(-2, 3):                                                # short locks round the back of the head, under the brim
        th = math.radians(180 + j * 25); s_, c_ = math.sin(th), math.cos(th); out = Vector((s_, 0, -c_)); root = Vector((0.5 * s_, 2.62, -0.5 * c_))
        tip = root + Vector((0, -(0.38 - 0.03 * abs(j)), 0)) + out * 0.1
        sweep(hr, [tuple(root + Vector((0, 0.08, 0)) - out * 0.08), tuple(root.lerp(tip, 0.45) + out * 0.08), tuple(tip)],
              [0.11, 0.155, 0.06], (lambda k, i, j=j: 'Ivory' if (j % 2) else ('Daisy' if i != 4 else 'DaisyS')), sides=6, up=(math.cos(th), 0, math.sin(th)))
    ht = b.piece('Hat'); hrows = [(2.68, 0.77, 0.0, 0), (2.84, 0.8, 0.0, 0), (3.08, 0.69, 0.02, 0), (3.42, 0.54, 0.1, 6), (3.74, 0.4, 0.24, 16), (3.99, 0.27, 0.43, 32), (4.16, 0.16, 0.62, 52), (4.255, 0.06, 0.79, 72)]
    def hat_ring(h, r, off, tilt):
        a = math.radians(tilt); U = Vector((math.cos(a), math.sin(a), 0)); c = Vector((-off, h, 0))
        return [tuple(c + U * (r * math.cos(FRF + 2 * math.pi * i / 10)) + Z * (r * math.sin(FRF + 2 * math.pi * i / 10))) for i in range(10)]
    loft(ht, [hat_ring(*r) for r in hrows], lambda k, i: 'BerryS' if (k == 4 and i in (2, 3, 4)) or (k == 5 and i in (7, 8, 9)) else ('Berry' if i in (0, 9) and k < 4 else 'HatPink'), caps=(None, 'HatPink'))
    lathe2(b.piece('Brim'), 0, 0, [(0.5, 2.7), (0.78, 2.69), (0.88, 2.715), (0.905, 2.78), (0.875, 2.85), (0.8, 2.875), (0.76, 2.86)], 10, ['BerryS', 'Berry', 'BerryL', 'BerryL', 'White', 'BerryL'], ph=FRF)
    pa = b.piece('Patch'); yy = 3.27; t_ = (yy - 3.08) / (3.42 - 3.08); rr_ = (0.69 + (0.54 - 0.69) * t_) * math.cos(math.pi / 10); off = 0.02 + 0.06 * t_
    sl_ = math.atan2(0.69 - 0.54, 3.42 - 3.08); n = Vector((0, math.sin(sl_), -math.cos(sl_))); upv = Vector((0, math.cos(sl_), math.sin(sl_)))
    a = math.radians(12); pu = X * math.cos(a) + upv * math.sin(a); pw = n.cross(pu)
    if pw.y < 0: pw = -pw
    c = Vector((-off, yy, -rr_)) + X * 0.0
    obox(pa, c + n * 0.008, pu, pw, n, 0.34, 0.3, 0.03, 'Lav', side='LavS')
    for (du, dw, along) in ((-0.17, 0.07, 0), (-0.17, -0.08, 0), (0.17, 0.08, 0), (0.17, -0.07, 0), (-0.05, 0.15, 1), (0.07, -0.15, 1)):
        obox(pa, c + pu * du + pw * dw + n * 0.027, pu if not along else pw, pw if not along else pu, n, 0.1, 0.028, 0.014, 'Daisy')
    for x_, y_ in (('Brim', 'Face'), ('Buckle', 'Beard'), ('Boots', 'Plinth'), ('Arms', 'Beard'), ('Hat', 'Face'), ('Soles', 'Tunic'), ('Arms', 'Hair')): b.forbid(x_, y_)
    b.notes.update(plinth_width=1.8, height=4.3)
    return b

def patio_table_top():
    """Everything on the patio table (cover box 8 x 3 x 6), as placed: +z is the south side players come from.
    One gingham cloth that folds over every edge and hangs to 0.4 above the paving, a plate of three flower
    biscuits front left and a low biscuit tin with a daisy lid back right. Nothing is higher than 3.5."""
    b = Build('GrandmasBackyardPatioTableTop', front_az=158.0, detail=((-1.9, 3.1, 1.3), 1.5))
    b.eyes = [('eye', (-3.0, 4.7, 12.6), (0, 2.4, 0))]; b.top_shot = True; b.detail2 = ((2.0, 3.2, -1.2), 1.4); b.sun_off = 150
    def stage():
        p = Piece('stage'); p.box(8.0, 3.0, 6.0, 0, 0, 0, 'Wood', bevel=0.0)
        loft(p, [hring(0, y, 0, 0.225, 0.225, 10) for y in (3.0, 9.0)], 'WoodS'); return [p]
    b.stage = stage
    TOP = 3.018; HX, HZ = 4.0, 3.0; CH = 0.5; GC = ('Daisy', 'LavL', 'Lav')
    def gcol(i, j): return GC[(i % 2) + (j % 2)]
    cl = b.piece('Cloth'); t = cl._tmp()
    for i in range(16):
        for j in range(12):
            x0 = -HX + i * CH; z0 = -HZ + j * CH; e = 0.0
            xa = x0 + (e if i == 0 else 0); xb = x0 + CH - (e if i == 15 else 0); za = z0 + (e if j == 0 else 0); zb = z0 + CH - (e if j == 11 else 0)
            r_mesh(t, [(xa, TOP, za), (xb, TOP, za), (xb, TOP, zb), (xa, TOP, zb)], [((0, 1, 2, 3), gcol(i, j))])
    # the hang: one loop of columns round the table, the same checks carried over the edge
    loop = []                                                              # (x, z, outward x, outward z, column index, row index start, kind)
    for i in range(17): loop.append((-HX + i * CH, HZ, 0, 1))
    for j in range(11, -1, -1): loop.append((HX, -HZ + j * CH, 1, 0))
    for i in range(15, -1, -1): loop.append((-HX + i * CH, -HZ, 0, -1))
    for j in range(1, 12): loop.append((-HX, -HZ + j * CH, -1, 0))
    n = len(loop); rows = [TOP, 2.955, 2.518, 2.018, 1.518, 1.018, 0.6, 0.54, 0.4]; NR = len(rows)
    def corner(k): x, z = loop[k][0], loop[k][1]; return abs(abs(x) - HX) < 1e-6 and abs(abs(z) - HZ) < 1e-6
    def vert(k, r):
        x, z, nx, nz = loop[k]; f = r / (NR - 1.0); y = rows[r]
        if r == 0: return (x, y, z)
        s_ = k * CH; out = 0.042 + 0.008 * f + 0.045 * f * (0.5 + 0.5 * math.sin(2 * math.pi * s_ / 1.75 + (1.3 if nx else 0.0)))
        if r >= NR - 2: out += 0.004
        if corner(k):
            sx = 1 if x > 0 else -1; sz = 1 if z > 0 else -1; o = 0.04 + 0.055 * f
            return (x + sx * o, y - 0.22 * f * f, z + sz * o)
        near = corner((k + 1) % n) or corner((k - 1) % n)
        return (x + nx * out, y - (0.07 * f * f if near else 0.0), z + nz * out)
    def side_col(k, r):
        x, z, nx, nz = loop[k]; x2, z2 = loop[(k + 1) % n][0], loop[(k + 1) % n][1]
        if r == NR - 3: return 'Daisy'                                    # piping
        if r == NR - 2: return 'LavS'                                     # hem
        rr_ = r - 1 if r else 0                                           # the bend belongs to the first hanging check
        if abs(z - z2) < 1e-6:                                            # a long side: column = x check, rows carry on from z
            i = int(round((min(x, x2) + HX) / CH)); j = (12 + rr_) if z > 0 else (-1 - rr_)
        else:
            j = int(round((min(z, z2) + HZ) / CH)); i = (16 + rr_) if x > 0 else (-1 - rr_)
        return gcol(i, j)
    for k in range(n):
        for r in range(NR - 1):
            q = [vert(k, r), vert((k + 1) % n, r), vert((k + 1) % n, r + 1), vert(k, r + 1)]
            cen = ((q[0][0] + q[1][0]) / 2 * 0.5, (q[0][1] + q[2][1]) / 2 - (0.4 if r == 0 else 0.0), (q[0][2] + q[1][2]) / 2 * 0.5)
            r_mesh(t, q, [((0, 1, 2), side_col(k, r)), ((0, 2, 3), side_col(k, r))], away=cen)
    cl._merge(t)
    # plate with a pink rim and three scalloped biscuits, each with a pressed flower
    px, pz = -1.9, 1.3; pl = b.piece('Plate')
    lathe2(pl, px, pz, [(0.55, TOP), (0.9, TOP + 0.09), (0.925, TOP + 0.14), (0.85, TOP + 0.14), (0.62, TOP + 0.095)], 16, ['DaisyS', 'Rose', 'Rose', 'Daisy'], caps=(None, 'DaisyS'))
    bi = b.piece('Biscuits'); yb = TOP + 0.097; U, W, N = Vector((1, 0, 0)), Vector((0, 0, 1)), Vector((0, 1, 0))
    for q in range(3):
        a = 0.5 + 2 * math.pi * q / 3; bx, bz = px + 0.335 * math.cos(a), pz + 0.335 * math.sin(a); ph = 0.4 * q
        def sc(k_, y): return [(bx + k_ * (0.27 if i % 2 == 0 else 0.232) * math.cos(ph + math.pi * i / 10), y, bz + k_ * (0.27 if i % 2 == 0 else 0.232) * math.sin(ph + math.pi * i / 10)) for i in range(20)]
        loft(bi, [sc(1.0, yb), sc(1.0, yb + 0.095), sc(0.93, yb + 0.11)], lambda k, i: ('BambooS', 'BambooM')[k], caps=(None, 'Bamboo'))
        for m in range(5):
            am = ph + 2 * math.pi * m / 5; d = Vector((math.cos(am), 0, math.sin(am))); s_ = Vector((-d.z, 0, d.x))
            oprism(bi, Vector((bx, yb + 0.11, bz)) + d * 0.12, d, s_, N, [(-0.06, 0), (0, -0.04), (0.06, 0), (0, 0.04)], 0.014, 'BambooM', side='BambooS')
        oprism(bi, (bx, yb + 0.11, bz), U, W, N, oval(0.04, 0.04, 6), 0.02, 'BambooS')
    # the tin: a rolled foot, a cream band, a lid that overlaps, a sunk top with a raised daisy, a thumb tab
    tx, tz = 2.0, -1.2; tn = b.piece('Tin')
    prof = [(0.87, TOP), (0.87, TOP + 0.045), (0.85, TOP + 0.05), (0.85, TOP + 0.105), (0.85, TOP + 0.155), (0.85, TOP + 0.215),
            (0.9, TOP + 0.215), (0.9, TOP + 0.345), (0.875, TOP + 0.37), (0.76, TOP + 0.37), (0.74, TOP + 0.347)]
    lathe2(tn, tx, tz, prof, 16, ['TeaBlueD', 'TeaBlueD', 'TeaBlueS', 'Daisy', 'TeaBlueS', 'TeaBlueD', 'TeaBlue', 'TeaBlueL', 'TeaBlueL', 'TeaBlueD'], caps=(None, 'TeaBlue'))
    obox(tn, (tx, TOP + 0.3, tz + 0.905), U, N, W, 0.24, 0.09, 0.05, 'TeaBlue', side='TeaBlueD')
    ds = b.piece('Daisy'); yd = TOP + 0.347
    for m in range(8):
        am = 2 * math.pi * m / 8 + 0.2; d = Vector((math.cos(am), 0, math.sin(am))); s_ = Vector((-d.z, 0, d.x))
        oprism(ds, Vector((tx, yd, tz)) + d * 0.15, d, s_, N, [(0, -0.05), (0.2, -0.095), (0.36, -0.07), (0.44, 0), (0.36, 0.07), (0.2, 0.095), (0, 0.05)], 0.02, 'Daisy' if m % 2 else 'White', side='DaisyS')
    oprism(ds, (tx, yd, tz), U, W, N, oval(0.15, 0.15, 10), 0.034, 'Bamboo', side='BambooS')
    for x_, y_ in (('Plate', 'Cloth'), ('Tin', 'Cloth'), ('Biscuits', 'Plate'), ('Daisy', 'Tin')): b.forbid(x_, y_)
    b.notes.update(cover=[8, 3, 6], cap=3.5)
    return b

TEAPOT_PROF = [(0.27, 0.0), (0.32, 0.05), (0.42, 0.18), (0.47, 0.39), (0.41, 0.58), (0.29, 0.72), (0.26, 0.76)]
def bench_tea_set():
    """Tea set for a bench seat: a lathed blue teapot (foot ring, cream lid rim, domed lid, faceted knob, open handle,
    curved spout with a dark mouth, a seven-petal daisy on the belly) on a scalloped mat, and two cups with ear
    handles, cream rims, tea, saucers and spoons. Front = -Z; the spout points east."""
    b = Build('GrandmasBackyardBenchTeaSet', front_az=-20.0, detail=((0, 0.5, -0.2), 1.05))
    def stage():
        p = Piece('stage')
        for i in range(4): p.box(5.0, 0.3, 0.86, 0, -0.3, -1.35 + 0.9 * i, 'WoodL' if i % 2 else 'Wood', bevel=0.03)
        return [p]
    b.stage = stage; b.floor_y = -2.8; b.eyes = [('eye', (2.6, 4.7 - 2.8, -9.6), (0, 0.4, 0))]; b.top_shot = True
    X, Y, Z = Vector((1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, 1)); FR = 1.5 * math.pi
    y0 = 0.014; tz = 0.2; PH = FR - math.pi / 12
    b.piece('Mat').prism([(x * 1.0, z * 1.0) for x, z in scallop(0.62, 12)], 0.012, 0, 0, tz, 'Daisy', side_color='DaisyS')
    tp = b.piece('Teapot')
    lathe2(tp, 0, tz, [(0.295, y0), (0.3, y0 + 0.05), (0.275, y0 + 0.058)], 12, ['Daisy', 'DaisyS'], ph=PH)
    lathe2(tp, 0, tz, [(r, y0 + h) for r, h in TEAPOT_PROF], 12, ['TeaBlueS', 'TeaBlueS', 'TeaBlue', 'TeaBlueL', 'TeaBlue', 'TeaBlue'], ph=PH)
    lathe2(tp, 0, tz, [(0.255, y0 + 0.755), (0.305, y0 + 0.765), (0.305, y0 + 0.808), (0.27, y0 + 0.82), (0.2, y0 + 0.875), (0.11, y0 + 0.91), (0.045, y0 + 0.922)], 12,
           ['Daisy', 'Daisy', 'DaisyS', 'TeaBlue', 'TeaBlueL', 'TeaBlueL'], ph=PH, caps=(None, 'TeaBlueL'))
    lathe2(tp, 0, tz, [(0.036, y0 + 0.915), (0.072, y0 + 0.95), (0.072, y0 + 0.968), (0.03, y0 + 0.986)], 8, ['TeaBlueS', 'TeaBlue', 'Daisy'], caps=(None, 'Daisy'))
    hd = b.piece('Handle')
    sweep(hd, [(-0.36, y0 + 0.6, tz), (-0.52, y0 + 0.665, tz), (-0.68, y0 + 0.63, tz), (-0.775, y0 + 0.5, tz), (-0.765, y0 + 0.36, tz), (-0.67, y0 + 0.25, tz), (-0.52, y0 + 0.2, tz), (-0.38, y0 + 0.23, tz)],
          [0.05, 0.045, 0.0425, 0.0425, 0.0425, 0.0425, 0.045, 0.05], lambda k, i: 'TeaBlueL' if i in (0, 5) else ('TeaBlue' if i in (1, 4) else 'TeaBlueS'), sides=6, up=(0, 0, 1))
    spt = b.piece('Spout'); path = [(0.36, y0 + 0.24, tz), (0.56, y0 + 0.33, tz), (0.72, y0 + 0.5, tz), (0.82, y0 + 0.68, tz), (0.875, y0 + 0.785, tz)]
    rings, fr = sweep(spt, path, [0.11, 0.095, 0.075, 0.06, 0.0525], lambda k, i: 'TeaBlueL' if i in (1, 2) else ('TeaBlue' if i in (0, 3) else 'TeaBlueS'), sides=8, up=(0, 0, 1), caps=(False, False))
    P, u, v, tg = fr[-1]
    def mr(r, back): return [tuple(P - tg * back + u * (r * math.cos(2 * math.pi * k / 8)) + v * (r * math.sin(2 * math.pi * k / 8))) for k in range(8)]
    loft(spt, [mr(0.0525, 0), mr(0.037, 0), mr(0.033, 0.035)], lambda k, i: ('Daisy', 'TeaBlueD')[k], caps=(None, 'TeaBlueD'))
    def prof_r(h):
        for (r0, h0), (r1, h1) in zip(TEAPOT_PROF, TEAPOT_PROF[1:]):
            if h0 <= h <= h1: return r0 + (r1 - r0) * (h - h0) / (h1 - h0)
        return 0.3
    ds = b.piece('Daisy'); dt = ds._tmp(); hc = 0.4
    def onpot(a_, b_, lift):                                             # a point of the belly: a_ across, b_ up from the daisy centre
        h = hc + b_; R = prof_r(h) + lift; al = a_ / prof_r(hc)
        return (-R * math.sin(al), y0 + h, tz - R * math.cos(al))
    for m in range(7):
        am = 2 * math.pi * m / 7 + math.pi / 2; ca, sa = math.cos(am), math.sin(am)
        def pp(rad, lat, lift): return onpot(rad * ca - lat * sa, rad * sa + lat * ca, lift)
        r_mesh(dt, [pp(0.05, 0, 0.02), pp(0.115, -0.042, 0.02), pp(0.175, 0, 0.02), pp(0.115, 0.042, 0.02), pp(0.115, 0, 0.032)],
               [((4, 0, 1), 'Daisy'), ((4, 1, 2), 'White'), ((4, 2, 3), 'Daisy'), ((4, 3, 0), 'DaisyS')], away=(0, y0 + hc, tz))
    r_mesh(dt, [onpot(0.052 * math.cos(q * math.pi / 3), 0.052 * math.sin(q * math.pi / 3), 0.038) for q in range(6)] + [onpot(0, 0, 0.05)],
           [((6, q, (q + 1) % 6), 'Bamboo' if q % 2 else 'BambooM') for q in range(6)], away=(0, y0 + hc, tz))
    r_mesh(dt, [onpot(0.052 * math.cos(q * math.pi / 3), 0.052 * math.sin(q * math.pi / 3), 0.038) for q in range(6)] + [onpot(0.052 * math.cos(q * math.pi / 3), 0.052 * math.sin(q * math.pi / 3), 0.012) for q in range(6)],
           [((q, (q + 1) % 6, 6 + (q + 1) % 6, 6 + q), 'BambooS') for q in range(6)], away=(0, y0 + hc, tz))
    ds._merge(dt)
    cu = b.piece('Cups'); sa_ = b.piece('Saucers'); spn = b.piece('Spoons')
    for (cx, cz, sg) in ((-0.52, -0.66, -1), (0.5, -0.76, 1)):
        lathe2(sa_, cx, cz, [(0.2, 0.0), (0.35, 0.05), (0.365, 0.066), (0.32, 0.076), (0.17, 0.04)], 12, ['DaisyS', 'TeaBlue', 'Daisy', 'Daisy'], caps=(None, 'DaisyS'))
        yc = 0.04
        lathe2(cu, cx, cz, [(0.12, yc), (0.15, yc + 0.008), (0.145, yc + 0.035), (0.2, yc + 0.16), (0.236, yc + 0.335), (0.245, yc + 0.338), (0.245, yc + 0.38), (0.21, yc + 0.38), (0.195, yc + 0.3)], 10,
               ['Daisy', 'Daisy', 'TeaBlueS', 'TeaBlue', 'Daisy', 'Daisy', 'Daisy', 'TeaBlueL'], caps=(None, 'WoodS'))
        hp = [(0.2, 0.3), (0.315, 0.315), (0.385, 0.24), (0.36, 0.15), (0.24, 0.115)]
        sweep(cu, [(cx + sg * r, yc + h, cz) for r, h in hp], [0.026, 0.0225, 0.0225, 0.0225, 0.026], lambda k, i: 'TeaBlueL' if i == 0 else 'TeaBlue', sides=5, up=(0, 0, 1))
        a0 = -0.9 if sg > 0 else math.pi + 0.9; d = Vector((math.cos(a0), 0, math.sin(a0))); s_ = Vector((-d.z, 0, d.x)); c = Vector((cx, 0.0765, cz)) + d * 0.265
        obox(spn, c + s_ * 0.05 + Y * 0.008, s_, d, Y, 0.3, 0.03, 0.014, 'Steel', side='SteelD')
        oprism(spn, c - s_ * 0.17, s_, d, Y, oval(0.075, 0.048, 6), 0.016, 'SteelL', side='SteelD', base='SteelD')
    for x_, y_ in (('Teapot', 'Cups'), ('Teapot', 'Saucers'), ('Handle', 'Cups'), ('Spout', 'Cups'), ('Cups', 'Spoons'), ('Spout', 'Saucers'), ('Handle', 'Saucers'), ('Daisy', 'Cups')): b.forbid(x_, y_)
    b.notes['leaf_intersections'] = leaf_intersections(b, skip=tuple(nm for nm in b.pieces if nm != 'Daisy'))
    return b

# ---- the blossom tree trunk. The tree stands at the map origin, so this mesh is built in map coordinates.
TRUNK_ROWS = [(0.0, 2.55, 2.40, 0.0, 0.0, 0), (1.0, 2.40, 2.28, -0.10, 0.05, 3), (2.5, 2.28, 2.18, -0.35, 0.10, 7), (4.5, 2.18, 2.03, -0.75, 0.20, 12),   # foot slimmer than the advice (3.35): the roots carry the spread
             
              (6.5, 2.05, 1.95, -0.65, 0.35, 16), (8.5, 2.10, 1.90, 0.10, 0.40, 20), (10.5, 1.90, 1.75, 0.85, 0.25, 25), (12.5, 1.60, 1.50, 1.15, 0.05, 29),
              (15.0, 1.15, 1.05, 0.65, -0.10, 34), (17.5, 0.72, 0.65, 0.15, -0.20, 38), (20.0, 0.30, 0.27, -0.25, -0.15, 42)]
TRUNK_Y0 = 2.3; TRUNK_TOP = K.CANOPY_CUT + 0.8; TRUNK_SC = (TRUNK_TOP - TRUNK_Y0) / 20.0; SOIL_Y = 2.56
BENCH_PARTS = [(14.4, 0.3, 3.6, 0, 2.65, -5.4), (14.4, 0.3, 3.6, 0, 2.65, 5.4), (3.6, 0.3, 7.2, -5.4, 2.65, 0), (3.6, 0.3, 7.2, 5.4, 2.65, 0),   # size, centre
               (2.6, 0.35, 2.4, -3.6, 2.97, 5.5), (2.7, 0.12, 2.5, -3.6, 2.86, 5.5)]

def trunk_at(h):
    """rx, rz, centre x, centre z and twist (radians) at advice height h (0 to 20), smooth between the rows."""
    R = TRUNK_ROWS; i = max(j for j in range(len(R) - 1) if R[j][0] <= h + 1e-9) if h < 20 else len(R) - 2
    a, b_ = R[i], R[i + 1]; p = R[max(i - 1, 0)]; q = R[min(i + 2, len(R) - 1)]; t = (h - a[0]) / (b_[0] - a[0])
    def cr(k):
        m0 = (b_[k] - p[k]) / (b_[0] - p[0]) if i > 0 else (b_[k] - a[k]) / (b_[0] - a[0])
        m1 = (q[k] - a[k]) / (q[0] - a[0]) if i + 2 < len(R) else (b_[k] - a[k]) / (b_[0] - a[0])
        dh = b_[0] - a[0]; t2, t3 = t * t, t * t * t
        return (2 * t3 - 3 * t2 + 1) * a[k] + (t3 - 2 * t2 + t) * dh * m0 + (-2 * t3 + 3 * t2) * b_[k] + (t3 - t2) * dh * m1
    return cr(1), cr(2), cr(3), -cr(4), math.radians(cr(5))

def trunk_y(h): return TRUNK_Y0 + h * TRUNK_SC
def trunk_pt(h, th, k=1.0):
    rx, rz, cx, cz, rot = trunk_at(h)
    return (cx + rx * k * math.cos(th + rot), trunk_y(h), cz + rz * k * math.sin(th + rot))

def in_canopy(q):
    return q[1] >= K.CANOPY_CUT and any(((q[0] - cx) / rx) ** 2 + ((q[1] - cy) / ry) ** 2 + ((q[2] - cz) / rz) ** 2 <= 1 for (cx, cy, cz, rx, ry, rz) in K.CANOPY_PUFFS)
_SHELLS = []; TIPS = []; TIP_CLEAR = 0.82      # a tip's middle is 0.82 from the canopy surface, so its end face (radius up to 0.21) keeps 0.6
def canopy_shells():
    """The real kit 1 canopy puffs (the same blob calls as kit.canopy), one closed shell each, as BVH trees."""
    if not _SHELLS:
        for (x, y, z, rx, ry, rz) in K.CANOPY_PUFFS:
            p = K.Prop('shell'); p.blob(rx, ry, rz, x, y, z, tone=K.P3, sub=3, cut_below=K.CANOPY_CUT, cap='BerryD')
            bm = p.bm.copy(); bmesh.ops.triangulate(bm, faces=bm.faces[:]); _SHELLS.append(BVHTree.FromBMesh(bm, epsilon=0.0)); bm.free()
    return _SHELLS
_RAY = Vector((0.137, 0.211, 0.967)).normalized()
def in_canopy_mesh(q):
    """q (Roblox) is inside at least one real canopy shell (ray parity per shell)."""
    o0 = Vector(B(tuple(q)))
    for tr in canopy_shells():
        n = 0; o = o0
        while True:
            h = tr.ray_cast(o, _RAY)
            if h[0] is None: break
            n += 1; o = h[0] + _RAY * 1e-4
        if n % 2: return True
    return False
def _dirs(sub):
    bm = bmesh.new(); bmesh.ops.create_icosphere(bm, subdivisions=sub, radius=1.0); d = [Vector((v.co.x, v.co.y, v.co.z)) for v in bm.verts]; bm.free(); return d
DIRS42 = _dirs(2); DIRS162 = _dirs(3)
def canopy_clear(q, r, dirs=DIRS42):
    """A ball of radius r round q lies inside the real canopy: q is at least r from its surface on every side."""
    q = Vector(q)
    if not in_canopy(q) or not in_canopy_mesh(q): return False
    return all(in_canopy_mesh(q + d * r) for d in dirs)
def reach_canopy(p, d, depth=TIP_CLEAR, tmax=18.0):
    """The first point along d from p that is depth clear of the canopy surface all round. A direction that only
    grazes the crown is bent upward a little at a time until it finds one."""
    for k in range(10):
        dd = (d + Vector((0, 0.25 * k, 0))).normalized(); t = 0.0
        while t <= tmax:
            q = p + dd * t
            if canopy_clear(q, depth): return q
            t += 0.05
    return None
def tip_depth(tip, d):
    TIPS.append(Vector(tip)); t = 0.0
    while in_canopy(tip - d * t) and t < 9: t += 0.01
    return t

def blossom_trunk():
    """The blossom tree's trunk, in map coordinates under the kit 1 canopy: 21 twisting rings of twelve bark plates
    with grooves between them, six buttress roots coming up out of a soil bed inside the bench's opening, an oval knot
    facing the Primary storm centre, a cut limb, and four branches that fork into the canopy. Every tip ends 0.8
    inside the canopy. Below the soil the trunk only runs 0.26 down into the bench's cover box."""
    b = Build('GrandmasBackyardBlossomTrunk', front_az=9.0, detail=((0.2, 7.0, -2.3), 2.7))
    def stage():
        p = Piece('stage'); p.box(14.0, 2.5, 14.0, 0, 0, 0, 'Wood', bevel=0.0); p.box(14.1, 0.45, 14.1, 0, 0, 0, 'WoodD', bevel=0.0)
        for (sx, sy, sz, x, y, z) in BENCH_PARTS[:4]: p.box(sx, sy, sz, x, y, z, 'WoodL', bevel=0.03, bottom=False)
        p.box(2.6, 0.35, 2.4, -3.6, 2.97, 5.5, 'Lav', bevel=0.08, bottom=False)
        return [p, K.canopy()]
    b.stage = stage; b.floor_y = 0.0
    b.eyes = [('primary', (2.0, 4.7, -13.0), (0.0, 8.5, 0.0)), ('below', (5.2, 3.9, -8.2), (0.2, 15.0, 0.6)), ('south', (-3.0, 4.7, 13.5), (0.0, 8.5, 0.0))]
    NS = 12; w = 2 * math.pi / NS; HW = 0.4 * w
    var = [1.0, 1.06, 0.97, 1.04, 0.96, 1.07, 1.0, 0.95, 1.05, 0.98, 1.06, 0.97]
    groove = {0: (0.5, 17.0, 0.13), 2: (0.0, 12.4, 0.11), 3: (1.5, 19.0, 0.14), 5: (0.0, 14.2, 0.12), 7: (2.0, 18.0, 0.10), 8: (0.0, 10.3, 0.13), 10: (1.0, 16.0, 0.12),
              1: (4.0, 7.0, 0.08), 6: (9.0, 11.5, 0.07), 11: (5.5, 8.0, 0.08)}
    RC = ['Bark', 'BarkW', 'Bark', 'BarkL', 'BarkW', 'Bark', 'BarkL', 'Bark', 'BarkW', 'BarkL', 'Bark', 'BarkW']
    hs = [0, 0.5, 1, 1.75, 2.5, 3.5, 4.5, 5.5, 6.5, 7.5, 8.5, 9.5, 10.5, 11.5, 12.5, 13.75, 15, 16.25, 17.5, 18.75, 20]
    def gdepth(i, h):
        rx, rz = trunk_at(h)[:2]; rm = (rx + rz) / 2; d = 0.015
        if i in groove:
            h0, h1, D = groove[i]; d = max(d, D * max(0.0, min(1.0, min(h - h0 + 0.3, h1 - h + 0.3) / 1.3)))
        return d * min(1.0, rm / 1.6), rm
    tr = b.piece('Trunk'); rings = []
    for h in hs:
        ring = []
        for i in range(NS):
            a = i * w; d, rm = gdepth(i, h)
            ring += [trunk_pt(h, a - HW, var[i]), trunk_pt(h, a + HW, var[i]), trunk_pt(h, a + w / 2, (var[i] + var[(i + 1) % NS]) / 2 * math.cos(w / 2 - HW) - d / rm)]
        rings.append(ring)
    def tcol(k, idx):
        i = idx // 3; hm = (hs[k] + hs[k + 1]) / 2
        if idx % 3 == 0: return 'BarkR' if hm < 0.8 else RC[(i + (1 if 9 < hm < 13 and i % 4 == 0 else 0)) % NS]
        return 'BarkG' if gdepth(i, hm)[0] > 0.045 else ('BarkR' if hm < 0.8 else RC[i])
    loft(tr, rings, tcol, caps=(None, 'BarkG'))
    def tcentre(h): rx, rz, cx, cz, rot = trunk_at(h); return Vector((cx, trunk_y(h), cz))
    def tradius(h, dx, dz):
        rx, rz = trunk_at(h)[:2]; return 1.0 / math.sqrt((dx / rx) ** 2 + (dz / rz) ** 2)
    # soil bed in the bench opening, darker pockets and a few fallen petals
    so = b.piece('Soil'); so.box(7.12, SOIL_Y - TRUNK_Y0, 7.12, 0, TRUNK_Y0, 0, 'Soil', bevel=0.0)
    rng = Rng(83); pk = so._tmp()
    for q in range(6):
        a = math.radians(50 + q * 60 + rng.r(-6, 6)); rr_ = rng.r(2.55, 2.95); cx, cz = rr_ * math.cos(a), rr_ * math.sin(a); ph = rng.r(0, 1)
        o = [(cx + rng.r(0.3, 0.5) * math.cos(ph + m * math.pi / 3), SOIL_Y + 0.014, cz + rng.r(0.3, 0.5) * math.sin(ph + m * math.pi / 3)) for m in range(6)]
        o = [(max(-3.5, min(3.5, x)), y, max(-3.5, min(3.5, z))) for x, y, z in o]
        r_mesh(pk, o + [(cx, SOIL_Y + 0.03, cz)], [((6, m, (m + 1) % 6), 'CocoaD' if m % 2 else 'CocoaS') for m in range(6)])
        r_mesh(pk, o + [(x, SOIL_Y - 0.01, z) for x, y, z in o], [((m, (m + 1) % 6, 6 + (m + 1) % 6, 6 + m), 'CocoaD') for m in range(6)], away=(cx, SOIL_Y, cz))
    for q in range(12):
        a = rng.r(0, 2 * math.pi); rr_ = rng.r(2.2, 3.3); cx, cz = max(-3.3, min(3.3, rr_ * math.cos(a))), max(-3.3, min(3.3, rr_ * math.sin(a))); ph = rng.r(0, 6.28)
        d = Vector((math.cos(ph), 0, math.sin(ph))); s_ = Vector((-d.z, 0, d.x)); c = Vector((cx, SOIL_Y + 0.05, cz))
        r_mesh(pk, [tuple(c - d * 0.14), tuple(c + s_ * 0.085 + Vector((0, 0.02, 0))), tuple(c + d * 0.14), tuple(c - s_ * 0.085 + Vector((0, 0.02, 0)))], [((0, 1, 2), 'BerryL'), ((0, 2, 3), 'Blush' if q % 2 else 'White')])
    so._merge(pk)
    # six buttress roots
    ro = b.piece('Roots'); ends = []
    for j in range(6):
        az = math.radians(20 + j * 60 + (5, -7, 8, -4, 6, -9)[j]); dx, dz = math.cos(az), math.sin(az)
        ys = SOIL_Y + (1.9, 2.6, 1.7, 2.9, 2.2, 2.4)[j]; hs_ = (ys - TRUNK_Y0) / TRUNK_SC; Rend = (3.38, 3.2, 3.42, 3.12, 3.34, 3.26)[j]; w0 = (1.2, 0.9, 1.35, 0.85, 1.1, 1.0)[j]
        S = tcentre(hs_) + Vector((dx, 0, dz)) * (0.72 * tradius(hs_, dx, dz)); E = Vector((Rend * dx, SOIL_Y - 0.15, Rend * dz)); pts = []
        for t in (0.0, 0.25, 0.5, 0.78, 1.0):
            pts.append((S.x + (E.x - S.x) * t, E.y + (S.y - E.y) * (1 - t) ** 1.45, S.z + (E.z - S.z) * t))
        rad = [(w0 / 2 * a, c_) for a, c_ in ((0.9, 0.7), (1.08, 0.66), (0.95, 0.5), (0.7, 0.33), (0.36, 0.15))]
        sweep(ro, pts, rad, lambda k, i: ('BarkW', 'BarkL', 'BarkW', 'BarkR', 'BarkG', 'BarkR')[i] if k < 3 else ('Bark', 'BarkW', 'Bark', 'BarkR', 'BarkG', 'BarkR')[i], sides=6, up=(0, 1, 0), caps=(False, True))
        ends.append(round(max(abs(E.x), abs(E.z)), 2))
    # the knot, on the bark plate that faces the Primary storm centre
    kn = b.piece('Knot'); hk = 6.2; c0 = tcentre(hk); view = Vector((2.0 - c0.x, 0, -13.0 - c0.z)).normalized(); rot = trunk_at(hk)[4]
    best = max(range(NS), key=lambda i: (Vector(trunk_pt(hk, i * w, 1.0)) - c0).normalized().dot(view))
    def plate_mid(h): return (Vector(trunk_pt(h, best * w - HW, var[best])) + Vector(trunk_pt(h, best * w + HW, var[best]))) / 2
    c = plate_mid(hk); chord = Vector(trunk_pt(hk, best * w + HW, var[best])) - Vector(trunk_pt(hk, best * w - HW, var[best]))
    upv = (plate_mid(hk + 0.6) - plate_mid(hk - 0.6)).normalized(); n = chord.cross(upv).normalized()
    if n.dot(c - c0) < 0: n = -n
    uu = upv.cross(n).normalized(); a = math.radians(24); ku = uu * math.cos(a) + upv * math.sin(a); kv = n.cross(ku)
    kprof = [(1.15, -0.14), (1.15, 0.1), (0.86, 0.14), (0.66, 0.075), (0.46, 0.05), (0.3, 0.016)]
    loft(kn, [[tuple(c + ku * (0.36 * s_ * math.cos(2 * math.pi * q / 12)) + kv * (0.525 * s_ * math.sin(2 * math.pi * q / 12)) + n * h) for q in range(12)] for s_, h in kprof],
         lambda k, i: ('Bark', 'BarkL', 'BarkW', 'BarkG', 'BarkK')[k], caps=(None, 'BarkK'))
    b.notes['knot'] = {'centre': [round(v, 2) for v in c], 'faces': [round(n.x, 2), round(n.z, 2)], 'to_primary_view': round(n.dot(view), 3)}
    # a cut limb on the south side
    st = b.piece('Stub'); hsb = 9.3; cs = tcentre(hsb); sd = Vector((-0.35, 0.28, 0.9)).normalized(); r0 = tradius(hsb, sd.x, sd.z)
    rr, fr = sweep(st, [tuple(cs + sd * (0.4 * r0)), tuple(cs + sd * (r0 + 0.25)), tuple(cs + sd * (r0 + 0.62))], [0.5, 0.42, 0.37], lambda k, i: 'Bark' if i % 2 else 'BarkW', sides=8, up=(0, 1, 0), caps=(False, False))
    P, u, v, tg = fr[-1]
    loft(st, [[tuple(P + tg * e + u * (r * math.cos(2 * math.pi * q / 8)) + v * (r * math.sin(2 * math.pi * q / 8))) for q in range(8)] for r, e in ((0.37, 0.0), (0.27, 0.03), (0.15, 0.03), (0.07, 0.015))],
         lambda k, i: ('BarkL', 'BarkW', 'BarkL')[k], caps=(None, 'BarkK'))
    # four branches, each forking into two, with twigs; every tip is carried 0.8 into the canopy
    br = b.piece('Branches'); tw = b.piece('Twigs'); depths = []; UP = Vector((0, 1, 0)); del TIPS[:]
    def bcol(k, i, n_=8):
        s_ = math.sin(2 * math.pi * (i + 0.5) / n_)
        return 'BarkL' if s_ > 0.6 else ('BarkR' if s_ < -0.6 else ('BarkW' if (i + k) % 2 else 'Bark'))
    def dirv(az, el): return Vector((math.cos(az) * math.cos(el), math.sin(el), math.sin(az) * math.cos(el)))
    for bi, (h0, az_deg, dbase, dtip, bend) in enumerate(((8.5, 205, 2.1, 0.65, 14), (10.3, 15, 2.3, 0.70, -16), (12.4, 125, 1.8, 0.50, 12), (14.2, 305, 1.5, 0.45, -12))):
        az0 = math.radians(-az_deg); c0 = tcentre(h0); h_ = Vector((math.cos(az0), 0, math.sin(az0))); rb = dbase / 2 * 0.85
        start = c0 + h_ * (0.3 * tradius(h0, h_.x, h_.z)); els = [48, 34, 18, 30, 56]; pts = None
        L = 4.0
        while L < 18.0:
            cand = [start]
            for s_ in range(5): cand.append(cand[-1] + dirv(az0 + math.radians(bend * s_ / 4), math.radians(els[s_])) * (L / 5))
            if cand[5].y >= K.CANOPY_CUT - 0.5 or in_canopy(cand[5]): pts = cand; break
            L += 0.05
        dl = (pts[5] - pts[4]).normalized(); tip = reach_canopy(pts[4], dl); pts[5] = tip; depths.append(tip_depth(tip, dl))
        sweep(br, [tuple(q) for q in pts], [rb * 1.22, rb, rb * 0.8, rb * 0.62, rb * 0.48, dtip / 2 * 0.6], lambda k, i: 'BarkG' if (k < 2 and i == 6) else bcol(k, i), sides=8, up=(0, 1, 0), caps=(False, True))
        fp = pts[3].lerp(pts[4], 0.25); tg = (pts[4] - pts[3]).normalized(); th_ = Vector((tg.x, 0, tg.z)).normalized(); pr = Vector((-th_.z, 0, th_.x)); rs = rb * 0.5
        for si, sg in enumerate((1, -1)):
            ang = math.radians(sg * (42 + 6 * bi)); hdir = th_ * math.cos(ang) + pr * math.sin(ang)
            d1 = (hdir * math.cos(math.radians(28)) + UP * math.sin(math.radians(28))).normalized(); kink = fp + d1 * (1.3 + 0.35 * si + 0.2 * bi)
            d2 = (hdir * math.cos(math.radians(58 - 8 * si)) + UP * math.sin(math.radians(58 - 8 * si))).normalized(); tip = reach_canopy(kink, d2)
            depths.append(tip_depth(tip, d2))
            sweep(br, [tuple(fp - d1 * 0.25), tuple(kink), tuple(kink.lerp(tip, 0.5)), tuple(tip)], [rs, rs * 0.74, rs * 0.55, rs * 0.4], lambda k, i: bcol(k, i, 6), sides=6, up=(0, 1, 0), caps=(False, True))
            ang2 = ang + math.radians(sg * 55); hd2 = th_ * math.cos(ang2) + pr * math.sin(ang2)
            d3 = (hd2 * math.cos(math.radians(50)) + UP * math.sin(math.radians(50))).normalized(); t0 = fp.lerp(kink, 0.85); tip = reach_canopy(t0, d3)
            depths.append(tip_depth(tip, d3))
            sweep(tw, [tuple(t0 - d3 * 0.1), tuple(t0.lerp(tip, 0.5) + hd2 * 0.12), tuple(tip)], [rs * 0.42, rs * 0.32, rs * 0.22], lambda k, i: bcol(k, i, 5), sides=5, up=(0, 1, 0), caps=(False, True))
        for ti, (ia, f_, sg2) in enumerate(((2, 0.5, 1), (4, 0.35, -1))):                                   # twigs along the main limb
            t0 = pts[ia].lerp(pts[ia + 1], f_); tg2 = (pts[ia + 1] - pts[ia]).normalized(); th2 = Vector((tg2.x, 0, tg2.z)).normalized(); p2 = Vector((-th2.z, 0, th2.x))
            d4 = (th2 * 0.25 + p2 * (sg2 * 0.5) + UP * 0.83).normalized(); tip = reach_canopy(t0, d4); depths.append(tip_depth(tip, d4)); r4 = rb * (0.2 if ia == 2 else 0.16)
            sweep(tw, [tuple(t0 - d4 * 0.2), tuple(t0.lerp(tip, 0.45) + p2 * (sg2 * 0.15)), tuple(tip)], [r4, r4 * 0.75, r4 * 0.5], lambda k, i: bcol(k, i, 5), sides=5, up=(1, 0, 0), caps=(False, True))
    for (hl, azd) in ((16.6, 70), (17.6, 250)):                                                              # two forks off the leader
        c0 = tcentre(hl); a_ = math.radians(azd); d5 = (Vector((math.cos(a_), 0, math.sin(a_))) * 0.62 + UP * 0.78).normalized(); tip = reach_canopy(c0, d5); depths.append(tip_depth(tip, d5))
        sweep(tw, [tuple(c0 - d5 * 0.1), tuple(c0.lerp(tip, 0.5)), tuple(tip)], [0.34, 0.24, 0.15], lambda k, i: bcol(k, i, 6), sides=6, up=(0, 0, 1) if azd == 70 else (1, 0, 0), caps=(False, True))
    # checks: tips, the bench, the opening
    seats = Piece('seats')
    for (sx, sy, sz, x, y, z) in BENCH_PARTS: seats.box(sx, sy, sz, x, y, z, 'Wood', bevel=0.0, bottom=False)
    sb = BVHTree.FromBMesh(seats.bm, epsilon=0.0); hits = 0
    for nm, p in b.pieces.items():
        bm = p.bm.copy(); hits += len(BVHTree.FromBMesh(bm, epsilon=0.0).overlap(sb)); bm.free()
    low = max(max(abs(v.co.x), abs(v.co.y)) for p in b.pieces.values() for v in p.bm.verts if v.co.z < 2.85)
    clear_n = sum(1 for q in TIPS if canopy_clear(q, TIP_CLEAR - 0.02, DIRS162))                             # every tip, against the real canopy mesh
    outside = sum(1 for p in b.pieces.values() for v in p.bm.verts if v.co.z > K.CANOPY_CUT + 0.9 and not in_canopy_mesh((v.co.x, v.co.z, -v.co.y)))
    b.notes['verts_outside_canopy_above_underside'] = outside
    b.notes.update(tip_path_depths=[round(min(depths), 2), round(max(depths), 2)], tips=len(depths) + 1, tips_clear_of_canopy_mesh=clear_n, tip_clear_radius=TIP_CLEAR, trunk_top_depth=round(TRUNK_TOP - K.CANOPY_CUT, 2), bench_clip_hits=hits,
                   widest_below_seat_top=round(low, 3), opening_half=3.6, root_ends=ends,
                   roots_widest=round(max(max(abs(v.co.x), abs(v.co.y)) for v in ro.bm.verts), 3))
    assert hits == 0 and low < 3.6 and clear_n == len(TIPS) == len(depths) and outside == 0, b.notes
    return b

def picnic_table_tea():
    """The picnic table of set 05 with the detailed tea set (bench_tea_set, full size) standing on the gingham where
    the old small set stood. One mesh: it replaces the set 05 PicnicTable."""
    b = picnic_table(tea=False, name='GrandmasBackyardPicnicTableTea'); t = bench_tea_set()
    off = Vector(B((-1.1, 2.302, 0.15)))
    for nm, p in t.pieces.items():
        bmesh.ops.translate(p.bm, vec=off, verts=p.bm.verts[:]); p.name = 'TeaSet_' + nm; b.pieces[p.name] = p
    for x_, y_ in t.rules: b.forbid('TeaSet_' + x_, 'TeaSet_' + y_)
    for nm in ('Cloth', 'Plate', 'Biscuits', 'Top', 'Benches'): b.forbid('TeaSet_', nm)
    b.detail = ((-1.1, 2.8, 0.0), 1.25); b.detail2 = ((-1.1, 2.7, -0.3), 0.75)
    b.notes.update(cap=3.5, tea_set_top=round(2.302 + 1.0, 3))
    b.notes['leaf_intersections'] = leaf_intersections(b, skip=tuple(nm for nm in b.pieces if nm != 'TeaSet_Daisy'))
    return b

# =============================================================== set 07: the second detail pass
# Shed tools (spade, fork, watering can), wheelbarrow, bird bath, laundry basket and potting bench. The spade and the
# fork are modelled upright (tip on the ground, back to +Z) so each can be leant at its own angle when placed.
for _n, _h in (('HoneyL', 'DDB590'), ('HoneyM', 'D8AE86'), ('WickerD', 'BE8650'), ('WickerRim', 'D49A58'), ('BenchLeg', 'C98A52'),
               ('BenchRail', 'CF9055'), ('BenchApron', 'D59A5E'), ('Tyre', '414B65'), ('TyreL', '536080'), ('HubBlue', '83B8D4'),
               ('SoilL', '895638'), ('SoilD', '593625'), ('BathStone', 'E5D1B5'), ('BathStoneL', 'F0DFC5'), ('BathStoneS', 'D6C5AD'),
               ('BathStoneD', 'C2B097'), ('Water', '79C4E7'), ('WaterL', 'C0EAF4'), ('BirdPink', 'ED93BA'), ('BirdPinkS', 'D8789F'),
               ('BirdBlue', '83B4DC'), ('BirdBlueS', '6496C8'), ('Beak', 'DB965D'), ('Chest', 'FFF0D8'), ('TowelSky', '99C4E8'),
               ('TowelSkyS', '7FAFD9'), ('CheckPink', 'EFA4C0'), ('CheckPinkL', 'F8CEDD'), ('Rope', 'EBCFA6'), ('RopeS', 'D6B98C')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

def _perp(N):
    N = Vector(N).normalized(); a = Vector((0, 1, 0)) if abs(N.y) < 0.9 else Vector((1, 0, 0))
    U = N.cross(a).normalized(); return U, N.cross(U).normalized(), N

def bolt(p, c, N, r=0.06, h=0.045, col='SteelL', side='SteelS', n=6):
    """A bolt head or rivet standing on a surface at c, along N."""
    U, W, N = _perp(N); oprism(p, Vector(c) - N * 0.015, U, W, N, oval(r, r, n), h + 0.015, col, side=side)

def tube_loop(p, pts, r, col, sides=6, up=(0, 1, 0), ph=0.0):
    """A closed tube through Roblox points (a rolled rim, a rope ring). r = radius or (side, up)."""
    P = [Vector(q) for q in pts]; n = len(P); upv = Vector(up); rings = []
    ra, rb = r if isinstance(r, tuple) else (r, r)
    for i in range(n):
        tg = (P[(i + 1) % n] - P[i - 1]).normalized(); u = tg.cross(upv).normalized(); v = u.cross(tg).normalized()
        rings.append([tuple(P[i] + u * (ra * math.cos(ph + 2 * math.pi * k / sides)) + v * (rb * math.sin(ph + 2 * math.pi * k / sides))) for k in range(sides)])
    loft(p, rings + [rings[0]], col)

def plank(p, c, U, W, N, su, sw, sn, col, side=None, ch=0.035, base=None):
    """A board: c = the middle of its under face, su along U, sw along W, sn thick along N, top edges chamfered."""
    c = Vector(c); U = Vector(U); W = Vector(W); N = Vector(N); side = side or col
    ring = lambda k, h: [tuple(c + U * (a * (su / 2 - k)) + W * (b_ * (sw / 2 - k)) + N * h) for a, b_ in ((-1, -1), (1, -1), (1, 1), (-1, 1))]
    loft(p, [ring(0, 0), ring(0, sn - ch), ring(ch, sn)], lambda k, i: side if k == 0 else col, caps=(base, col))

def post(p, x, z, y0, y1, sx, sz, col, side=None, ch=0.05, top=None):
    """An upright post with chamfered edges and a chamfered top."""
    side = side or col
    rg = lambda k, y: [(x + a, y, z + b_) for a, b_ in rect8(sx / 2 - k, sz / 2 - k, ch)]
    loft(p, [rg(0, y0), rg(0, y1 - ch), rg(ch, y1)], lambda k, i: (top or col) if k else (col if i in (0, 4) else (side if i in (2, 6) else col)), caps=(None, top or col))

def slab(p, c, U, W, N, L, wd, th, col, side=None, ch=None):
    """A soft-edged bar: an eight-sided section (wd along W, th along N) run L along U, centred on c."""
    c = Vector(c); U = Vector(U); W = Vector(W); N = Vector(N); side = side or col; ch = ch or th * 0.3
    sec = rect8(wd / 2, th / 2, ch)
    loft(p, [[tuple(c + U * e + W * a + N * b_) for a, b_ in sec] for e in (-L / 2, L / 2)], lambda k, i: col if i in (3, 4, 5) else side, caps=(side, side))

def both_sides(p, pts, faces, back):
    """Thin leaves: the given faces turned up, and the same faces again turned down in the back colour."""
    t = p._tmp(); tb = p._tmp(); r_mesh(t, pts, faces, tb=tb, back=back); p._merge(t); p._merge(tb)

X_ = Vector((1, 0, 0)); Y_ = Vector((0, 1, 0)); Z_ = Vector((0, 0, 1))

def _tool_frame():
    return (lambda u, y, d: (-u, y, -d)), Vector((-1, 0, 0)), Vector((0, 1, 0)), Vector((0, 0, -1))

def shed_stage():
    """Render only: the shed's plank wall behind a leaning tool."""
    p = Piece('stage')
    for i in range(8): p.box(0.94, 12.0, 0.2, -3.5 + i, 0, 0.26, 'TeaBlue' if i % 2 else 'TeaBlueS', bevel=0.03)
    return [p]

WOOD6 = ('HoneyL', 'HoneyL', 'HoneyM', 'Bamboo', 'HoneyM', 'HoneyL')

def _d_handle(b, F, y0):
    """A wooden D handle on a shaft that ends at y0: a turned throat, two arms and a cross grip. 0.75 wide, 0.55 tall."""
    g = b.piece('Grip'); ph = math.pi / 8
    loft(g, [[F(a, y, c_) for a, c_ in oval(ru, rd, 6, 0)] for ru, rd, y in ((0.105, 0.115, y0 - 0.2), (0.125, 0.125, y0 - 0.16), (0.14, 0.12, y0 - 0.02), (0.11, 0.095, y0 + 0.05))],
         lambda k, i: ('Bamboo', 'HoneyM', 'HoneyL')[k], caps=('Bamboo', 'HoneyL'))
    yg = y0 + 0.47
    for su in (-1, 1):
        sweep(g, [F(su * 0.06, y0 - 0.03, 0), F(su * 0.2, y0 + 0.16, 0), F(su * 0.295, y0 + 0.34, 0), F(su * 0.305, yg, 0)], [(0.068, 0.062)] * 4,
              lambda k, i: WOOD6[i], sides=6, up=(0, 0, 1))
    sweep(g, [F(-0.375, yg, 0), F(-0.335, yg, 0), F(0.335, yg, 0), F(0.375, yg, 0)], [0.05, 0.075, 0.075, 0.05],
          lambda k, i: 'HoneyL' if i in (0, 1, 5) else 'HoneyM', sides=6, up=(0, 0, 1))
    return g

def _socket(b, F, U, Y, D, y0=1.22):
    """A riveted steel socket, 0.48 long, with a strap running down onto the head."""
    so = b.piece('Socket')
    loft(so, [[F(a, y, c_) for a, c_ in oval(r, r, 8, math.pi / 8)] for r, y in ((0.12, y0), (0.12, y0 + 0.42), (0.137, y0 + 0.42), (0.137, y0 + 0.48), (0.1, y0 + 0.485))],
         lambda k, i: ('SteelD', 'Slate', 'SteelS', 'SteelD')[k] if k else ('SteelD' if i % 2 else 'Slate'), caps=('SteelD', 'SteelD'))
    for yy in (y0 + 0.13, y0 + 0.31): bolt(so, F(0, yy, 0.111), D, r=0.04, h=0.03)
    return so

def _shaft(b, F, y0, y1):
    sweep(b.piece('Shaft'), [F(0, y0, 0), F(0, y1, 0)], [0.09, 0.09], lambda k, i: 'BambooM' if i in (1, 5) else 'Bamboo', sides=8, up=(0, 0, 1), ph=math.pi / 8)

def shed_spade():
    """Spade standing on its tip: a pointed blade with a centre ridge, a pale cutting edge and folded shoulders, a
    riveted socket, a wooden shaft and a wooden D handle. Modelled upright; it is leant on the shed when placed."""
    b = Build('GrandmasBackyardShedSpade', front_az=-24.0, detail=((0, 1.0, 0), 1.2)); b.detail2 = ((0, 4.75, 0), 0.85)
    b.stage = shed_stage; b.eyes = [('eye', (3.0, 4.7, -9.5), (0, 2.6, 0))]
    F, U, Y, D = _tool_frame()
    bl = b.piece('Blade'); rows = [0, 0.3, 0.55, 0.85, 1.1, 1.24, 1.3]; hw = [0.55, 0.55, 0.55, 0.47, 0.3, 0.13, 0.06]; ts = [-1, -0.5, 0, 0.5, 1]
    def fr(s_, t_, back):
        k = 1 - 0.9 * s_ / 1.3; ridge = 0.08 * k * max(0.0, 1 - abs(t_) * 2); curl = 0.07 * t_ * t_
        return F(t_ * hw[rows.index(s_)], 1.3 - s_, curl + (-0.035 if back else 0.035 + ridge))
    sheet(bl, [[fr(s_, t_, False) for t_ in ts] for s_ in rows], [[fr(s_, t_, True) for t_ in ts] for s_ in rows],
          lambda i, j: 'SteelL' if i >= 4 else ('SteelS', 'Steel', 'SteelL', 'Steel')[j], 'SteelD', 'SteelD')
    for su in (-1, 1): obox(bl, F(su * 0.375, 1.325, 0.075), U, Y, D, 0.3, 0.07, 0.12, 'SteelL', side='SteelS')   # shoulders folded back
    so = _socket(b, F, U, Y, D)
    sweep(so, [F(0, 1.3, 0.04), F(0, 1.08, 0.085), F(0, 0.9, 0.1)], [(0.08, 0.1), (0.055, 0.07), (0.024, 0.03)], 'SteelD', sides=6, up=(1, 0, 0))
    _shaft(b, F, 1.62, 4.5); _d_handle(b, F, 4.6)
    b.forbid('Blade', 'Shaft'); b.forbid('Blade', 'Grip'); b.forbid('Socket', 'Grip')
    return b

def shed_fork():
    """Garden fork standing on its tines: four tapered tines that curve forward at the tips, an arched yoke, a
    riveted socket, a wooden shaft and a wooden D handle. Modelled upright; it is leant on the shed when placed."""
    b = Build('GrandmasBackyardShedFork', front_az=-24.0, detail=((0, 0.95, 0), 1.2)); b.detail2 = ((0, 4.6, 0), 0.85)
    b.stage = shed_stage; b.eyes = [('eye', (3.0, 4.7, -9.5), (0, 2.6, 0))]
    F, U, Y, D = _tool_frame()
    hd = b.piece('Yoke')
    sweep(hd, [F(-0.575, 1.08, 0), F(-0.52, 1.17, 0), F(0, 1.25, 0), F(0.52, 1.17, 0), F(0.575, 1.08, 0)],
          [(0.05, 0.045), (0.06, 0.05), (0.085, 0.07), (0.06, 0.05), (0.05, 0.045)],
          lambda k, i: ('SteelL', 'Steel', 'SteelS', 'SteelD', 'SteelS', 'Steel')[i], sides=6, up=(0, 0, 1))
    for n_, (u, yt) in enumerate(((-0.555, 1.12), (-0.185, 1.21), (0.185, 1.21), (0.555, 1.12))):
        ss = (0.0, 0.45, 0.8, 1.0)
        sweep(b.piece(f'Tine_{n_}'), [F(u, yt * (1 - s_), 0.2 * s_ ** 2.4) for s_ in ss], [(0.052 - 0.038 * s_, 0.042 - 0.03 * s_) for s_ in ss],
              lambda k, i: ('Steel', 'SteelL', 'SteelS', 'SteelD')[i], sides=4, up=(1, 0, 0))
    so = _socket(b, F, U, Y, D)
    sweep(so, [F(0, 1.26, 0), F(0, 1.14, 0)], [(0.1, 0.09), (0.07, 0.06)], 'SteelD', sides=6, up=(1, 0, 0), caps=(False, False))
    _shaft(b, F, 1.62, 4.35); _d_handle(b, F, 4.45)
    b.forbid('Tine', 'Shaft'); b.forbid('Tine', 'Grip'); b.forbid('Socket', 'Grip'); b.forbid('Tine', 'Tine'); b.forbid('Yoke', 'Shaft')
    return b

def shed_watering_can():
    """Lilac watering can: a twelve-sided tapered body on a foot ring with two raised bands and a rolled lip, an open
    filling hole with water inside, a half cover, a spout with a rose (seven holes), a strap loop at the back and an
    arched carrying strap."""
    b = Build('GrandmasBackyardShedWateringCan', front_az=-25.0, detail=((-1.2, 1.25, 0), 0.8)); b.detail2 = ((0.2, 1.55, 0), 0.9)
    b.eyes = [('eye', (3.0, 4.7, -8.5), (0, 1.0, 0))]
    R = lambda y: 0.74 - 0.14 * (y - 0.14) / 1.36; ph = math.pi / 12
    prof = [(0.775, 0), (0.775, 0.12)]
    for y0 in (0.42, 0.98): prof += [(R(y0), y0), (R(y0) + 0.035, y0 + 0.015), (R(y0 + 0.12) + 0.035, y0 + 0.105), (R(y0 + 0.12), y0 + 0.12)]
    prof += [(R(1.44), 1.44), (R(1.44) + 0.045, 1.455), (R(1.5) + 0.045, 1.53), (R(1.5) - 0.03, 1.545), (0.55, 1.27)]
    cols = ['LavS', 'LavD', 'LavS', 'LavS', 'LavS', 'Lav', 'LavS', 'LavS', 'LavS', 'Lav', 'LavL', 'LavL', 'LavL', 'LavD']
    lathe2(b.piece('Body'), 0, 0, prof, 12, cols, ph=ph, caps=('LavD', 'Water'))
    b.piece('Cover').prism([(0.6 * math.cos(a), 0.6 * math.sin(a)) for a in [math.radians(90 + 180 * i / 6) for i in range(7)]], 0.06, 0, 1.54, 0, 'LavL', side_color='LavS')
    sp = b.piece('Spout'); A = Vector((-0.5, 0.36, 0)); Bp = Vector((-1.5, 1.3, 0)); dr = (Bp - A).normalized()
    sweep(sp, [A, A.lerp(Bp, 0.5), Bp], [0.21, 0.145, 0.105], lambda k, i: ('LavL', 'Lav', 'LavS', 'LavS', 'LavD', 'LavS', 'Lav', 'LavL')[i], sides=8, up=(0, 0, 1), caps=(False, False))
    sweep(sp, [A + dr * 0.2, A + dr * 0.36], [0.235, 0.215], 'LavS', sides=8, up=(0, 0, 1), caps=(False, False))
    ro = b.piece('Rose'); C = Bp + dr * 0.3; Up = dr.cross(Z_).normalized()
    rings, _ = sweep_rings([Bp - dr * 0.04, Bp + dr * 0.04, C - dr * 0.03, C], [0.125, 0.125, 0.22, 0.2], sides=8, up=(0, 0, 1))
    loft(ro, rings, lambda k, i: ('LavS', 'Ivory', 'DaisyS')[k], caps=('LavS', 'Daisy'))
    for (a, c_) in [(0, 0)] + [(0.115 * math.cos(math.radians(60 * i)), 0.115 * math.sin(math.radians(60 * i))) for i in range(6)]:
        oprism(ro, C + Up * a + Z_ * c_ - dr * 0.01, Up, Z_, dr, [(0.03 * e, 0.03 * f_) for e, f_ in oval(1, 1, 4)], 0.022, 'LavD', side='LavD')
    strap = lambda k, i: ('LavL', 'LavS', 'LavD', 'LavS')[i]
    lp = b.piece('Loop')
    sweep(lp, [(0.52, 1.3, 0), (0.92, 1.36, 0), (1.2, 1.14, 0), (1.24, 0.82, 0), (1.02, 0.52, 0), (0.62, 0.4, 0)], [(0.055, 0.15)] * 6, strap, sides=4, up=(0, 0, 1), ph=math.pi / 4, caps=(False, False))
    for (x, y, sl) in ((0.64, 1.3, 0.1), (0.73, 0.42, 0.1)): obox(lp, (x, y, 0), Vector((-sl, 1, 0)).normalized(), Z_, Vector((1, sl, 0)).normalized(), 0.26, 0.3, 0.07, 'LavL', side='LavS')
    cy = b.piece('Carry'); arc = [(0.02 + 0.52 * math.cos(math.radians(a)), 1.5 + 0.56 * math.sin(math.radians(a)), 0) for a in (180, 154, 128, 103, 77, 52, 26, 0)]
    sweep(cy, [(-0.5, 1.46, 0)] + arc[1:-1] + [(0.54, 1.46, 0)], [(0.05, 0.13)] * 8, strap, sides=4, up=(0, 0, 1), ph=math.pi / 4, caps=(False, False))
    for x in (-0.5, 0.54): obox(cy, (x, 1.57, 0), X_, Z_, Y_, 0.16, 0.24, 0.06, 'LavL', side='LavS')
    b.forbid('Loop', 'Carry'); b.forbid('Spout', 'Carry'); b.forbid('Rose', 'Body'); b.forbid('Rose', 'Carry'); b.forbid('Loop', 'Cover'); b.forbid('Spout', 'Cover')
    return b

# ---------------------------------------------------------------- small garden hand tools (wheelbarrow, potting bench)
def hand_tool(b, name, o, a, n, kind, grip=('TeaBlueL', 'TeaBlue', 'TeaBlueS'), k=1.0):
    """A trowel or a three-tine hand fork 1.1 x k long lying along a from its tip o, n = the side its face looks to."""
    o = Vector(o); a = Vector(a).normalized(); n = Vector(n).normalized(); s = a.cross(n).normalized()
    P = lambda l, t_, h: tuple(o + (a * l + s * t_ + n * h) * k)
    def sw(p, pts, radii, *a_, **kw): sweep(p, pts, [tuple(v * k for v in r) if isinstance(r, tuple) else r * k for r in radii], *a_, **kw)
    hd = b.piece(name + 'Head')
    if kind == 'trowel':
        rows = [(0.0, 0.018), (0.1, 0.1), (0.26, 0.145), (0.42, 0.13), (0.5, 0.07)]; ts = (-1, 0, 1)
        g = lambda back: [[P(l, t_ * hw, 0.02 + 0.035 * t_ * t_ * (hw / 0.145) + (-0.015 if back else 0.015)) for t_ in ts] for l, hw in rows]
        sheet(hd, g(False), g(True), lambda i, j: ('SteelL', 'Steel')[j], 'SteelD', 'SteelS')
    else:
        sw(hd, [P(0.34, -0.14, 0.035), P(0.36, 0, 0.035), P(0.34, 0.14, 0.035)], [(0.035, 0.03)] * 3, 'SteelS', sides=4, up=n)
        for t_ in (-0.125, 0, 0.125):
            sw(hd, [P(0.36, t_, 0.035), P(0.2, t_, 0.03), P(0.0, t_, 0.05)], [(0.03, 0.026), (0.026, 0.022), (0.008, 0.008)], lambda k, i: ('Steel', 'SteelL', 'SteelS', 'SteelD')[i], sides=4, up=n)
    sw(hd, [P(0.34 if kind != 'trowel' else 0.46, 0, 0.035), P(0.52, 0, 0.07), P(0.64, 0, 0.07)], [(0.035, 0.028), (0.03, 0.03), (0.03, 0.03)], 'SteelS', sides=4, up=n)
    gp = b.piece(name + 'Grip')
    sw(gp, [P(0.58, 0, 0.07), P(0.66, 0, 0.07)], [0.052, 0.052], 'SteelL', sides=6, up=n)
    sw(gp, [P(0.64, 0, 0.07), P(0.7, 0, 0.07), P(0.9, 0, 0.07), P(1.05, 0, 0.07), P(1.1, 0, 0.07)], [0.045, 0.062, 0.07, 0.06, 0.03],
          lambda k, i: grip[0] if i in (0, 1) else (grip[1] if i in (2, 5) else grip[2]), sides=6, up=n)

# ---------------------------------------------------------------- wheelbarrow
def rrect(hx, hz, r, nc=4):
    """A rounded rectangle as (dx, dz): nc points to a corner and one in the middle of each side."""
    out = []
    for q, (sx, sz) in enumerate(((1, 1), (-1, 1), (-1, -1), (1, -1))):
        for j in range(nc):
            a = math.radians(90 * q + 90 * j / (nc - 1)); out.append((sx * (hx - r) + r * math.cos(a), sz * (hz - r) + r * math.sin(a)))
        out.append(((0.0, hz), (-hx, 0.0), (0.0, -hz), (hx, 0.0))[q])
    return out

def clod(p, c, r, h, rng, tone):
    """A faceted lump of soil sitting on c."""
    c = Vector(c); ph = rng.r(0, 6.28)
    rg = lambda k, y: [tuple(c + Vector((k * r * rng.r(0.8, 1.1) * math.cos(ph + 2 * math.pi * i / 5), y, k * r * rng.r(0.8, 1.1) * math.sin(ph + 2 * math.pi * i / 5)))) for i in range(5)]
    loft(p, [rg(1.0, -0.06), rg(1.05, h * 0.5), rg(0.55, h)], lambda k, i: tone[(i + k) % len(tone)], caps=(None, tone[0]))

def wheelbarrow():
    """Wheelbarrow, wheel at the -X end: a tapered terracotta tub with a rolled rim and six rivets, heaped soil with
    clods and a trowel stuck in it, a treaded tyre on a six-spoke rim, two wooden rails with dark grips, and two braced
    steel legs. Top under 3.5."""
    b = Build('GrandmasBackyardWheelbarrow', front_az=-32.0, detail=((-2.2, 1.0, -0.2), 1.25)); b.detail2 = ((0.2, 2.6, 0), 1.3); b.top_shot = True
    b.eyes = [('eye', (4.5, 4.7, -9.0), (0, 1.4, 0))]
    rng = Rng(71); XW = -2.4; YW = 0.955
    ry = lambda x: YW + 0.2218 * (x - XW)                    # the rails' centre line
    rz = lambda x: 0.36 + (x - XW) * 0.3667 if x < -1.2 else (0.8 + (x + 1.2) * 0.1524 if x < 0.9 else 1.12 + (x - 0.9) * 0.0457)
    # wheel
    wr = lambda r, z: [(XW + r * math.cos(2 * math.pi * i / 16), YW + r * math.sin(2 * math.pi * i / 16), z) for i in range(16)]
    ty = b.piece('Tyre')
    loft(ty, [wr(r, z) for r, z in ((0.6, -0.17), (0.79, -0.21), (0.9, -0.13), (0.9, 0.13), (0.79, 0.21), (0.6, 0.17))], lambda k, i: ('Tyre', 'TyreL', 'Tyre', 'TyreL', 'Tyre')[k])
    for i in range(16):
        a = 2 * math.pi * (i + 0.5) / 16; rd = Vector((math.cos(a), math.sin(a), 0)); tg = Vector((-math.sin(a), math.cos(a), 0))
        obox(ty, Vector((XW, YW, (0.065 if i % 2 else -0.065))) + rd * 0.918, tg, Z_, rd, 0.19, 0.25, 0.075, 'TyreL', side='Tyre')
    rm = b.piece('Rim')
    loft(rm, [wr(r, z) for r, z in ((0.615, -0.15), (0.5, -0.13), (0.5, 0.13), (0.615, 0.15))], lambda k, i: ('HubBlue', 'TeaBlueS', 'HubBlue')[k])
    for i in range(6):
        a = math.radians(60 * i + 30); rd = Vector((math.cos(a), math.sin(a), 0)); tg = Vector((-math.sin(a), math.cos(a), 0))
        obox(rm, Vector((XW, YW, 0)) + rd * 0.33, tg, Z_, rd, 0.085, 0.12, 0.4, 'HubBlue', side='TeaBlueS')
    hub = b.piece('Hub'); h8 = lambda r, z: [(XW + r * math.cos(2 * math.pi * i / 8), YW + r * math.sin(2 * math.pi * i / 8), z) for i in range(8)]
    loft(hub, [h8(r, z) for r, z in ((0.07, -0.47), (0.07, -0.25), (0.11, -0.25), (0.17, -0.19), (0.17, 0.19), (0.11, 0.25), (0.07, 0.25), (0.07, 0.47))],
         lambda k, i: ('SteelS', 'SteelL', 'Steel', 'SteelS', 'Steel', 'SteelL', 'SteelS')[k], caps=('SteelL', 'SteelL'))
    # rails, grips
    for n_, sz in enumerate((-1, 1)):
        rl = b.piece(f'Rail_{n_}'); xs = (-2.68, XW, -1.2, 0.9, 2.66)
        sweep(rl, [(x, ry(x), sz * rz(max(x, XW))) for x in xs], [0.134] * 5, lambda k, i: ('Bamboo', 'HoneyL', 'HoneyM', 'BambooM')[i], sides=4, up=(0, 1, 0), ph=math.pi / 4)
        bolt(rl, (XW, YW, sz * (rz(XW) + 0.095)), (0, 0, sz), r=0.075, h=0.05)
        gp = b.piece(f'Grip_{n_}'); d = Vector((1, 0.2218, 0.0457 * sz)).normalized(); o = Vector((2.6, ry(2.6), sz * rz(2.6)))
        sweep(gp, [o, o + d * 0.06, o + d * 0.07, o + d * 0.62, o + d * 0.7], [0.15, 0.15, 0.12, 0.12, 0.085], lambda k, i: ('TyreL', 'Tyre', 'TyreL', 'Tyre')[k], sides=8, up=(0, 1, 0))
    # tub
    rim_y = lambda x: 2.3 + (x + 2.0) / 3.8 * 0.4
    bot_y = lambda x: ry(x) + 0.1
    top = [(-0.1 + dx, rim_y(-0.1 + dx), dz) for dx, dz in rrect(1.9, 1.575, 0.55)]
    bot = [(0.05 + dx, bot_y(0.05 + dx), dz) for dx, dz in rrect(1.3, 1.18, 0.4)]
    mid = [tuple(Vector(q).lerp(Vector(t_), 0.38)) for q, t_ in zip(bot, top)]
    tb = b.piece('Tub')
    loft(tb, [bot, mid, top], lambda k, i: 'TerraS' if k == 0 else 'Terra', caps=('TerraD', None))
    inn = [(-0.1 + dx, rim_y(-0.1 + dx) + 0.02, dz) for dx, dz in rrect(1.8, 1.475, 0.47)]
    loft(tb, [top, inn], 'TerraL')
    tube_loop(b.piece('TubRim'), [(q[0], q[1] + 0.02, q[2]) for q in top], 0.11, lambda k, i: 'TerraL' if i in (1, 2) else ('Terra' if i in (0, 3) else 'TerraS'), sides=6)
    for sz in (-1, 1):
        for x in (-1.0, 0.1, 1.2):
            lo_ = Vector((0.05 + (x + 0.1) * 1.3 / 1.9, 0, sz * 1.18)); lo_.y = bot_y(lo_.x); hi_ = Vector((x, rim_y(x), sz * 1.575))
            n = (hi_ - lo_).cross(X_); n = n if n.z * sz > 0 else -n
            bolt(tb, lo_.lerp(hi_, 0.62), n, r=0.065, h=0.045)
    # soil
    so = b.piece('Soil'); nrm = len(inn)
    def srg(k, h, jit):
        return [(-0.1 + (q[0] + 0.1) * k + rng.r(-jit, jit), rim_y(-0.1 + (q[0] + 0.1) * k) + 0.02 + h + rng.r(-jit, jit) * 0.6, q[2] * k + rng.r(-jit, jit)) for q in inn]
    loft(so, [srg(1.0, 0, 0), srg(0.74, 0.27, 0.05), srg(0.42, 0.47, 0.05), srg(0.14, 0.53, 0.02)], lambda k, i: ('Soil', 'Soil', 'SoilL')[k] if (i * 7 + k * 3) % 5 else ('SoilD', 'SoilL', 'Soil')[k], caps=(None, 'SoilL'))
    hgt = lambda k: 0.27 * (1 - k) / 0.26 if k > 0.74 else (0.27 + 0.2 * (0.74 - k) / 0.32 if k > 0.42 else 0.47 + 0.06 * (0.42 - k) / 0.28)
    for n_, (ang, k, r) in enumerate(((20, 0.5, 0.2), (75, 0.62, 0.17), (130, 0.45, 0.21), (170, 0.7, 0.16), (215, 0.5, 0.2), (265, 0.66, 0.17), (310, 0.5, 0.21), (345, 0.74, 0.15), (95, 0.16, 0.2), (250, 0.2, 0.19), (40, 0.8, 0.13))):
        a = math.radians(ang); x = -0.1 + 1.8 * k * math.cos(a) * 0.9; z = 1.475 * k * math.sin(a) * 0.9
        clod(so, (x, rim_y(x) + 0.02 + hgt(k * 0.95), z), r, r * 0.95, rng, (('SoilL', 'Soil', 'SoilD'), ('Soil', 'SoilD', 'SoilL'), ('SoilL', 'SoilL', 'Soil'))[n_ % 3])
    a = Vector((0.35, 0.5, -0.79)).normalized(); n0 = Vector((0.8, 0.3, 0.5))
    hand_tool(b, 'Trowel', (-0.4, 2.75, -0.2), a, n0 - a * n0.dot(a), 'trowel', grip=('Mint', 'Mint', 'MintS'))
    # legs
    lg = b.piece('Legs'); steel = lambda k, i: ('SteelS', 'SteelL', 'SteelD', 'SlateD')[i]
    for sz in (-1, 1):
        z = sz * rz(1.25)
        sweep(lg, [(1.25, ry(1.25) - 0.05, z), (1.5, 0.75, z), (1.62, 0.06, z)], [0.1] * 3, steel, sides=4, up=(0, 0, 1), ph=math.pi / 4)
        sweep(lg, [(0.45, ry(0.45) - 0.05, sz * rz(0.45)), (1.47, 0.86, z)], [0.075] * 2, steel, sides=4, up=(0, 0, 1), ph=math.pi / 4)
        plank(lg, (1.66, 0, z), X_, Z_, Y_, 0.5, 0.24, 0.07, 'SteelS', side='SlateD', ch=0.02)
        bolt(lg, (1.25, ry(1.25), z + sz * 0.095), (0, 0, sz), r=0.06, h=0.04)
    sweep(lg, [(1.53, 0.6, -rz(1.25)), (1.53, 0.6, rz(1.25))], [0.075] * 2, steel, sides=4, up=(0, 1, 0), ph=math.pi / 4, caps=(False, False))
    b.forbid('Tyre', 'Rail'); b.forbid('Rim', 'Rail'); b.forbid('Tyre', 'Tub'); b.forbid('Tyre', 'Legs'); b.forbid('Grip', 'Tub'); b.forbid('Legs', 'Tub')
    b.forbid('TrowelGrip', 'Tub'); b.forbid('TrowelGrip', 'TubRim'); b.forbid('Tyre', 'TubRim'); b.forbid('Rail', 'TubRim'); b.forbid('TrowelGrip', 'Soil')
    return b

# ---------------------------------------------------------------- bird bath
def _bird(b, name, pos, yaw, tone):
    """A small perched bird, about 0.9 long and 0.7 tall: faceted body, head, beak, tail, wings, eyes, legs."""
    a = math.radians(yaw); f = Vector((math.cos(a), 0, math.sin(a))); r = Vector((-math.sin(a), 0, math.cos(a))); o = Vector(pos)
    P = lambda l, h, s=0.0: o + f * l + Y_ * h + r * s
    body, dark, chest = tone; p = b.piece(name)
    def rg(l, h, rw, rh, tilt=0.0):
        return [tuple(P(l + tilt * rh * math.sin(2 * math.pi * (i + 0.5) / 6), h + rh * math.sin(2 * math.pi * (i + 0.5) / 6), rw * math.cos(2 * math.pi * (i + 0.5) / 6))) for i in range(6)]
    loft(p, [rg(-0.3, 0.3, 0.07, 0.06), rg(-0.17, 0.31, 0.16, 0.15), rg(0.0, 0.33, 0.2, 0.2), rg(0.15, 0.39, 0.17, 0.18, 0.3), rg(0.24, 0.47, 0.1, 0.1, 0.5)],
         lambda k, i: chest if (i in (3, 4) and k >= 1) else (dark if k == 0 else body), caps=(dark, body))
    hr = lambda rr, h, l=0.2: [tuple(P(l + rr * math.cos(2 * math.pi * i / 6), h, 0) + r * (rr * 0.95 * math.sin(2 * math.pi * i / 6))) for i in range(6)]
    loft(p, [hr(0.1, 0.42), hr(0.155, 0.49), hr(0.16, 0.58), hr(0.1, 0.655)], lambda k, i: chest if (k == 0 and i in (0, 1, 5)) else body, caps=(None, body))
    bk = b.piece(name + 'Beak')
    sweep(bk, [P(0.33, 0.535), P(0.47, 0.515)], [(0.05, 0.04), (0.004, 0.004)], 'Beak', sides=4, up=(0, 1, 0))
    sweep(p, [P(-0.24, 0.3), P(-0.52, 0.24)], [(0.07, 0.03), (0.1, 0.02)], lambda k, i: dark, sides=4, up=(0, 1, 0))
    for sg in (-1, 1):
        oprism(p, P(-0.02, 0.36, sg * 0.165), f, Y_, r * sg, [(-0.24, -0.05), (-0.02, -0.11), (0.13, -0.02), (0.1, 0.07), (-0.08, 0.09)], 0.05, dark, side=dark)
        bolt(p, P(0.275, 0.56, sg * 0.125), r * sg + f * 0.35, r=0.03, h=0.02, col='Ink', side='Ink')
        sweep(bk, [P(0.03, 0.17, sg * 0.06), P(0.04, 0.0, sg * 0.06)], [0.022, 0.022], 'Beak', sides=4, up=(1, 0, 0), caps=(False, False))
        plank(bk, P(0.07, 0.0, sg * 0.06), f, r, Y_, 0.17, 0.07, 0.035, 'Beak', ch=0.012)

def bird_bath():
    """Stone bird bath about 4 tall with its birds: two stepped base slabs, a fluted pedestal between turned mouldings,
    a collar, a shallow bowl 2.9 across with twelve scallops round the rim (the widest that keeps 1.2 from the bot link beside it), recessed water with two ripple marks, and a pink and
    a blue bird perched on the rim."""
    b = Build('GrandmasBackyardBirdBath', front_az=-20.0, detail=((0, 3.3, 0), 1.55)); b.detail2 = ((0, 1.2, 0), 1.25); b.top_shot = True
    b.eyes = [('eye', (3.5, 4.7, -9.0), (0, 2.2, 0))]
    ba = b.piece('Base')
    lathe2(ba, 0, 0, [(0.925, 0), (0.925, 0.17), (0.86, 0.24), (0.75, 0.24), (0.75, 0.36), (0.7, 0.42), (0.6, 0.42)], 12,
           ['BathStoneS', 'BathStone', 'BathStoneL', 'BathStone', 'BathStoneL', 'BathStoneL'], ph=math.pi / 12)
    lathe2(ba, 0, 0, [(0.6, 0.42), (0.63, 0.5), (0.55, 0.6), (0.47, 0.62)], 12, ['BathStoneS', 'BathStone', 'BathStoneL'], ph=math.pi / 12, caps=(None, 'BathStoneL'))
    pe = b.piece('Pedestal')
    fl = lambda rr, y: [((rr if i % 2 else rr - 0.055) * math.cos(2 * math.pi * i / 24), y, (rr if i % 2 else rr - 0.055) * math.sin(2 * math.pi * i / 24)) for i in range(24)]
    loft(pe, [fl(0.5, 0.6), fl(0.4, 1.0), fl(0.355, 1.5), fl(0.38, 1.9), fl(0.47, 2.14)], lambda k, i: 'BathStone' if i % 2 else 'BathStoneS')
    co = b.piece('Collar')
    lathe2(co, 0, 0, [(0.5, 2.08), (0.54, 2.13), (0.56, 2.21), (0.5, 2.27), (0.58, 2.3), (0.62, 2.36), (0.5, 2.4)], 12,
           ['BathStoneS', 'BathStone', 'BathStoneL', 'BathStoneS', 'BathStoneL', 'BathStoneL'], ph=math.pi / 12, caps=('BathStoneS', None))
    bw = b.piece('Bowl'); p5 = math.radians(5)
    def sc(rr, y, k):
        return [(rr * (1 - k * (0.0 if i % 3 == 1 else 0.075)) * math.cos(p5 + 2 * math.pi * i / 36), y, rr * (1 - k * (0.0 if i % 3 == 1 else 0.075)) * math.sin(p5 + 2 * math.pi * i / 36)) for i in range(36)]
    under = (('BathStoneD', 'BathStoneS'), ('BathStoneS', 'BathStone'), ('BathStone', 'BathStoneL'))
    loft(bw, [sc(0.5, 2.39, 0), sc(0.97, 2.6, 0.5), sc(1.34, 2.9, 0.9), sc(1.45, 3.06, 1), sc(1.45, 3.14, 1), sc(1.25, 3.14, 0.6), sc(1.19, 3.05, 0.3)],
         lambda k, i: under[k][0 if i % 3 == 2 else 1] if k < 3 else ('BathStone', 'BathStoneL', 'BathStoneS')[k - 3], caps=(None, 'Water'))
    wa = b.piece('Ripples')
    wa.arc_mark(0.1, 3.062, -0.05, 0.54, 0.61, 200, 330, 'WaterL', n=8); wa.arc_mark(-0.12, 3.062, 0.08, 0.84, 0.91, 20, 130, 'WaterL', n=8)
    wa.arc_mark(0.1, 3.062, -0.05, 0.22, 0.275, 30, 150, 'WaterL', n=5)
    for name, ang, yaw, tone in (('PinkBird', 75, 190, ('BirdPink', 'BirdPinkS', 'Chest')), ('BlueBird', 255, 10, ('BirdBlue', 'BirdBlueS', 'Chest'))):
        a = math.radians(ang); _bird(b, name, (1.35 * math.cos(a), 3.14, 1.35 * math.sin(a)), yaw, tone)
    b.forbid('PinkBird', 'Bowl'); b.forbid('BlueBird', 'Bowl'); b.forbid('Ripples', 'Bowl'); b.forbid('Pedestal', 'Bowl')
    return b

# ---------------------------------------------------------------- laundry basket
def soft_towel(p, c, yaw, L, wd, th, tone):
    """A folded towel lying on c (the middle of its under side): a rounded fold roll along the front (-Z at yaw 0),
    a slightly domed top, and the two layers showing as a notch along the back and at both ends."""
    a = math.radians(yaw); U = Vector((math.cos(a), 0, math.sin(a))); W = Vector((-math.sin(a), 0, math.cos(a))); c = Vector(c); r = th / 2
    sec = [(-wd / 2 + r + r * math.cos(math.radians(q)), r + r * math.sin(math.radians(q))) for q in (270, 225, 180, 135, 90)]
    sec += [(0.0, th * 1.06), (wd / 2 - 0.07, th), (wd / 2, th * 0.88), (wd / 2, th * 0.62), (wd / 2 - 0.07, th * 0.52), (wd / 2 + 0.02, th * 0.42), (wd / 2 + 0.02, th * 0.12), (wd / 2 - 0.05, 0.0), (0.0, 0.0)]
    cols = [tone[1], tone[1], tone[0], tone[0], tone[0], tone[0], tone[1], tone[1], tone[2], tone[2], tone[1], tone[2], tone[2], tone[2]]
    ring = lambda e, k: [tuple(c + U * e + W * (w * k) + Y_ * (r + (h - r) * k)) for w, h in sec]
    loft(p, [ring(-L / 2, 0.86), ring(-L / 2 + 0.07, 1.0), ring(L / 2 - 0.07, 1.0), ring(L / 2, 0.86)], lambda k, i: cols[i], caps=(tone[1], tone[1]))

def laundry_basket():
    """Woven laundry basket: an oval tapered body with five even rows of weave (each band passes over one upright
    reed and under the next), a foot ring, a rolled rim, two loop handles, three soft folded towels, a narrow pink
    check cloth over the front rim and a lilac fabric peg pocket hung by a strap, with three clothes pegs in it."""
    b = Build('GrandmasBackyardLaundryBasket', front_az=-28.0, detail=((0.2, 1.0, -1.1), 1.2)); b.detail2 = ((-0.2, 1.7, 0), 1.3); b.top_shot = True
    b.eyes = [('eye', (3.5, 4.7, -8.5), (0, 0.9, 0))]
    H = 1.45; NS = 16; NR = 5; G = 0.03
    A = lambda y: 1.28 + 0.24 * y / H; Bz = lambda y: 0.93 + 0.19 * y / H
    P = lambda a, y, off=0.0: ((A(y) + off) * math.cos(a), y, (Bz(y) + off) * math.sin(a))
    ang = lambda i: 2 * math.pi * i / NS
    ys = [0.12 + r * (H - 0.12) / NR for r in range(NR + 1)]
    co = b.piece('Body'); rings = [[P(ang(i), 0.0, 0.04) for i in range(NS)], [P(ang(i), 0.1, 0.04) for i in range(NS)]]; cols = ['WickerD', 'BambooS']
    for r in range(NR):
        rings += [[P(ang(i), ys[r]) for i in range(NS)], [P(ang(i), ys[r] + G) for i in range(NS)]]; cols += ['BambooS', 'Bamboo']
    rings.append([P(ang(i), H) for i in range(NS)])
    loft(co, rings, lambda k, i: cols[k], caps=('BambooS', None))
    wv = b.piece('Weave'); t = wv._tmp()
    for r in range(NR):
        yb, yt = ys[r] + G, ys[r + 1]
        for i in range(NS):
            if (i + r) % 2: continue
            a0, a1, am = ang(i), ang(i + 1), ang(i + 0.5)
            pts = [P(a0, yb), P(a0, yt), P(am, yb + 0.012, 0.1), P(am, yt - 0.012, 0.1), P(a1, yb), P(a1, yt)]
            r_mesh(t, pts, [((0, 2, 3, 1), 'Bamboo'), ((2, 4, 5, 3), 'Bamboo'), ((1, 3, 5), 'Bamboo'), ((0, 4, 2), 'BambooS')], away=(0, (yb + yt) / 2, 0))
    wv._merge(t)
    st = b.piece('Reeds'); da = 0.06 / 1.3
    for i in range(NS):
        am = ang(i + 0.5)
        loft(st, [[P(am - da, y, -0.01), P(am - da, y, 0.06), P(am + da, y, 0.06), P(am + da, y, -0.01)] for y in (0.1, H)], 'WickerD')
    tube_loop(b.piece('Rim'), [P(ang(i), H + 0.06, 0.035) for i in range(NS)], 0.11, lambda k, i: 'WickerRim' if i in (0, 1, 2) else 'WickerD', sides=6)
    fi = b.piece('Inside')
    loft(fi, [[P(ang(i), H + 0.03, -0.04) for i in range(NS)], [P(ang(i), 1.42, -0.1) for i in range(NS)]], 'BambooS', caps=(None, 'BambooS'), inward=True)
    for n_, sx in enumerate((-1, 1)):
        hp = [(sx * x, y, z) for x, y, z in ((1.53, 1.42, -0.46), (1.6, 1.62, -0.44), (1.7, 1.82, -0.3), (1.73, 1.88, -0.1), (1.73, 1.88, 0.1), (1.7, 1.82, 0.3), (1.6, 1.62, 0.44), (1.53, 1.42, 0.46))]
        sweep(b.piece(f'Handle_{n_}'), hp, [0.075] * 8, lambda k, i: 'WickerRim' if i in (0, 1, 2) else 'WickerD', sides=6, up=(1, 0, 0), caps=(False, False))
    soft_towel(b.piece('TowelCream'), (-0.52, 1.42, 0.0), 0, 1.25, 1.2, 0.3, ('Daisy', 'DaisyS', 'DaisyD'))
    soft_towel(b.piece('TowelLav'), (-0.55, 1.742, 0.03), -6, 1.08, 0.98, 0.24, ('LavL', 'Lav', 'LavS'))
    soft_towel(b.piece('TowelSky'), (0.72, 1.42, 0.0), 0, 1.0, 1.0, 0.4, ('SkyL', 'TowelSky', 'TowelSkyS'))
    # the check cloth over the front rim (front = -Z): a soft fold over the rim, an uneven hem
    cl = b.piece('Cloth'); NC = 5; a0 = math.radians(236); a1 = math.radians(257)
    prof = [(1.47, -0.2, 0, 1), (1.62, -0.13, -0.6, 0.7), (1.68, 0.03, -1, 0), (1.64, 0.14, -0.7, -0.7), (1.53, 0.21, -0.3, -0.95), (1.3, 0.17, 0, -1), (1.06, 0.16, 0, -1), (0.84, 0.17, 0, -1)]
    hem = (0.0, 0.09, 0.03, 0.12, 0.05); wav = lambda r, j: (0.0 if r < 5 else (r - 4) * 0.014 * (1, -1, 0.6, -0.8, 1)[j])
    cg = lambda th: [[P(a0 + (a1 - a0) * j / (NC - 1), y + dy * th + (hem[j] if r == len(prof) - 1 else 0), o_ + do * th + wav(r, j)) for j in range(NC)] for r, (y, o_, dy, do) in enumerate(prof)]
    sheet(cl, cg(0.0), cg(0.022), lambda i, j: 'CheckPink' if (i % 2 == 0 and j % 2 == 0) else ('CheckPinkL' if (i % 2 and j % 2) else 'Blush'), 'CheckPink', 'CheckPink')
    # the peg pocket: soft fabric, open at the top, hung by a strap over the rim
    ap = math.radians(294); q0 = Vector(P(ap, 0.8, 0.12)); q1 = Vector(P(ap, 1.4, 0.12)); W = (q1 - q0).normalized()
    T_ = Vector((-math.sin(ap), 0, math.cos(ap))).normalized(); N = T_.cross(W); N = N if N.dot(Vector((math.cos(ap), 0, math.sin(ap)))) > 0 else -N
    po = b.piece('Pouch')
    pr = lambda v, w, d: [tuple(q0 + W * v + T_ * a_ + N * (d / 2 + b_)) for a_, b_ in rect8(w / 2, d / 2, min(0.06, d * 0.3))]
    loft(po, [pr(0.0, 0.42, 0.07), pr(0.07, 0.56, 0.17), pr(0.3, 0.62, 0.22), pr(0.5, 0.6, 0.19), pr(0.6, 0.6, 0.18)], lambda k, i: ('LavS', 'Lav', 'Lav', 'LavL')[k] if i in (3, 4, 5) or k == 3 else ('LavD', 'LavS', 'LavS', 'Lav')[k], caps=('LavD', None))
    inn = lambda v: [tuple(q0 + W * v + T_ * a_ + N * (0.09 + b_)) for a_, b_ in rect8(0.25, 0.05, 0.03)]
    loft(po, [pr(0.6, 0.6, 0.18), inn(0.6), inn(0.47)], lambda k, i: ('LavL', 'LavD')[k], caps=(None, 'LavD'))
    sweep(b.piece('PouchStrap'), [P(ap, 1.3, 0.135), P(ap, 1.53, 0.2), P(ap, 1.64, 0.14), P(ap, 1.68, 0.03), P(ap, 1.62, -0.13), P(ap, 1.47, -0.2)], [(0.022, 0.19)] * 6, 'LavS', sides=4, up=tuple(T_), ph=math.pi / 4)
    pg = b.piece('Pegs')
    for n_, (u, lean, hh) in enumerate(((-0.165, -9, 0.82), (0.0, 3, 0.88), (0.165, 10, 0.8))):
        l = math.radians(lean); up = (W * math.cos(l) + T_ * math.sin(l)).normalized(); sd = N.cross(up).normalized(); o = q0 + W * 0.38 + T_ * u + N * 0.09
        for e in (-1, 1): plank(pg, o + sd * (e * 0.031), sd, N, up, 0.052, 0.07, hh - 0.38, ('HoneyL', 'HoneyM')[e > 0], side='Bamboo', ch=0.016)
        bolt(pg, o + up * (hh - 0.38 - 0.13) + N * 0.035, N, r=0.03, h=0.02)
    b.forbid('Towel', 'Rim'); b.forbid('Cloth', 'Rim'); b.forbid('Cloth', 'Weave'); b.forbid('Cloth', 'Towel'); b.forbid('Handle', 'Towel'); b.forbid('Pouch', 'Cloth')
    b.forbid('Pegs', 'Rim'); b.forbid('Pouch', 'Weave'); b.forbid('TowelCream', 'TowelSky'); b.forbid('Pouch', 'Rim'); b.forbid('Pegs', 'Weave')
    b.forbid('TowelCream', 'TowelLav'); b.forbid('TowelSky', 'TowelLav'); b.forbid('Pouch', 'Reeds'); b.forbid('Towel', 'Body')
    return b

# ---------------------------------------------------------------- potting bench
def clay_pot(p, x, y, z, r, h, n=10, fill='soil', ph=0.0):
    """A clay pot standing at (x, y, z): tapered wall, a deep rim band, and either soil near the top or a dark inside."""
    pr = [(0.66 * r, 0), (0.94 * r, 0.7 * h), (1.1 * r, 0.7 * h), (1.1 * r, h), (0.93 * r, h)] + ([(0.9 * r, h - 0.07)] if fill == 'soil' else [(0.7 * r, 0.4 * h)])
    lathe2(p, x, z, [(rr, y + yy) for rr, yy in pr], n, ['Terra', 'TerraS', 'TerraL', 'TerraL', 'TerraS' if fill == 'soil' else 'TerraD'], ph=ph, caps=(None, 'Soil' if fill == 'soil' else 'TerraD'))

def potting_bench():
    """Potting bench 8 x 4, worktop at 2.25: five planks, four chamfered legs (the back pair run up to carry the back
    rail), aprons, bolt heads, and a lower shelf of eight slats on two stretchers. On top: three clay pots with
    seedlings, a tied seed sack, a wound spool of twine with crossing wraps and a loose end, a hand fork and a trowel. Below: two stacks of nested pots and a
    six-cell seed tray. The back rail is on the +Z side."""
    b = Build('GrandmasBackyardPottingBench', front_az=-27.0, detail=((-1.3, 2.7, 0.2), 1.75)); b.detail2 = ((1.7, 2.55, -0.2), 1.7); b.top_shot = True
    b.eyes = [('eye', (4.0, 4.7, -9.5), (0, 1.7, 0))]
    T = 2.25; rng = Rng(77)
    lg = b.piece('Legs')
    for sx in (-1, 1):
        post(lg, sx * 3.7, -1.72, 0, T - 0.18, 0.38, 0.38, 'BenchLeg', side='BenchRail')
        post(lg, sx * 3.81, 1.81, 0, 3.08, 0.38, 0.38, 'BenchLeg', side='BenchRail', top='BenchApron')
    tp = b.piece('Top'); w = 0.8825
    for k in range(4): plank(tp, (0, T - 0.18, -2.0 + w / 2 + k * (w + 0.03)), X_, Z_, Y_, 8.0, w, 0.18, ('HoneyL', 'HoneyM')[k % 2], side='Bamboo', ch=0.04)
    plank(tp, (0, T - 0.18, 1.81 + 0.015), X_, Z_, Y_, 7.22, 0.35, 0.18, 'HoneyL', side='Bamboo', ch=0.04)
    ap = b.piece('Aprons')
    obox(ap, (0, T - 0.18 - 0.16, -1.8), X_, Y_, Z_, 7.02, 0.32, 0.14, 'BenchApron', side='BenchRail')
    obox(ap, (0, T - 0.18 - 0.16, 1.84), X_, Y_, Z_, 7.24, 0.32, 0.14, 'BenchApron', side='BenchRail')
    for sx in (-1, 1): obox(ap, (sx * 3.78, T - 0.18 - 0.16, 0.045), Z_, Y_, X_, 3.15, 0.32, 0.14, 'BenchApron', side='BenchRail')
    obox(ap, (0, 0.52, -1.72), X_, Y_, Z_, 7.02, 0.24, 0.2, 'BenchApron', side='BenchRail')
    obox(ap, (0, 0.52, 1.81), X_, Y_, Z_, 7.24, 0.24, 0.2, 'BenchApron', side='BenchRail')
    sh = b.piece('Shelf'); S = 0.74
    for k in range(8): plank(sh, (-3.5 + 0.42 + k * 0.88, 0.64, 0.045), X_, Z_, Y_, 0.84, 3.73, 0.1, ('Bamboo', 'BambooM')[k % 2], side='BambooS', ch=0.03)
    rl = b.piece('BackRail')
    plank(rl, (0, 2.74, 1.62), X_, Y_, -Z_, 8.0, 0.65, 0.16, 'BenchRail', side='BenchLeg', ch=0.04, base='BenchLeg')
    bt = b.piece('Bolts')
    for sx in (-1, 1):
        bolt(bt, (sx * 3.7, T - 0.34, -1.91), (0, 0, -1), r=0.085); bolt(bt, (sx * 3.7, 0.52, -1.91), (0, 0, -1), r=0.085)
        bolt(bt, (sx * 3.81, 2.74, 1.46), (0, 0, -1), r=0.085); bolt(bt, (sx * 3.89, T - 0.34, -1.72), (sx, 0, 0), r=0.085)
        bolt(bt, (sx * 4.0, T - 0.34, 1.81), (sx, 0, 0), r=0.085); bolt(bt, (sx * 3.6, T, -1.6), (0, 1, 0), r=0.075, h=0.03)
    # on the worktop
    for n_, (x, z, r, h) in enumerate(((-2.9, 0.6, 0.5, 0.7), (-1.65, 0.75, 0.55, 0.78), (-0.45, 0.55, 0.48, 0.68))):
        p = b.piece(f'Pot_{n_}'); clay_pot(p, x, T, z, r, h, ph=0.3 * n_)
        sd = b.piece(f'Seedling_{n_}'); y0 = T + h - 0.07; yaw = math.radians(25 + 50 * n_); hs = 0.14 + 0.03 * n_
        sweep(sd, [(x, y0, z), (x + 0.01, y0 + hs, z)], [0.04, 0.03], 'LeafS', sides=4, up=(1, 0, 0), caps=(False, False))
        for sg in (-1, 1):
            d = Vector((sg * math.cos(yaw), 0.55, sg * math.sin(yaw))); sdv = Vector((-math.sin(yaw), 0, math.cos(yaw)))
            pts, fcs = leaf3((x + 0.01, y0 + hs - 0.01, z), d, sdv, 0.4 - 0.04 * (sg > 0), 0.3, ('LeafL', 'LeafM'), ridge=0.03, droop=0.05)
            both_sides(sd, pts, fcs, 'LeafS')
    sk = b.piece('Sack'); sx_, sz_, q = 1.15, 0.72, 1.25
    rg = lambda rr, y, lean=0.0: [(sx_ + lean + q * rr * (1 + 0.07 * (-1) ** i) * math.cos(2 * math.pi * i / 8), T + q * y, sz_ + q * rr * 0.86 * (1 + 0.07 * (-1) ** i) * math.sin(2 * math.pi * i / 8)) for i in range(8)]
    loft(sk, [rg(0.34, 0), rg(0.46, 0.1), rg(0.48, 0.32), rg(0.4, 0.52, 0.02), rg(0.19, 0.66, 0.03), rg(0.17, 0.71, 0.03), rg(0.3, 0.88, 0.04), rg(0.17, 0.84, 0.04)],
         lambda k, i: ('LavS', 'Lav', 'Lav', 'LavL', 'LavS', 'LavL', 'LavD')[k] if i % 2 or k in (4, 6) else ('LavS', 'LavS', 'Lav', 'Lav', 'LavS', 'Lav', 'LavD')[k], caps=(None, 'LavD'))
    rp = b.piece('SackRope'); ry_ = T + q * 0.685
    tube_loop(rp, [(sx_ + 0.03 + q * 0.2 * math.cos(2 * math.pi * i / 8), ry_, sz_ + q * 0.18 * math.sin(2 * math.pi * i / 8)) for i in range(8)], 0.045, lambda k, i: ('Rope', 'RopeS')[k % 2], sides=4)
    for sg in (-1, 1):
        sweep(rp, [(sx_ + 0.03, ry_, sz_ - q * 0.19), (sx_ + 0.03 + sg * 0.13, ry_ - 0.1, sz_ - q * 0.3), (sx_ + 0.03 + sg * 0.17, ry_ - 0.33, sz_ - q * 0.43)], [0.04, 0.04, 0.048], 'Rope', sides=4, up=(1, 0, 0))
    sp = b.piece('Twine'); cx, cz, RT, HT = 2.9, 0.72, 0.4, 0.56          # a squat wound spool, no end discs
    lathe2(sp, cx, cz, [(RT - 0.07, T), (RT, T + 0.06), (RT, T + HT - 0.06), (RT - 0.07, T + HT), (0.13, T + HT), (0.13, T + HT - 0.06)], 10, ['RopeS', 'RopeS', 'RopeS', 'Rope', 'BenchLeg'], caps=(None, 'CocoaS'))
    wr = b.piece('TwineWraps')
    for j_ in range(5):
        for sg in (-1, 1):
            a0 = 2 * math.pi * j_ / 5 + (0.35 if sg > 0 else 0.0)
            sweep(wr, [(cx + (RT + 0.012) * math.cos(a0 + sg * 1.9 * t_), T + 0.05 + t_ * (HT - 0.1), cz + (RT + 0.012) * math.sin(a0 + sg * 1.9 * t_)) for t_ in (0, 0.25, 0.5, 0.75, 1)],
                  [(0.04, 0.085)] * 5, 'Rope', sides=4, up=(0, 1, 0), ph=math.pi / 4, caps=(False, False))
    sweep(sp, [(cx - 0.38, T + 0.13, cz - 0.15), (cx - 0.52, T + 0.04, cz - 0.45), (cx - 0.3, T + 0.04, cz - 0.9), (cx + 0.05, T + 0.04, cz - 1.08), (cx + 0.36, T + 0.04, cz - 0.9), (cx + 0.5, T + 0.04, cz - 0.6)], [0.04] * 6, 'Rope', sides=4, up=(0, 1, 0), ph=math.pi / 4)
    hand_tool(b, 'Fork', (0.05, T, -0.9), Vector((1, 0, -0.15)), Y_, 'fork', k=1.4)
    hand_tool(b, 'Trowel', (1.95, T, -1.4), Vector((1, 0, 0.33)), Y_, 'trowel', k=1.4)
    # on the shelf
    for n_, (x, z, r, h) in enumerate(((-2.55, -0.75, 0.52, 0.62), (-1.15, -0.95, 0.46, 0.56))):
        p = b.piece(f'Stack_{n_}'); clay_pot(p, x, S, z, r, h, fill=None, ph=0.2 * n_); clay_pot(b.piece(f'StackTop_{n_}'), x, S + 0.42 * h, z, r * 0.955, h, fill=None, ph=0.5 + n_)
    ty = b.piece('Tray'); tx, tz, TL, TW, TH = 1.7, -0.8, 2.5, 1.5, 0.28
    obox(ty, (tx, S + 0.03, tz), X_, Z_, Y_, TL - 0.04, TW - 0.04, 0.06, 'CocoaL', side='Cocoa')
    for sz in (-1, 1): plank(ty, (tx, S, tz + sz * (TW / 2 - 0.045)), X_, Z_, Y_, TL, 0.09, TH, 'HoneyM', side='BenchLeg', ch=0.02)
    for sx in (-1, 1): plank(ty, (tx + sx * (TL / 2 - 0.045), S, tz), X_, Z_, Y_, 0.09, TW - 0.18, TH, 'HoneyM', side='BenchRail', ch=0.02)
    plank(ty, (tx, S + 0.06, tz), X_, Z_, Y_, TL - 0.18, 0.07, TH - 0.09, 'HoneyM', side='BenchLeg', ch=0.015)
    for sx in (-1, 1):
        for sz in (-1, 1): plank(ty, (tx + sx * (TL - 0.18) / 6, S + 0.06, tz + sz * (TW / 4 - 0.01)), X_, Z_, Y_, 0.07, TW / 2 - 0.125, TH - 0.09, 'HoneyM', side='BenchRail', ch=0.015)
    b.forbid('Pot_', 'Pot_'); b.forbid('Sack', 'Pot'); b.forbid('Twine', 'Sack'); b.forbid('Fork', 'Trowel'); b.forbid('Fork', 'Pot'); b.forbid('Trowel', 'Twine')
    b.forbid('Stack_', 'Stack_'); b.forbid('StackTop', 'Tray'); b.forbid('Stack', 'Aprons'); b.forbid('Stack', 'Top'); b.forbid('Sack', 'BackRail'); b.forbid('Pot', 'BackRail')
    b.forbid('Twine', 'BackRail'); b.forbid('Seedling', 'BackRail'); b.forbid('Fork', 'Top'); b.forbid('Trowel', 'Top'); b.forbid('Stack', 'Legs'); b.forbid('Tray', 'Legs')
    return b

# =============================================================== set 08: the garden shed and the wishing well
# Both are built in map axes around their cover box (pivot = the box's bottom centre), because each one hides a
# solid cover box that goes invisible: every box face a player can see is covered, and nothing is open behind a
# seam. Two parallel faces in different colours are never closer than 0.035 (no flicker): the wall boards are cut
# out behind the doors and windows instead of running under them. The lamp and lantern glows stay as map parts,
# so only their housings are modelled here.
for _n, _h in (('ShAlt', '50B6EE'), ('ShSeam', '348FBE'), ('ShNavy', '40689A'), ('ShCap', '97A4CA'), ('ShIron', '405572'),
               ('ShIronL', '65759D'), ('ShDoor', 'A7E3DE'), ('ShPane', '88CDD9'), ('ShBox', 'BB8066'), ('WlWoodL', 'CA9465'),
               ('WlWood', 'BF8854'), ('WlDark', '75492F'), ('ShLeafL', '76B782'), ('ShLeafD', '4E995E'), ('ShPetalP', 'EE9AC0'),
               ('ShPetalV', 'BD9ADD'), ('WlMortar', 'D9BC98'), ('WlStone', 'E4CBA8'), ('WlStoneL', 'F5E1BF'), ('WlWater', '62C2D5'),
               ('WlShingleL', '93A1CA')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

class Sk:
    """Flat faces gathered for one piece. f(points, colour, out): the face is turned to face along out."""
    def __init__(self, p): self.p = p; self.t = p._tmp(); self.c = self.t.faces.layers.int['col']; self.s = self.t.faces.layers.int['sm']
    def f(self, pts, col, out):
        f = self.t.faces.new([self.t.verts.new(B(q)) for q in pts]); f[self.c] = ci(col); f[self.s] = 0; f.normal_update()
        if f.normal.dot(B(tuple(out))) < 0: f.normal_flip()
    def done(self): self.p._merge(self.t)

class WF:
    """A wall face of a box: P(u, y, d) = u along the wall, y up, d out from the face."""
    def __init__(self, o, U, N): self.o = Vector(o); self.U = Vector(U); self.N = Vector(N)
    def P(self, u, y, d): v = self.o + self.U * u + self.N * d; return (v.x, y, v.z)

def board_segs(n, total, seam, col, seamcol):
    w = (total - (n - 1) * seam) / n; out = []
    for i in range(n):
        out.append(('b', w, col(i) if callable(col) else col))
        if i < n - 1: out.append(('s', seam, seamcol))
    return out

def siding(sk, wf, segs, u0, y0, y1, proud, holes=(), vd=0.03, top=None):
    """Boards with V seams as one closed skin. segs = [('b' board | 's' seam, width, colour)]; holes = (u0, u1, y0,
    y1) rectangles left open (something solid stands in each). top = f(u) for a sloping top edge."""
    spans = []; u = u0; yt = top or (lambda x: y1)
    for kind, w, col in segs:
        if kind == 'b': spans.append((u, u + w, proud, proud, col))
        else: spans.append((u, u + w / 2, proud, proud - vd, col)); spans.append((u + w / 2, u + w, proud - vd, proud, col))
        u += w
    for ua, ub, da, db, col in spans:
        cuts = sorted({ua, ub} | {e for h in holes for e in (h[0], h[1]) if ua + 1e-6 < e < ub - 1e-6})
        for a, b_ in zip(cuts, cuts[1:]):
            dep = lambda x: da + (db - da) * (x - ua) / (ub - ua)
            iv = [(y0, None)]
            for h in holes:
                if h[0] - 1e-6 <= a and b_ <= h[1] + 1e-6:
                    nv = []
                    for lo, hi in iv:
                        hh = y1 if hi is None else hi
                        if h[2] > lo + 1e-6: nv.append((lo, min(hh, h[2]) if (hi is not None or h[2] < y1) else None))
                        if h[3] < hh - 1e-6: nv.append((max(lo, h[3]), hi))
                    iv = nv
            for lo, hi in iv:
                ha, hb = (yt(a), yt(b_)) if hi is None else (hi, hi)
                if max(ha, hb) - lo < 1e-6: continue
                sk.f([wf.P(a, lo, dep(a)), wf.P(b_, lo, dep(b_)), wf.P(b_, hb, dep(b_)), wf.P(a, ha, dep(a))], col, wf.N)
    return u

def panel(sk, wf, u0, u1, y0, y1, d0, d1, col, side=None, sides='lrtb', front=True):
    """A board standing off a wall: its front and the chosen edges (l, r = low and high u; t, b = top, bottom)."""
    P = wf.P; side = side or col
    if front: sk.f([P(u0, y0, d1), P(u1, y0, d1), P(u1, y1, d1), P(u0, y1, d1)], col, wf.N)
    if 'l' in sides: sk.f([P(u0, y0, d0), P(u0, y0, d1), P(u0, y1, d1), P(u0, y1, d0)], side, -wf.U)
    if 'r' in sides: sk.f([P(u1, y0, d0), P(u1, y0, d1), P(u1, y1, d1), P(u1, y1, d0)], side, wf.U)
    if 't' in sides: sk.f([P(u0, y1, d0), P(u1, y1, d0), P(u1, y1, d1), P(u0, y1, d1)], side, (0, 1, 0))
    if 'b' in sides: sk.f([P(u0, y0, d0), P(u1, y0, d0), P(u1, y0, d1), P(u0, y0, d1)], side, (0, -1, 0))

def ppoly(sk, wf, outline, d0, d1, col, side=None, front=True):
    """A flat convex shape standing off a wall: outline = [(u, y)]."""
    P = wf.P; side = side or col; n = len(outline)
    cu = sum(q[0] for q in outline) / n; cy = sum(q[1] for q in outline) / n
    if front: sk.f([P(u, y, d1) for u, y in outline], col, wf.N)
    for i in range(n):
        (ua, ya), (ub, yb) = outline[i], outline[(i + 1) % n]
        out = wf.U * ((ua + ub) / 2 - cu) + Vector((0, 1, 0)) * ((ya + yb) / 2 - cy)
        sk.f([P(ua, ya, d0), P(ub, yb, d0), P(ub, yb, d1), P(ua, ya, d1)], side, out)

def frame(sk, wf, u0, u1, y0, y1, w, d1, col, d0=0.0, din=None, bottom=True, wt=None, side=None):
    """A picture frame standing off a wall: mitred front, outer edges down to d0, inner edges down to din."""
    P = wf.P; N = wf.N; U = wf.U; wt = wt or w; din = d0 if din is None else din; side = side or col
    a0, a1, b1 = u0 + w, u1 - w, y1 - wt; b0 = y0 + (w if bottom else 0)
    if bottom: sk.f([P(u0, y0, d1), P(u1, y0, d1), P(a1, b0, d1), P(a0, b0, d1)], col, N)
    sk.f([P(u0, y0, d1), P(a0, b0, d1), P(a0, b1, d1), P(u0, y1, d1)], col, N)
    sk.f([P(u1, y0, d1), P(a1, b0, d1), P(a1, b1, d1), P(u1, y1, d1)], col, N)
    sk.f([P(u0, y1, d1), P(u1, y1, d1), P(a1, b1, d1), P(a0, b1, d1)], col, N)
    panel(sk, wf, u0, u1, y0, y1, d0, d1, side, sides='lrtb' if bottom else 'lrt', front=False)
    sk.f([P(a0, b0, din), P(a0, b0, d1), P(a0, b1, d1), P(a0, b1, din)], side, U)
    sk.f([P(a1, b0, din), P(a1, b0, d1), P(a1, b1, d1), P(a1, b1, din)], side, -U)
    sk.f([P(a0, b1, din), P(a1, b1, din), P(a1, b1, d1), P(a0, b1, d1)], side, (0, -1, 0))
    if bottom: sk.f([P(a0, b0, din), P(a1, b0, din), P(a1, b0, d1), P(a0, b0, d1)], side, (0, 1, 0))

def bx(sk, lo, hi, col, faces='xXyYzZ', cols=None):
    """Chosen faces of an axis-aligned box in Roblox space: x, y, z = the low faces, X, Y, Z = the high ones."""
    (x0, y0, z0), (x1, y1, z1) = lo, hi; cols = cols or {}
    F = {'x': ([(x0, y0, z0), (x0, y1, z0), (x0, y1, z1), (x0, y0, z1)], (-1, 0, 0)), 'X': ([(x1, y0, z0), (x1, y1, z0), (x1, y1, z1), (x1, y0, z1)], (1, 0, 0)),
         'y': ([(x0, y0, z0), (x1, y0, z0), (x1, y0, z1), (x0, y0, z1)], (0, -1, 0)), 'Y': ([(x0, y1, z0), (x1, y1, z0), (x1, y1, z1), (x0, y1, z1)], (0, 1, 0)),
         'z': ([(x0, y0, z0), (x1, y0, z0), (x1, y1, z0), (x0, y1, z0)], (0, 0, -1)), 'Z': ([(x0, y0, z1), (x1, y0, z1), (x1, y1, z1), (x0, y1, z1)], (0, 0, 1))}
    for k in faces: sk.f(F[k][0], cols.get(k, col), F[k][1])

def xring(x, y, z, r, n, ph=0.0, ell=1.0):
    return [(x, y + r * math.cos(ph + 2 * math.pi * i / n), z + r * ell * math.sin(ph + 2 * math.pi * i / n)) for i in range(n)]

def xlathe(p, y, z, prof, n, col, caps=(None, None), ph=0.0):
    """Turned about an axis along X: prof = [(x, radius)]."""
    loft(p, [xring(x, y, z, r, n, ph) for x, r in prof], (lambda k, i: col[k]) if isinstance(col, (list, tuple)) else col, caps=caps)

def tube8(p, pts, r, col, **kw): return sweep(p, pts, [r] * len(pts), col, **kw)

def leaf2(sk, base, d, nrm, L, W, col, back, fold=0.05):
    """A folded pointed leaf, both sides: base point, direction d, face normal nrm."""
    b0 = Vector(base); d = Vector(d).normalized(); nrm = Vector(nrm).normalized(); s = d.cross(nrm).normalized()
    pts = [b0, b0 + d * (0.42 * L) + s * (W / 2) + nrm * fold, b0 + d * L, b0 + d * (0.42 * L) - s * (W / 2) + nrm * fold]
    for idx in ((0, 1, 2), (0, 2, 3)):
        tri = [tuple(pts[i]) for i in idx]; n_ = (pts[idx[1]] - pts[idx[0]]).cross(pts[idx[2]] - pts[idx[0]])
        if n_.dot(nrm) < 0: n_ = -n_
        sk.f(tri, col, n_); sk.f(tri, back, -n_)

def flower8(p, base, head, n, r, petal, ph):
    """A stem, five tapered petals with real thickness cupped round a six-sided centre. No spheres."""
    base = Vector(base); c = Vector(head); n = Vector(n).normalized(); U, W, _ = _perp(n)
    sweep(p, [tuple(base), tuple(c - n * 0.03)], [0.024, 0.018], 'ShLeafD', sides=4, up=(1, 0, 0.3), caps=(False, False))
    L = r - 0.02
    for k in range(5):
        a = ph + 2 * math.pi * k / 5; dr = U * math.cos(a) + W * math.sin(a); pr = n.cross(dr).normalized()
        du = (dr + n * 0.28).normalized(); dn = (n - dr * 0.28).normalized()
        oprism(p, c + dr * 0.02 - dn * 0.0175, du, pr, dn, [(0, 0.03), (0.5 * L, 0.5 * L), (L, 0.0), (0.5 * L, -0.5 * L), (0, -0.03)], 0.035, petal[0], side=petal[1], base=petal[1])
    oprism(p, c - n * 0.01, U, W, n, oval(0.07, 0.07, 6), 0.07, 'Daisy', side='DaisyS')

def flower_box(b, tag, wf, uc, ytop, rng):
    """Window box: tapered terracotta box with a lip, soil, folded leaves along the wall and five petal flowers."""
    bp = b.piece('Box' + tag); sk = Sk(bp); P = wf.P; hw = 1.775; D = 0.57
    T = [(uc - hw, 0.0), (uc + hw, 0.0), (uc + hw, D), (uc - hw, D)]; Bm = [(uc - hw + 0.13, 0.0), (uc + hw - 0.13, 0.0), (uc + hw - 0.13, D - 0.12), (uc - hw + 0.13, D - 0.12)]
    y0 = ytop - 0.68; yl = ytop - 0.11
    loft(bp, [[P(u, y0, d) for u, d in Bm], [P(u, yl, d) for u, d in T]], 'ShBox', caps=('ShBox', None))
    L0 = [(uc - hw - 0.03, 0.0), (uc + hw + 0.03, 0.0), (uc + hw + 0.03, D + 0.03), (uc - hw - 0.03, D + 0.03)]
    loft(bp, [[P(u, yl, d) for u, d in T], [P(u, yl, d) for u, d in L0], [P(u, ytop, d) for u, d in L0]], 'WlWoodL')
    I0 = [(uc - hw + 0.07, 0.0), (uc + hw - 0.07, 0.0), (uc + hw - 0.07, D - 0.07), (uc - hw + 0.07, D - 0.07)]
    for i in (1, 2, 3):
        j = (i + 1) % 4
        sk.f([P(*L0[i][:1], ytop, L0[i][1]), P(*L0[j][:1], ytop, L0[j][1]), P(I0[j][0], ytop, I0[j][1]), P(I0[i][0], ytop, I0[i][1])], 'WlWoodL', (0, 1, 0))
    ys = ytop - 0.06
    sk.f([P(u, ys, d) for u, d in I0], 'WlDark', (0, 1, 0))
    for i in (1, 2, 3):
        j = (i + 1) % 4; mid = wf.U * (uc - (I0[i][0] + I0[j][0]) / 2) + wf.N * (D / 2 - (I0[i][1] + I0[j][1]) / 2)
        sk.f([P(I0[i][0], ys, I0[i][1]), P(I0[j][0], ys, I0[j][1]), P(I0[j][0], ytop, I0[j][1]), P(I0[i][0], ytop, I0[i][1])], 'WlWoodL', mid)
    sk.done()
    fp = b.piece('Plants' + tag); sk = Sk(fp); Y = Vector((0, 1, 0))
    for i in range(14):
        u = uc - 1.58 + 3.16 * i / 13 + rng.r(-0.05, 0.05); d = (0.16, 0.36, 0.26)[i % 3] + rng.r(-0.03, 0.03)
        lean = wf.U * rng.r(-0.75, 0.75) + wf.N * ((0.75, 0.15, -0.1)[i % 3]) + Y * rng.r(0.55, 1.0)
        nrm = (wf.N * 0.8 + Y * 0.5 - wf.U * lean.dot(wf.U) * 0.3)
        nrm = (nrm - lean.normalized() * nrm.dot(lean.normalized())).normalized()
        L = rng.r(0.36, 0.5); L = min(L, 0.3 / max(lean.normalized().y, 0.3))
        leaf2(sk, P(u, ys - 0.02, d), lean, nrm, L, rng.r(0.2, 0.27), ('ShLeafL', 'ShLeafD')[i % 2], 'ShLeafD' if i % 2 == 0 else 'LeafS')
    sk.done()
    for i in range(5):
        u = uc - 1.3 + 0.65 * i + rng.r(-0.07, 0.07); d = (0.3, 0.2, 0.36, 0.22, 0.3)[i] + rng.r(-0.02, 0.02); h = (0.22, 0.16, 0.25, 0.18, 0.2)[i]
        tilt = math.radians(rng.r(12, 28)); sd = rng.r(-0.5, 0.5)
        n = (Y * math.cos(tilt) + (wf.N + wf.U * sd).normalized() * math.sin(tilt)).normalized()
        base = Vector(P(u, ys - 0.02, d)); head = base + Y * (0.06 + h) + (wf.N + wf.U * sd).normalized() * (h * 0.35)
        flower8(fp, base, head, n, (0.2, 0.17, 0.24, 0.18, 0.22)[i], (('ShPetalP', 'BerryS'), ('ShPetalV', 'LavS'))[i % 2], rng.r(0, 1.2))

def shed_window(b, tag, wf, uc, rng, sill=2.025):
    """Window 3.8 x 4.1 centred at y 7.0: frame, four panes (the lower two darker), crossbars, sill, flower box."""
    w = b.piece('Window' + tag); sk = Sk(w); u0, u1, y0, y1 = uc - 1.9, uc + 1.9, 4.95, 9.05
    frame(sk, wf, u0, u1, y0, y1, 0.27, 0.2, 'Daisy', din=0.12)
    panel(sk, wf, u0 + 0.27, u1 - 0.27, 7.0, y1 - 0.27, 0.12, 0.12, 'ShDoor', sides='')
    panel(sk, wf, u0 + 0.27, u1 - 0.27, y0 + 0.27, 7.0, 0.12, 0.12, 'ShPane', sides='')
    panel(sk, wf, uc - 0.075, uc + 0.075, y0 + 0.27, y1 - 0.27, 0.12, 0.17, 'Daisy', sides='lr')
    for a, c_ in ((u0 + 0.27, uc - 0.075), (uc + 0.075, u1 - 0.27)): panel(sk, wf, a, c_, 6.925, 7.075, 0.12, 0.17, 'Daisy', sides='tb')
    panel(sk, wf, uc - sill, uc + sill, y0 - 0.17, y0, 0.0, 0.32, 'Daisy', side='DaisyS', sides='lrb'); panel(sk, wf, uc - sill, uc + sill, y0 - 0.17, y0, 0.2, 0.32, 'Daisy', sides='t', front=False)
    sk.done()
    flower_box(b, tag, wf, uc, 4.28, rng)
    return (u0, u1, y0, y1)

def garden_shed():
    """Garden shed over cover box 18 x 13 x 16 (map x 47..65, z -8..8), pivot (56, 0, 0). West front: double doors with
    V braces, strap hinges, pulls, a step, a window and the door lamp's housing. South: window and side door. North:
    window, the rest flat for the leaning tools. Flat roof deck with eaves, fascia and a parapet with a corner pad."""
    b = Build('GrandmasBackyardShed', front_az=-125.0, detail=((-9.0, 4.9, -1.5), 3.3)); b.detail2 = ((-9.3, 5.6, 5.3), 2.5); b.top_shot = True
    b.eyes = [('front10', (-19.6, 5.5, 1.5), (-9, 5.2, -0.5)), ('front30', (-35.0, 5.5, 14.0), (0, 5.5, 0)), ('south10', (2.0, 5.5, 18.5), (2.0, 5.2, 8)),
              ('back10', (1.5, 5.5, -18.5), (1.0, 5.2, -8)), ('back30', (-16.0, 5.5, -34.0), (0, 5.5, 0)), ('roof', (-2.0, 18.5, 3.0), (-8.6, 13.6, -7.6))]
    rng = Rng(808)
    WW = WF((-9, 0, 0), (0, 0, 1), (-1, 0, 0)); WS = WF((0, 0, 8), (1, 0, 0), (0, 0, 1)); WN = WF((0, 0, -8), (1, 0, 0), (0, 0, -1)); WE = WF((9, 0, 0), (0, 0, 1), (1, 0, 0))
    PW, PS, PN = 0.055, 0.055, 0.10; KW, KS, KN = 0.13, 0.13, 0.16; YK = 0.48; YF = 12.58
    body = lambda i: 'ShAlt' if i % 4 == 3 else 'Sky'
    # ---- windows first (their outer rectangles are the holes in the siding)
    hw = shed_window(b, 'W', WW, 5.3, rng); hs = shed_window(b, 'S', WS, -4.0, rng); hn = shed_window(b, 'N', WN, 0.0, rng, sill=1.99)
    DOOR = (-5.72, 2.72, 0.3, 9.46); SIDE = (2.2, 5.8, 0.3, 8.45)
    sd = b.piece('Siding'); sk = Sk(sd)
    siding(sk, WW, board_segs(16, 16.0, 0.03, body, 'ShSeam'), -8.0, YK, YF, PW, holes=(hw, (DOOR[0], DOOR[1], 0.0, DOOR[3])))
    siding(sk, WS, board_segs(18, 18.0, 0.03, body, 'ShSeam'), -9.0, YK, YF, PS, holes=(hs, (SIDE[0], SIDE[1], 0.0, SIDE[3])))
    siding(sk, WN, board_segs(18, 18.0, 0.03, body, 'ShSeam'), -9.0, YK, YF, PN, holes=(hn,))
    sk.f([(9, 0, -8.1), (9, 0, 8.14), (9, 13.0, 8.14), (9, 13.0, -8.1)], 'Sky', (1, 0, 0))
    sk.done()
    # ---- kick rail and corner trim
    tr = b.piece('Trim'); sk = Sk(tr)
    def kick(wf, a, c_, k):
        sk.f([wf.P(a, 0, k), wf.P(c_, 0, k), wf.P(c_, YK, k), wf.P(a, YK, k)], 'ShNavy', wf.N)
        sk.f([wf.P(a, YK, 0), wf.P(c_, YK, 0), wf.P(c_, YK, k), wf.P(a, YK, k)], 'ShNavy', (0, 1, 0))
    kick(WW, -8.0 - KN, DOOR[0], KW); kick(WW, DOOR[1], 8.0 + KS, KW)
    kick(WS, -9.0 - KW, SIDE[0], KS); kick(WS, SIDE[1], 9.0, KS); kick(WN, -9.0 - KW, 9.0, KN)
    def corner(cx, cz, ax, bz, pa, pb, wd=0.52):
        xo = cx + ax * pa; zo = cz + bz * pb; xi = cx - ax * wd; zi = cz - bz * wd
        for y0, y1 in ((YK, YF),):
            sk.f([(xo, y0, zo), (xo, y0, zi), (xo, y1, zi), (xo, y1, zo)], 'Daisy', (ax, 0, 0))
            sk.f([(xo, y0, zi), (cx, y0, zi), (cx, y1, zi), (xo, y1, zi)], 'DaisyS', (0, 0, -bz))
            sk.f([(xo, y0, zo), (xi, y0, zo), (xi, y1, zo), (xo, y1, zo)], 'Daisy', (0, 0, bz))
            sk.f([(xi, y0, zo), (xi, y0, cz), (xi, y1, cz), (xi, y1, zo)], 'DaisyS', (-ax, 0, 0))
            sk.f([(xo, y0, zo), (xo, y0, zi), (cx, y0, zi), (cx, y0, cz), (xi, y0, cz), (xi, y0, zo)], 'DaisyS', (0, -1, 0))
    corner(-9, -8, -1, -1, 0.14, 0.18); corner(-9, 8, -1, 1, 0.14, 0.14); corner(9, 8, 1, 1, 0.14, 0.14)
    sk.done()
    # ---- roof: fascia, soffit, parapet with a cap band, deck, corner pad for the perch lantern
    rf = b.piece('Roof'); sk = Sk(rf); X0, X1, Z0, Z1 = -9.6, 9.35, -8.6, 8.6
    bx(sk, (X0, YF, Z0), (X1, 13.0, Z1), 'Daisy', faces='xXzZ')
    for q in ([(X0, Z0), (X1, Z0), (9, -8), (-9, -8)], [(X1, Z0), (X1, Z1), (9, 8), (9, -8)], [(X1, Z1), (X0, Z1), (-9, 8), (9, 8)], [(X0, Z1), (X0, Z0), (-9, -8), (-9, 8)]):
        sk.f([(x, YF, z) for x, z in q], 'DaisyS', (0, -1, 0))
    TH = 0.32; YC = 14.35; YT = 14.45; YD = 13.03; e = 0.04
    bx(sk, (X0, 13.0, Z0), (X1, YC, Z1), 'Slate', faces='xXzZ')
    I = (X0 + TH, X1 - TH, Z0 + TH, Z1 - TH)
    sk.f([(I[0], YD, I[2]), (I[1], YD, I[2]), (I[1], YD, I[3]), (I[0], YD, I[3])], 'Slate', (0, 1, 0))
    sk.f([(I[0], YD, I[2]), (I[0], YC, I[2]), (I[0], YC, I[3]), (I[0], YD, I[3])], 'SlateD', (1, 0, 0)); sk.f([(I[1], YD, I[2]), (I[1], YC, I[2]), (I[1], YC, I[3]), (I[1], YD, I[3])], 'SlateD', (-1, 0, 0))
    sk.f([(I[0], YD, I[2]), (I[0], YC, I[2]), (I[1], YC, I[2]), (I[1], YD, I[2])], 'SlateD', (0, 0, 1)); sk.f([(I[0], YD, I[3]), (I[0], YC, I[3]), (I[1], YC, I[3]), (I[1], YD, I[3])], 'SlateD', (0, 0, -1))
    O = (X0 - e, X1, Z0 - e, Z1 + e); J = (I[0] + e, I[1] - e, I[2] + e, I[3] - e)
    bx(sk, (O[0], YC, O[2]), (O[1], YT, O[3]), 'ShCap', faces='xXzZ')
    sk.f([(J[0], YC, J[2]), (J[0], YT, J[2]), (J[0], YT, J[3]), (J[0], YC, J[3])], 'ShCap', (1, 0, 0)); sk.f([(J[1], YC, J[2]), (J[1], YT, J[2]), (J[1], YT, J[3]), (J[1], YC, J[3])], 'ShCap', (-1, 0, 0))
    sk.f([(J[0], YC, J[2]), (J[0], YT, J[2]), (J[1], YT, J[2]), (J[1], YC, J[2])], 'ShCap', (0, 0, 1)); sk.f([(J[0], YC, J[3]), (J[0], YT, J[3]), (J[1], YT, J[3]), (J[1], YC, J[3])], 'ShCap', (0, 0, -1))
    def ring(y, A, Bq, col, out):
        (a0, a1, a2, a3), (c0, c1, c2, c3) = A, Bq
        for q in ([(a0, a2), (a1, a2), (c1, c2), (c0, c2)], [(a1, a2), (a1, a3), (c1, c3), (c1, c2)], [(a1, a3), (a0, a3), (c0, c3), (c1, c3)], [(a0, a3), (a0, a2), (c0, c2), (c0, c3)]):
            sk.f([(x, y, z) for x, z in q], col, out)
    ring(YT, O, J, 'ShCap', (0, 1, 0)); ring(YC, O, (X0, X1 + 1e-4, Z0, Z1), 'ShCap', (0, -1, 0)); ring(YC, I, J, 'ShCap', (0, -1, 0))
    for x in (-6.0, -3.0, 0.0, 3.0, 6.0): bx(sk, (x - 0.07, YD, I[2]), (x + 0.07, 13.10, I[3]), 'ShCap', faces='xXY')
    bx(sk, (I[0], YD, I[2]), (-8.0, 14.43, -7.0), 'Slate', faces='XZY', cols={'Y': 'ShCap'})
    sk.done()
    # ---- double doors: casing, plank leaves, perimeter rails, V braces, centre seam
    dr = b.piece('Doors'); sk = Sk(dr)
    frame(sk, WW, DOOR[0], DOOR[1], DOOR[2], DOOR[3], 0.32, 0.22, 'Daisy', din=0.07, bottom=False, wt=0.36)
    pw = (7.8 - 0.045 - 8 * 0.025) / 10
    leaf = [s_ for i in range(5) for s_ in (('b', pw, 'ShDoor'), ('s', 0.025, 'ShPane'))][:-1]
    siding(sk, WW, leaf + [('s', 0.045, 'ShNavy')] + leaf, -5.4, 0.3, 9.1, 0.07, vd=0.035)
    for a, c_, sg in ((-5.4, -1.5225, 1), (-1.4775, 2.4, -1)):
        frame(sk, WW, a, c_, 0.3, 9.1, 0.38, 0.18, 'Daisy', d0=0.07, side='DaisyS')
        uo, ui = (a + 0.38, c_ - 0.38) if sg == 1 else (c_ - 0.38, a + 0.38)
        ppoly(sk, WW, [(uo, 8.72), (uo + sg * 0.52, 8.72), (ui, 0.68), (ui - sg * 0.52, 0.68)], 0.07, 0.16, 'Daisy', side='DaisyS')
    bx(sk, (-10.5, 0.0, -6.0), (-9.0, 0.3, 3.0), 'StoneS', faces='xYzZ', cols={'Y': 'Stone'})
    sk.done()
    # ---- door hardware: four tapered strap hinges with bolt heads, two U pulls on backplates
    hd = b.piece('Hardware'); sk = Sk(hd)
    for ue, sg in ((-5.4, 1), (2.4, -1)):
        for y in (7.65, 1.55):
            ppoly(sk, WW, [(ue, y - 0.15), (ue + sg * 1.05, y - 0.075), (ue + sg * 1.05, y + 0.075), (ue, y + 0.15)], 0.18, 0.235, 'ShIron')
            panel(sk, WW, min(ue, ue - sg * 0.13), max(ue, ue - sg * 0.13), y - 0.22, y + 0.22, 0.22, 0.285, 'ShIron')
            for k in range(3): ppoly(sk, WW, [(ue + sg * (0.16 + 0.34 * k) + 0.05 * math.cos(math.pi * j / 3), y + 0.05 * math.sin(math.pi * j / 3)) for j in range(6)], 0.235, 0.275, 'Slate')
    sk.done()
    for u in (-1.8, -1.2):
        sk = Sk(hd); panel(sk, WW, u - 0.145, u + 0.145, 4.2 - 0.425, 4.2 + 0.425, 0.18, 0.225, 'ShIron'); sk.done()
        tube8(hd, [WW.P(u, 3.84, 0.21), WW.P(u, 3.9, 0.285), WW.P(u, 4.5, 0.285), WW.P(u, 4.56, 0.21)], 0.0525, 'ShIronL', sides=6, up=(0, 0, 1))
    # ---- door lamp housing: wall plate, bent arm, shallow eight-sided hood over the glow (which stays a map part)
    lp = b.piece('Lamp'); sk = Sk(lp)
    panel(sk, WW, -1.79, -1.21, 10.34, 10.96, PW, 0.125, 'ShIron')
    for y in (10.47, 10.83): ppoly(sk, WW, [(-1.5 + 0.045 * math.cos(math.pi * j / 3), y + 0.045 * math.sin(math.pi * j / 3)) for j in range(6)], 0.125, 0.16, 'Slate')
    sk.done()
    tube8(lp, [(-9.1, 10.65, -1.5), (-9.36, 11.04, -1.5), (-9.74, 11.2, -1.5), (-10.0, 11.18, -1.5), (-10.1, 11.07, -1.5), (-10.1, 10.92, -1.5)], 0.05, 'ShIron', sides=6, up=(0, 0, 1))
    HOOD = [(0.76, 10.62), (0.6, 10.8), (0.19, 10.95)]
    lathe2(lp, -10.1, -1.5, HOOD, 8, 'ShIron', caps=(None, 'ShIron'), ph=math.pi / 8)
    loft(lp, [hring(-10.1, y - 0.035, -1.5, r - 0.04, r - 0.04, 8, math.pi / 8) for r, y in HOOD], 'ShIronL', caps=(None, 'ShIronL'), inward=True)
    lathe2(lp, -10.1, -1.5, [(0.72, 10.585), (0.8, 10.6), (0.8, 10.66), (0.76, 10.66)], 8, 'ShIronL', ph=math.pi / 8)
    # ---- side door (south): navy planks, cream frame and brace, pull, hinges, step
    sp = b.piece('SideDoor'); sk = Sk(sp)
    frame(sk, WS, SIDE[0], SIDE[1], SIDE[2], SIDE[3], 0.25, 0.18, 'Daisy', din=0.07, bottom=False)
    siding(sk, WS, board_segs(4, 3.1, 0.03, 'ShNavy', 'ShIron'), 2.45, 0.3, 8.2, 0.07, vd=0.035)
    ppoly(sk, WS, [(2.45, 0.3), (2.8, 0.3), (5.55, 8.2), (5.2, 8.2)], 0.07, 0.13, 'Daisy', side='DaisyS')
    for y in (7.0, 1.4): ppoly(sk, WS, [(5.55, y - 0.13), (4.75, y - 0.07), (4.75, y + 0.07), (5.55, y + 0.13)], 0.07, 0.185, 'ShIron')
    panel(sk, WS, 2.62, 2.86, 3.9, 4.6, 0.07, 0.11, 'ShIron')
    bx(sk, (1.7, 0.0, 8.0), (6.3, 0.3, 9.1), 'Stone', faces='xXYZ', cols={'Y': 'StoneL'})
    sk.done()
    tube8(sp, [WS.P(2.74, 4.0, 0.1), WS.P(2.74, 4.06, 0.2), WS.P(2.74, 4.44, 0.2), WS.P(2.74, 4.5, 0.1)], 0.045, 'ShIronL', sides=6, up=(1, 0, 0))
    b.forbid('Plants', 'Window'); b.forbid('Lamp', 'Roof'); b.forbid('Lamp', 'Doors'); b.forbid('Hardware', 'Lamp'); b.forbid('Plants', 'Siding'); b.forbid('Box', 'Window')
    def stage():
        p = Piece('stage'); p.blob(0.8, 0.8, 0.8, -10.1, 9.8, -1.5, color='Butter'); p.box(1.5, 0.25, 1.5, -8.8, 14.425, -7.8, 'WoodS', bevel=0.02)
        p.box(3.0, 9.0, 0.7, 9.6, 0, -8.3, 'Wood', bevel=0.05); p.box(0.3, 8.0, 40.0, 9.5, 0, 0, 'Wood', bevel=0.0)
        return [p]
    b.stage = stage; b.floor_y = 0.0
    return b

def wishing_well():
    """Wishing well over cover box 8 x 10 x 6 (map x -5..3, z 23..29), pivot (-1, 0, 26), front = south. Stone base in
    running bond, curb, a plank housing on four posts with a dark recess (water, spindle, rope, hooped bucket), a
    crank on the east side, a gabled shingle roof with the ridge running north-south, and the lantern's hook, hood
    and cage (the glow stays a map part)."""
    b = Build('GrandmasBackyardWishingWell', front_az=148.0, detail=((0.0, 6.2, 3.0), 2.5)); b.detail2 = ((3.6, 6.9, 2.4), 2.0); b.top_shot = True
    b.eyes = [('front10', (1.5, 5.5, 13.6), (0, 5.3, 3)), ('front30', (15.0, 5.5, 29.5), (0, 5.2, 0)), ('east10', (14.6, 5.5, 2.0), (4, 5.6, 0.5)),
              ('back10', (-1.5, 5.5, -13.6), (0, 5.3, -3)), ('back30', (-15.0, 5.5, -29.5), (0, 5.2, 0))]
    WS = WF((0, 0, 3), (1, 0, 0), (0, 0, 1)); WN = WF((0, 0, -3), (1, 0, 0), (0, 0, -1)); WE = WF((4, 0, 0), (0, 0, 1), (1, 0, 0)); WW = WF((-4, 0, 0), (0, 0, 1), (-1, 0, 0))
    FACES = ((WS, 4.0), (WN, 4.0), (WE, 3.0), (WW, 3.0))
    # ---- stone base: plinth, three courses in running bond over a mortar backing
    bs = b.piece('Base'); sk = Sk(bs); SP = 0.05; G = 0.055; CH = 0.06
    # plinth and curb lips are 0.10 (footprint 8.2 x 6.2), so the south-west corner stays 1.25 from bot link 82-88
    loft(bs, [[(x, 0.0, z) for x, z in ((-4.1, -3.1), (4.1, -3.1), (4.1, 3.1), (-4.1, 3.1))], [(x, 0.27, z) for x, z in ((-4.1, -3.1), (4.1, -3.1), (4.1, 3.1), (-4.1, 3.1))],
              [(x, 0.32, z) for x, z in ((-4.07, -3.07), (4.07, -3.07), (4.07, 3.07), (-4.07, 3.07))], [(x, 0.32, z) for x, z in ((-4.0, -3.0), (4.0, -3.0), (4.0, 3.0), (-4.0, 3.0))]], 'WlMortar')
    ST = ('WlStone', 'WlStoneL')
    for fi, (wf, half) in enumerate(FACES):
        sk.f([wf.P(-half, 0.32, 0), wf.P(half, 0.32, 0), wf.P(half, 4.04, 0), wf.P(-half, 4.04, 0)], 'WlMortar', wf.N)
        n = int(round(half)); rows = ([2.0] * n, [1.0] + [2.0] * (n - 1) + [1.0], [2.0] * n)
        for r, widths in enumerate(rows):
            y0 = 0.32 + 1.24 * r + G / 2; y1 = 0.32 + 1.24 * (r + 1) - G / 2; u = -half
            for k, wd in enumerate(widths):
                a = u + G / 2 if k else u - SP; c_ = u + wd - G / 2 if k < len(widths) - 1 else u + wd + SP; u += wd
                col = ST[(r + k + fi) % 2]
                O4 = [(a, y0), (c_, y0), (c_, y1), (a, y1)]; I4 = [(a + CH, y0 + CH), (c_ - CH, y0 + CH), (c_ - CH, y1 - CH), (a + CH, y1 - CH)]
                sk.f([wf.P(u_, y, SP) for u_, y in I4], col, wf.N)
                for i in range(4):
                    j = (i + 1) % 4; out = wf.N * 0.7 + wf.U * ((O4[i][0] + O4[j][0]) / 2 - (a + c_) / 2) + Vector((0, 1, 0)) * ((O4[i][1] + O4[j][1]) / 2 - (y0 + y1) / 2)
                    sk.f([wf.P(O4[i][0], O4[i][1], 0), wf.P(O4[j][0], O4[j][1], 0), wf.P(I4[j][0], I4[j][1], SP), wf.P(I4[i][0], I4[i][1], SP)], col, out)
    sk.done()
    # ---- curb and front step
    cb = b.piece('Curb')
    R4 = lambda hx_, hz_, y: [(-hx_, y, -hz_), (hx_, y, -hz_), (hx_, y, hz_), (-hx_, y, hz_)]
    loft(cb, [R4(4.0, 3.0, 4.04), R4(4.06, 3.06, 4.04), R4(4.1, 3.1, 4.09), R4(4.1, 3.1, 4.55), R4(4.06, 3.06, 4.6)], 'WlStoneL', caps=(None, 'WlStoneL'))
    loft(cb, [[(x, 0.0, z) for x, z in ((-2.4, 3.05), (2.4, 3.05), (2.4, 4.4), (-2.4, 4.4))], [(x, 0.3, z) for x, z in ((-2.4, 3.05), (2.4, 3.05), (2.4, 4.4), (-2.4, 4.4))],
              [(x, 0.35, z) for x, z in ((-2.35, 3.05), (2.35, 3.05), (2.35, 4.35), (-2.35, 4.35))]], 'WlStone', caps=(None, 'WlStoneL'))
    # ---- housing: corner posts with foot collars, plank walls on three sides, front jambs and header
    ps = b.piece('Posts')
    for sx in (-1, 1):
        for sz in (-1, 1):
            post(ps, sx * 3.67, sz * 2.67, 4.6, 8.12, 0.78, 0.78, 'WlWood', side='WlWood', ch=0.06)
            loft(ps, [hring(sx * 3.67, 4.6, sz * 2.67, 0.64, 0.64, 4, math.pi / 4), hring(sx * 3.67, 4.69, sz * 2.67, 0.64, 0.64, 4, math.pi / 4), hring(sx * 3.67, 4.72, sz * 2.67, 0.59, 0.59, 4, math.pi / 4)], 'WlWoodL', caps=(None, 'WlWoodL'))
    hs = b.piece('Housing'); sk = Sk(hs); PL = 0.03
    wood = lambda i: 'WlWood' if i % 3 == 2 else 'WlWoodL'
    siding(sk, WN, board_segs(8, 6.7, 0.035, wood, 'WlDark'), -3.35, 4.6, 8.1, PL)   # runs 0.07 into each post, so no slit shows beside the post chamfer
    siding(sk, WE, board_segs(6, 4.7, 0.035, wood, 'WlDark'), -2.35, 4.6, 8.1, PL)
    siding(sk, WW, board_segs(6, 4.7, 0.035, wood, 'WlDark'), -2.35, 4.6, 8.1, PL)
    RD = -0.55
    for a, c_ in ((-3.35, -2.8), (2.8, 3.35)): panel(sk, WS, a, c_, 4.6, 8.1, 0, PL, 'WlWood', sides='')
    panel(sk, WS, -2.8, 2.8, 7.55, 8.1, 0, PL, 'WlWoodL', sides=''); panel(sk, WS, -2.8, 2.8, 4.6, 4.7, 0, PL, 'WlWood', sides='')
    sk.f([WS.P(-2.8, 4.68, RD), WS.P(-2.8, 4.68, PL), WS.P(-2.8, 7.55, PL), WS.P(-2.8, 7.55, RD)], 'WlWood', (1, 0, 0)); sk.f([WS.P(2.8, 4.68, RD), WS.P(2.8, 4.68, PL), WS.P(2.8, 7.55, PL), WS.P(2.8, 7.55, RD)], 'WlWood', (-1, 0, 0))
    sk.f([WS.P(-2.8, 7.55, RD), WS.P(2.8, 7.55, RD), WS.P(2.8, 7.55, PL), WS.P(-2.8, 7.55, PL)], 'WlWood', (0, -1, 0))
    sk.f([WS.P(-2.8, 4.7, -0.06), WS.P(2.8, 4.7, -0.06), WS.P(2.8, 4.7, PL), WS.P(-2.8, 4.7, PL)], 'WlWood', (0, 1, 0))
    sk.f([WS.P(-2.8, 4.68, -0.06), WS.P(2.8, 4.68, -0.06), WS.P(2.8, 4.7, -0.06), WS.P(-2.8, 4.7, -0.06)], 'WlWood', (0, 0, -1))
    sk.f([WS.P(-2.8, 4.68, RD), WS.P(2.8, 4.68, RD), WS.P(2.8, 7.55, RD), WS.P(-2.8, 7.55, RD)], 'WlDark', (0, 0, 1))
    sk.done()
    wt = b.piece('Water'); sk = Sk(wt)
    sk.f([WS.P(-2.8, 4.68, RD), WS.P(2.8, 4.68, RD), WS.P(2.8, 4.68, -0.06), WS.P(-2.8, 4.68, -0.06)], 'WlWater', (0, 1, 0))
    for u0, u1, d in ((-2.2, -0.9, -0.2), (0.75, 2.3, -0.36)):
        sk.f([WS.P(u0, 4.716, d), WS.P((u0 + u1) / 2, 4.716, d - 0.035), WS.P(u1, 4.716, d), WS.P((u0 + u1) / 2, 4.716, d + 0.035)], 'ShDoor', (0, 1, 0))
    sk.done()
    # ---- spindle with collars and a rope coil, hanging rope, hooped bucket with an arch handle
    AY = 7.10; AZ = 2.72
    sn = b.piece('Spindle')
    xlathe(sn, AY, AZ, [(-2.8, 0.135), (2.8, 0.135)], 8, 'WlWood')
    for x in (-2.5, 2.5): xlathe(sn, AY, AZ, [(x - 0.09, 0.14), (x - 0.07, 0.23), (x + 0.07, 0.23), (x + 0.09, 0.14)], 8, 'WlDark')
    coil = [(-0.33, 0.14)]; cc = []
    for k in range(5):
        x = -0.3 + 0.12 * k; coil += [(x + 0.015, 0.205), (x + 0.105, 0.205), (x + 0.12, 0.165)]; cc += ['RopeS', 'WlStone', 'RopeS']
    coil[-1] = (0.33, 0.14)
    xlathe(sn, AY, AZ, coil, 8, cc)
    rp = b.piece('Rope'); tube8(rp, [(0.0, AY - 0.19, AZ), (0.0, 6.39, AZ)], 0.0525, 'WlStone', sides=6, up=(1, 0, 0), caps=(False, False))
    bk = b.piece('Bucket'); EL = 0.46 / 1.08; BZ = 2.73
    stave = lambda k, i: ('WlWoodL', 'WlWood')[i % 2]
    loft(bk, [hring(0, y, BZ, r, r * EL, 10) for r, y in ((0.43, 4.98), (0.54, 5.92))], stave, caps=('WlDark', None))
    loft(bk, [hring(0, y, BZ, r, r * EL, 10) for r, y in ((0.54, 5.92), (0.49, 5.92))], 'WlWoodL')
    loft(bk, [hring(0, y, BZ, r, (r + 0.05) * EL - 0.05, 10) for r, y in ((0.49, 5.92), (0.47, 5.7))], 'WlWood', caps=('WlDark', None), inward=True)
    for y in (5.2, 5.66):
        r = 0.43 + 0.11 * (y - 4.98) / 0.94
        loft(bk, [hring(0, yy, BZ, rr, rr * EL + (0.012 if k_ in (1, 2) else 0), 10) for k_, (rr, yy) in enumerate(((r - 0.006, y - 0.065), (r + 0.022, y - 0.05), (r + 0.027, y + 0.05), (r + 0.006, y + 0.065)))], 'ShIron')
    tube8(bk, [(0.52 * math.cos(math.pi * k / 7), 5.9 + 0.48 * math.sin(math.pi * k / 7), BZ) for k in range(8)], 0.03, 'ShIronL', sides=4, up=(0, 0, 1))
    # ---- crank on the east side
    ck = b.piece('Crank')
    oprism(ck, (4.0, AY, 0.0), (0, 1, 0), (0, 0, 1), (1, 0, 0), oval(0.29, 0.29, 8, math.pi / 8), 0.075, 'ShIron')
    xlathe(ck, AY, 0.0, [(4.075, 0.095), (4.4, 0.095)], 8, 'ShIronL', caps=(None, 'ShIronL'))
    a15 = math.radians(15); av = Vector((0, math.cos(a15), math.sin(a15))); aw = Vector((0, -math.sin(a15), math.cos(a15)))
    c0 = Vector((4.3, AY, 0.0)); obox(ck, c0 + av * 0.315 + Vector((0.04, 0, 0)), av, aw, (1, 0, 0), 0.83, 0.15, 0.08, 'ShIron')
    g = c0 + av * 0.63
    xlathe(ck, g.y, g.z, [(4.38, 0.06), (4.46, 0.06)], 6, 'ShIronL')
    xlathe(ck, g.y, g.z, [(4.44, 0.1), (4.5, 0.125), (4.95, 0.125), (5.01, 0.1)], 8, 'WlWoodL', caps=('WlWoodL', None))
    xlathe(ck, g.y, g.z, [(5.01, 0.1), (5.05, 0.085)], 8, 'WlDark', caps=(None, 'WlDark'))
    # ---- roof: frieze, boarded gables (a diamond vent in the south one), two steep slopes with four shingle
    # courses each, ridge cap, cream gable fascia and eave trim, corbels under the eaves
    rf = b.piece('Roof'); sk = Sk(rf); FP = 0.08; SL = 2.8 / 4.0; TK = 0.22 / math.cos(math.atan(SL)); Y = Vector((0, 1, 0))
    top = lambda x: 12.85 - SL * abs(x); und = lambda x: top(x) - TK; YE = und(4.0 + FP)
    for wf, half in ((WE, 3.0), (WW, 3.0)): panel(sk, wf, -half - FP, half + FP, 8.1, YE, 0, FP, 'WlWood', sides='b')
    VH = 0.4; VY = 11.0; VENT = (-VH, VH, VY - VH, VY + VH)
    for wf in (WS, WN):
        panel(sk, wf, -4.0 - FP, 4.0 + FP, 8.1, 9.6, 0, FP, 'WlWood', sides='b')
        siding(sk, wf, board_segs(8, 8.0 + 2 * FP, 0.035, lambda i: 'WlWoodL', 'WlDark'), -4.0 - FP, 9.6, 13.0, FP, top=lambda u: und(u), holes=(VENT,) if wf is WS else ())
    D4 = [(0.0, VY - VH), (VH, VY), (0.0, VY + VH), (-VH, VY)]; I4 = [(u * 0.78, VY + (y - VY) * 0.78) for u, y in D4]
    for i, (cu, cy) in enumerate(((VH, VY - VH), (VH, VY + VH), (-VH, VY + VH), (-VH, VY - VH))):
        sk.f([WS.P(cu, cy, FP), WS.P(D4[i][0], D4[i][1], FP), WS.P(D4[(i + 1) % 4][0], D4[(i + 1) % 4][1], FP)], 'WlWoodL', WS.N)
    for i in range(4):
        j = (i + 1) % 4
        sk.f([WS.P(D4[i][0], D4[i][1], FP), WS.P(D4[j][0], D4[j][1], FP), WS.P(I4[j][0], I4[j][1], FP - 0.1), WS.P(I4[i][0], I4[i][1], FP - 0.1)], 'WlWood', WS.N)
    sk.f([WS.P(u, y, FP - 0.1) for u, y in I4], 'WlDark', WS.N)
    ROWS = (0.22, 1.4, 2.55, 3.7, 4.86); ZA = (-3.8, -1.9, 0.0, 1.9, 3.8); ZB_ = (-3.8, -2.85, -0.95, 0.95, 2.85, 3.8)
    for s_ in (-1, 1):
        nrm = Vector((s_ * SL, 1, 0)).normalized(); pt = lambda x, z, off: tuple(Vector((s_ * x, top(x), z)) + nrm * off)
        sk.f([(0, 12.85, -3.8), (0, 12.85, 3.8), (s_ * 4.8, top(4.8), 3.8), (s_ * 4.8, top(4.8), -3.8)], 'ShIronL', nrm)
        sk.f([(0, und(0), -3.8), (0, und(0), 3.8), (s_ * 4.8, und(4.8), 3.8), (s_ * 4.8, und(4.8), -3.8)], 'WlWood', -nrm)
        for row in range(4):
            xa, xb = ROWS[row], ROWS[row + 1]; zs = ZB_ if row % 2 == 0 else ZA; xc = xb - 0.07
            for k in range(len(zs) - 1):
                z0 = zs[k] + 0.02; z1 = zs[k + 1] - 0.02; col = ('Slate', 'WlShingleL')[(k + row + (s_ > 0)) % 2]
                sk.f([pt(xa, z0, 0.035), pt(xa, z1, 0.035), pt(xc, z1, 0.095), pt(xc, z0, 0.095)], col, nrm)
                sk.f([pt(xc, z0, 0.095), pt(xc, z1, 0.095), pt(xb, z1, 0.055), pt(xb, z0, 0.055)], 'WlShingleL' if col == 'Slate' else 'ShCap', nrm + Vector((s_ * 0.5, 0, 0)))
                sk.f([pt(xb, z0, 0.055), pt(xb, z1, 0.055), pt(xb, z1, 0.0), pt(xb, z0, 0.0)], 'ShIronL', (s_, -0.5, 0))
                for zz, sg in ((z0, -1), (z1, 1)):
                    sk.f([pt(xa, zz, 0.035), pt(xc, zz, 0.095), pt(xb, zz, 0.055), pt(xb, zz, 0.0), pt(xa, zz, 0.0)], 'ShIronL', (0, 0, sg))
        ex = s_ * 4.8; yt_ = top(4.9) + 0.03; yb_ = top(4.9) - 0.27
        sk.f([(ex, top(4.8) + 0.03 * 0, -3.8), (ex, top(4.8), 3.8), (ex + s_ * 0.1, yt_, 3.8), (ex + s_ * 0.1, yt_, -3.8)], 'Daisy', (0, 1, 0))
        sk.f([(ex + s_ * 0.1, yt_, -3.8), (ex + s_ * 0.1, yt_, 3.8), (ex + s_ * 0.1, yb_, 3.8), (ex + s_ * 0.1, yb_, -3.8)], 'Daisy', (s_, 0, 0))
        sk.f([(ex, und(4.8), -3.8), (ex, und(4.8), 3.8), (ex + s_ * 0.1, yb_, 3.8), (ex + s_ * 0.1, yb_, -3.8)], 'DaisyS', (0, -1, 0))
        for zf, sg in ((3.8, 1), (-3.8, -1)):
            o = [(s_ * 4.9, top(4.9) + 0.1), (0.0, 12.95), (0.0, 12.55), (s_ * 4.9, top(4.9) - 0.3)]
            sk.f([(x, y, zf + sg * 0.1) for x, y in o], 'Daisy', (0, 0, sg)); sk.f([(x, y, zf) for x, y in o], 'DaisyS', (0, 0, -sg))
            sk.f([(o[0][0], o[0][1], zf), (o[1][0], o[1][1], zf), (o[1][0], o[1][1], zf + sg * 0.1), (o[0][0], o[0][1], zf + sg * 0.1)], 'Daisy', nrm)
            sk.f([(o[3][0], o[3][1], zf), (o[2][0], o[2][1], zf), (o[2][0], o[2][1], zf + sg * 0.1), (o[3][0], o[3][1], zf + sg * 0.1)], 'DaisyS', -nrm)
            sk.f([(o[0][0], o[0][1], zf), (o[3][0], o[3][1], zf), (o[3][0], o[3][1], zf + sg * 0.1), (o[0][0], o[0][1], zf + sg * 0.1)], 'Daisy', (s_, 0, 0))
    for wf in (WE, WW):
        for u in (-2.67, 2.67):
            tri = [(FP, 8.85), (FP, YE - 0.01), (0.64, und(4.64))]
            for uu, sg in ((u - 0.08, -1), (u + 0.08, 1)): sk.f([wf.P(uu, y, d) for d, y in tri], 'WlWoodL', wf.U * sg)
            sk.f([wf.P(u - 0.08, 8.85, FP), wf.P(u + 0.08, 8.85, FP), wf.P(u + 0.08, und(4.64), 0.64), wf.P(u - 0.08, und(4.64), 0.64)], 'WlWood', wf.N * 0.6 - Y)
    sk.done()
    pg = b.piece('Pegs'); sk = Sk(pg)
    for wf in (WS, WN):
        for u in (-3.67, 3.67):
            for y in (5.05, 7.75): ppoly(sk, wf, [(u + 0.07 * math.cos(math.pi * j / 3), y + 0.07 * math.sin(math.pi * j / 3)) for j in range(6)], 0.06, 0.1, 'WlDark')
    sk.done()
    lathe2(rp, 0.0, AZ, [(0.06, 6.38), (0.085, 6.41), (0.085, 6.47), (0.06, 6.5)], 6, 'RopeS')
    RC = [(-0.25, 13.0 - 0.25 * SL - 0.13), (-0.25, 13.0 - 0.25 * SL), (0.0, 13.0), (0.25, 13.0 - 0.25 * SL), (0.25, 13.0 - 0.25 * SL - 0.13)]
    loft(rf, [[(x, y, z) for x, y in RC] + [(0.0, 12.78, z)] for z in (-3.92, 3.92)], 'ShIronL', caps=('ShIronL', 'ShIronL'))
    # ---- lantern hardware: plate on the front-right post, hook, loop, hood, cage bars, lower plate
    ln = b.piece('Lantern'); LX, LZ = 3.2, 3.7; ZB = 3.1
    oprism(ln, (3.67, 7.6, 3.06), (1, 0, 0), (0, 1, 0), (0, 0, 1), [(-0.14, -0.2), (0.14, -0.2), (0.14, 0.2), (-0.14, 0.2)], 0.05, 'ShIron')
    tube8(ln, [(3.67, 7.6, 3.1), (3.64, 7.86, 3.24), (3.54, 8.0, 3.42), (3.4, 8.04, 3.58), (3.27, 7.99, 3.68), (3.2, 7.9, 3.7), (3.2, 7.84, 3.7)], 0.05, 'ShIron', sides=6, up=(1, 0, -1))
    tube_loop(ln, [(LX, 7.73 + 0.105 * math.cos(2 * math.pi * k / 8), LZ + 0.105 * math.sin(2 * math.pi * k / 8)) for k in range(8)], 0.028, 'ShIronL', sides=4, up=(1, 0, 0))
    hb = [(LX - 0.85, 7.32, ZB), (LX + 0.85, 7.32, ZB), (LX + 0.85, 7.32, LZ + 0.85), (LX - 0.85, 7.32, LZ + 0.85)]; ht = [(LX - 0.14, 7.64, LZ - 0.14), (LX + 0.14, 7.64, LZ - 0.14), (LX + 0.14, 7.64, LZ + 0.14), (LX - 0.14, 7.64, LZ + 0.14)]
    loft(ln, [hb, ht], 'ShIron', caps=(None, 'ShIron'))
    loft(ln, [[(x, y - 0.0, z) for x, y, z in hb], [(x, y - 0.04, z) for x, y, z in ht]], 'ShIronL', inward=True)
    sk = Sk(ln)
    for sx in (-1, 1):
        for sz, yt_ in ((-1, 7.35), (1, 7.44)):
            x, z = LX + sx * 0.55, LZ + sz * 0.55; bx(sk, (x - 0.0325, 5.85, z - 0.0325), (x + 0.0325, yt_, z + 0.0325), 'ShIron', faces='xXzZ')
    bx(sk, (LX - 0.8, 5.75, ZB), (LX + 0.8, 5.85, LZ + 0.8), 'ShIronL', faces='xXyYzZ')
    sk.done()
    b.forbid('Bucket', 'Housing'); b.forbid('Bucket', 'Water'); b.forbid('Bucket', 'Spindle'); b.forbid('Spindle', 'Housing'); b.forbid('Lantern', 'Posts'); b.forbid('Lantern', 'Roof')
    b.forbid('Crank', 'Roof'); b.forbid('Lantern', 'Curb'); b.forbid('Rope', 'Housing')
    def stage():
        p = Piece('stage'); p.blob(0.7, 0.7, 0.7, LX, 6.6, LZ, color='Butter'); return [p]
    b.stage = stage; b.floor_y = 0.0
    return b

# =============================================================== set 09: swing seat, bin store, patio bench, tree ring bench
# Four more props that each hide a solid cover box which goes invisible. Same method as set 08: built in map axes
# around the box, pivot = the box's bottom centre, every box face a player can see covered. Layers in different
# colours are never closer than 0.03 (no flicker), and no strip ends flush with a face of another colour.
for _n, _h in (('N9Post', '7E8CB8'), ('N9Cream', 'FFF7EC'), ('N9Tan', 'DDBFA5'), ('N9Wood', 'C49A78'), ('N9Dark', '876448'),
               ('N9Lilac', 'B49AE6'), ('N9Iron', '405572'), ('N9Soil', '75492F'), ('N9Petal', 'EE9AC0')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

class PF:
    """A plane with free axes: P(u, v, d) = u along U, v along V, d out along N (siding() runs its boards along U)."""
    def __init__(self, o, U, V, N): self.o = Vector(o); self.U = Vector(U); self.V = Vector(V); self.N = Vector(N)
    def P(self, u, v, d): w = self.o + self.U * u + self.V * v + self.N * d; return (w.x, w.y, w.z)

def rbox(p, c, U, W, N, su, sw, sn, ch, col, caps=(True, True), ends=True):
    """A box with cut edges: su along U, sw along W, sn along N, centred on c. caps = (low N, high N)."""
    c = Vector(c); U = Vector(U); W = Vector(W); N = Vector(N)
    rg = lambda k, n: [tuple(c + U * a + W * b_ + N * n) for a, b_ in rect8(su / 2 - k, sw / 2 - k, ch)]
    rings = [rg(ch, -sn / 2), rg(0, -sn / 2 + ch), rg(0, sn / 2 - ch), rg(ch, sn / 2)] if ends else [rg(0, -sn / 2), rg(0, sn / 2)]
    loft(p, rings, col, caps=(col if caps[0] else None, col if caps[1] else None))

def cb(p, lo, hi, col, ch=0.035, caps=(True, True), ends=True):
    """rbox between two corners, standing upright."""
    rbox(p, [(lo[i] + hi[i]) / 2 for i in range(3)], (1, 0, 0), (0, 0, 1), (0, 1, 0), hi[0] - lo[0], hi[2] - lo[2], hi[1] - lo[1], ch, col, caps=caps, ends=ends)

def piping(p, c, U, W, N, su, sw, n0, n1, ch, col, out=0.035):
    """A raised band round a cushion between n0 and n1 along N."""
    c = Vector(c); U = Vector(U); W = Vector(W); N = Vector(N)
    rg = lambda k, n: [tuple(c + U * a + W * b_ + N * n) for a, b_ in rect8(su / 2 + k, sw / 2 + k, ch + k * 0.4)]
    loft(p, [rg(-0.02, n0), rg(out, n0), rg(out, n1), rg(-0.02, n1)], col)

def hexpts(u, y, r): return [(u + r * math.cos(math.pi * j / 3), y + r * math.sin(math.pi * j / 3)) for j in range(6)]

def chain_link(sk, c, H, T, L=0.5, wd=0.24, t=0.065, th=0.06, col='N9Iron'):
    """One long chain link as a flat frame: L tall, wd wide along H, th thick along T."""
    c = Vector(c); H = Vector(H); T = Vector(T); Y = Vector((0, 1, 0))
    P = lambda h, y, d: tuple(c + H * h + Y * y + T * d)
    O = [(-wd / 2, -L / 2), (wd / 2, -L / 2), (wd / 2, L / 2), (-wd / 2, L / 2)]; I = [(-wd / 2 + t, -L / 2 + t), (wd / 2 - t, -L / 2 + t), (wd / 2 - t, L / 2 - t), (-wd / 2 + t, L / 2 - t)]
    for i in range(4):
        j = (i + 1) % 4; mid = H * ((O[i][0] + O[j][0]) / 2) + Y * ((O[i][1] + O[j][1]) / 2)
        for d, out in ((th / 2, T), (-th / 2, -T)): sk.f([P(*O[i], d), P(*O[j], d), P(*I[j], d), P(*I[i], d)], col, out)
        sk.f([P(*O[i], -th / 2), P(*O[j], -th / 2), P(*O[j], th / 2), P(*O[i], th / 2)], col, mid)
        sk.f([P(*I[i], -th / 2), P(*I[j], -th / 2), P(*I[j], th / 2), P(*I[i], th / 2)], col, -mid)

def s9_check(b, lo, hi, bands=()):
    """Notes for the report. cover: for each visible face of the cover box (lo, hi), the first outward-facing
    surface met from 0.3 inside the box, as its distance proud of the face. close: pairs of same-facing faces in
    different colours closer than 0.03 over each other. bounds: the mesh's extent, whole and per height band."""
    from mathutils.bvhtree import BVHTree
    bm = bmesh.new(); bm.faces.layers.int.new('col'); bm.faces.layers.int.new('sm')
    for p in b.pieces.values():
        me = bpy.data.meshes.new('t'); p.bm.to_mesh(me); bm.from_mesh(me); bpy.data.meshes.remove(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:]); bm.faces.ensure_lookup_table(); bm.normal_update(); cl = bm.faces.layers.int['col']
    tree = BVHTree.FromBMesh(bm); R = lambda v: (round(v.x, 3), round(v.z, 3), round(-v.y, 3))
    cover = {}
    for name, ax, sg in (('west', 0, -1), ('east', 0, 1), ('north', 2, -1), ('south', 2, 1), ('top', 1, 1)):
        o1, o2 = [k for k in range(3) if k != ax]; n = [0, 0, 0]; n[ax] = sg; d = Vector(B(n)); vals = []; miss = 0; worst = None
        steps = lambda a, c_: [a + 0.05 + (c_ - a - 0.1) * i / max(1, round((c_ - a) / 0.2)) for i in range(max(1, round((c_ - a) / 0.2)) + 1)]
        for a in steps(lo[o1], hi[o1]):
            for c_ in steps(lo[o2], hi[o2]):
                q = [0, 0, 0]; q[ax] = hi[ax] if sg > 0 else lo[ax]; q[o1] = a; q[o2] = c_
                o = Vector(B(q)) - d * 0.3; t0 = 0.0; got = None
                for _ in range(16):
                    loc, nrm, idx, dist = tree.ray_cast(o + d * t0, d, 8.0)
                    if loc is None: break
                    if nrm.dot(d) > 0.05: got = t0 + dist - 0.3; break
                    t0 += dist + 1e-4
                if got is None: miss += 1; worst = worst or [round(v, 2) for v in q]
                else: vals.append(got)
        cover[name] = {'samples': len(vals) + miss, 'open': miss, 'min': round(min(vals), 3), 'max': round(max(vals), 3),
                       'share_0.02_to_0.35': round(sum(1 for v in vals if 0.0199 <= v <= 0.3501) / max(1, len(vals)), 3),
                       'recessed_more_than_0.3': sum(1 for v in vals if v < -0.3001), 'under_0.02': sum(1 for v in vals if v < 0.0199)}
        if worst: cover[name]['first_open_at'] = worst
    close = {}
    for f in bm.faces:
        if f.calc_area() < 1e-5: continue
        n = f.normal; cen = f.calc_center_median()
        for p0 in [cen] + [cen.lerp(v.co, 0.8) for v in f.verts]:
            o = p0 + n * 1e-3; t0 = 0.0
            for _ in range(8):
                if 0.031 - t0 <= 0: break
                loc, nrm, idx, dist = tree.ray_cast(o - n * t0, -n, 0.031 - t0)
                if loc is None: break
                t0 += dist + 1e-5
                if idx == f.index: continue
                g = bm.faces[idx]
                if nrm.dot(n) > 0.98 and g[cl] != f[cl]:
                    k = K.NAMES[f[cl]] + ' over ' + K.NAMES[g[cl]]; e = close.setdefault(k, {'n': 0, 'at': R(p0), 'gap': round(t0 - 1e-3, 4)}); e['n'] += 1
    def ext(y0, y1):
        vs = [R(v.co) for v in bm.verts if y0 - 1e-6 <= v.co.z <= y1 + 1e-6]
        return [[min(v[i] for v in vs) for i in range(3)], [max(v[i] for v in vs) for i in range(3)]] if vs else None
    b.notes['cover'] = cover; b.notes['close'] = close; b.notes['bounds'] = {'all': ext(-1e9, 1e9), **{nm: ext(a, c_) for nm, a, c_ in bands}}
    bm.free()

def swing_seat():
    """Garden swing seat over cover box 10 x 9 x 4 (map x -35..-25, z -25..-21), pivot (-30, 0, -23), facing north.
    Cream board walls on the four box faces, four posts on feet, a storage base with three framed panels, a seat
    platform and cushions in front of the north wall, armrests, two chains from a front beam and a striped canopy
    with a scalloped valance."""
    b = Build('GrandmasBackyardSwingSeat', front_az=-24.0, detail=((0.0, 3.4, -3.0), 3.0)); b.detail2 = ((4.4, 6.4, -3.0), 2.6); b.top_shot = True
    b.eyes = [('front10', (2.0, 5.5, -13.4), (0, 4.6, -2.5)), ('front30', (-13.0, 5.5, -30.5), (0, 4.6, 0)), ('back10', (-2.0, 5.5, 12.2), (0, 4.6, 2)),
              ('back30', (14.0, 5.5, 29.0), (0, 4.6, 0)), ('side10', (15.2, 5.5, -3.4), (5, 4.6, -1))]
    WN = WF((0, 0, -2), (1, 0, 0), (0, 0, -1)); WS = WF((0, 0, 2), (1, 0, 0), (0, 0, 1)); WE = WF((5, 0, 0), (0, 0, 1), (1, 0, 0)); WW = WF((-5, 0, 0), (0, 0, 1), (-1, 0, 0))
    YU = 9.02; X = Vector((1, 0, 0)); Y = Vector((0, 1, 0)); Z = Vector((0, 0, 1))
    wl = b.piece('Walls'); sk = Sk(wl)
    siding(sk, WN, board_segs(10, 10.1, 0.035, 'N9Cream', 'N9Tan'), -5.05, 0.0, YU, 0.05)
    siding(sk, WS, board_segs(10, 9.14, 0.035, 'N9Cream', 'N9Tan'), -4.57, 0.0, YU, 0.05)      # runs 0.07 into the back posts
    for wf in (WE, WW): siding(sk, wf, board_segs(5, 3.62, 0.035, 'N9Cream', 'N9Tan'), -2.05, 0.0, YU, 0.05)
    for sx in (-1, 1):                                                                          # gussets under the canopy
        wf = WF((sx * 4.91, 0, 0), (0, 0, 1), (sx, 0, 0)); tri = [(-2.7, 8.17), (-2.05, YU), (-2.7, YU)]
        ppoly(sk, wf, tri, -0.12, 0.0, 'N9Cream'); sk.f([wf.P(u, y, -0.12) for u, y in tri], 'N9Cream', -wf.N)
    sk.done()
    ps = b.piece('Posts')
    for sx in (-1, 1):
        for zc, zf in ((-3.05, -3.04), (1.85, 1.74)):
            post(ps, sx * 4.85, zc, 0.0, 9.1, 0.7, 0.7, 'N9Post', ch=0.045)
            post(ps, sx * 4.74, zf, 0.0, 0.8, 0.92, 0.92, 'N9Post', ch=0.07)
    rbox(ps, (0, 8.1, -2.95), Y, Z, X, 0.4, 0.4, 9.0, 0.04, 'N9Post', caps=(False, False), ends=False)
    # ---- storage base, kick, seat platform
    bs = b.piece('Base'); sk = Sk(bs); WB = WF((0, 0, -3.405), (1, 0, 0), (0, 0, -1))   # frames stop 0.04 behind the feet's front faces
    sk.f([WB.P(-4.5, 0.3, 0), WB.P(4.5, 0.3, 0), WB.P(4.5, 2.15, 0), WB.P(-4.5, 2.15, 0)], 'N9Wood', WB.N)
    for i in range(3): frame(sk, WB, -4.5 + 3 * i, -1.5 + 3 * i, 0.3, 2.15, 0.22, 0.055, 'N9Tan')
    sk.f([WB.P(-4.5, 0, -0.045), WB.P(4.5, 0, -0.045), WB.P(4.5, 0.3, -0.045), WB.P(-4.5, 0.3, -0.045)], 'N9Dark', WB.N)
    sk.f([WB.P(-4.5, 0.3, -0.045), WB.P(4.5, 0.3, -0.045), WB.P(4.5, 0.3, 0), WB.P(-4.5, 0.3, 0)], 'N9Dark', (0, -1, 0))
    for sx in (-1, 1): sk.f([(sx * 4.5, 0, -3.405), (sx * 4.5, 0, -2.05), (sx * 4.5, 2.15, -2.05), (sx * 4.5, 2.15, -3.405)], 'N9Wood', (sx, 0, 0))
    sk.done()
    cb(bs, (-4.5, 2.15, -3.5), (4.5, 2.30, -2.05), 'N9Wood', ch=0.03, caps=(False, True))
    # ---- cushions
    cu = b.piece('Cushions')
    rbox(cu, (0, 2.55, -2.775), X, Z, Y, 7.7, 1.35, 0.5, 0.10, 'N9Lilac', caps=(False, True))
    piping(cu, (0, 2.55, -2.775), X, Z, Y, 7.7, 1.35, 0.105, 0.15, 0.10, 'N9Cream')
    th = math.radians(8); UP = Vector((0, math.cos(th), math.sin(th))); NT = Vector((0, -math.sin(th), math.cos(th)))
    for xc, col in ((-2.6, 'N9Lilac'), (0.0, 'N9Cream'), (2.6, 'N9Lilac')):
        c = (xc, 3.947, -2.418)
        rbox(cu, c, X, UP, NT, 2.48, 2.3, 0.40, 0.10, col, caps=(True, False))
        if col == 'N9Lilac': piping(cu, c, X, UP, NT, 2.48, 2.3, -0.10, -0.055, 0.10, 'N9Cream')
    # ---- armrests and chains
    ar = b.piece('Arms'); ch_ = b.piece('Chains'); sk = Sk(ch_)
    for sx in (-1, 1):
        x = sx * 4.25
        cb(ar, (x - 0.2, 3.6, -3.5), (x + 0.2, 3.8, -2.05), 'N9Tan', ch=0.03)
        for zc in (-3.3, -2.3): cb(ar, (x - 0.15, 2.3, zc - 0.15), (x + 0.15, 3.6, zc + 0.15), 'N9Tan', caps=(False, False), ends=False)
        for i in range(11): chain_link(sk, (x, 7.93 - 0.25 - 0.366 * i, -2.9), X if i % 2 == 0 else Z, Z if i % 2 == 0 else X)
    sk.done()
    b.notes['chain'] = {'top': 7.93, 'beam_underside': 7.9, 'bottom': round(7.93 - 0.5 - 3.66, 3), 'armrest_top': 3.8}
    # ---- canopy and valance
    cn = b.piece('Canopy'); sk = Sk(cn); XS = [-5.65 + 11.3 * i / 7 for i in range(8)]; ZN, ZS = -3.5, 2.75
    yt = lambda x: 9.2 + 0.3 * (1 - (x / 5.65) ** 2); stripe = lambda i: 'N9Lilac' if i % 2 == 0 else 'N9Cream'
    for i in range(7):
        x0, x1 = XS[i], XS[i + 1]; col = stripe(i)
        sk.f([(x0, yt(x0), ZN), (x1, yt(x1), ZN), (x1, yt(x1), ZS), (x0, yt(x0), ZS)], col, (0, 1, 0))
        for z, sg in ((ZN, -1), (ZS, 1)): sk.f([(x0, YU, z), (x1, YU, z), (x1, yt(x1), z), (x0, yt(x0), z)], col, (0, 0, sg))
    for sx in (-1, 1): sk.f([(sx * 5.65, YU, ZN), (sx * 5.65, YU, ZS), (sx * 5.65, yt(5.65), ZS), (sx * 5.65, yt(5.65), ZN)], 'N9Lilac', (sx, 0, 0))
    sk.f([(-5.65, YU, ZN), (5.65, YU, ZN), (5.65, YU, ZS), (-5.65, YU, ZS)], 'N9Cream', (0, -1, 0))
    sk.done()
    vl = b.piece('Valance'); sk = Sk(vl)
    def scallop(wf, u0, u1, col):
        w = u1 - u0; pts = [(u0, YU), (u1, YU), (u1, 8.66)] + [(u1 - w * t / 6, 8.66 - 0.38 * math.sin(math.pi * t / 6)) for t in range(1, 6)] + [(u0, 8.66)]
        q = [wf.P(u, y, 0) for u, y in pts]; sk.f(q, col, wf.N); sk.f(q, col, -wf.N)
    for i in range(7):
        scallop(WF((0, 0, ZN), (1, 0, 0), (0, 0, -1)), XS[i], XS[i + 1], stripe(i)); scallop(WF((0, 0, ZS), (1, 0, 0), (0, 0, 1)), XS[i], XS[i + 1], stripe(i))
    for sx in (-1, 1):
        for i in range(4): scallop(WF((sx * 5.65, 0, 0), (0, 0, 1), (sx, 0, 0)), ZN + 6.25 * i / 4, ZN + 6.25 * (i + 1) / 4, 'N9Lilac')
    sk.done()
    b.forbid('Chains', 'Cushions'); b.forbid('Valance', 'Posts'); b.forbid('Chains', 'Base'); b.forbid('Cushions', 'Arms')
    b.floor_y = 0.0
    s9_check(b, (-5, 0, -2), (5, 9, 2), bands=(('below_y7', -1, 7.0), ('above_y8', 8.0, 99)))
    return b

def bin_store():
    """Wheelie-bin store over cover box 16 x 9 x 3 (map x 28..44, z -28..-25), pivot (36, 0, -26.5), front = south.
    Four cream uprights, three louvred doors with strap hinges and pull latches, a kickboard, three sloping lids
    with recessed grips, a boarded back and boarded, trimmed ends."""
    b = Build('GrandmasBackyardBinStore', front_az=158.0, detail=((0.0, 4.6, 1.7), 3.3)); b.detail2 = ((-5.3, 8.7, 1.0), 2.8); b.top_shot = True
    b.eyes = [('front10', (2.0, 5.5, 11.8), (0, 4.4, 1.5)), ('front30', (-14.0, 5.5, 29.0), (0, 4.4, 0)), ('back10', (-2.0, 5.5, -11.8), (0, 4.4, -1.5)),
              ('back30', (14.0, 5.5, -29.0), (0, 4.4, 0)), ('end10', (18.2, 5.5, 3.0), (8, 4.4, 0))]
    WS = WF((0, 0, 1.5), (1, 0, 0), (0, 0, 1)); YP = 9.03
    up = b.piece('Uprights')
    for x in (-2.65, 2.65): post(up, x, 0.0, 0.0, YP, 0.5, 3.6, 'N9Cream', ch=0.035)
    for sx in (-1, 1):
        post(up, sx * 7.875, 0.0, 0.0, YP, 0.35, 3.6, 'N9Cream', ch=0.035)
        wf = WF((sx * 8.05, 0, 0), (0, 0, 1), (sx, 0, 0)); sk = Sk(up)
        frame(sk, wf, -1.8, 1.8, 0.0, YP, 0.32, 0.15, 'N9Cream', d0=0.0, din=0.07)
        siding(sk, wf, board_segs(5, 2.96, 0.035, 'N9Wood', 'N9Dark'), -1.48, 0.32, YP - 0.32, 0.07)
        sk.done()
    dr = b.piece('Doors'); hw = b.piece('Hardware'); NL = 7; pitch = (8.18 - 0.77) / NL; LR = -0.10   # louvre top edges sit 0.22 behind the door face
    for xc in (-5.3, 0.0, 5.3):
        sk = Sk(dr)
        frame(sk, WS, xc - 2.4, xc + 2.4, 0.5, 8.45, 0.27, 0.12, 'N9Wood', d0=0.06, din=LR)
        for j in range(NL):
            y0 = 0.77 + j * pitch; y1 = y0 + pitch; a, c_ = xc - 2.13, xc + 2.13
            sk.f([WS.P(a, y0, 0.12), WS.P(c_, y0, 0.12), WS.P(c_, y1, LR), WS.P(a, y1, LR)], 'N9Tan', (0, 0.2, 1))
            if j: sk.f([WS.P(a, y0, LR), WS.P(c_, y0, LR), WS.P(c_, y0, 0.12), WS.P(a, y0, 0.12)], 'N9Dark', (0, -1, 0))
        sk.done()
        sk = Sk(hw); ue = xc - 2.4
        for y in (6.9, 2.05):
            ppoly(sk, WS, [(ue + 0.03, y - 0.16), (ue + 0.86, y - 0.075), (ue + 0.86, y + 0.075), (ue + 0.03, y + 0.16)], 0.12, 0.195, 'N9Iron')
            for du in (0.2, 0.56): ppoly(sk, WS, hexpts(ue + du, y, 0.06), 0.195, 0.235, 'N9Post')
        ul = xc + 2.4 - 0.19
        panel(sk, WS, ul - 0.16, ul + 0.16, 4.16, 4.84, 0.12, 0.165, 'N9Iron')
        sk.done()
        tube8(hw, [WS.P(ul, 4.3, 0.15), WS.P(ul, 4.33, 0.3), WS.P(ul, 4.67, 0.3), WS.P(ul, 4.7, 0.15)], 0.04, 'N9Iron', sides=4, up=(1, 0, 0))
    sk = Sk(dr)
    sk.f([WS.P(-7.7, 8.45, 0.07), WS.P(7.7, 8.45, 0.07), WS.P(7.7, 9.0, 0.07), WS.P(-7.7, 9.0, 0.07)], 'N9Cream', WS.N)
    sk.f([WS.P(-7.7, 0, 0.06), WS.P(7.7, 0, 0.06), WS.P(7.7, 0.5, 0.06), WS.P(-7.7, 0.5, 0.06)], 'N9Dark', WS.N)
    sk.done()
    # ---- back: five horizontal boards between the uprights, kick
    bk = b.piece('Back'); sk = Sk(bk); WNh = PF((0, 0, -1.5), (0, 1, 0), (1, 0, 0), (0, 0, -1))
    siding(sk, WNh, board_segs(5, 8.5, 0.04, 'N9Wood', 'N9Dark'), 0.5, -7.7, 7.7, 0.09)
    sk.f([(-7.7, 0, -1.54), (7.7, 0, -1.54), (7.7, 0.5, -1.54), (-7.7, 0.5, -1.54)], 'N9Dark', (0, 0, -1))
    sk.f([(-7.7, 0.5, -1.59), (7.7, 0.5, -1.59), (7.7, 0.5, -1.54), (-7.7, 0.5, -1.54)], 'N9Dark', (0, -1, 0))
    sk.done()
    # ---- lids: three wedges sloping to the front, front lip, recessed grip
    ld = b.piece('Lids'); sk = Sk(ld); ZB, ZF, ZL = -1.8, 1.855, 1.9; yl = lambda z: 9.48 - 0.36 * (z - ZB) / 3.7
    for xc in (-5.3, 0.0, 5.3):
        x0, x1 = xc - 2.6, xc + 2.6; g0, g1, h0, h1 = xc - 0.525, xc + 0.525, 1.05, 1.53; T = lambda x, z, d=0.0: (x, yl(z) - d, z)
        for q in ([(x0, ZB), (x1, ZB), (x1, h0), (x0, h0)], [(x0, h1), (x1, h1), (x1, ZF), (x0, ZF)], [(x0, h0), (g0, h0), (g0, h1), (x0, h1)], [(g1, h0), (x1, h0), (x1, h1), (g1, h1)]):
            sk.f([T(x, z) for x, z in q], 'N9Post', (0, 1, 0))
        sk.f([T(g0, h0, 0.06), T(g1, h0, 0.06), T(g1, h1, 0.06), T(g0, h1, 0.06)], 'N9Iron', (0, 1, 0))
        for (xa, za), (xb, zb), out in (((g0, h0), (g1, h0), (0, 0, 1)), ((g0, h1), (g1, h1), (0, 0, -1)), ((g0, h0), (g0, h1), (1, 0, 0)), ((g1, h0), (g1, h1), (-1, 0, 0))):
            sk.f([T(xa, za, 0.06), T(xb, zb, 0.06), T(xb, zb), T(xa, za)], 'N9Iron', out)
        sk.f([T(x0, ZF), T(x1, ZF), (x1, 9.08, ZL), (x0, 9.08, ZL)], 'N9Post', (0, 1, 1))
        sk.f([(x0, 8.94, ZL), (x1, 8.94, ZL), (x1, 9.08, ZL), (x0, 9.08, ZL)], 'N9Post', (0, 0, 1))
        sk.f([(x0, 8.94, 1.55), (x1, 8.94, 1.55), (x1, 8.94, ZL), (x0, 8.94, ZL)], 'N9Post', (0, -1, 0))
        sk.f([(x0, 9.0, ZB), (x1, 9.0, ZB), (x1, 9.48, ZB), (x0, 9.48, ZB)], 'N9Post', (0, 0, -1))
        sk.f([(x0, 9.0, ZB), (x1, 9.0, ZB), (x1, 9.0, -1.5), (x0, 9.0, -1.5)], 'N9Post', (0, -1, 0))
        for x, sg in ((x0, -1), (x1, 1)):
            sk.f([(x, 9.0, ZB), (x, 9.0, ZL), (x, 9.08, ZL), T(x, ZF), (x, 9.48, ZB)], 'N9Post', (sg, 0, 0))
            sk.f([(x, 8.94, 1.55), (x, 8.94, ZL), (x, 9.0, ZL), (x, 9.0, 1.55)], 'N9Post', (sg, 0, 0))
    sk.done()
    b.forbid('Hardware', 'Lids'); b.forbid('Hardware', 'Uprights')
    b.floor_y = 0.0
    s9_check(b, (-8, 0, -1.5), (8, 9, 1.5))
    return b

def dent_cushion(p, cx, cz, su, sw, y0, y1, ch, col, dents, dw=0.34, dd=0.28, depth=0.045):
    """A seat cushion with cut edges and shallow tuft dents in its top (moved vertices, no buttons)."""
    hu, hd = su / 2, sw / 2; xs = sorted(x for d in dents for x in (d - dw / 2, d + dw / 2))
    def ring(k, y):
        a, b_ = hu - k, hd - k
        pts = [(-a + ch, -b_)] + [(x, -b_) for x in xs] + [(a - ch, -b_), (a, -b_ + ch), (a, b_ - ch), (a - ch, b_)] + [(x, b_) for x in reversed(xs)] + [(-a + ch, b_), (-a, b_ - ch), (-a, -b_ + ch)]
        return [(cx + u, y, cz + w) for u, w in pts]
    loft(p, [ring(0, y0), ring(0, y1 - ch), ring(ch, y1)], col)
    sk = Sk(p); a, b_ = hu - ch, hd - ch; up = (0, 1, 0); P = lambda u, w, dy=0.0: (cx + u, y1 - dy, cz + w)
    for sg in (-1, 1): sk.f([P(sg * a, -b_ + ch), P(sg * (a - ch), -b_), P(sg * (a - ch), b_), P(sg * a, b_ - ch)], col, up)
    cuts = [-a + ch] + xs + [a - ch]
    for i in range(len(cuts) - 1):
        u0, u1 = cuts[i], cuts[i + 1]
        if i % 2 == 0: sk.f([P(u0, -b_), P(u1, -b_), P(u1, b_), P(u0, b_)], col, up); continue
        sk.f([P(u0, -b_), P(u1, -b_), P(u1, -dd / 2), P(u0, -dd / 2)], col, up); sk.f([P(u0, dd / 2), P(u1, dd / 2), P(u1, b_), P(u0, b_)], col, up)
        O = [(u0, -dd / 2), (u1, -dd / 2), (u1, dd / 2), (u0, dd / 2)]; I = [(u0 + 0.09, -dd / 2 + 0.08), (u1 - 0.09, -dd / 2 + 0.08), (u1 - 0.09, dd / 2 - 0.08), (u0 + 0.09, dd / 2 - 0.08)]
        sk.f([P(u, w, depth) for u, w in I], col, up)
        for k in range(4): j = (k + 1) % 4; sk.f([P(*O[k]), P(*O[j]), P(*I[j], depth), P(*I[k], depth)], col, up)
    sk.done()

def patio_bench():
    """Patio storage bench over cover box 8 x 3 x 3 (map x 36..44, z -44..-41), pivot (40, 0, -42.5), front = south.
    A chest with corner posts, framed panels on all four sides, a dark plinth, a lid, a tufted cushion with piping
    and front hardware (two plates, a bail pull)."""
    b = Build('GrandmasBackyardPatioBench', front_az=158.0, detail=((0.0, 2.4, 1.6), 2.2)); b.detail2 = ((-1.8, 3.2, 0.0), 1.8); b.top_shot = True
    b.eyes = [('front10', (1.5, 5.5, 10.6), (0, 1.8, 1.5)), ('front30', (-10.0, 5.5, 28.0), (0, 1.8, 0)), ('back10', (-1.5, 5.5, -10.6), (0, 1.8, -1.5)), ('back30', (10.0, 5.5, -28.0), (0, 1.8, 0))]
    X = Vector((1, 0, 0)); Y = Vector((0, 1, 0)); Z = Vector((0, 0, 1)); YL = 2.78; DB, DF, DP = 0.03, 0.085, 0.10
    WS = WF((0, 0, 1.5), (1, 0, 0), (0, 0, 1)); WN = WF((0, 0, -1.5), (1, 0, 0), (0, 0, -1)); WE = WF((4, 0, 0), (0, 0, 1), (1, 0, 0)); WW = WF((-4, 0, 0), (0, 0, 1), (-1, 0, 0))
    bd = b.piece('Body'); sk = Sk(bd)
    for wf, half, nfr in ((WS, 4.0, 3), (WN, 4.0, 2), (WE, 1.5, 1), (WW, 1.5, 1)):
        hs = half + DP - 0.34; hb = half - 0.1
        if wf is WS:                                                       # two boards with one seam across the front
            siding(sk, PF(wf.o, (0, 1, 0), wf.U, wf.N), board_segs(2, YL - 0.28, 0.035, 'N9Wood', 'N9Dark'), 0.28, -hb, hb, DB)
        else: sk.f([wf.P(-hb, 0.28, DB), wf.P(hb, 0.28, DB), wf.P(hb, YL, DB), wf.P(-hb, YL, DB)], 'N9Wood', wf.N)
        sk.f([wf.P(-hb, 0, -0.02), wf.P(hb, 0, -0.02), wf.P(hb, 0.28, -0.02), wf.P(-hb, 0.28, -0.02)], 'N9Dark', wf.N)
        sk.f([wf.P(-hb, 0.28, -0.02), wf.P(hb, 0.28, -0.02), wf.P(hb, 0.28, DB), wf.P(-hb, 0.28, DB)], 'N9Dark', (0, -1, 0))
        for i in range(nfr): frame(sk, wf, -hs + 2 * hs * i / nfr, -hs + 2 * hs * (i + 1) / nfr, 0.28, YL, 0.18, DF, 'N9Tan', d0=DB, wt=0.3)
    sk.done()
    for sx in (-1, 1):
        for sz in (-1, 1): post(bd, sx * (4 + DP - 0.17), sz * (1.5 + DP - 0.17), 0.0, YL, 0.34, 0.34, 'N9Tan', ch=0.035)
    ld = b.piece('Lid'); rbox(ld, (0, 2.90, 0), X, Z, Y, 8.3, 3.2, 0.24, 0.035, 'N9Tan')
    cu = b.piece('Cushion'); dent_cushion(cu, 0.0, 0.0, 7.95, 2.95, 3.02, 3.44, 0.10, 'N9Lilac', (-1.8, 1.8))
    piping(cu, (0, 3.23, 0), X, Z, Y, 7.95, 2.95, 0.065, 0.11, 0.10, 'N9Cream')
    hw = b.piece('Hardware'); sk = Sk(hw); hs = 4 + DP - 0.34
    for u in (-hs / 3, hs / 3):
        panel(sk, WS, u - 0.31, u + 0.31, 2.52, 2.74, DF, 0.115, 'N9Iron')
        for du in (-0.19, 0.19): ppoly(sk, WS, hexpts(u + du, 2.63, 0.0525), 0.115, 0.15, 'N9Post')
    for u in (-0.36, 0.36): panel(sk, WS, u - 0.06, u + 0.06, 2.55, 2.71, DF, 0.13, 'N9Iron')
    sk.done()
    tube8(hw, [WS.P(-0.36, 2.63, 0.108), WS.P(-0.36, 2.46, 0.11), WS.P(0.36, 2.46, 0.11), WS.P(0.36, 2.63, 0.108)], 0.0375, 'N9Iron', sides=6, up=(0, 0, 1))
    b.forbid('Hardware', 'Lid'); b.forbid('Cushion', 'Body')
    b.floor_y = 0.0
    s9_check(b, (-4, 0, -1.5), (4, 3, 1.5))
    return b

def tree_bench():
    """Tree ring bench over the solid cover box 14 x 2.5 x 14 (map x -7..7, z -7..7), pivot (0, 0, 0). Four square
    rings of mitred seat planks over dark seams, boarded aprons between pegged corner posts, a dark plinth, and in
    the middle a soil bed with fallen petals (the trunk mesh stands in it). One cushion on the south side."""
    b = Build('GrandmasBackyardTreeBench', front_az=152.0, detail=((6.3, 1.7, 6.3), 2.6)); b.detail2 = ((-3.6, 2.9, 5.5), 2.4); b.top_shot = True
    b.eyes = [('front10', (3.0, 5.5, 16.5), (0, 1.5, 5)), ('front30', (-16.0, 5.5, 33.0), (0, 1.5, 0)), ('back10', (-3.0, 5.5, -16.5), (0, 1.5, -5)), ('back30', (16.0, 5.5, -33.0), (0, 1.5, 0))]
    X = Vector((1, 0, 0)); Y = Vector((0, 1, 0)); Z = Vector((0, 0, 1)); up = (0, 1, 0)
    walls = [WF((0, 0, 7), (1, 0, 0), (0, 0, 1)), WF((0, 0, -7), (1, 0, 0), (0, 0, -1)), WF((7, 0, 0), (0, 0, 1), (1, 0, 0)), WF((-7, 0, 0), (0, 0, 1), (-1, 0, 0))]
    ap = b.piece('Apron'); pg = b.piece('Pegs'); sk = Sk(ap); sp = Sk(pg)
    for wf in walls:
        siding(sk, wf, board_segs(12, 13.28, 0.04, 'N9Wood', 'N9Dark'), -6.64, 0.25, 2.55, 0.05)
        sk.f([wf.P(-6.6, 0, -0.03), wf.P(6.6, 0, -0.03), wf.P(6.6, 0.25, -0.03), wf.P(-6.6, 0.25, -0.03)], 'N9Dark', wf.N)
        sk.f([wf.P(-6.6, 0.25, -0.03), wf.P(6.6, 0.25, -0.03), wf.P(6.6, 0.25, 0.05), wf.P(-6.6, 0.25, 0.05)], 'N9Dark', (0, -1, 0))
        for u in (-6.86, 6.86):
            for y in (0.65, 2.05): ppoly(sp, wf, hexpts(u, y, 0.075), 0.15, 0.19, 'N9Dark')
    sk.done(); sp.done()
    ps = b.piece('Posts')
    for sx in (-1, 1):
        for sz in (-1, 1): post(ps, sx * 6.86, sz * 6.86, 0.0, 2.55, 0.58, 0.58, 'N9Tan', ch=0.04)
    # ---- seat: dark base, four rings of mitred planks with cut edges, outer edge, inner apron
    st = b.piece('Seat'); sk = Sk(st); YB, YT = 2.76, 2.80; m = 0.028; c = 0.022; cd = c * math.sqrt(2)
    RINGS = ((7.2, 6.33, 'N9Tan'), (6.29, 5.42, 'N9Wood'), (5.38, 4.51, 'N9Tan'), (4.47, 3.6, 'N9Tan'))
    for R in (lambda x, z: (x, z), lambda x, z: (-z, x), lambda x, z: (-x, -z), lambda x, z: (z, -x)):
        q = lambda x, y, z: (R(x, z)[0], y, R(x, z)[1]); out = (R(0, 1)[0], 0, R(0, 1)[1]); inn = (-out[0], 0, -out[2])
        sk.f([q(-7.16, YB, 7.16), q(7.16, YB, 7.16), q(3.6, YB, 3.6), q(-3.6, YB, 3.6)], 'N9Dark', up)
        for ri, (a, bb, col) in enumerate(RINGS):
            O = [(-(a - m), a), (a - m, a), (bb - m, bb), (-(bb - m), bb)]
            I = [(-(a - c - m - cd), a - c), (a - c - m - cd, a - c), (bb + c - m - cd, bb + c), (-(bb + c - m - cd), bb + c)]
            sk.f([q(x, YT, z) for x, z in I], col, up)
            for k in range(4): j = (k + 1) % 4; sk.f([q(O[k][0], YB, O[k][1]), q(O[j][0], YB, O[j][1]), q(I[j][0], YT, I[j][1]), q(I[k][0], YT, I[k][1])], col if (k == 0 and ri == 0) else 'N9Dark', up)
        sk.f([q(-7.2, 2.55, 7.2), q(7.2, 2.55, 7.2), q(7.2, YB, 7.2), q(-7.2, YB, 7.2)], 'N9Tan', out)
        sk.f([q(-7.2, YB, 7.2), q(7.2, YB, 7.2), q(7.16, YB, 7.16), q(-7.16, YB, 7.16)], 'N9Tan', up)
        sk.f([q(-7.2, 2.55, 7.2), q(7.2, 2.55, 7.2), q(7.05, 2.55, 7.05), q(-7.05, 2.55, 7.05)], 'N9Dark', (0, -1, 0))
        sk.f([q(-3.6, 2.52, 3.6), q(3.6, 2.52, 3.6), q(3.6, YB, 3.6), q(-3.6, YB, 3.6)], 'N9Dark', inn)
    sk.done()
    so = b.piece('Soil'); sk = Sk(so)
    sk.f([(-3.6, 2.52, -3.6), (3.6, 2.52, -3.6), (3.6, 2.52, 3.6), (-3.6, 2.52, 3.6)], 'N9Soil', up); sk.done()
    pt = b.piece('Petals'); rng = Rng(909); n = 0
    while n < 10:
        x, z = rng.r(-3.25, 3.25), rng.r(-3.25, 3.25)
        if max(abs(x), abs(z)) < 2.45: continue
        a = rng.r(0, 2 * math.pi); s = rng.r(0.2, 0.3)
        oprism(pt, (x, 2.52, z), (math.cos(a), 0, math.sin(a)), (-math.sin(a), 0, math.cos(a)), (0, 1, 0),
               [(-s, 0.0), (-0.25 * s, -0.55 * s), (0.6 * s, -0.42 * s), (s, 0.0), (0.6 * s, 0.42 * s), (-0.25 * s, 0.55 * s)], 0.035, 'N9Petal'); n += 1
    cu = b.piece('Cushion'); rbox(cu, (-3.6, 2.975, 5.5), X, Z, Y, 2.6, 2.4, 0.35, 0.08, 'N9Lilac', caps=(False, True))
    piping(cu, (-3.6, 2.975, 5.5), X, Z, Y, 2.6, 2.4, 0.03, 0.075, 0.08, 'N9Cream')
    def stage():
        p = Piece('stage'); p.box(2.6, 9.0, 2.6, 0, 2.29, 0, 'WlWood', bevel=0.4); return [p]
    b.stage = stage; b.floor_y = 0.0
    s9_check(b, (-7, 0, -7), (7, 2.5, 7))
    b.notes['soil'] = {'y': 2.52, 'half': 3.6}
    return b

# =============================================================== set 10: brick BBQ fireplace
# One prop over the solid cover box 02_Cover.BrickBBQ (8 x 10 x 4, map x 5..13, y 0..10, z -32..-28), which goes
# invisible. Same method as sets 08 and 09: built in map axes around the box, pivot = the box's bottom centre (9, 0,
# -30), so here the box is x -4..4, y 0..10, z -2..2 and the front (south) is +z. The bricks are raised faces with
# cut edges standing on one closed mortar shell, so the box never shows through a joint. Every vertex below y 7 keeps
# 1.25 in plan from the seven bot links round it (s10_check measures it), which is why the plinth, belt and back quoins
# have a cut corner at the back east and the mantel shelf has cut front corners.
for _n, _h in (('BqMortar', 'A3583F'), ('BqBrick', 'E0896A'), ('BqBrickD', 'D47B61'), ('BqBrickL', 'E79A7D'),
               ('BqStone', 'D8D2C4'), ('BqStoneL', 'ECE8DF'), ('BqStoneS', 'BDB6A6'), ('BqSoot', '382E32'),
               ('BqIron', '405572'), ('BqSteel', '7E8CB8'), ('BqCoal', '704E39'), ('BqEmber', 'F0AC93'),
               ('BqLilac', 'B49AE6'), ('BqLeaf', '76B782')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

BQ_PIVOT = (9.0, 0.0, -30.0)
BQ_LINKS = (('7-41', (13, -22), (-5, -31)), ('7-71', (13, -22), (16, -32)), ('45-76', (7, -36), (24, -29)),
            ('42-71', (-1, -47), (16, -32)), ('41-45', (-5, -31), (7, -36)), ('71-76', (16, -32), (24, -29)),
            ('47-71', (14, -47), (16, -32)))

def inset2(poly, k):
    """A simple polygon [(a, b)] offset inward by k, corners mitred (works for reflex corners too)."""
    n = len(poly); area = sum(poly[i][0] * poly[(i + 1) % n][1] - poly[(i + 1) % n][0] * poly[i][1] for i in range(n))
    sg = 1.0 if area > 0 else -1.0; out = []
    def nrm(p, q):
        dx, dy = q[0] - p[0], q[1] - p[1]; L = math.hypot(dx, dy); return (-dy / L * sg, dx / L * sg)
    for i in range(n):
        n1 = nrm(poly[i - 1], poly[i]); n2 = nrm(poly[i], poly[(i + 1) % n]); d = 1.0 + n1[0] * n2[0] + n1[1] * n2[1]
        out.append((poly[i][0] + k * (n1[0] + n2[0]) / d, poly[i][1] + k * (n1[1] + n2[1]) / d))
    return out

def bq_stone(n, c=None):
    """Stone colours by a Roblox normal: tops and top chamfers light, undersides shade, sides plain."""
    return 'BqStoneL' if n[1] > 0.5 else ('BqStoneS' if n[1] < -0.5 else 'BqStone')

def bq_solid(p, rings, colfn):
    """A closed solid skinned over rings of Roblox points (all the same length), both ends capped, faces turned
    outward and coloured by colfn(normal, centre) in Roblox axes."""
    t = p._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']; n = len(rings[0])
    vs = [[t.verts.new(B(q)) for q in r] for r in rings]
    for k in range(len(vs) - 1):
        for i in range(n):
            j = (i + 1) % n; t.faces.new((vs[k][i], vs[k][j], vs[k + 1][j], vs[k + 1][i]))
    t.faces.new(list(reversed(vs[0]))); t.faces.new(vs[-1])
    bmesh.ops.recalc_face_normals(t, faces=t.faces[:]); t.normal_update()
    for f in t.faces:
        nb = f.normal; m = f.calc_center_median(); f[c] = ci(colfn((nb.x, nb.z, -nb.y), (m.x, m.z, -m.y))); f[s] = 0
    p._merge(t)

def bq_slab(p, poly, y0, y1, colfn=bq_stone, cht=0.04, chb=0.04):
    """A flat stone: a plan outline [(x, z)] from y0 to y1, top and bottom edges cut by cht and chb."""
    rings = []
    if chb: rings.append([(x, y0, z) for x, z in inset2(poly, chb)])
    rings.append([(x, y0 + chb, z) for x, z in poly]); rings.append([(x, y1 - cht, z) for x, z in poly])
    if cht: rings.append([(x, y1, z) for x, z in inset2(poly, cht)])
    bq_solid(p, rings, colfn)

def bq_front(p, poly, z0, z1, colfn, ch=0.03):
    """A stone facing +z: an outline [(x, y)] from z0 back to z1 front, its front edges cut by ch."""
    bq_solid(p, [[(x, y, z0) for x, y in poly], [(x, y, z1 - ch) for x, y in poly], [(x, y, z1) for x, y in inset2(poly, ch)]], colfn)

def rect_cut(x0, x1, z0, z1, cuts):
    """Plan rectangle with its corners cut: cuts = {corner index (0 = x0 z0, 1 = x1 z0, 2 = x1 z1, 3 = x0 z1): size}."""
    P = [(x0, z0), (x1, z0), (x1, z1), (x0, z1)]; out = []
    for i, (x, z) in enumerate(P):
        c = cuts.get(i, 0.0)
        if c <= 0: out.append((x, z)); continue
        px, pz = P[i - 1]; qx, qz = P[(i + 1) % 4]
        a = (x + math.copysign(c, px - x) if px != x else x, z + math.copysign(c, pz - z) if pz != z else z)
        b_ = (x + math.copysign(c, qx - x) if qx != x else x, z + math.copysign(c, qz - z) if qz != z else z)
        out += [a, b_]
    return out

class BrickPick:
    """Brick colours from a fixed sequence: 65 % base, 20 % dark, 15 % light, never two dark bricks touching."""
    def __init__(self, seed): self.rng = Rng(seed); self.prev = []; self.cur = []; self.last = None
    def course(self): self.prev = self.cur; self.cur = []; self.last = None
    def pick(self, u0, u1, fixed=None):
        r = self.rng.f(); col = fixed or ('BqBrickD' if r < 0.20 else ('BqBrickL' if r < 0.35 else 'BqBrick'))
        if col == 'BqBrickD' and not fixed and (self.last == 'BqBrickD' or any(a < u1 + 0.1 and u0 - 0.1 < b_ for a, b_ in self.prev)):
            col = 'BqBrick'
        if col == 'BqBrickD': self.cur.append((u0, u1))
        self.last = col; return col

def bq_brick(sk, wf, ua, ub, ya, yb, rel, col, ends, g=0.0275, ch=0.025, half=None):
    """One brick on a wall face: a raised front face with cut edges, rel proud of the mortar plane. ends = (lo, hi):
    'mitre' runs round the face edge (front to half + rel), anything else stops a half joint short with a cut end."""
    P = wf.P; N = Vector(wf.N); U = Vector(wf.U); Y = Vector((0, 1, 0))
    ba = -half if ends[0] == 'mitre' else ua + g; bb = half if ends[1] == 'mitre' else ub - g
    fa = -half - rel if ends[0] == 'mitre' else ba + ch; fb = half + rel if ends[1] == 'mitre' else bb - ch
    by0, by1 = ya + g, yb - g; fy0, fy1 = by0 + ch, by1 - ch
    if bb - ba < 0.12 or by1 - by0 < 0.12: return 0
    sk.f([P(fa, fy0, rel), P(fb, fy0, rel), P(fb, fy1, rel), P(fa, fy1, rel)], col, N)
    sk.f([P(fa, fy1, rel), P(fb, fy1, rel), P(bb, by1, 0), P(ba, by1, 0)], col, N + Y)
    sk.f([P(ba, by0, 0), P(bb, by0, 0), P(fb, fy0, rel), P(fa, fy0, rel)], col, N - Y)
    if ends[0] != 'mitre': sk.f([P(ba, by0, 0), P(fa, fy0, rel), P(fa, fy1, rel), P(ba, by1, 0)], col, N - U)
    if ends[1] != 'mitre': sk.f([P(bb, by0, 0), P(fb, fy0, rel), P(fb, fy1, rel), P(bb, by1, 0)], col, N + U)
    return 1

def bq_wall(sk, wf, half, rel, courses, holes, pick, pitch=1.6, minw=0.3, fixed=None):
    """Running bond on one wall face, u from -half to half. courses = [(y0, y1, joint offset, mitre lo, mitre hi)].
    holes = [(u0, u1, y0, y1)]: stones and fittings; bricks stop a half joint short of them. A hole that covers only
    part of a course leaves short bricks in the rest of the course under or over it."""
    n = 0
    for (y0, y1, off, m0, m1) in courses:
        pick.course(); over = [h for h in holes if h[2] < y1 - 1e-6 and h[3] > y0 + 1e-6]
        bands = []; a = -half; ea = 'mitre' if m0 else 'edge'; segs = []
        for h0, h1 in sorted((max(-half, h[0]), min(half, h[1])) for h in over):
            if h1 <= a: continue
            if h0 > a: segs.append((a, h0, ea, 'hole'))
            a = max(a, h1); ea = 'hole'
        if a < half: segs.append((a, half, ea, 'mitre' if m1 else 'edge'))
        bands.append((y0, y1, segs))
        for h in over:
            for ya, yb in ((y0, h[2]), (h[3], y1)):
                if yb - ya >= 0.25: bands.append((ya, yb, [(max(-half, h[0]), min(half, h[1]), 'hole', 'hole')]))
        for ya, yb, segs in bands:
            for s0, s1, e0, e1 in segs:
                if s1 - s0 < 0.2: continue
                k0 = math.ceil((s0 + minw - off) / pitch); cuts = [s0]
                while off + k0 * pitch < s1 - minw: cuts.append(off + k0 * pitch); k0 += 1
                cuts.append(s1)
                for i in range(len(cuts) - 1):
                    ends = (e0 if i == 0 else 'joint', e1 if i == len(cuts) - 2 else 'joint')
                    col = pick.pick(cuts[i], cuts[i + 1], fixed or ('BqBrick' if 'mitre' in ends else None))
                    n += bq_brick(sk, wf, cuts[i], cuts[i + 1], ya, yb, rel, col, ends, half=half)
    return n

def above_chain(chain, u0, u1, y0, y1):
    """The parts of the rectangle u0..u1, y0..y1 above a polyline chain [(x, y)] (x rising): a list of outlines."""
    def f(x):
        if x <= chain[0][0] or x >= chain[-1][0]: return -1e9
        for (xa, ya), (xb, yb) in zip(chain, chain[1:]):
            if xa <= x <= xb: return ya + (yb - ya) * (x - xa) / (xb - xa) if xb > xa else max(ya, yb)
        return -1e9
    xs = {u0, u1} | {x for x, _ in chain if u0 < x < u1}
    for (xa, ya), (xb, yb) in zip(chain, chain[1:]):
        for lv in (y0, y1):
            if xb > xa and (ya - lv) * (yb - lv) < 0:
                x = xa + (lv - ya) * (xb - xa) / (yb - ya)
                if u0 < x < u1: xs.add(x)
    xs = sorted(xs); g = [min(max(y0, f(x)), y1) for x in xs]; polys = []; run = []
    for x, y in zip(xs, g):
        if y < y1 - 1e-6: run.append((x, y)); continue
        if run: run.append((x, y)); polys.append(run); run = []
        run = [(x, y)]
    if len(run) > 1 or (run and run[0][1] < y1 - 1e-6): polys.append(run)
    out = []
    for r in polys:
        if len(r) < 2: continue
        poly = list(r) + [(r[-1][0], y1), (r[0][0], y1)]
        clean = []
        for q in poly:
            if not clean or abs(q[0] - clean[-1][0]) + abs(q[1] - clean[-1][1]) > 1e-6: clean.append(q)
        if abs(clean[0][0] - clean[-1][0]) + abs(clean[0][1] - clean[-1][1]) < 1e-6: clean.pop()
        if len(clean) >= 3: out.append(clean)
    return out

def poly_area(poly):
    n = len(poly); return sum(poly[i][0] * poly[(i + 1) % n][1] - poly[(i + 1) % n][0] * poly[i][1] for i in range(n)) / 2

def bq_prism(sk, poly, z0, z1, col):
    """A flat brick facing +z cut to an outline [(x, y)]: its front at z1 and straight sides back to z0."""
    sg = 1.0 if poly_area(poly) > 0 else -1.0
    sk.f([(x, y, z1) for x, y in poly], col, (0, 0, 1))
    for i in range(len(poly)):
        (xa, ya), (xb, yb) = poly[i], poly[(i + 1) % len(poly)]
        sk.f([(xa, ya, z0), (xb, yb, z0), (xb, yb, z1), (xa, ya, z1)], col, (sg * (yb - ya), -sg * (xb - xa), 0))

def leaf_fold(sk, base, d, side, L, W, col, fold=0.04):
    """A folded pointed leaf, both sides: base point, direction d along it, side across it (Roblox vectors)."""
    base = Vector(base); d = Vector(d).normalized(); side = Vector(side).normalized(); up = side.cross(d)
    if up.y < 0: up = -up
    tip = base + d * L; m = base + d * (0.45 * L); l = m + side * W - up * fold; r = m - side * W - up * fold
    for tri in ((base, l, tip), (base, tip, r)):
        q = [tuple(v) for v in tri]; nrm = (tri[1] - tri[0]).cross(tri[2] - tri[0])
        if nrm.dot(up) < 0: nrm = -nrm
        sk.f(q, col, tuple(nrm)); sk.f(q, col, tuple(-nrm))

def seg_dist(px, pz, a, b_):
    ax, az = a; bx_, bz = b_; dx, dz = bx_ - ax, bz - az; L2 = dx * dx + dz * dz
    t = max(0.0, min(1.0, ((px - ax) * dx + (pz - az) * dz) / L2)); return math.hypot(px - ax - t * dx, pz - az - t * dz)

def s10_check(b, lo, hi, pivot, links, y_link=7.0, need=1.25, close_lim=0.02):
    """Checks for a prop over a cover box that goes invisible. Prints and stores: triangles; bounds; for each visible
    box face (lo, hi) the first outward-facing surface met from 0.3 inside the box (shell) and the surface a player
    sees from outside (outer), as distances proud of the face, and any open sample spot; pairs of same-facing faces in
    different colours closer than close_lim; the nearest reserved colour; and for every vertex below y_link the plan
    distance to each bot link segment (map coordinates: pivot + local), with the minimum and the worst vertex."""
    bm = bmesh.new(); bm.faces.layers.int.new('col'); bm.faces.layers.int.new('sm')
    for p in b.pieces.values():
        me = bpy.data.meshes.new('t'); p.bm.to_mesh(me); bm.from_mesh(me); bpy.data.meshes.remove(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:]); bm.faces.ensure_lookup_table(); bm.normal_update(); cl = bm.faces.layers.int['col']
    tree = BVHTree.FromBMesh(bm); R = lambda v: (round(v.x, 3), round(v.z, 3), round(-v.y, 3)); out = {'triangles': len(bm.faces)}
    cover = {}
    for name, ax, sg in (('west', 0, -1), ('east', 0, 1), ('north', 2, -1), ('south', 2, 1), ('top', 1, 1)):
        o1, o2 = [k for k in range(3) if k != ax]; n = [0, 0, 0]; n[ax] = sg; d = Vector(B(n)); shell = []; outer = []; miss = 0; first = None
        steps = lambda a, c_: [a + 0.05 + (c_ - a - 0.1) * i / max(1, round((c_ - a) / 0.2)) for i in range(max(1, round((c_ - a) / 0.2)) + 1)]
        for a in steps(lo[o1], hi[o1]):
            for c_ in steps(lo[o2], hi[o2]):
                q = [0, 0, 0]; q[ax] = hi[ax] if sg > 0 else lo[ax]; q[o1] = a; q[o2] = c_
                o = Vector(B(q)) - d * 0.3; t0 = 0.0; got = None
                for _ in range(16):
                    loc, nrm, idx, dist = tree.ray_cast(o + d * t0, d, 8.0)
                    if loc is None: break
                    if nrm.dot(d) > 0.05: got = t0 + dist - 0.3; break
                    t0 += dist + 1e-4
                if got is None: miss += 1; first = first or [round(v + pivot[i], 2) for i, v in enumerate(q)]; continue
                shell.append(got)
                o = Vector(B(q)) + d * 30.0; loc, nrm, idx, dist = tree.ray_cast(o, -d, 40.0)
                if loc is not None: outer.append(30.0 - dist)
        e = {'samples': len(shell) + miss, 'open': miss, 'shell_min': round(min(shell), 3), 'shell_max': round(max(shell), 3),
             'recessed_more_than_0.3': sum(1 for v in shell if v < -0.3001), 'outer_min': round(min(outer), 3), 'outer_max': round(max(outer), 3),
             'outer_share_0.02_to_0.35': round(sum(1 for v in outer if 0.0199 <= v <= 0.3501) / max(1, len(outer)), 3)}
        if first: e['first_open_at'] = first
        cover[name] = e
    close = {}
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
                g_ = bm.faces[idx]
                if nrm.dot(nn) > 0.98 and g_[cl] != f[cl]:
                    k = K.NAMES[f[cl]] + ' over ' + K.NAMES[g_[cl]]; e = close.setdefault(k, {'n': 0, 'at': R(p0), 'gap': round(t0 - 1e-3, 4)}); e['n'] += 1
    best = (1e9, None, None)
    for v in bm.verts:
        x, y, z = v.co.x + pivot[0], v.co.z + pivot[1], -v.co.y + pivot[2]
        if y >= y_link: continue
        for nm, a, b_ in links:
            dd = seg_dist(x, z, a, b_)
            if dd < best[0]: best = (dd, nm, (round(x, 3), round(y, 3), round(z, 3)))
    vs = [R(v.co) for v in bm.verts]
    out['bounds'] = [[min(v[i] for v in vs) for i in range(3)], [max(v[i] for v in vs) for i in range(3)]]
    out['cover'] = cover; out['close'] = close; out['nearest_reserved'] = colour_report(b)['nearest_reserved']
    out['link'] = {'min': round(best[0], 4), 'link': best[1], 'worst_vertex_map': best[2], 'need': need, 'ok': best[0] >= need}
    print('S10 triangles', out['triangles'], 'bounds (local)', out['bounds'])
    out['piece_tris'] = {nm: sum(len(f.verts) - 2 for f in p.bm.faces) for nm, p in b.pieces.items()}; print('S10 triangles by piece', out['piece_tris'])
    for nm, e in cover.items(): print('S10 cover', nm, e)
    print('S10 coplanar pairs closer than', close_lim, ':', close if close else 'none')
    print('S10 nearest reserved colour', out['nearest_reserved'])
    print('S10 link clearance below y', y_link, ': min', out['link']['min'], 'from link', best[1], 'at map vertex', best[2], 'OK' if best[0] >= need else 'FAIL')
    b.notes['s10'] = out; bm.free()

def bbq():
    """Brick BBQ fireplace over cover box 8 x 10 x 4 (map x 5..13, z -32..-28), pivot (9, 0, -30), front = south.
    A stone plinth, running bond brick on a mortar shell, corner quoins, a stone belt and mantel shelf, an arched
    firebox set forward as a chimney breast (jambs, nine voussoirs and a keystone, a grill over a coal tray), a
    warming oven door over the mantel, three pots on the shelf, a hook and tongs on the west end, a stone cap and a
    brick chimney stack with a stone collar and a clay pot."""
    b = Build('GrandmasBackyardBBQ', front_az=205.0, detail=((0.0, 2.9, 2.6), 3.1)); b.detail2 = ((0.2, 7.0, 2.4), 3.2); b.top_shot = True
    b.eyes = [('front10', (0.4, 5.5, 12.5), (0, 5.2, 0)), ('qsw10', (-7.5, 5.5, 10.5), (0, 5.0, 0)), ('qse10', (8.0, 5.5, 10.0), (0, 5.0, 0)),
              ('west10', (-12.0, 5.5, 2.0), (-4, 4.6, 0)), ('back10', (-3.0, 5.5, -11.5), (0, 5.4, -2)), ('fire6', (-1.2, 4.2, 8.6), (0, 3.6, 2.4))]
    X = Vector((1, 0, 0)); Y = Vector((0, 1, 0)); Z = Vector((0, 0, 1))
    HX, HZ, YT = 4.04, 2.04, 10.04                      # mortar shell, 0.04 proud of the box
    REL = 0.07                                          # brick faces 0.11 proud of the box
    BE = {1: 0.14}                                      # back east plan corner cut (links 45-76 runs past it)
    WF_ = {'S': WF((0, 0, HZ), (1, 0, 0), (0, 0, 1)), 'N': WF((0, 0, -HZ), (1, 0, 0), (0, 0, -1)),
           'E': WF((HX, 0, 0), (0, 0, 1), (1, 0, 0)), 'W': WF((-HX, 0, 0), (0, 0, 1), (-1, 0, 0))}
    # ---- mortar shell
    mo = b.piece('Mortar'); sk = Sk(mo); bx(sk, (-HX, 0, -HZ), (HX, YT, HZ), 'BqMortar', faces='xXzZY'); sk.done()
    # ---- quoins: five levels on all four corners, long and short faces alternating
    qu = b.piece('Quoins'); LEV = (0.8, 2.4, 4.0, 7.0, 8.6); Q = 0.16; holes = {k: [] for k in 'SNEW'}
    for sx in (-1, 1):
        for sz in (-1, 1):
            for i, yc in enumerate(LEV):
                lx, lz = (0.78, 0.66) if (i + (sz < 0)) % 2 == 0 else (0.66, 0.78)
                cc = 0.14 if (sx > 0 and sz < 0) else 0.03
                loc = [(-lx, -lz), (Q, -lz), (Q, Q - cc), (Q - cc, Q), (-lx, Q)]
                poly = [(sx * (4 + a), sz * (2 + c_)) for a, c_ in loc]
                ret = lambda n, c, sx=sx, sz=sz: n[0] * sx + n[2] * sz < -0.3
                bq_slab(qu, poly, yc - 0.38, yc + 0.38, lambda n, c, r=ret: 'BqStoneS' if (abs(n[1]) <= 0.5 and r(n, c)) else bq_stone(n), cht=0.03, chb=0.03 if yc > 6 else 0.0)   # undersides cut only above eye height
                y0, y1 = yc - 0.38, yc + 0.38
                holes['S' if sz > 0 else 'N'].append((4 - lx, 9, y0, y1) if sx > 0 else (-9, -4 + lx, y0, y1))
                holes['E' if sx > 0 else 'W'].append((2 - lz, 9, y0, y1) if sz > 0 else (-9, -2 + lz, y0, y1))
    # ---- plinth, belt, mantel shelf, cap
    st = b.piece('Stone')
    bq_slab(st, rect_cut(-4.16, 4.16, -2.16, 2.16, {0: 0.055, 1: BE[1], 2: 0.055, 3: 0.055}), 0.0, 0.40, lambda n, c: 'BqStoneS', cht=0.055, chb=0.0)
    belt = [(-4.16, -2.16), (4.16 - BE[1], -2.16), (4.16, -2.16 + BE[1]), (4.16, 2.16), (3.0, 2.16), (3.0, 3.0), (-3.0, 3.0), (-3.0, 2.16), (-4.16, 2.16)]
    bq_slab(st, belt, 5.20, 5.70, cht=0.04, chb=0.04)
    shelf = [(-4.15, 2.0), (4.15, 2.0), (4.15, 2.45), (4.05, 2.55), (2.95, 2.55), (2.95, 3.08), (-2.95, 3.08), (-2.95, 2.55), (-4.05, 2.55), (-4.15, 2.45)]
    bq_slab(st, shelf, 5.70, 6.15, cht=0.055, chb=0.04)
    bq_slab(st, rect8(4.3, 2.3, 0.065), 9.80, 10.28, cht=0.065, chb=0.065)
    # ---- hearth slab and sill under the firebox
    bq_slab(st, rect_cut(-3.0, 3.0, 2.0, 3.10, {2: 0.05, 3: 0.05}), 0.0, 0.10,
            lambda n, c: 'BqStoneL' if n[1] > 0.9 else ('BqStoneS' if n[1] > 0.3 else bq_stone(n)), cht=0.03, chb=0.0)
    bq_slab(st, rect_cut(-2.9, 2.9, 2.0, 3.02, {2: 0.03, 3: 0.03}), 0.10, 0.40, lambda n, c: 'BqStoneS', cht=0.03, chb=0.0)
    # ---- arch: jambs, nine voussoirs (the middle one the keystone), dark backing
    ar = b.piece('Arch'); ZB, ZF, ZK = 2.14, 2.98, 3.08
    inner = lambda t: (2.32 * math.cos(t), 2.90 + 1.30 * math.sin(t)); outer = lambda t: (2.90 * math.cos(t), 2.90 + 1.86 * math.sin(t))
    for sx in (-1, 1):
        for k in range(3):
            ya, yb = 0.40 + k * 2.5 / 3, 0.40 + (k + 1) * 2.5 / 3
            poly = rect_cut(min(sx * 2.32, sx * 2.9), max(sx * 2.32, sx * 2.9), 2.0, ZF, {2: 0.03, 3: 0.03})
            rv = lambda n, c, sx=sx: 'BqStoneS' if (abs(n[1]) <= 0.5 and n[0] * sx < -0.5) else bq_stone(n)
            bq_slab(ar, poly, ya, yb, rv, cht=0.03, chb=0.0)
    T = [math.pi * k / 9 for k in range(10)]; KUP = 0.18
    def vcol(n, c, key=False):
        if n[2] > 0.5: return 'BqStoneL' if key else 'BqStone'
        r = Vector((-c[0], 2.9 - c[1], 0)).normalized(); nn = Vector((n[0], n[1], 0))
        return 'BqStoneS' if nn.length > 0.3 and nn.normalized().dot(r) > 0.6 else ('BqStoneL' if key and n[1] > 0.5 else 'BqStone')
    for k in range(9):
        a, c_ = T[k], T[k + 1]
        if k == 4:
            o0, o1 = outer(a), outer(c_)
            poly = [inner(c_), inner(a), o0, (o0[0] - 0.014, o0[1] + KUP), (o1[0] + 0.014, o1[1] + KUP), o1]
            bq_front(ar, poly, ZB, ZK, lambda n, c: vcol(n, c, True))
        else:
            bq_front(ar, [inner(a), outer(a), outer(c_), inner(c_)], ZB, ZF, vcol)
    o4, o5 = outer(T[4]), outer(T[5])
    chain = [outer(t) for t in reversed(T[5:])] + [(o5[0] + 0.014, o5[1] + KUP), (o4[0] - 0.014, o4[1] + KUP)] + [outer(t) for t in reversed(T[:5])]
    bk = b.piece('Backing'); sk = Sk(bk)
    sk.f([(2.32, 0.40, ZB)] + [(x, y, ZB) for x, y in (inner(t) for t in T)] + [(-2.32, 0.40, ZB)], 'BqSoot', (0, 0, 1)); sk.done()
    # ---- brickwork: four main faces, the breast front and its two sides
    br = b.piece('Bricks'); sk = Sk(br); nb = 0
    lower = [(0.40 + 0.8 * i, 1.20 + 0.8 * i, 0.8 * (i % 2)) for i in range(6)]
    upper = [(6.60 + 0.8 * i, 7.40 + 0.8 * i, 0.8 * ((i + 1) % 2)) for i in range(4)]
    allc = [(y0, y1, o, True, True) for y0, y1, o in lower] + [(5.70, 6.60, 0.0, True, True)] + [(y0, y1, o, True, True) for y0, y1, o in upper]
    for key, half, seed in (('N', HX, 101), ('E', HZ, 103), ('W', HZ, 107)):
        cs = allc if key == 'N' else [c if c[0] != 5.70 else (5.70, 6.60, 0.0, True, False) for c in allc]   # no mitre beside the front soldiers
        nb += bq_wall(sk, WF_[key], half, REL, cs, holes[key], BrickPick(seed))
    fs = holes['S'] + [(-2.9, 2.9, 0.40, 2.80), (-2.97, 2.97, 2.80, 5.20), (-1.55, 1.55, 7.0, 8.95)]
    pk = BrickPick(109)
    nb += bq_wall(sk, WF_['S'], HX, REL, [(y0, y1, o, True, True) for y0, y1, o in lower + upper], fs, pk)
    nb += bq_wall(sk, WF_['S'], HX, REL, [(5.70, 6.60, -HX, False, False)], [], pk, pitch=2 * HX / 16, minw=0.2, fixed='BqBrickD')
    # breast: mortar front outside the arch, mortar sides, cut bricks round the arch, one header a course on each side
    sk2 = Sk(mo); ZM = 2.86
    for poly in above_chain(chain, -2.9, 2.9, 2.90, 5.20): sk2.f([(x, y, ZM) for x, y in poly], 'BqMortar', (0, 0, 1))
    for sx in (-1, 1): sk2.f([(sx * 2.9, 2.9, HZ), (sx * 2.9, 2.9, ZM), (sx * 2.9, 5.2, ZM), (sx * 2.9, 5.2, HZ)], 'BqMortar', (sx, 0, 0))
    sk2.done()
    g = 0.0275; pk = BrickPick(113)
    for i, (y0, y1, off) in enumerate(lower[3:]):
        pk.course(); cuts = [-2.9] + [off + 1.6 * k for k in range(-3, 4) if -2.9 + 0.3 < off + 1.6 * k < 2.9 - 0.3] + [2.9]
        for ua, ub in zip(cuts, cuts[1:]):
            raised = [(x, y + g) for x, y in chain]
            for poly in above_chain(raised, ua + g, ub - g, y0 + g, y1 - g):
                if abs(poly_area(poly)) < 0.03: continue
                bq_prism(sk, poly, ZM, ZM + REL, pk.pick(ua, ub)); nb += 1
    for sx in (-1, 1):
        wf = WF((sx * 2.9, 0, 0), (0, 0, 1), (sx, 0, 0))
        for y0, y1 in ((2.9, 3.6), (3.6, 4.4), (4.4, 5.2)):
            nb += bq_brick(sk, wf, HZ + REL, ZM, y0, y1, REL, 'BqBrick', ('joint', 'joint'), half=9)
    sk.done(); b.notes['bricks'] = nb
    # ---- grill and coal tray
    gr = b.piece('Grill')
    for zc in (2.27, 2.85): rbox(gr, (0, 1.79, zc), Y, Z, X, 0.14, 0.14, 4.54, 0.03, 'BqIron', ends=False)
    for sx in (-1, 1): rbox(gr, (sx * 2.31, 1.79, 2.53), Y, X, Z, 0.14, 0.14, 0.78, 0.03, 'BqIron', ends=False)
    sk = Sk(gr)
    for i in range(11):
        x = -2.1 + 0.42 * i; bx(sk, (x - 0.0525, 1.86, 2.19), (x + 0.0525, 1.965, 2.93), 'BqSteel', faces='xXYzZ')
    sk.done()
    tr = b.piece('Tray'); hx_, hz_, zc = 2.075, 0.40, 2.58
    rg = lambda a, c_, y, ch=0.04: [(x, y, zc + z) for x, z in rect8(a, c_, ch)]
    loft(tr, [rg(hx_, hz_, 0.40), rg(hx_, hz_, 0.68), rg(hx_ + 0.03, hz_ + 0.03, 0.70), rg(hx_ + 0.03, hz_ + 0.03, 0.74),
              rg(hx_ - 0.05, hz_ - 0.05, 0.74), rg(hx_ - 0.07, hz_ - 0.07, 0.50)],
         lambda k, i: 'BqIron' if k in (0, 4) else 'BqSteel', caps=(None, 'BqIron'))
    co = b.piece('Coals'); rng = Rng(1010)
    for (x, sx_, sz_, sy_, zz, yaw) in ((-1.55, 0.62, 0.52, 0.36, 2.52, 18), (-0.85, 0.48, 0.44, 0.30, 2.70, -25), (-0.2, 0.72, 0.56, 0.40, 2.50, 8),
                                         (0.55, 0.50, 0.46, 0.32, 2.68, 32), (1.15, 0.66, 0.50, 0.38, 2.48, -12), (1.75, 0.40, 0.40, 0.28, 2.66, 40)):
        co.lump(sx_, sy_, sz_, x, 0.50 + sy_ / 2 - 0.03, zz, ('BqCoal', 'BqCoal', 'BqSoot'), rng, bevel=0.12, jit=0.03, rot=(0, yaw, 0),
                clamp=(-1.98, 1.98, 0.48, 1.2, 2.25, 2.91))
    cfa = co.bm.faces.layers.int['col']; side = 0; emb = 0
    for f in co.bm.faces:
        f.normal_update(); ny = f.normal.z
        if -0.2 <= ny <= 0.5:
            side += 1
            if side % 3 == 0: f[cfa] = ci('BqSoot')
        if ny > -0.2 and (side + int(f.index)) % 15 == 7: f[cfa] = ci('BqEmber'); emb += 1
    b.notes['coal_faces'] = len(co.bm.faces); b.notes['ember_faces'] = emb
    # ---- warming oven over the mantel
    ov = b.piece('Oven')
    cb(ov, (-1.55, 7.0, 2.0), (1.55, 8.95, 2.17), 'BqIron', ch=0.03)
    rr = lambda z, k: [(x, y, z) for x, y in inset2([(-1.38, 7.17), (1.38, 7.17), (1.38, 8.78), (-1.38, 8.78)], k)]
    loft(ov, [rr(2.17, 0), rr(2.215, 0), rr(2.255, 0.04)], 'BqSteel', caps=(None, 'BqIron'))
    sk = Sk(ov); WD = WF((0, 0, 2.255), (1, 0, 0), (0, 0, 1))
    for yh in (7.52, 8.43):
        ppoly(sk, WD, [(-1.40, yh - 0.12), (-0.62, yh - 0.06), (-0.56, yh), (-0.62, yh + 0.06), (-1.40, yh + 0.12)], 0.0, 0.035, 'BqSteel')
    sk.done()
    for yh in (7.52, 8.43):
        lathe2(ov, -1.43, 2.22, [(0.055, yh - 0.15), (0.055, yh + 0.15)], 6, 'BqSteel', caps=('BqSteel', 'BqSteel'))
    sk = Sk(ov)
    for xh in (0.24, 0.86): bx(sk, (xh - 0.04, 7.935, 2.255), (xh + 0.04, 8.015, 2.30), 'BqSteel', faces='xXyYZ')
    sk.done()
    rbox(ov, (0.55, 7.975, 2.32), Y, Z, X, 0.09, 0.05, 0.78, 0.02, 'BqSteel', ends=False)
    for x, y in ((-1.465, 7.085), (1.465, 7.085), (-1.465, 8.865), (1.465, 8.865)):
        bolt(ov, (x, y, 2.17), (0, 0, 1), r=0.045, h=0.035, col='BqStoneS', side='BqStoneS')
    # ---- mantel pots (all below y 7)
    mp = b.piece('MantelPots'); YS = 6.15
    lathe2(mp, -2.25, 2.54, [(0.27, YS), (0.33, YS + 0.52), (0.37, YS + 0.55), (0.37, YS + 0.64), (0.32, YS + 0.64), (0.31, YS + 0.58)], 10, 'BqLilac', caps=(None, 'BqCoal'))
    sk = Sk(mp)
    for i in range(6):
        a = 2 * math.pi * i / 6; d = Vector((math.cos(a), 0.62, math.sin(a))); sd = Vector((-math.sin(a), 0, math.cos(a)))
        leaf_fold(sk, (-2.25 + 0.04 * math.cos(a), YS + 0.585, 2.54 + 0.04 * math.sin(a)), d, sd, 0.46, 0.11, 'BqLeaf')
    sk.done()
    for x, r, h, col in ((1.85, 0.24, 0.54, 'BqSteel'), (2.44, 0.25, 0.62, 'BqStoneL')):
        lathe2(mp, x, 2.57, [(r - 0.02, YS), (r, YS + 0.07), (r, YS + h - 0.16), (r - 0.03, YS + h - 0.12)], 8, col, caps=(None, col))
        lathe2(mp, x, 2.57, [(r + 0.005, YS + h - 0.12), (r + 0.005, YS + h - 0.09), (r - 0.04, YS + h - 0.065)], 8, col, caps=(col, col))
        lathe2(mp, x, 2.57, [(0.06, YS + h - 0.07), (0.05, YS + h)], 6, col, caps=(None, col))
    # ---- hook and tongs on the west end (x -4 face, z 0)
    hk = b.piece('Hook')
    oprism(hk, (-4.10, 4.48, 0.0), (0, 0, 1), (0, 1, 0), (-1, 0, 0), oval(0.17, 0.17, 8, math.pi / 8), 0.05, 'BqIron')
    tube8(hk, [(-4.14, 4.48, 0.0), (-4.64, 4.48, 0.0), (-4.76, 4.53, 0.0), (-4.80, 4.65, 0.0)], 0.04, 'BqIron', sides=6, up=(0, 0, 1))
    tg = b.piece('Tongs'); XT = -4.52; RT = 0.11
    tube_loop(tg, [(XT, 4.435 + RT * math.sin(2 * math.pi * i / 10), RT * math.cos(2 * math.pi * i / 10)) for i in range(8)], 0.026, 'BqSteel', sides=4, up=(1, 0, 0))
    for sz in (-1, 1):
        sweep(tg, [(XT, 4.26, sz * 0.03), (XT, 3.80, sz * 0.10), (XT, 2.40, sz * 0.19), (XT, 2.28, sz * 0.16)], [(0.067, 0.067)] * 4, 'BqIron', sides=4, up=(1, 0, 0), ph=math.pi / 4)
        jaw = [(0.0, 0.10), (0.05, 0.12), (0.07, 0.04), (0.05, -0.04), (0.06, -0.10), (0.02, -0.16), (-0.03, -0.12), (-0.02, -0.04), (-0.04, 0.04), (-0.02, 0.10)]
        oprism(tg, (XT + 0.03, 2.21, sz * 0.13), (0, 0, sz), (0, 1, 0), (-1, 0, 0), jaw, 0.06, 'BqIron')
    oprism(tg, (XT + 0.07, 4.22, 0.0), (0, 0, 1), (0, 1, 0), (-1, 0, 0), oval(0.075, 0.075, 6), 0.14, 'BqSteel')
    # ---- chimney stack, collar, pot
    ch_ = b.piece('Chimney'); CX = -1.6; CH = 1.22; sk = Sk(ch_)
    bx(sk, (CX - CH, 10.28, -CH), (CX + CH, 12.68, CH), 'BqMortar', faces='xXzZY')
    cfs = {'S': WF((CX, 0, CH), (1, 0, 0), (0, 0, 1)), 'N': WF((CX, 0, -CH), (1, 0, 0), (0, 0, -1)), 'E': WF((CX + CH, 0, 0), (0, 0, 1), (1, 0, 0)), 'W': WF((CX - CH, 0, 0), (0, 0, 1), (-1, 0, 0))}
    for j, (key, wf) in enumerate(cfs.items()):
        cs = [(10.28 + 0.8 * i, 11.08 + 0.8 * i, 0.8 * ((i + j) % 2) - 0.4, True, True) for i in range(3)]
        nb += bq_wall(sk, wf, CH, 0.08, cs, [], BrickPick(200 + j))
    sk.done(); b.notes['bricks'] = nb
    bq_slab(ch_, [(CX + x, z) for x, z in rect8(1.46, 1.46, 0.04)], 12.68, 13.02, cht=0.04, chb=0.04)
    prof = [(0.87, 13.02), (0.92, 13.12), (0.89, 13.30), (0.64, 14.45), (0.66, 14.59), (0.77, 14.68), (0.77, 14.86), (0.70, 14.95), (0.53, 14.95), (0.53, 14.55)]
    lathe2(ch_, CX, 0.0, prof, 12, ['BqBrickD'] * 4 + ['BqBrick', 'BqBrick', 'BqBrickL', 'BqBrickL', 'BqBrickD'], caps=(None, 'BqCoal'))
    b.forbid('Coals', 'Grill'); b.forbid('Tongs', 'Bricks'); b.forbid('Tongs', 'Hook'); b.forbid('MantelPots', 'Oven'); b.forbid('Grill', 'Tray')
    b.floor_y = 0.0
    s10_check(b, (-4, 0, -2), (4, 10, 2), BQ_PIVOT, BQ_LINKS)
    return b

# =============================================================== set 11: garden fence and house wall trim (modules)
# Reusable modules, each in its own local axes: X along the wall, Y up, +Z out of the wall toward the garden, the wall
# face is the plane z = 0 and the pivot is on the wall face at ground level, at the module's middle in X
# (FenceCornerPost: the inner corner, its wall faces are x = 0 and z = 0). A module placed with no rotation faces +Z.
# They are skins on the gameplay shell, placed many times in Studio. Nothing goes behind the wall face except contact
# faces (0.05 at most, sunk into the clapboards) and the post caps that run back over the fence top. Faces that only
# touch the shell (backs of boards, rails and trim) are left out where nobody can see them. s11_check prints the depth
# limits, colour gaps and the fit checks per module; s11_assembly checks the modules placed together.
for _n, _h in (('S11Board', 'B8906F'), ('S11LeafD', '4E995E'), ('S11SlateL', '6F7DAA')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

S11_WINDOWS = (-54, -38, -20, 14, 34, 54)                  # house window centres (local x = map x)
S11_BOXES = (('WindowFlowerBoxA', -54), ('WindowFlowerBoxB', -20), ('WindowFlowerBoxC', 54))
S11_DOOR_X = -3.0
S11_GLOW = ((4.5, 7.45, 0.3), (5.9, 9.05, 1.7))             # the kept lamp glow block, BackDoor local axes

def m_const(col): return lambda n, c: col

def ext(p, sec, axis, a0, a1, colfn, ch0=0.0, ch1=0.0):
    """A straight closed solid: a section [(s, t)] run along an axis from a0 to a1, its end edges cut by ch0 and ch1.
    axis 'x': the section is (y, z); 'y': (x, z); 'z': (x, y). colfn = a colour name or f(normal, centre)."""
    pt = {'x': lambda s, t, a: (a, s, t), 'y': lambda s, t, a: (s, a, t), 'z': lambda s, t, a: (s, t, a)}[axis]
    rings = []
    if ch0: rings.append([pt(s, t, a0) for s, t in inset2(sec, ch0)])
    rings.append([pt(s, t, a0 + ch0) for s, t in sec]); rings.append([pt(s, t, a1 - ch1) for s, t in sec])
    if ch1: rings.append([pt(s, t, a1) for s, t in inset2(sec, ch1)])
    bq_solid(p, rings, colfn if callable(colfn) else m_const(colfn))

def fsec(s0, s1, t0, t1, ch):
    """A rectangle section with its two front corners (at t1) cut by ch."""
    return [(s0, t0), (s1, t0), (s1, t1 - ch), (s1 - ch, t1), (s0 + ch, t1), (s0, t1 - ch)]

def pframe(sk, o, i, d1, d0, din, col, side=None, bottom=True):
    """A flat frame facing +z: outer rectangle o = (x0, x1, y0, y1), opening i = (a0, a1, b0, b1). Mitred front at
    d1, outer edges back to d0 (bottom one only if bottom), opening edges back to din (None: no opening edges)."""
    (x0, x1, y0, y1), (a0, a1, b0, b1) = o, i; side = side or col
    sk.f([(x0, y0, d1), (a0, b0, d1), (a0, b1, d1), (x0, y1, d1)], col, (0, 0, 1))
    sk.f([(x1, y0, d1), (x1, y1, d1), (a1, b1, d1), (a1, b0, d1)], col, (0, 0, 1))
    sk.f([(x0, y1, d1), (a0, b1, d1), (a1, b1, d1), (x1, y1, d1)], col, (0, 0, 1))
    if b0 > y0 + 1e-6: sk.f([(x0, y0, d1), (x1, y0, d1), (a1, b0, d1), (a0, b0, d1)], col, (0, 0, 1))
    bx(sk, (x0, y0, d0), (x1, y1, d1), side, faces='xXY' + ('y' if bottom else ''))
    if din is not None:
        sk.f([(a0, b0, din), (a0, b1, din), (a0, b1, d1), (a0, b0, d1)], side, (1, 0, 0))
        sk.f([(a1, b0, din), (a1, b1, din), (a1, b1, d1), (a1, b0, d1)], side, (-1, 0, 0))
        sk.f([(a0, b1, din), (a1, b1, din), (a1, b1, d1), (a0, b1, d1)], side, (0, -1, 0))
        if b0 > y0 + 1e-6: sk.f([(a0, b0, din), (a1, b0, din), (a1, b0, d1), (a0, b0, d1)], side, (0, 1, 0))

def mirror_x(b):
    """Mirror every piece in X (Roblox x = Blender x) and turn the faces back outward."""
    for p in b.pieces.values():
        bmesh.ops.scale(p.bm, vec=(-1.0, 1.0, 1.0), verts=p.bm.verts); bmesh.ops.reverse_faces(p.bm, faces=p.bm.faces[:])

# ---- checks
def s11_tri(p, mat=None):
    """A triangulated copy of a piece's mesh (Blender axes), moved by mat."""
    t = p.bm.copy(); bmesh.ops.triangulate(t, faces=t.faces[:])
    if mat is not None: bmesh.ops.transform(t, matrix=mat, verts=t.verts)
    t.normal_update(); return t

def s11_join(parts):
    """parts = [(label, piece, matrix or None)]: one triangulated bmesh and each label's face range."""
    bm = bmesh.new(); bm.faces.layers.int.new('col'); bm.faces.layers.int.new('sm'); ranges = []
    for lab, p, mat in parts:
        t = s11_tri(p, mat); me = bpy.data.meshes.new('t'); t.to_mesh(me); t.free()
        n0 = len(bm.faces); bm.from_mesh(me); bpy.data.meshes.remove(me); ranges.append((lab, n0, len(bm.faces)))
    bm.faces.ensure_lookup_table(); bm.normal_update(); return bm, ranges

def s11_label(ranges, idx):
    for lab, a, c_ in ranges:
        if a <= idx < c_: return lab
    return '?'

def s11_close(bm, ranges, close_lim=0.02, cross_only=False):
    """Same-facing faces in different colours closer than close_lim, by ray from each face (as s10_check)."""
    tree = BVHTree.FromBMesh(bm); cl = bm.faces.layers.int['col']; R = lambda v: (round(v.x, 3), round(v.z, 3), round(-v.y, 3)); close = {}
    for f in bm.faces:
        if f.calc_area() < 1e-6: continue
        nn = f.normal; cen = f.calc_center_median(); la = s11_label(ranges, f.index)
        for p0 in [cen] + [cen.lerp(v.co, 0.8) for v in f.verts]:
            o = p0 + nn * 1e-3; t0 = 0.0
            for _ in range(8):
                lim = close_lim + 1e-3 - t0
                if lim <= 0: break
                loc, nrm, idx, dist = tree.ray_cast(o - nn * t0, -nn, lim)
                if loc is None: break
                t0 += dist + 1e-5
                if idx == f.index: continue
                g_ = bm.faces[idx]; lb = s11_label(ranges, idx)
                if cross_only and la.split('#')[0] == lb.split('#')[0]: continue
                if nrm.dot(nn) > 0.98 and g_[cl] != f[cl]:
                    k = f'{la}:{K.NAMES[f[cl]]} over {lb}:{K.NAMES[g_[cl]]}'
                    e = close.setdefault(k, {'n': 0, 'at': R(p0), 'gap': round(t0 - 1e-3, 4)}); e['n'] += 1
    return close

def rb_verts(p):
    """A piece's vertices in Roblox axes."""
    return [(v.co.x, v.co.z, -v.co.y) for v in p.bm.verts]

def box_dist(q, lo, hi):
    """Signed distance from a point to an axis-aligned box (negative inside)."""
    d = [max(lo[i] - q[i], 0.0, q[i] - hi[i]) for i in range(3)]
    out = math.sqrt(sum(v * v for v in d))
    if out > 0: return out
    return -min(min(q[i] - lo[i], hi[i] - q[i]) for i in range(3))

def tri_samples(bm, n=8):
    """Points over every triangle of a triangulated bmesh (Roblox axes): a barycentric grid, edges and corners."""
    out = []
    for f in bm.faces:
        a, b_, c = [Vector((v.co.x, v.co.z, -v.co.y)) for v in f.verts[:3]]
        for i in range(n + 1):
            for j in range(n + 1 - i):
                out.append(a + (b_ - a) * (i / n) + (c - a) * (j / n))
    return out

def s11_check(b, kind, close_lim=0.02):
    """Checks for one module (local axes). Prints and stores: triangles; bounds; the deepest z below y 7 and above y 7
    against the limits (below y 7: 1.7; above: the BackDoor hood 3.1 and lamp housing 1.8, everything else 1.7);
    anything behind the wall face (z < -0.02, and x < -0.02 for the corner post) outside the post caps and bands;
    same-facing faces of different colours closer than close_lim; the nearest reserved colour. Extra per kind: bay
    boards inside x -3.425..3.425 and the board colours; window x inside -7.9..7.9; flower box z <= 1.65 and the
    flower head heights; drainpipes inside their x bands and the shoe front; the lamp housing against the glow block
    and the east hood bracket against the housing."""
    out = {'kind': kind}; ok = True
    bm, ranges = s11_join([(nm, p, None) for nm, p in b.pieces.items()])
    out['triangles'] = len(bm.faces)
    vs = [(v.co.x, v.co.z, -v.co.y) for v in bm.verts]
    out['bounds'] = [[round(min(v[i] for v in vs), 3) for i in range(3)], [round(max(v[i] for v in vs), 3) for i in range(3)]]
    lim_hi = lambda nm: 3.1 if (kind == 'door' and nm.startswith('Hood')) else (1.8 if (kind == 'door' and nm.startswith('Lamp')) else 1.7)
    low = (-1e9, None); high = {}; behind = []; allowed = []
    for nm, p in b.pieces.items():
        pv = rb_verts(p)
        for x, y, z in pv:
            if y < 7.0 and z > low[0]: low = (z, nm)
            if y >= 7.0:
                lim = lim_hi(nm); e = high.setdefault(lim, (-1e9, None))
                if z > e[0]: high[lim] = (z, nm)
        zmin = min(v[2] for v in pv); xmin = min(v[0] for v in pv)
        back = min(zmin, xmin) if kind == 'corner' else zmin
        if back < -0.02:
            if kind in ('post', 'corner') and (nm.startswith('Cap') or nm.startswith('Band')): allowed.append((nm, round(back, 3)))
            else: behind.append((nm, round(back, 3)))
    out['deepest_below_y7'] = [round(low[0], 3), low[1], 1.7, low[0] <= 1.7 + 1e-6]
    out['deepest_above_y7'] = {str(lim): [round(z, 3), nm, z <= lim + 1e-6] for lim, (z, nm) in sorted(high.items())}
    ok = ok and out['deepest_below_y7'][3] and all(v[2] for v in out['deepest_above_y7'].values())
    out['behind_wall'] = behind; out['behind_wall_allowed'] = allowed; ok = ok and not behind
    if allowed: ok = ok and all(v >= -1.0 - 1e-6 for _, v in allowed)
    out['close'] = s11_close(bm, ranges, close_lim); ok = ok and not out['close']
    out['nearest_reserved'] = colour_report(b)['nearest_reserved']; ok = ok and out['nearest_reserved'][0] >= 70
    print(f'S11 {b.name}: triangles {out["triangles"]}, bounds (local) {out["bounds"]}')
    print(f'S11 {b.name}: deepest z below y 7 {out["deepest_below_y7"][0]} ({out["deepest_below_y7"][1]}) limit 1.7;'
          f' above y 7 ' + ', '.join(f'{v[0]} ({v[1]}) limit {lim}' for lim, v in out['deepest_above_y7'].items()))
    print(f'S11 {b.name}: behind the wall face (< -0.02): {behind or "none"}; allowed (post caps over the fence top, to -1.0): {allowed or "none"}')
    print(f'S11 {b.name}: same-facing faces of different colours closer than {close_lim}: {out["close"] or "none"}')
    print(f'S11 {b.name}: nearest reserved colour {out["nearest_reserved"]}')
    if kind == 'bay':
        pv = rb_verts(b.pieces['Boards']); x0 = min(v[0] for v in pv); x1 = max(v[0] for v in pv)
        out['boards_x'] = [round(x0, 4), round(x1, 4), x0 >= -3.425 - 1e-6 and x1 <= 3.425 + 1e-6]; ok = ok and out['boards_x'][2]
        rgb = [round(v * 255) for v in K.RGB[ci('S11Board')]]
        out['board_variation_B8906F_to_reserved'] = {nm: round(math.sqrt(sum((rgb[k] - r[k]) ** 2 for k in range(3))), 1) for nm, r in RESERVED.items()}
        print(f'S11 {b.name}: boards x {out["boards_x"][0]}..{out["boards_x"][1]} inside -3.425..3.425: {"OK" if out["boards_x"][2] else "FAIL"};'
              f' board colour B8906F to reserved {out["board_variation_B8906F_to_reserved"]}')
    if kind == 'window':
        out['x'] = [out['bounds'][0][0], out['bounds'][1][0], out['bounds'][0][0] >= -7.9 and out['bounds'][1][0] <= 7.9]; ok = ok and out['x'][2]
        print(f'S11 {b.name}: x {out["x"][0]}..{out["x"][1]} inside -7.9..7.9: {"OK" if out["x"][2] else "FAIL"}')
    if kind == 'box':
        zmax = out['bounds'][1][2]; fv = rb_verts(b.pieces['Flowers']); y0 = min(v[1] for v in fv); y1 = max(v[1] for v in fv)
        heads = [round(y, 3) for y in b.notes.get('head_y', [])]
        out['box'] = {'z_max': zmax, 'z_ok': zmax <= 1.65 + 1e-6, 'flower_y': [round(y0, 3), round(y1, 3)], 'head_extent_y': b.notes.get('head_extent'),
                      'heads_ok': bool(heads) and min(heads) >= 6.0 - 1e-6 and max(heads) <= 7.25 + 1e-6,
                      'leaves': b.notes.get('leaves'), 'flowers': len(heads)}
        ok = ok and out['box']['z_ok'] and out['box']['heads_ok']
        print(f'S11 {b.name}: z max {zmax} (limit 1.65), flower head centres y [{min(heads)}, {max(heads)}] (6.0..7.25), petal extent y {out["box"]["head_extent_y"]}, leaves {out["box"]["leaves"]}, trailing ends y {b.notes.get("trail_ends")}, flowers {len(heads)}')
    if kind == 'siding':
        out['pipes'] = {}
        for tag, lo_, hi_ in (('W', -63.3, -62.1), ('E', 45.3, 46.1)):
            pv = [v for nm in ('Pipe', 'Hopper', 'PipeBrackets') for v in rb_verts(b.pieces[nm + tag])]
            x0 = min(v[0] for v in pv); x1 = max(v[0] for v in pv); shoe = max(v[2] for v in rb_verts(b.pieces['Pipe' + tag]))
            good = x0 >= lo_ - 1e-6 and x1 <= hi_ + 1e-6 and shoe <= 1.6 + 1e-6
            out['pipes'][tag] = {'x': [round(x0, 4), round(x1, 4)], 'band': [lo_, hi_], 'shoe_front_z': round(shoe, 3), 'ok': good}; ok = ok and good
            print(f'S11 {b.name}: drainpipe {tag} x {round(x0, 4)}..{round(x1, 4)} inside {lo_}..{hi_}, shoe front z {round(shoe, 3)} (<= 1.6): {"OK" if good else "FAIL"}')
    if kind == 'door':
        lo_, hi_ = S11_GLOW
        hb = bmesh.new()
        for nm in ('LampHousing', 'LampMount'):
            t = s11_tri(b.pieces[nm]); me = bpy.data.meshes.new('t'); t.to_mesh(me); t.free(); hb.from_mesh(me); bpy.data.meshes.remove(me)
        bmesh.ops.triangulate(hb, faces=hb.faces[:]); hb.normal_update()
        ss = tri_samples(hb, 10); dmin = min(box_dist(q, lo_, hi_) for q in ss); inside = sum(1 for q in ss if box_dist(q, lo_, hi_) <= 0)
        htree = BVHTree.FromBMesh(hb)
        gb = bmesh.new(); bmesh.ops.create_cube(gb, size=1.0)
        bmesh.ops.scale(gb, vec=(hi_[0] - lo_[0], hi_[2] - lo_[2], hi_[1] - lo_[1]), verts=gb.verts)
        bmesh.ops.translate(gb, vec=B([(lo_[i] + hi_[i]) / 2 for i in range(3)]), verts=gb.verts)
        bmesh.ops.triangulate(gb, faces=gb.faces[:]); gtree = BVHTree.FromBMesh(gb)
        hits = len(htree.overlap(gtree))
        for q in tri_samples(gb, 24):
            loc, nrm, idx, dd = htree.find_nearest(B(q))
            if loc is not None: dmin = min(dmin, dd)
        gb.free()
        eb = bmesh.new(); t = s11_tri(b.pieces['HoodBracketE']); me = bpy.data.meshes.new('t'); t.to_mesh(me); t.free(); eb.from_mesh(me); bpy.data.meshes.remove(me)
        bmesh.ops.triangulate(eb, faces=eb.faces[:]); etree = BVHTree.FromBMesh(eb); bmin = 1e9
        for q in tri_samples(eb, 10):
            loc, nrm, idx, dd = htree.find_nearest(B(q))
            if loc is not None: bmin = min(bmin, dd)
        for q in ss:
            loc, nrm, idx, dd = etree.find_nearest(B(q))
            if loc is not None: bmin = min(bmin, dd)
        eb.free(); hb.free()
        good = dmin > 0 and inside == 0 and hits == 0 and bmin >= 0.2
        out['lamp'] = {'glow_block': [list(lo_), list(hi_)], 'min_gap': round(dmin, 4), 'samples_inside_block': inside, 'faces_cutting_block': hits,
                       'east_bracket_to_housing': round(bmin, 4), 'ok': good}; ok = ok and good
        print(f'S11 {b.name}: lamp housing to glow block min gap {round(dmin, 4)} (> 0), housing samples inside the block {inside}, faces cutting it {hits};'
              f' east hood bracket to housing {round(bmin, 4)} (>= 0.2): {"OK" if good else "FAIL"}')
    out['ok'] = bool(ok); print(f'S11 {b.name}: {"ALL OK" if ok else "PROBLEM"}')
    b.notes['s11'] = out; bm.free()

# ---- fence
BAY_X = (-2.945, -1.965, -0.990, -0.005, 0.995, 1.985, 2.955)
BAY_W = (0.92, 0.96, 0.91, 0.98, 0.94, 0.96, 0.90)

def fence_bay(name, dark, knot, mirror):
    """Fence bay between two posts 8.25 apart: seven dog-ear boards in the 6.85 clear span, two chamfered rails with
    hex nail heads, a kickboard and (A, B) a knot on the fifth board. B is A mirrored in X."""
    b = Build(name); b.pivot_note = 'fence garden face at ground level, bay middle'
    bd = b.piece('Boards')
    for i, (cx, w) in enumerate(zip(BAY_X, BAY_W)):
        x0, x1 = cx - w / 2, cx + w / 2; E = 0.35
        ext(bd, [(x0, 0.7), (x1, 0.7), (x1, 12.0 - E), (x1 - E, 12.0), (x0 + E, 12.0), (x0, 12.0 - E)], 'z', 0.03, 0.17,
            'S11Board' if i in dark else 'Wood', ch1=0.025)
    rl = b.piece('Rails')
    for yc in (2.30, 9.95):
        y0, y1, c = yc - 0.425, yc + 0.425, 0.05
        ext(rl, [(y0, 0.17), (y1, 0.17), (y1, 0.46 - c), (y1 - c, 0.46), (y0 + c, 0.46), (y0, 0.46 - c)], 'x', -3.425, 3.425, 'WoodL')
    kb = b.piece('Kick'); ext(kb, [(0.0, 0.0), (0.70, 0.0), (0.70, 0.17), (0.67, 0.20), (0.0, 0.20)], 'x', -3.425, 3.425, 'WoodD')
    nl = b.piece('Nails')
    for x in (-3.0, 3.0):
        for y in (2.30, 9.95):
            oprism(nl, (x, y, 0.44), (1, 0, 0), (0, 1, 0), (0, 0, 1), oval(0.095, 0.095, 6, math.pi / 6), 0.08, 'WoodD')
    if knot:
        kn = b.piece('Knot')
        oprism(kn, (BAY_X[4], 5.9, 0.165), (1, 0, 0), (0, 1, 0), (0, 0, 1),
               [(0.0, -0.31), (0.07, -0.13), (0.115, 0.03), (0.06, 0.18), (0.0, 0.31), (-0.06, 0.18), (-0.115, 0.03), (-0.07, -0.13)], 0.03, 'WoodS')
    b.forbid('Nails', 'Boards'); b.forbid('Knot', 'Rails')
    if mirror: mirror_x(b)
    s11_check(b, 'bay')
    return b

def post_parts(b, post, collar, band, cap, top):
    """Post, foot collar, cap band, cap (light top, mid sides) and the sloped cap top, from plan sections (x, z)."""
    po = b.piece('Post'); ext(po, post, 'y', 0.45, 12.0, 'WoodS')
    co = b.piece('Collar'); ext(co, collar, 'y', -0.03, 0.50, 'WoodL', ch1=0.04)   # sunk 0.03: its base is not level with the kickboard's
    bn = b.piece('Band'); ext(bn, band, 'y', 12.0, 12.16, 'WoodS')
    cp = b.piece('Cap'); ext(cp, cap, 'y', 12.16, 12.59, lambda n, c: 'WoodL' if n[1] > 0.5 else 'Wood', ch0=0.03, ch1=0.04)
    sk = Sk(cp); (bx0, bz0), (bx1, bz1), ridge = top
    q = [(bx0, 12.59, bz0), (bx1, 12.59, bz0), (bx1, 12.59, bz1), (bx0, 12.59, bz1)]
    r0 = (ridge[0], 12.95, ridge[1]); r1 = (ridge[0], 12.95, ridge[2])
    sk.f([q[3], q[2], r1], 'WoodL', (0, 0.4, 1)); sk.f([q[1], q[0], r0], 'WoodL', (0, 0.4, -1))
    if ridge[1] == ridge[2]:
        sk.f([q[2], q[1], r0], 'WoodL', (1, 0.4, 0)); sk.f([q[0], q[3], r0], 'WoodL', (-1, 0.4, 0))
    else:
        sk.f([q[2], q[1], r0, r1], 'WoodL', (1, 0.4, 0)); sk.f([q[0], q[3], r1, r0], 'WoodL', (-1, 0.4, 0))
    sk.done()

def fence_post():
    """Plain post 1.4 wide between bays: post, foot collar, cap band and cap running back over the 1.0 thick fence top."""
    b = Build('FencePost'); b.pivot_note = 'fence garden face at ground level, post middle'
    post_parts(b, fsec(-0.7, 0.7, 0.0, 0.46, 0.045), fsec(-0.775, 0.775, 0.0, 0.56, 0.04),
               [(-0.76, -1.0), (0.76, -1.0), (0.76, 0.56), (-0.76, 0.56)], [(-0.835, -1.0), (0.835, -1.0), (0.835, 0.60), (-0.835, 0.60)],
               ((-0.765, -0.93), (0.765, 0.53), (0.0, -0.30, -0.10)))
    s11_check(b, 'post')
    return b

def fence_corner_post():
    """Corner post 1.5 square in the inner corner of two walls (planes x = 0 and z = 0, garden at x > 0, z > 0). The
    same shape both ways round, so one turn of 0, 90, 180 or 270 degrees fits any inner corner. Cap and band run back
    over both wall tops to -1.0."""
    b = Build('FenceCornerPost'); b.pivot_note = 'inner corner at ground level; wall faces x = 0 and z = 0'
    sq = lambda a, c, ch: [(a, a), (c, a), (c, c - ch), (c - ch, c), (a, c)]
    post_parts(b, sq(0.0, 1.5, 0.045), sq(0.0, 1.6, 0.04), [(-1.0, -1.0), (1.6, -1.0), (1.6, 1.6), (-1.0, 1.6)],
               [(-1.0, -1.0), (1.67, -1.0), (1.67, 1.67), (-1.0, 1.67)], ((-0.93, -0.93), (1.60, 1.60), (0.335, 0.335, 0.335)))
    s11_check(b, 'corner')
    return b

# ---- house
def drainpipe(b, tag, x):
    """Round 8-sided downpipe (flats on the x sides) standing off the wall at z 0.8, a hopper head under the fascia,
    three collar brackets with stems back to the wall, and a kick-out shoe at the foot."""
    ph = math.pi / 8; pp = b.piece('Pipe' + tag)
    rings, _ = sweep_rings([(x, 28.6, 0.8), (x, 1.5, 0.8), (x, 1.12, 0.85), (x, 0.84, 1.0), (x, 0.66, 1.22)], [0.4] * 5, 8, up=(1, 0, 0), ph=ph)
    loft(pp, rings, 'Slate', caps=(None, 'N9Iron'))
    hp = b.piece('Hopper' + tag); W = 0.39
    rr = lambda y, z0, z1: [(x - W, y, z0), (x + W, y, z0), (x + W, y, z1), (x - W, y, z1)]
    loft(hp, [rr(28.40, 0.40, 1.20), rr(28.85, 0.10, 1.32), rr(29.16, 0.10, 1.32), rr(29.16, 0.07, 1.37), rr(29.33, 0.07, 1.37)],
         lambda k, i: 'N9Iron' if k == 3 else 'Slate', caps=('Slate', 'N9Iron'))
    br = b.piece('PipeBrackets' + tag)
    for yb in (7.0, 15.0, 23.0):
        lathe2(br, x, 0.8, [(0.4275, yb - 0.1), (0.4275, yb + 0.1)], 8, 'N9Iron', ph=ph, caps=('N9Iron', 'N9Iron'))
        ext(br, [(yb - 0.08, 0.03), (yb + 0.08, 0.03), (yb + 0.08, 0.42), (yb - 0.08, 0.42)], 'x', x - 0.09, x + 0.09, 'N9Iron')
    b.forbid('PipeBrackets' + tag, 'Hopper' + tag)

def house_siding():
    """The south house wall face, map x -65.5..65.5, y 0..30: ten clapboard courses as one stepped skin, a bottom
    skirt, a top fascia and two drainpipes. Pivot = map (0, 0, -50), local x = map x."""
    b = Build('HouseSiding'); b.pivot_note = 'map (0, 0, -50): wall face at ground level, local x = map x'; b.map_pivot = (0.0, 0.0, -50.0)
    X0, X1 = -65.5, 65.5
    sd = b.piece('Siding'); sk = Sk(sd); prof = []
    for k in range(10):
        y0 = 3.0 * k; prof += [(y0, 0.045), (y0 + 0.065, 0.16), (y0 + 0.13, 0.16)]
    prof.append((30.0, 0.045))
    for (ya, za), (yb, zb) in zip(prof, prof[1:]):
        sk.f([(X0, ya, za), (X1, ya, za), (X1, yb, zb), (X0, yb, zb)], 'Stone' if yb - ya > 1 else 'StoneS', (0, -(zb - za), yb - ya))
    sk.done()
    tr = b.piece('Trim')
    ext(tr, [(0.0, 0.0), (0.75, 0.0), (0.75, 0.21), (0.72, 0.24), (0.0, 0.24)], 'x', X0, X1, 'StoneL')
    ext(tr, [(29.35, 0.0), (29.35, 0.23), (29.38, 0.26), (30.0, 0.26), (30.0, 0.0)], 'x', X0, X1, 'Daisy')
    drainpipe(b, 'W', -62.7); drainpipe(b, 'E', 45.7)
    s11_check(b, 'siding')
    return b

def heart_outline(cx, cy, w, h, n=96):
    pts = [(16 * math.sin(t) ** 3, 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
           for t in (2 * math.pi * i / n for i in range(n))]
    y0 = min(p[1] for p in pts); y1 = max(p[1] for p in pts)
    return [(cx + px / 32.0 * w, cy + (py - (y0 + y1) / 2) / (y1 - y0) * h) for px, py in pts], cy + (0 - (y0 + y1) / 2) / (y1 - y0) * h

def ray_poly(o, a, poly):
    """Farthest hit of a ray from o at angle a on a closed polygon."""
    dx, dy = math.cos(a), math.sin(a); best = None
    for (x1, y1), (x2, y2) in zip(poly, poly[1:] + poly[:1]):
        ex, ey = x2 - x1, y2 - y1; den = dx * ey - dy * ex
        if abs(den) < 1e-12: continue
        t = ((x1 - o[0]) * ey - (y1 - o[1]) * ex) / den; s = ((x1 - o[0]) * dy - (y1 - o[1]) * dx) / den
        if t > 1e-9 and -1e-9 <= s <= 1 + 1e-9 and (best is None or t > best): best = t
    return (o[0] + dx * best, o[1] + dy * best)

def shutter(p, xc):
    """Shutter 2.3 x 11.9 (x xc +- 1.15, y 7.05..18.95, front z 0.58): stiles, bottom rail, ten louvres over a dark
    backing, a top panel with a recessed heart."""
    sk = Sk(p); X0, X1, Y0, Y1, ZF, ZB = xc - 1.15, xc + 1.15, 7.05, 18.95, 0.58, 0.05
    a0, a1, yb, yt = X0 + 0.26, X1 - 0.26, 7.41, 16.95
    sk.f([(X0, Y0, ZF), (a0, Y0, ZF), (a0, yt, ZF), (X0, yt, ZF)], 'LavS', (0, 0, 1))
    sk.f([(a1, Y0, ZF), (X1, Y0, ZF), (X1, yt, ZF), (a1, yt, ZF)], 'LavS', (0, 0, 1))
    sk.f([(a0, Y0, ZF), (a1, Y0, ZF), (a1, yb, ZF), (a0, yb, ZF)], 'LavS', (0, 0, 1))
    bx(sk, (X0, Y0, ZB), (X1, Y1, ZF), 'LavS', faces='xXyY')
    sk.f([(a0, yb, 0.20), (a0, yt, 0.20), (a0, yt, ZF), (a0, yb, ZF)], 'LavS', (1, 0, 0))
    sk.f([(a1, yb, 0.20), (a1, yt, 0.20), (a1, yt, ZF), (a1, yb, ZF)], 'LavS', (-1, 0, 0))
    sk.f([(a0, yb, 0.20), (a1, yb, 0.20), (a1, yb, ZF), (a0, yb, ZF)], 'LavS', (0, 1, 0))
    sk.f([(a0, yt, 0.20), (a1, yt, 0.20), (a1, yt, ZF), (a0, yt, ZF)], 'LavS', (0, -1, 0))
    sk.f([(a0, yb, 0.20), (a1, yb, 0.20), (a1, yt, 0.20), (a0, yt, 0.20)], 'Slate', (0, 0, 1))
    pitch = (yt - yb) / 10
    for k in range(10):
        y = yt - 0.07 - k * pitch
        bt, ft, fb, bb = (y, 0.22), (y - 0.40, 0.54), (y - 0.50, 0.54), (y - 0.10, 0.22)
        sk.f([(a0, *bt), (a1, *bt), (a1, *ft), (a0, *ft)], 'LavS', (0, 0.62, 0.78))
        sk.f([(a0, *ft), (a1, *ft), (a1, *fb), (a0, *fb)], 'LavS', (0, 0, 1))
        sk.f([(a0, *fb), (a1, *fb), (a1, *bb), (a0, *bb)], 'Slate', (0, -0.62, -0.78))
    hc, hcy = xc, 17.95; poly, sy = heart_outline(hc, hcy, 0.9, 0.85)
    o = (hc, sy); corners = [(X0, yt), (X1, yt), (X1, Y1), (X0, Y1)]
    angs = sorted({2 * math.pi * i / 16 + 0.01 for i in range(16)} | {math.atan2(cy_ - o[1], cx_ - o[0]) % (2 * math.pi) for cx_, cy_ in corners})
    H = [ray_poly(o, a, poly) for a in angs]; Rr = [ray_poly(o, a, corners) for a in angs]; n = len(angs); HB = 0.30
    for i in range(n):
        j = (i + 1) % n
        sk.f([(*H[i], ZF), (*H[j], ZF), (*Rr[j], ZF), (*Rr[i], ZF)], 'LavS', (0, 0, 1))
        mx, my = (H[i][0] + H[j][0]) / 2, (H[i][1] + H[j][1]) / 2
        sk.f([(*H[i], ZF), (*H[j], ZF), (*H[j], HB), (*H[i], HB)], 'Slate', (o[0] - mx, o[1] - my, 0))
        sk.f([(*o, HB), (*H[i], HB), (*H[j], HB)], 'N9Iron', (0, 0, 1))
    sk.done()

def curtain(p, s):
    """A tied-back pleated curtain between the pane (z 0.25) and the mullions (z 0.46), on side s (+1 right)."""
    sk = Sk(p); rows = [(18.55, 2.95, 0.13), (15.6, 3.25, 0.12), (12.5, 4.02, 0.05), (11.95, 3.98, 0.05), (7.45, 3.15, 0.13)]
    grid = []
    for y, xin, amp in rows:
        grid.append([(s * (4.57 + (xin - 4.57) * j / 6), y, 0.355 + (amp / 2 if j % 2 == 0 else -amp / 2)) for j in range(7)])
    for r in range(len(rows) - 1):
        for j in range(6):
            col = 'LavL' if (j % 2 == 0) == (s > 0) else 'Lav'
            sk.f([grid[r][j], grid[r][j + 1], grid[r + 1][j + 1], grid[r + 1][j]], col, (0, 0, 1))
    xa, xb = sorted((s * 3.93, s * 4.58))
    bx(sk, (xa, 11.92, 0.27), (xb, 12.53, 0.45), 'LavS', faces='yYZ' + ('x' if s > 0 else 'X'))
    sk.done()

def house_window():
    """Window used six times: casing, blue inner frame, pane, cross mullions, tied-back curtains, sill, scalloped
    apron, head trim and cap, louvred shutters with hearts. Pivot = window middle in x, ground level, wall face."""
    b = Build('HouseWindow'); b.pivot_note = 'window middle in x, ground level, wall face (map x -54, -38, -20, 14, 34, 54; z -50)'
    ca = b.piece('Casing'); sk = Sk(ca)
    pframe(sk, (-5.45, 5.45, 6.97, 19.45), (-4.90, 4.90, 7.10, 18.90), 0.50, 0.05, None, 'Daisy', bottom=False); sk.done()
    fr = b.piece('Frame'); sk = Sk(fr)
    pframe(sk, (-4.90, 4.90, 7.10, 18.90), (-4.60, 4.60, 7.40, 18.60), 0.60, 0.50, 0.25, 'Slate')
    sk.f([(-4.6, 7.4, 0.25), (4.6, 7.4, 0.25), (4.6, 18.6, 0.25), (-4.6, 18.6, 0.25)], 'SkyL', (0, 0, 1)); sk.done()
    mu = b.piece('Mullions'); sk = Sk(mu)
    bx(sk, (-0.14, 7.40, 0.46), (0.14, 18.60, 0.68), 'Daisy', faces='xXZ')
    for xa, xb in ((-4.60, -0.14), (0.14, 4.60)): bx(sk, (xa, 13.26, 0.46), (xb, 13.54, 0.68), 'Daisy', faces='yYZ')
    sk.done()
    for s, nm in ((-1, 'CurtainL'), (1, 'CurtainR')): curtain(b.piece(nm), s)
    sl = b.piece('Sill'); ext(sl, [(6.55, 0.0), (6.55, 1.42), (6.92, 1.42), (6.97, 1.37), (6.97, 0.0)], 'x', -5.85, 5.85, 'Daisy')
    ap = b.piece('Apron'); sk = Sk(ap); pts = [(-5.225, 5.89)]
    for c in (-3.2, 0.0, 3.2):
        pts += [(c - 1.3 + 0.65 * k, 5.89 + 0.16 * math.sin(math.pi * k / 4)) for k in range(5)]
    pts.append((5.225, 5.89))
    for (xa, ya), (xb, yb) in zip(pts, pts[1:]):
        sk.f([(xa, ya, 0.50), (xb, yb, 0.50), (xb, 6.55, 0.50), (xa, 6.55, 0.50)], 'StoneL', (0, 0, 1))
        sk.f([(xa, ya, 0.05), (xb, yb, 0.05), (xb, yb, 0.50), (xa, ya, 0.50)], 'StoneL', (yb - ya, -(xb - xa), 0))
    for x, sx in ((-5.225, -1), (5.225, 1)): sk.f([(x, 5.89, 0.05), (x, 6.55, 0.05), (x, 6.55, 0.50), (x, 5.89, 0.50)], 'StoneL', (sx, 0, 0))
    sk.done()
    hd = b.piece('Head')
    ext(hd, [(19.45, 0.05), (19.45, 0.62), (19.80, 0.62), (19.80, 0.05)], 'x', -5.6, 5.6, 'StoneL')
    ext(hd, [(19.80, 0.0), (19.80, 0.84), (19.94, 0.98), (20.10, 0.98), (20.13, 0.95), (20.13, 0.0)], 'x', -6.0, 6.0, 'Daisy')
    for s, nm in ((-1, 'ShutterL'), (1, 'ShutterR')): shutter(b.piece(nm), s * 6.7)
    b.forbid('Curtain', 'Mullions'); b.forbid('Curtain', 'Frame'); b.forbid('Shutter', 'Casing'); b.forbid('Shutter', 'Head')
    s11_check(b, 'window')
    return b

S11_OBST = [((-5.85, 6.55, -1.0), (5.85, 6.97, 1.42)), ((-5.225, 5.89, -1.0), (5.225, 6.55, 0.50)),
            ((-5.45, 6.97, -1.0), (5.45, 19.45, 0.60)), ((-6.0, 19.45, -1.0), (6.0, 20.13, 0.98))]

def box_free(q, heads=(), pad=0.03):
    """A point the flower box plants may use: clear of the window sill, apron, casing and head, inside z 0.05..1.63
    and |x| <= 5.62, outside the box except over the soil, and not inside a flower head disc (z > 1.44 within the
    head radius in plan and less than 0.03 behind it)."""
    x, y, z = q
    if z > 1.63 or z < 0.05 or abs(x) > 5.62: return False
    for lo, hi in S11_OBST:
        if all(lo[i] - pad < q[i] < hi[i] + pad for i in range(3)): return False
    if -5.66 - pad < x < 5.66 + pad and 4.40 - pad < y < 5.86 + pad and 0.25 - pad < z < 1.37 + pad:
        if not (y >= 5.745 and -5.46 < x < 5.46 and 0.39 < z < 1.19): return False
    for c, r in heads:
        if z > c.z - 0.03 and math.hypot(x - c.x, y - c.y) < r: return False
    return True

def leaf_pts(base, d, side, L, W, fold=0.04):
    base = Vector(base); d = Vector(d).normalized(); side = Vector(side).normalized(); up = side.cross(d)
    if up.y < 0: up = -up
    tip = base + d * L; m = base + d * (0.45 * L); l = m + side * W - up * fold; r = m - side * W - up * fold
    pts = [base, tip, l, r]
    return pts + [(a + c) / 2 for a, c in ((base, l), (base, r), (tip, l), (tip, r), (l, r))]

def s11_flower_box(name, order, trail, seed):
    """Window flower box under a HouseWindow (same pivot): tapered box with a deep lip, bottom trim, soil, two
    brackets and a scalloped board on the wall under it; a mound of 15 cupped five-petal flowers in two staggered
    rows (back row in front of the sill, front row lower and further out), a bed of folded leaves, lower leaves over
    the lip and trailing stems hanging down the front. order = petal colour cycle, trail = x of the trailing stems."""
    b = Build(name); b.pivot_note = 'as HouseWindow: window middle in x, ground level, wall face'; rng = Rng(seed)
    bp = b.piece('Box'); ext(bp, [(-5.50, 0.27), (5.50, 0.27), (5.50, 1.19), (-5.50, 1.19)], 'y', 4.48, 4.66, 'WoodS', ch0=0.03)
    loft(bp, [[(-5.45, 4.66, 0.29), (5.45, 4.66, 0.29), (5.45, 4.66, 1.14), (-5.45, 4.66, 1.14)],
              [(-5.60, 5.68, 0.29), (5.60, 5.68, 0.29), (5.60, 5.68, 1.29), (-5.60, 5.68, 1.29)]], 'Wood')
    # deep lip: 0.30 tall (y 5.56..5.86), out to z 1.37
    sk = Sk(bp); LO = (-5.66, 5.66, 0.25, 1.37); IN = (-5.48, 5.48, 0.37, 1.21); BT = (-5.582, 5.582, 0.29, 1.272)
    rc = lambda r, y: [(r[0], y, r[2]), (r[1], y, r[2]), (r[1], y, r[3]), (r[0], y, r[3])]
    bx(sk, (LO[0], 5.56, LO[2]), (LO[1], 5.86, LO[3]), 'WoodL', faces='xXZ')
    o_, i_ = rc(LO, 5.86), rc(IN, 5.86); ob_, bb_ = rc(LO, 5.56), rc(BT, 5.56)
    cen = Vector((0, 5.86, 0.8))
    for k in range(4):
        j = (k + 1) % 4
        sk.f([o_[k], o_[j], i_[j], i_[k]], 'WoodL', (0, 1, 0))
        sk.f([ob_[k], ob_[j], bb_[j], bb_[k]], 'WoodL', (0, -1, 0))
        ia, ib = Vector(rc(IN, 5.75)[k]), Vector(rc(IN, 5.75)[j]); mid = (ia + ib) / 2
        sk.f([tuple(ia), tuple(ib), i_[j], i_[k]], 'WoodL', tuple(cen - mid))
    sk.f(rc(IN, 5.75), 'WoodD', (0, 1, 0)); sk.done()
    bk = b.piece('Brackets')
    for xb in (-3.7, 3.7):
        ext(bk, [(4.48, 0.04), (4.48, 0.95), (4.30, 0.52), (3.98, 0.24), (3.40, 0.04)], 'x', xb - 0.12, xb + 0.12, 'WoodS')
    # scalloped board on the wall under the box, between the brackets (three scallops), z 0.17..0.30
    ap = b.piece('Apron'); sk = Sk(ap); pts = []
    for c in (-2.33, 0.0, 2.33):
        pts += [(c - 1.165 + 0.29125 * k, 4.06 - 0.20 * math.sin(math.pi * k / 8)) for k in range(9)][0 if not pts else 1:]
    ZA, ZB, YT = 0.17, 0.30, 4.46
    for (xa, ya), (xb_, yb) in zip(pts, pts[1:]):
        sk.f([(xa, ya, ZB), (xb_, yb, ZB), (xb_, YT, ZB), (xa, YT, ZB)], 'StoneL', (0, 0, 1))
        sk.f([(xa, ya, ZA), (xb_, yb, ZA), (xb_, yb, ZB), (xa, ya, ZB)], 'StoneL', (yb - ya, -(xb_ - xa), 0))
    for (x, y), sx in ((pts[0], -1), (pts[-1], 1)): sk.f([(x, y, ZA), (x, YT, ZA), (x, YT, ZB), (x, y, ZB)], 'StoneL', (sx, 0, 0))
    sk.f([(pts[0][0], YT, ZA), (pts[-1][0], YT, ZA), (pts[-1][0], YT, ZB), (pts[0][0], YT, ZB)], 'StoneL', (0, 1, 0))
    sk.done()
    # flowers: 8 in a back row in front of the sill (centre z 1.47), 7 in a front row lower and further out (1.57);
    # flat to the garden with cupped petals (tips 0.07 forward) and a raised hex centre
    fl = b.piece('Flowers'); stp = b.piece('Stems'); sk = Sk(fl); heads = []; hn = []; head_y = []; ext_y = [9.0, 0.0]; stems = []
    rows = [(-4.55 + 1.3 * i, (6.80, 7.08, 6.88, 7.16, 6.84, 7.04, 6.92, 7.12)[i], 1.50, rng.r(0.5, 0.6)) for i in range(8)]
    rows += [(-3.9 + 1.3 * i, (6.26, 6.42, 6.18, 6.46, 6.30, 6.20, 6.40)[i], 1.585, rng.r(0.45, 0.58)) for i in range(7)]
    n = Vector((0, 0, 1)); U, W_ = Vector((1, 0, 0)), Vector((0, 1, 0)); CUP = 0.06
    for i, (x0, yc, zc, R) in enumerate(rows):
        x = x0 + rng.r(-0.03, 0.03); c = Vector((x, yc, zc)); petal = order[i % 3]; back = i < 8
        xb = x + rng.r(-0.25, 0.25); zb = rng.r(0.75, 0.95)
        if back: sp = [(xb, 5.77, zb), (xb, 5.95, zb + 0.06), (x * 0.6 + xb * 0.4, 6.15, 1.38), (x, 6.5, 1.455), (x, yc - 0.05, 1.455)]
        else: sp = [(xb, 5.77, zb), (xb, 5.95, zb + 0.06), (x * 0.6 + xb * 0.4, 6.0, 1.2), (x, yc - 0.12, 1.44), (x, yc - 0.04, 1.545)]
        stems.append((sp, back))
        sweep(stp, sp, [0.032, 0.032, 0.03, 0.024, 0.02], 'S11LeafD', sides=3, up=(1, 0, 0), caps=(False, True))
        ph = rng.r(0, 1.2)
        for k in range(5):
            a = ph + 2 * math.pi * k / 5; dr = U * math.cos(a) + W_ * math.sin(a); sd = n.cross(dr).normalized()
            b0 = c + dr * (0.08 * R) + n * 0.004; tip = c + dr * R + n * CUP
            s1 = c + dr * (0.55 * R) + sd * (0.38 * R) + n * (CUP * 0.6); s2 = c + dr * (0.55 * R) - sd * (0.38 * R) + n * (CUP * 0.6)
            for tri in ((b0, s1, tip), (b0, tip, s2)):
                q = [tuple(v) for v in tri]; sk.f(q, petal, tuple(n)); sk.f(q, petal, tuple(-n))
            for v in (tip, s1, s2): ext_y = [min(ext_y[0], v.y), max(ext_y[1], v.y)]
        heads.append((c, R + 0.05)); hn.append((c, R)); head_y.append(yc)
    sk.done()
    for c, R in hn:
        oprism(fl, c + n * 0.002, U, W_, n, oval(0.3 * R, 0.3 * R, 6, math.pi / 6), 0.058, 'WoodL')
    # leaf bed: folded leaves from the soil pointing up and out, kept clear of the window, the box and the heads
    lv = b.piece('Leaves'); sk = Sk(lv); n_up = 0; tries = 0
    hard = [BVHTree.FromBMesh(p_.bm) for p_ in (bp, bk)]
    ov_, of_ = [], []                                  # the window parts as solid boxes (0.02 bigger), so no leaf edge cuts a corner
    for lo, hi in S11_OBST:
        lo = [v - 0.02 for v in lo]; hi = [v + 0.02 for v in hi]; k0 = len(ov_)
        ov_ += [B((lo[0] if i & 1 == 0 else hi[0], lo[1] if i & 2 == 0 else hi[1], lo[2] if i & 4 == 0 else hi[2])) for i in range(8)]
        of_ += [tuple(k0 + q for q in f) for f in ((0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6), (0, 2, 6, 4), (1, 5, 7, 3))]
    hard.append(BVHTree.FromPolygons(ov_, of_, epsilon=0.0))
    def fits(base, d, side, L, Wd):
        q = leaf_pts(base, d, side, L, Wd)
        if not all(box_free(tuple(v), heads) for v in q[1:]): return False
        t = BVHTree.FromPolygons([B(tuple(v)) for v in q[:4]], [(0, 2, 1), (0, 1, 3)], epsilon=0.0)
        return not any(t.overlap(h) for h in hard)
    for i, (sp, back) in enumerate(stems):            # one leaf on each back-row stem, below the front heads
        if not back: continue
        a, c_ = Vector(sp[2]), Vector(sp[3]); sgn = (-1) ** i
        for t, k in ((0.5, 1.0), (0.3, 0.85), (0.7, 0.7)):
            base = a.lerp(c_, t); d = Vector((sgn * 0.85, 0.25, 0.3)); side = Vector((0, 0.5, 0.87)).cross(d)
            L = rng.r(0.7, 0.85) * k; Wd = L * rng.r(0.3, 0.36)
            if fits(base, d, side, L, Wd):
                leaf_fold(sk, tuple(base), tuple(d), tuple(side), L, Wd, 'BqLeaf'); n_up += 1; break
    while n_up < 32 and tries < 8000:
        tries += 1
        x = rng.r(-5.3, 5.3); base = Vector((x, 5.76, rng.r(0.5, 1.15)))
        d = Vector((rng.r(-0.7, 0.7), rng.r(0.45, 1.0), rng.r(0.3, 0.9))); side = Vector((0, 0.5, 0.87)).cross(d)
        L = rng.r(0.7, 1.1); Wd = L * rng.r(0.3, 0.36)
        if not fits(base, d, side, L, Wd): continue
        leaf_fold(sk, tuple(base), tuple(d), tuple(side), L, Wd, 'BqLeaf'); n_up += 1
    n_low = 0; tries = 0
    while n_low < 10 and tries < 6000:
        tries += 1
        x = -5.2 + 10.4 * (n_low + rng.r(0.1, 0.9)) / 10; base = Vector((x, 5.90, rng.r(1.44, 1.46)))
        d = Vector((rng.r(-0.5, 0.5), -0.8, rng.r(0.1, 0.2))); side = Vector((d.y, -d.x, 0))
        L = rng.r(0.7, 0.9); Wd = L * rng.r(0.3, 0.35)
        if not fits(base, d, side, L, Wd): continue
        leaf_fold(sk, tuple(base), tuple(d), tuple(side), L, Wd, 'S11LeafD'); n_low += 1
    sk.done()
    # trailing stems over the lip front and down the box face, four or five leaves each
    tsk = b.piece('Trailing'); n_tr = 0; ends = []
    for j, xt in enumerate(trail):
        s = 1.0 if xt > 0 else -1.0; dx = -0.06 * s; ye = 3.6 + 0.15 * (j % 3)
        path = [(xt, 5.76, 1.0), (xt, 5.98, 1.30), (xt + dx, 5.94, 1.47), (xt + 2 * dx, 5.40, 1.50), (xt + 3 * dx, 4.80, 1.49),
                (xt + 4 * dx, 4.20, 1.47), (xt + 5 * dx, ye, 1.45)]
        sweep(tsk, path, [0.034, 0.032, 0.032, 0.03, 0.028, 0.026, 0.022], 'S11LeafD', sides=3, up=(1, 0, 0), caps=(False, True))
        ends.append(ye); sk = Sk(tsk); nl = 5 if ye < 3.7 else 4
        for m in range(nl):
            y_ = 5.1 - (5.1 - (ye + 0.15)) * m / (nl - 1); sgn = 1 if (m + j) % 2 == 0 else -1
            seg = next(k for k in range(2, len(path) - 1) if path[k + 1][1] <= y_ <= path[k][1]); pa, pb = Vector(path[seg]), Vector(path[seg + 1])
            base = pa.lerp(pb, (pa.y - y_) / (pa.y - pb.y)) + Vector((0, 0, 0.055)); d = Vector((sgn * 0.72, -0.6, 0.1)); side = Vector((d.y, -d.x, 0))
            for L in (0.62, 0.5, 0.4):
                if fits(base, d, side, L, L * 0.36):
                    leaf_fold(sk, tuple(base), tuple(d), tuple(side), L, L * 0.36, 'BqLeaf'); n_tr += 1; break
        sk.done()
    b.notes['leaves'] = {'bed': n_up, 'lower': n_low, 'trailing': n_tr}; b.notes['trail_ends'] = ends
    b.notes['head_y'] = head_y; b.notes['head_extent'] = [round(ext_y[0], 3), round(ext_y[1], 3)]
    b.forbid('Leaves', 'Box'); b.forbid('Leaves', 'Brackets'); b.forbid('Flowers', 'Box'); b.forbid('Stems', 'Box')
    b.forbid('Trailing', 'Box'); b.forbid('Trailing', 'Brackets'); b.forbid('Leaves', 'Flowers'); b.forbid('Trailing', 'Flowers')
    s11_check(b, 'box')
    return b

def back_door():
    """Back door, map door centre x -3 (pivot map (-3, 0, -50)): casing, threshold, door leaf with two raised panels
    and a four-pane window, lever handle on a backplate and spindle, hinges; a steep lean-to porch hood with three
    stepped courses of slate tiles, rake boards, a fascia with a drip, a header beam and two curved braced brackets;
    the lamp housing round the kept glow block."""
    b = Build('BackDoor'); b.pivot_note = 'map (-3, 0, -50): door middle in x, ground level, wall face'; b.map_pivot = (-3.0, 0.0, -50.0)
    fr = b.piece('Frame'); sk = Sk(fr)
    pframe(sk, (-3.8, 3.8, 0.25, 10.9), (-3.2, 3.2, 0.25, 10.3), 0.55, 0.05, 0.30, 'Daisy', bottom=False); sk.done()
    ext(fr, [(0.0, 0.0), (0.0, 0.75), (0.21, 0.75), (0.25, 0.71), (0.25, 0.0)], 'x', -3.95, 3.95, 'StoneL')
    lf = b.piece('Leaf'); sk = Sk(lf); ZL = 0.30
    for x0, x1, y0, y1 in ((-3.2, 3.2, 0.25, 5.75), (-3.2, 3.2, 9.45, 10.3), (-3.2, -1.85, 5.75, 9.45), (1.85, 3.2, 5.75, 9.45)):
        sk.f([(x0, y0, ZL), (x1, y0, ZL), (x1, y1, ZL), (x0, y1, ZL)], 'Slate', (0, 0, 1))
    for xa, xb in ((-2.6, -0.35), (0.35, 2.6)):
        y0, y1, k, zf = 0.95, 5.05, 0.16, 0.40
        O = [(xa, y0), (xb, y0), (xb, y1), (xa, y1)]; I = [(xa + k, y0 + k), (xb - k, y0 + k), (xb - k, y1 - k), (xa + k, y1 - k)]
        for i in range(4):
            j = (i + 1) % 4; mid = ((O[i][0] + O[j][0]) / 2 - (xa + xb) / 2, (O[i][1] + O[j][1]) / 2 - (y0 + y1) / 2)
            sk.f([(*O[i], ZL), (*O[j], ZL), (*I[j], zf), (*I[i], zf)], 'SlateD', (mid[0], mid[1], 0.6))
        sk.f([(*q, zf) for q in I], 'Slate', (0, 0, 1))
    sk.done()
    sa = b.piece('Sash'); sk = Sk(sa)
    pframe(sk, (-1.85, 1.85, 5.75, 9.45), (-1.63, 1.63, 5.97, 9.23), 0.40, ZL, 0.22, 'Daisy')
    bx(sk, (-0.08, 5.97, 0.22), (0.08, 9.23, 0.36), 'Daisy', faces='xXZ')
    for xa, xb in ((-1.63, -0.08), (0.08, 1.63)): bx(sk, (xa, 7.52, 0.22), (xb, 7.68, 0.36), 'Daisy', faces='yYZ')
    sk.f([(-1.63, 5.97, 0.22), (1.63, 5.97, 0.22), (1.63, 9.23, 0.22), (-1.63, 9.23, 0.22)], 'SkyL', (0, 0, 1)); sk.done()
    hd = b.piece('Handle')
    cb(hd, (2.47, 4.60, ZL), (2.79, 6.05, 0.37), 'N9Iron', ch=0.025)
    oprism(hd, (2.63, 5.62, 0.36), (1, 0, 0), (0, 1, 0), (0, 0, 1), oval(0.075, 0.075, 8, math.pi / 8), 0.15, 'N9Iron')
    sweep(hd, [(2.70, 5.62, 0.55), (2.06, 5.62, 0.55), (1.92, 5.555, 0.55)], [(0.09, 0.07)] * 3, 'N9Iron', sides=4, up=(0, 0, 1), ph=math.pi / 4)
    oprism(hd, (2.63, 4.92, 0.36), (1, 0, 0), (0, 1, 0), (0, 0, 1), [(-0.04, -0.1), (0.04, -0.1), (0.04, 0.02), (0.06, 0.06), (0.0, 0.1), (-0.06, 0.06), (-0.04, 0.02)], 0.035, 'Slate')
    hg = b.piece('Hinges'); sk = Sk(hg)
    for y0 in (1.45, 8.55): bx(sk, (-3.2, y0, ZL), (-2.96, y0 + 0.62, 0.345), 'N9Iron', faces='XyYZ')
    sk.done()
    # ---- porch hood: a steep lean-to (40 deg) from y 14.70 at the wall to 12.15 at the fascia, so the slate shows as
    # a tall band from the garden. A 0.40 slab carries three courses of slate tiles; each course stands 0.11 above the
    # one in front and overhangs it by 0.05 (0.10 for the front course), with darker lip and underside faces. Cream
    # rake boards at both ends, a 0.65 deep fascia with a drip moulding, a header beam over the door casing, and two
    # big cream brackets beside the casing (post down to y 9.55, curved knee, brace up to the fascia).
    k_ = 0.85; BT = lambda z: 14.70 - (z - 0.05) * k_; SB = lambda z: BT(z) - 0.40; TT = 0.11; XT = 4.93
    ho = b.piece('HoodBody')
    ext(ho, [(SB(0.05), 0.05), (BT(0.05), 0.05), (BT(2.93), 2.93), (SB(2.93), 2.93)], 'x', -4.90, 4.90,
        lambda n, c: 'SlateD' if n[1] > 0.5 else ('StoneL' if n[1] < -0.5 else 'Daisy'))
    hf = b.piece('HoodFascia'); FB = BT(3.05) - 0.65
    ext(hf, [(FB, 2.93), (BT(2.93), 2.93), (BT(3.05), 3.05), (FB, 3.05)], 'x', -5.0, 5.0, 'Daisy')
    ext(hf, [(FB - 0.08, 2.88), (FB, 2.88), (FB, 3.08), (FB - 0.08, 3.08)], 'x', -4.97, 4.97, 'StoneL')
    for sx in (-1, 1):                                  # rake boards over the slab ends, following the slope
        top = lambda z: BT(z) + 0.37 - (z - 0.05) / 3.03 * 0.21
        ext(hf, [(BT(0.05) - 0.45, 0.05), (top(0.05), 0.05), (top(3.08), 3.08), (BT(3.08) - 0.45, 3.08)], 'x',
            min(sx * XT, sx * 5.05), max(sx * XT, sx * 5.05), 'Daisy')
    hz = b.piece('HoodFrieze')
    ext(hz, [(10.95, 0.05), (11.55, 0.05), (11.55, 0.40), (11.01, 0.40), (10.95, 0.34)], 'x', -3.65, 3.65, 'Daisy')
    pn = b.piece('HoodPanels'); sk = Sk(pn); DK = 'S11SlateL'
    def tile(xa, xb, za, zb, f, ov, back):
        P = lambda x, z, h: (x, BT(z) + h, z); o0, o1 = f * TT + 0.02, (f + 1) * TT
        sk.f([P(xa, za, o1), P(xb, za, o1), P(xb, zb + ov, o1), P(xa, zb + ov, o1)], 'Slate', (0, 1, k_))
        sk.f([P(xa, zb, 0), P(xb, zb, 0), P(xb, zb, o0), P(xa, zb, o0)], DK, (0, 0, 1))
        sk.f([P(xa, zb, o0), P(xb, zb, o0), P(xb, zb + ov, o0), P(xa, zb + ov, o0)], DK, (0, -1, -k_))
        sk.f([P(xa, zb + ov, o0), P(xb, zb + ov, o0), P(xb, zb + ov, o1), P(xa, zb + ov, o1)], DK, (0, 0, 1))
        for x, sx in ((xa, -1), (xb, 1)):
            sk.f([P(x, za, 0), P(x, zb, 0), P(x, zb, o1), P(x, za, o1)], 'Slate', (sx, 0, 0))
            sk.f([P(x, zb, o0), P(x, zb + ov, o0), P(x, zb + ov, o1), P(x, zb, o1)], 'Slate', (sx, 0, 0))
        if back: sk.f([P(xa, za, 0), P(xb, za, 0), P(xb, za, o1), P(xa, za, o1)], 'Slate', (0, 0, -1))
    for f, (za, zb, ov, cnt) in enumerate(((2.05, 2.98, 0.10, 4), (1.05, 2.05, 0.05, 5), (0.08, 1.05, 0.05, 4))):
        w = (2 * XT - (cnt - 1) * 0.04) / cnt
        for i in range(cnt): tile(-XT + i * (w + 0.04), -XT + i * (w + 0.04) + w, za, zb, f, ov, f == 2)
    sk.done()
    for tag, sx in (('W', -1), ('E', 1)):
        bp = b.piece('HoodBracket' + tag); x0, x1 = sorted((sx * 3.65, sx * 4.15))
        yS = lambda z: SB(z) + 0.03; ZP = 0.60; YK = 12.2; ZK = 1.6
        P0, P1, P2 = Vector((YK, ZP)), Vector((12.85, 0.72)), Vector((yS(ZK), ZK))
        curve = [tuple(P0 * (1 - t) ** 2 + P1 * 2 * t * (1 - t) + P2 * t * t) for t in [i / 6 for i in range(7)]]
        prof = [(9.55, 0.05), (9.55, 0.35), (9.75, ZP)] + curve + [(yS(0.05), 0.05)]
        ext(bp, prof, 'x', x0, x1, lambda n, c: 'StoneL' if abs(n[0]) > 0.5 else 'Daisy')
        xc = sx * 3.90; p0 = Vector((xc, 10.25, ZP - 0.06)); p1 = Vector((xc, FB + 0.22, 2.95))
        Wd = (p1 - p0).normalized(); L = (p1 - p0).length
        obox(bp, (p0 + p1) / 2, (1, 0, 0), tuple(Wd), tuple(Vector((1, 0, 0)).cross(Wd)), 0.36, L, 0.26, 'Daisy', side='StoneL')
    # ---- lamp housing: clear box 1.5 x 1.7 x 1.5 round the glow block, corner bars, plates, roof, wall plate and arm
    lh = b.piece('LampHousing'); sk = Sk(lh)
    XA, XB, ZA, ZB, YA, YB = 4.45, 5.95, 0.25, 1.75, 7.40, 9.10
    for xa, xb in ((XA - 0.075, XA), (XB, XB + 0.075)):
        for za, zb in ((ZA - 0.075, ZA), (ZB, ZB + 0.05)):
            bx(sk, (xa, YA, za), (xb, YB, zb), 'N9Iron', faces='xXzZ')
    sk.done()
    pl = [(XA - 0.075, ZA - 0.075), (XB + 0.075, ZA - 0.075), (XB + 0.075, ZB + 0.05), (XA - 0.075, ZB + 0.05)]
    ext(lh, pl, 'y', YA - 0.15, YA, 'N9Iron', ch0=0.03)
    ext(lh, pl, 'y', YB, YB + 0.12, 'N9Iron')
    cx_, cz_ = (XA + XB) / 2, (pl[0][1] + pl[2][1]) / 2
    bq_solid(lh, [[(x, YB + 0.12, z) for x, z in pl], [(cx_ + (x - cx_) * 0.2, 9.85, cz_ + (z - cz_) * 0.2) for x, z in pl]],
             lambda n, c: 'N9Iron' if abs(n[1]) > 0.9 else 'Slate')
    bq_solid(lh, [[(cx_ + (x - cx_) * 0.3, YA - 0.15, cz_ + (z - cz_) * 0.3) for x, z in pl], [(cx_ + (x - cx_) * 0.06, YA - 0.36, cz_ + (z - cz_) * 0.06) for x, z in pl]], m_const('N9Iron'))
    lm = b.piece('LampMount'); sk = Sk(lm)
    bx(sk, (4.95, 8.95, 0.04), (5.45, 9.95, 0.20), 'N9Iron', faces='xXyYZ')
    bx(sk, (5.13, 9.50, 0.20), (5.27, 9.64, 0.62), 'N9Iron', faces='xXyY')
    sk.done()
    b.forbid('Handle', 'Sash'); b.forbid('HoodBracketE', 'Lamp'); b.forbid('Lamp', 'HoodPanels')
    s11_check(b, 'door')
    return b

BUILDERS_11 = [lambda: fence_bay('FenceBayA', (1, 5), True, False), lambda: fence_bay('FenceBayB', (1, 5), True, True),
               lambda: fence_bay('FenceBayC', (2, 4), False, False), fence_post, fence_corner_post, house_siding, house_window,
               lambda: s11_flower_box('WindowFlowerBoxA', ('N9Petal', 'Lav', 'Daisy'), (-5.05, -4.35, -3.3), 1101),
               lambda: s11_flower_box('WindowFlowerBoxB', ('Lav', 'Daisy', 'N9Petal'), (3.3, 4.35, 5.05), 1102),
               lambda: s11_flower_box('WindowFlowerBoxC', ('Daisy', 'N9Petal', 'Lav'), (-5.05, -4.2, 4.2, 5.05), 1103), back_door]

# ---- placing modules together (checks and renders)
def s11_mat(pos, rot=0.0, sx=1.0):
    """Blender matrix for a module placed at a Roblox position, turned rot degrees about Y, scaled sx along local X."""
    return Matrix.Translation(B(pos)) @ Matrix.Rotation(math.radians(rot), 4, 'Z') @ Matrix.Diagonal((sx, 1.0, 1.0, 1.0))

def s11_house_layout():
    """The house wall as placed: siding, six windows, three flower boxes, the door (house local x = map x)."""
    L = [('HouseSiding', (0, 0, 0), 0.0, 1.0)] + [('HouseWindow', (x, 0, 0), 0.0, 1.0) for x in S11_WINDOWS]
    L += [(nm, (x, 0, 0), 0.0, 1.0) for nm, x in S11_BOXES] + [('BackDoor', (S11_DOOR_X, 0, 0), 0.0, 1.0)]
    return L

def s11_side_fence(x_face, sgn, n_bays=3, pitch=8.21):
    """A side fence run out from the house (house local axes): corner post at the house corner, bays and posts.
    sgn = +1 for the west run (garden face x = x_face looking east), -1 for the east run."""
    rot = 90.0 * sgn; L = [('FenceCornerPost', (x_face, 0, 0), 0.0 if sgn > 0 else -90.0, 1.0)]
    bays = ('FenceBayA', 'FenceBayB', 'FenceBayC'); z0 = 1.5
    for i in range(n_bays):
        zc = z0 + 6.85 * (pitch / 8.25) / 2; L.append((bays[i % 3], (x_face, 0, zc), rot, pitch / 8.25))
        zp = z0 + 6.85 * (pitch / 8.25) + 0.7; L.append(('FencePost', (x_face, 0, zp), rot, 1.0)); z0 = zp + 0.7
    return L

def s11_fence_run(n=3, pitch=8.25):
    """A straight run: post, bay, post ... along x, all facing +z."""
    L = []; bays = ('FenceBayA', 'FenceBayB', 'FenceBayC'); x = -pitch * n / 2
    L.append(('FencePost', (x, 0, 0), 0.0, 1.0))
    for i in range(n):
        L.append((bays[i % 3], (x + pitch / 2, 0, 0), 0.0, pitch / 8.25)); x += pitch; L.append(('FencePost', (x, 0, 0), 0.0, 1.0))
    return L

def s11_corner_layout():
    """Two runs meeting at an inner corner: one along +x (facing +z), one along +z (facing +x)."""
    L = [('FenceCornerPost', (0, 0, 0), 0.0, 1.0)]
    L += [('FenceBayA', (1.5 + 3.425, 0, 0), 0.0, 1.0), ('FencePost', (1.5 + 6.85 + 0.7, 0, 0), 0.0, 1.0), ('FenceBayC', (1.5 + 6.85 + 1.4 + 3.425, 0, 0), 0.0, 1.0)]
    L += [('FenceBayB', (0, 0, 1.5 + 3.425), 90.0, 1.0), ('FencePost', (0, 0, 1.5 + 6.85 + 0.7), 90.0, 1.0), ('FenceBayA', (0, 0, 1.5 + 6.85 + 1.4 + 3.425), 90.0, 1.0)]
    return L

def s11_assembly(mods):
    """Cross-module checks with the modules placed as in the map: same-facing faces of different modules and
    colours closer than 0.02, and solid overlaps between flower boxes, windows, the door and the drainpipes."""
    res = {}
    for tag, layout in (('house', s11_house_layout()), ('fence_run', s11_fence_run(3)), ('fence_run_squeezed', s11_fence_run(3, 8.03)),
                        ('corner', s11_corner_layout()), ('side_fences', s11_side_fence(-65.0, 1) + s11_side_fence(65.0, -1))):
        parts = []
        for i, (nm, pos, rot, sx) in enumerate(layout):
            for pn, p in mods[nm].pieces.items(): parts.append((f'{nm}#{i}.{pn}', p, s11_mat(pos, rot, sx)))
        bm, ranges = s11_join(parts)
        close = s11_close(bm, ranges, 0.02, cross_only=True)
        res[tag] = {'modules': len(layout), 'triangles': len(bm.faces), 'close_across_modules': close}
        print(f'S11 assembly {tag}: {len(layout)} modules, {len(bm.faces)} triangles, same-facing faces of different modules and colours closer than 0.02: {close or "none"}')
        bm.free()
    trees = {}
    def tree(nm, pos, pieces=None):
        t = bmesh.new()
        for pn, p in mods[nm].pieces.items():
            if pieces and not any(pn.startswith(q) for q in pieces): continue
            u = s11_tri(p, s11_mat(pos)); me = bpy.data.meshes.new('t'); u.to_mesh(me); u.free(); t.from_mesh(me); bpy.data.meshes.remove(me)
        tr = BVHTree.FromBMesh(t); t.free(); return tr
    win = {x: tree('HouseWindow', (x, 0, 0)) for x in S11_WINDOWS}
    pipes = tree('HouseSiding', (0, 0, 0), ('Pipe', 'Hopper'))
    door = tree('BackDoor', (S11_DOOR_X, 0, 0))
    ov = {}
    for nm, x in S11_BOXES:
        t = tree(nm, (x, 0, 0)); ov[f'{nm} x {x} / HouseWindow'] = len(t.overlap(win[x])); ov[f'{nm} / drainpipes'] = len(t.overlap(pipes))
        if ov[f'{nm} x {x} / HouseWindow']:                # say where they meet
            bb = bmesh.new()
            for p in mods[nm].pieces.values():
                u = s11_tri(p, s11_mat((x, 0, 0))); me = bpy.data.meshes.new('t'); u.to_mesh(me); u.free(); bb.from_mesh(me); bpy.data.meshes.remove(me)
            bb.faces.ensure_lookup_table(); tb = BVHTree.FromBMesh(bb)
            for i, j in tb.overlap(win[x])[:6]:
                m = bb.faces[i].calc_center_median(); print(f'S11 assembly overlap {nm} / HouseWindow at map ({m.x:.3f}, {m.z:.3f}, {-m.y:.3f})')
            bb.free()
    for x in S11_WINDOWS: ov[f'HouseWindow x {x} / drainpipes'] = len(win[x].overlap(pipes)); ov[f'HouseWindow x {x} / BackDoor'] = len(win[x].overlap(door))
    res['overlaps'] = ov
    print('S11 assembly overlaps (triangle pairs, all must be 0):', ov)
    return res

def render11(mods, mat, fmat):
    """QA renders of the modules placed together, written to <out>/qa11/<tag>.jpg."""
    sc = bpy.context.scene; cam = sc.camera; sun = bpy.data.objects['sun']; base = {}
    for nm, m in mods.items():
        ob = m.pieces[m.name].to_object(); ob.data.materials.append(mat); ob.data.set_sharp_from_angle(angle=math.radians(46)); ob.hide_render = True; base[nm] = ob
    def stage(boxes):
        p = Piece('stage')
        for lo, hi, col in boxes: p.box(hi[0] - lo[0], hi[1] - lo[1], hi[2] - lo[2], (lo[0] + hi[0]) / 2, lo[1], (lo[2] + hi[2]) / 2, col, bevel=0)
        p.finish(); ob = p.to_object(); ob.data.materials.append(mat); return ob
    def scene(layout, boxes, shots, floor=(0.0, 0.0, 200.0)):
        obs = []
        for nm, pos, rot, sx in layout:
            o = bpy.data.objects.new(nm + '_i', base[nm].data); sc.collection.objects.link(o)
            o.matrix_world = s11_mat(pos, rot, sx); obs.append(o)
        if boxes: obs.append(stage(boxes))
        cx, cz, r = floor
        gm = bpy.data.meshes.new('floor'); gm.from_pydata([B((cx - r, 0, cz - r)), B((cx + r, 0, cz - r)), B((cx + r, 0, cz + r)), B((cx - r, 0, cz + r))], [], [(0, 1, 2, 3)])
        fl = bpy.data.objects.new('floor', gm); sc.collection.objects.link(fl); gm.materials.append(fmat); obs.append(fl)
        for tag, eye, look, lens, res, light, ortho in shots:
            sc.render.resolution_x, sc.render.resolution_y = res
            cam.data.type = 'ORTHO' if ortho else 'PERSP'
            if ortho: cam.data.ortho_scale = ortho
            cam.data.lens = lens; cam.location = B(eye); cam.rotation_euler = (B(look) - cam.location).to_track_quat('-Z', 'Y').to_euler()
            sun.rotation_euler = B(light).to_track_quat('-Z', 'Y').to_euler()
            sc.render.filepath = os.path.join(OUT, 'qa11', f'{tag}.jpg'); bpy.ops.render.render(write_still=True)
        for o in obs:
            me = o.data; bpy.data.objects.remove(o)
            if me.users == 0: bpy.data.meshes.remove(me)
    LF = (0.35, -0.75, -0.55); LH = (0.45, -0.7, -0.55)
    shell = lambda x0, x1, z0, z1: ((x0, 0, z0), (x1, 12.0, z1), 'Wood')
    # fence: a run of three bays with posts, and a single bay close up
    run = s11_fence_run(3)
    scene(run, [shell(-14, 14, -1.0, 0.0)], [
        ('fence_run_front', (0, 6.5, 30), (0, 6.0, 0), 35, (1600, 900), LF, None),
        ('fence_run_quarter', (-16, 5.0, 17), (1, 6.0, 0), 30, (1600, 900), LF, None),
        ('fence_bay_front', (0, 6.6, 21.0), (0, 6.6, 0), 45, (1000, 1200), LF, None),
        ('fence_bay_quarter', (-8.5, 6.0, 10.5), (0, 6.2, 0), 45, (1000, 1200), LF, None),
        ('fence_cap_detail', (-2.4, 14.2, 3.2), (-4.1, 12.3, 0), 50, (1000, 800), LF, None)])
    scene(s11_corner_layout(), [shell(-1, 22, -1.0, 0.0), shell(-1.0, 0.0, -1, 22)], [
        ('fence_corner', (16, 8.5, 16), (2.0, 6.0, 2.0), 32, (1400, 1000), (-0.3, -0.75, -0.55), None),
        ('fence_corner_close', (5.2, 13.6, 5.2), (0.4, 11.6, 0.4), 40, (1000, 1000), (-0.3, -0.75, -0.55), None)])
    # window with shutters and flower box, the door, the siding and a drainpipe (house local axes = map x)
    house = s11_house_layout(); sides = s11_side_fence(-65.0, 1) + s11_side_fence(65.0, -1)
    fences = [shell(-66.0, -65.0, -1.0, 40.0), shell(65.0, 66.0, -1.0, 40.0)]
    scene(house + sides, fences, [
        ('window_front', (-54, 12.5, 26), (-54, 12.0, 0), 42, (1100, 1200), LH, None),
        ('window_quarter', (-42, 9.0, 17), (-54, 11.0, 0), 38, (1100, 1200), LH, None),
        ('window_box_close', (-50.5, 7.2, 6.5), (-53.5, 6.0, 0.6), 40, (1400, 1000), LH, None),
        ('window_low', (-54, 4.5, 14), (-54, 10.0, 0), 32, (1000, 1200), LH, None),
        ('door_front', (-3, 7.0, 24), (-3, 7.0, 0), 40, (1100, 1200), LH, None),
        ('door_quarter', (8, 6.0, 15), (-2, 7.5, 0), 32, (1100, 1200), LH, None),
        ('door_lamp_close', (4.7, 8.7, 6.0), (4.0, 9.5, 0.8), 40, (1000, 1000), LH, None),
        ('door_hood_close', (-11, 7.5, 9.5), (-4.0, 11.3, 1.2), 36, (1200, 1000), LH, None),
        ('siding_pipe_west', (-55, 8.0, 22), (-62, 13.0, 0), 35, (1000, 1200), LH, None),
        ('siding_pipe_east', (40, 3.5, 9), (45.7, 4.0, 0.5), 40, (1000, 1000), LH, None),
        ('house_wall_front', (0, 17, 118), (0, 12, 0), 24, (1800, 900), LH, None),
        ('house_wall_quarter', (-38, 7.0, 42), (-25, 12, 0), 30, (1600, 1000), LH, None),
        ('house_corner_sw', (-48, 6.0, 26), (-62, 11, 4), 32, (1600, 1000), LH, None)], floor=(0.0, 30.0, 250.0))
    # the glow block (a kept map part) shown in yellow beside the housing, for the lamp shots only
    lo_, hi_ = S11_GLOW
    scene([('BackDoor', (0, 0, 0), 0.0, 1.0), ('HouseSiding', (3.0, 0, 0), 0.0, 1.0)],
          [((lo_[0], lo_[1], lo_[2]), (hi_[0], hi_[1], hi_[2]), 'Butter')], [
        ('door_lamp_glow', (8.5, 8.6, 6.5), (5.0, 8.6, 0.8), 40, (1000, 1000), LH, None),
        ('door_front_glow', (0, 7.0, 24), (0, 7.0, 0), 40, (1100, 1200), LH, None),
        ('door_top', (6, 19.0, 9.0), (0, 12.0, 1.0), 40, (1100, 1000), LH, None)])
    scene([('BackDoor', (0, 0, 0), 0.0, 1.0)], [((-9.0, 0.0, -1.0), (9.0, 16.0, 0.0), 'Stone'), ((lo_[0], lo_[1], lo_[2]), (hi_[0], hi_[1], hi_[2]), 'Butter')], [
        ('door_side', (20, 8.0, 1.6), (0, 8.0, 1.6), 50, (1100, 1100), (-0.55, -0.6, -0.4), 15.0)])
    for ob in base.values():
        me = ob.data; bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)

# =============================================================== set 12: laundry lines, rose trellis, canopy blossom clusters
# Style fix round. LaundryS, LaundryE and RoseTrellis are built in map axes round their cover boxes like sets 08 to 10
# (pivot = the box's bottom centre, placed without rotation); the boxes go invisible, so the mesh covers every box
# face a player can see. CanopyBlossoms is an add-on for the kit 1 canopy (which is not changed), built in map axes
# with the pivot at the map origin. Every vertex below y 7 keeps 1.25 in plan from the bot links round each prop
# (S12_LINKS); s12_check measures it with the cover, colour and close-face checks, and for the canopy clusters the
# height over the canopy surface and the clearance from the lanterns, their glow balls and their hook twigs.
for _n, _h in (('L12Pink', 'F4B6C8'), ('L12PinkS', 'E4A1B6'), ('L12BlueS', '8FCBEC'), ('L12CreamS', 'E9DFCC'), ('L12LavS', '9E86D6'),
               ('T12Rose', 'E37BA0'), ('T12RoseL', 'F09DBC'), ('T12RoseS', 'C9628A'), ('T12RoseD', 'A84870'), ('T12Bud', 'D9688F'),
               ('C12PinkL', 'F7B8CF'), ('C12Pink', 'EC8FB2'), ('C12PinkD', 'D96A97')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

S12_PIVOT = {'LaundryS': (10.25, 0.0, 24.0), 'LaundryE': (16.25, 0.0, 9.0), 'RoseTrellis': (-10.0, 0.0, -23.5), 'CanopyBlossoms': (0.0, 0.0, 0.0)}
S12_BOX = {'LaundryS': ((-0.75, 0.0, -12.0), (0.75, 9.0, 12.0)), 'LaundryE': ((-0.75, 0.0, -9.0), (0.75, 9.0, 9.0)),
           'RoseTrellis': ((-1.0, 0.0, -9.5), (1.0, 9.0, 9.5))}            # cover boxes in local axes (pivot at the bottom centre)
# bot links (map x, z) within 5 studs of each cover box, from the map's BotNode Links
S12_LINKS = {
    'LaundryS': (('4-5', (11.5, 3), (6, 12.5)), ('4-75', (11.5, 3), (12, 9)), ('5-72', (6, 12.5), (7, 37)), ('5-75', (6, 12.5), (12, 9)),
                 ('37-72', (-19, 47), (7, 37)), ('40-72', (-9, 38), (7, 37)), ('43-50', (1, 47), (23, 33)), ('43-72', (1, 47), (7, 37)),
                 ('44-72', (3, 33), (7, 37)), ('46-48', (13, 42), (15, 22)), ('46-72', (13, 42), (7, 37)), ('46-86', (13, 42), (22, 17)),
                 ('48-50', (15, 22), (23, 33)), ('48-53', (15, 22), (34, 26)), ('48-75', (15, 22), (12, 9)), ('48-86', (15, 22), (22, 17)),
                 ('72-88', (7, 37), (-4, 33))),
    'LaundryE': (('1-70', (11, -9), (13, -2)), ('4-5', (11.5, 3), (6, 12.5)), ('4-70', (11.5, 3), (13, -2)), ('4-75', (11.5, 3), (12, 9)),
                 ('5-75', (6, 12.5), (12, 9)), ('46-48', (13, 42), (15, 22)), ('46-86', (13, 42), (22, 17)), ('48-50', (15, 22), (23, 33)),
                 ('48-53', (15, 22), (34, 26)), ('48-75', (15, 22), (12, 9)), ('48-86', (15, 22), (22, 17)), ('70-85', (13, -2), (22, -1))),
    'RoseTrellis': (('1-41', (11, -9), (-5, -31)), ('2-8', (0, -11), (-10, -10.5)), ('2-41', (0, -11), (-5, -31)), ('2-83', (0, -11), (-6, -15)),
                    ('3-8', (-9.5, -4), (-10, -10.5)), ('3-79', (-9.5, -4), (-14, -19)), ('3-83', (-9.5, -4), (-6, -15)), ('7-41', (13, -22), (-5, -31)),
                    ('7-83', (13, -22), (-6, -15)), ('8-83', (-10, -10.5), (-6, -15)), ('8-87', (-10, -10.5), (-16, -11)), ('26-79', (-42, -18), (-14, -19)),
                    ('34-79', (-25, -34), (-14, -19)), ('36-79', (-21, -21), (-14, -19)), ('39-41', (-13, -42), (-5, -31)), ('39-79', (-13, -42), (-14, -19)),
                    ('41-42', (-5, -31), (-1, -47)), ('41-45', (-5, -31), (7, -36)), ('41-83', (-5, -31), (-6, -15)), ('79-87', (-14, -19), (-16, -11)))}
S12_NEED = 1.27                                     # build margin over the 1.25 rule

def s12_clear(tag, x, z):
    """Plan distance from a local point (x, z) of prop tag to its nearest bot link."""
    pv = S12_PIVOT[tag]; X, Z = x + pv[0], z + pv[2]
    return min(seg_dist(X, Z, a, b_) for _, a, b_ in S12_LINKS[tag])

def s12_fit(tag, x, z, nx, nz, d, dmin=0.02):
    """Outset d from the box face point (x, z) along the plan normal (nx, nz), cut back until the link margin holds."""
    while d > dmin and s12_clear(tag, x + nx * d, z + nz * d) < S12_NEED: d -= 0.005
    return max(d, dmin)

class Mesh12:
    """Faces with shared vertices for one piece (so smooth faces shade softly). v() makes a vertex from a Roblox point;
    f() makes a face turned to face along out, coloured col, smooth or flat."""
    def __init__(self, p): self.p = p; self.t = p._tmp(); self.c = self.t.faces.layers.int['col']; self.s = self.t.faces.layers.int['sm']
    def v(self, q): return self.t.verts.new(B(tuple(q)))
    def f(self, vs, col, out, smooth=False):
        if len(set(vs)) < 3: return None
        try: g = self.t.faces.new(vs)
        except ValueError: return None
        g[self.c] = ci(col); g[self.s] = 1 if smooth else 0; g.normal_update()
        if g.normal.length > 1e-9 and g.normal.dot(B(tuple(out))) < 0: g.normal_flip()
        return g
    def done(self): self.p._merge(self.t)

# ---- laundry lines
LN_XB = 0.75; LN_T = 0.02; LN_LINE_R = 0.06; LN_TOP_MIN = 9.07
LN_SHEETS = {'LaundryS': (('gingham', 6.2, 4), ('stripes', 5.9, 3), ('pink', 6.1, 4), ('blue', 6.16, 5)),
             'LaundryE': (('gingham', 6.2, 4), ('stripes', 5.96, 3), ('pink', 6.1, 4))}

def ln_line_y(z, pz):
    """Centre height of the sagging line: 10.3 at the cross arms (z = +-pz), lowest 9.45 in the middle (its underside 9.39)."""
    return 9.45 + 0.85 * (z / pz) ** 2

def laundry_line(tag, seed):
    """A washing line over cover box 1.5 x 9 x L (local x -0.75..0.75, z -L/2..L/2): two posts with feet, cross arms
    and caps, a sagging line, and sheets hung folded over it, each with a front cloth on +x and a back cloth on -x
    joined over the line by a rounded roll. Sheets overlap their neighbours by 0.1 (every second one 0.03 further
    out); the outermost sheets close the box ends with a side panel. Folds are a low zig-zag across each sheet,
    deepest at the hem, and the hem dips under each fold (y 0.35..0.6). Pegs: two per sheet on the line."""
    b = Build('GrandmasBackyard' + tag, front_az=-60.0); rng = Rng(seed); (lo, hi) = S12_BOX[tag]; L = hi[2] - lo[2]; half = L / 2
    pz = half - 0.45; ze = half + 0.03                                   # post centres; the end panels 0.03 outside the box ends
    b.pivot_map = S12_PIVOT[tag]
    # ---- sheets laid out from the north end
    sheets = []; z = -ze
    for i, (kind, w, nf) in enumerate(LN_SHEETS[tag]):
        sheets.append({'kind': kind, 'z0': z, 'z1': z + w, 'over': i % 2 == 1, 'nf': nf, 'i': i}); z += w - 0.1
    assert abs(sheets[-1]['z1'] - ze) < 1e-6, (tag, sheets[-1]['z1'], ze)
    pegs = []
    for s_ in sheets:
        a = s_['z0'] + (1.35 if s_['i'] == 0 else 0.55); c_ = s_['z1'] - (1.35 if s_ is sheets[-1] else 0.55)
        s_['pegs'] = (a, c_); pegs += [(a, s_['i'], 0), (c_, s_['i'], 1)]
    pegs.sort()
    def apex(z):
        """Top of the cloth (the under sheets): on the line at each peg, drooping between pegs and toward the ends."""
        base = ln_line_y(min(abs(z), pz), pz) + LN_LINE_R + 0.03
        zs = [p[0] for p in pegs]
        if z <= zs[0]:
            t = (zs[0] - z) / (zs[0] + ze); drop = 0.42 * t ** 1.2
        elif z >= zs[-1]:
            t = (z - zs[-1]) / (ze - zs[-1]); drop = 0.42 * t ** 1.2
        else:
            k = max(i for i in range(len(zs) - 1) if zs[i] <= z + 1e-9); t = (z - zs[k]) / (zs[k + 1] - zs[k])
            amp = 0.22 if pegs[k][1] == pegs[k + 1][1] else 0.12
            drop = amp * math.sin(math.pi * t)
            # where a droop meets the peg of the next sheet it is the same line, so it is smooth across sheets
        return max(base - drop, LN_TOP_MIN + 0.30)
    def roll_h(z): return min(0.42, max(0.30, apex(z) - LN_TOP_MIN))
    # ---- folds per sheet: a triangle wave, 0 at the edges (flat margins) and 1 on each ridge
    for s_ in sheets:
        z0, z1, nf = s_['z0'], s_['z1'], s_['nf']; m = 0.5; w = z1 - z0 - 2 * m
        ridges = [z0 + m + (k + 0.5) * w / nf + rng.r(-0.12, 0.12) for k in range(nf)]
        knots = [(z0, 0.0), (z0 + 0.3, 0.0)]
        for k, r in enumerate(ridges):
            knots.append((r, rng.r(0.8, 1.0)))
            if k < nf - 1: knots.append(((r + ridges[k + 1]) / 2, rng.r(0.0, 0.12)))
        knots += [(z1 - 0.3, 0.0), (z1, 0.0)]; s_['knots'] = knots
        cols = {round(q[0], 4) for q in knots} | {round((za + zb) / 2, 4) for (za, _), (zb, _) in zip(knots, knots[1:]) if zb - za > 0.5}
        if s_['kind'] == 'gingham':
            k = 1
            while z0 + 0.75 * k < z1 - 0.05: cols.add(round(z0 + 0.75 * k, 4)); k += 1
        cols = sorted(cols); full = [cols[0]]
        for c_ in cols[1:]:
            n = max(1, int(math.ceil((c_ - full[-1]) / 0.5)))
            full += [full[-1] + (c_ - full[-1]) * j / n for j in range(1, n + 1)]
        s_['cols'] = [c_ for i, c_ in enumerate(full) if i == 0 or c_ - full[i - 1] > 0.08 or i == len(full) - 1]
    def tri(s_, z):
        kn = s_['knots']
        for (za, va), (zb, vb) in zip(kn, kn[1:]):
            if za <= z <= zb: return va + (vb - va) * (1 - math.cos(math.pi * (z - za) / max(zb - za, 1e-9))) / 2
        return 0.0
    def hem(s_, z): return 0.6 - 0.25 * tri(s_, z)
    BASE = {-1: 0.035, 1: 0.04}; AMP = {-1: 0.13, 1: 0.15}
    def out(s_, z, sx, s):
        d = BASE[sx] + (0.03 if s_['over'] else 0.0) + AMP[sx] * (0.35 + 0.65 * s) * tri(s_, z)
        return s12_fit(tag, sx * LN_XB, z, sx, 0.0, d)
    # ---- face rows and colours per sheet. A row is (order, kind, value): 's' a share of the face from the top
    # (0) to the hem (1), 't' a distance below the face top (gingham cells hang from the top), 'a' a height above
    # the grass (stripes and the hem band stay level).
    def rows_for(s_):
        k = s_['kind']; r = [(0.0, 's', 0.0), (1.0, 's', 1.0)]
        if k == 'gingham': r += [(0.75 * j / 9.0, 't', 0.75 * j) for j in range(1, 12) if 0.75 * j <= 8.2]
        else: r += [(f, 's', f) for f in ((0.25, 0.5, 0.72) if k == 'stripes' else (0.25, 0.5, 0.75))]
        if k == 'stripes': r += [(1 - (y - 0.5) / 9.0, 'a', y) for y in (1.0, 1.35, 1.7, 2.05)]
        if k == 'blue': r += [(1 - (1.05 - 0.5) / 9.0, 'a', 1.05)]
        if k == 'pink': r += [(1 - (1.1 - 0.5) / 9.0, 'a', 1.1)]
        return sorted(r)
    def face_col(s_, ymid, dist, cz):
        """Colour of a face band with its middle at height ymid, dist below the face top, column cell cz."""
        k = s_['kind']
        if k == 'gingham':
            lav_r = int(dist / 0.75) % 2 == 0; lav_c = cz % 2 == 0
            return 'Lav' if (lav_r and lav_c) else ('LavL' if (lav_r or lav_c) else 'Daisy')
        if k == 'stripes': return 'SkyL' if (1.0 < ymid < 1.35 or 1.7 < ymid < 2.05) else 'Daisy'
        if k == 'blue': return 'Daisy' if ymid < 1.05 else 'SkyL'
        return 'L12Pink'
    def roll_col(s_, band, cz):
        k = s_['kind']
        if k == 'gingham':
            lav_r = band % 2 == 1; lav_c = cz % 2 == 0
            return 'Lav' if (lav_r and lav_c) else ('LavL' if (lav_r or lav_c) else 'Daisy')
        return {'stripes': 'Daisy', 'blue': 'SkyL', 'pink': 'L12Pink'}[k]
    SHADE = {'gingham': 'L12LavS', 'stripes': 'L12CreamS', 'blue': 'L12BlueS', 'pink': 'L12PinkS'}
    TH = (math.pi / 2, 3 * math.pi / 8, math.pi / 4, math.pi / 8)        # roll rows from the face top to the apex
    cl = b.piece('Cloth'); M = Mesh12(cl); n_tri_cloth = 0
    for s_ in sheets:
        rows = rows_for(s_); cols = s_['cols']; up = 0.03 if s_['over'] else 0.0; z0, z1 = s_['z0'], s_['z1']; sh = SHADE[s_['kind']]
        def Y(z, row):
            yt = apex(z) - roll_h(z); yh = hem(s_, z); kind, v = row[1], row[2]
            y = yt + (yh - yt) * v if kind == 's' else (yt - v if kind == 't' else v)
            return y, yt, yh
        def P(z, sx, row, inset=0.0):
            y, yt, yh = Y(z, row)
            return (sx * (LN_XB + out(s_, z, sx, (yt - y) / (yt - yh)) - inset), y, z)
        def R(z, sx, th):
            yt = apex(z) - roll_h(z); X = LN_XB + out(s_, z, sx, 0.0); H = roll_h(z) + up
            return (sx * X * math.sin(th), yt + H * math.cos(th), z)
        TOP, HEM = rows[0], rows[-1]; frows = rows[:-1]                 # the band down to the hem is drawn on finer columns
        prof = [('f', -1, r) for r in reversed(frows)] + [('r', -1, th) for th in TH[1:]] + [('a', 0, 0.0)] + [('r', 1, th) for th in reversed(TH[1:])] + [('f', 1, r) for r in frows]
        def pt(kind, sx, a, z):
            if kind == 'f': return P(z, sx, a)
            return R(z, sx if kind == 'r' else 1, a if kind == 'r' else 0.0)
        def fcol(z, ra, rb, band):
            ym = (Y(z, ra)[0] + Y(z, rb)[0]) / 2; cz = int((z - z0) / 0.75)
            if s_['kind'] == 'gingham':
                lav_r = band % 2 == 0; lav_c = cz % 2 == 0
                return 'Lav' if (lav_r and lav_c) else ('LavL' if (lav_r or lav_c) else 'Daisy')
            return face_col(s_, ym, Y(z, ra)[1] - ym, cz)
        grid = [[M.v(pt(k_, sx, a, z)) for (k_, sx, a) in prof] for z in cols]
        nr = len(prof)
        for j in range(len(cols) - 1):
            zc = (cols[j] + cols[j + 1]) / 2; cz = int((zc - z0) / 0.75)
            for i in range(nr - 1):
                (ka, sa_, aa), (kb, sb_, ab) = prof[i], prof[i + 1]
                if ka == 'f' and kb == 'f':
                    hi_r, lo_r = (aa, ab) if aa < ab else (ab, aa)
                    col = fcol(zc, hi_r, lo_r, frows.index(hi_r)); o = (sa_, 0, 0)
                else:
                    th = (aa if ka == 'r' else (0.0 if ka == 'a' else math.pi / 2)); th2 = (ab if kb == 'r' else (0.0 if kb == 'a' else math.pi / 2))
                    col = roll_col(s_, 1 if min(th, th2) < math.pi / 4 - 1e-6 else 0, cz)
                    yt = apex(zc) - roll_h(zc); q = pt(ka, sa_, aa, zc); o = (q[0], q[1] - yt + 1e-3, 0)
                M.f([grid[j][i], grid[j + 1][i], grid[j + 1][i + 1], grid[j][i + 1]], col, o, smooth=True)
        # the hem band on fine columns, the hem strip and the inner cloth (the side facing the box), 0.02 thick
        nfz = max(len(cols), int(math.ceil((z1 - z0) / 0.2)))
        fz = sorted(list(cols) + [q for q in (z0 + (z1 - z0) * k / nfz for k in range(1, nfz)) if min(abs(q - c_) for c_ in cols) > 0.04])
        def strip(upper, lower, colfn, o, smooth):
            for j in range(len(cols) - 1):
                ks = [k for k, z in enumerate(fz) if cols[j] <= z <= cols[j + 1]]; mid = len(ks) // 2
                tris = [(upper[j], lower[ks[a]], lower[ks[a + 1]]) for a in range(mid)] + [(upper[j], lower[ks[mid]], upper[j + 1])]
                tris += [(upper[j + 1], lower[ks[a]], lower[ks[a + 1]]) for a in range(mid, len(ks) - 1)]
                for t3 in tris:
                    zc = sum(-v.co.y for v in t3) / 3
                    M.f(list(t3), colfn(zc), o, smooth=smooth)
        band_lo = len(frows) - 1
        for sx in (-1, 1):
            iu = 0 if sx < 0 else nr - 1
            low = [M.v(P(z, sx, HEM)) for z in fz]; inn_low = [M.v(P(z, sx, HEM, LN_T)) for z in fz]
            inn_top = [M.v(P(z, sx, TOP, LN_T)) for z in cols]
            strip([grid[j][iu] for j in range(len(cols))], low, lambda zc: fcol(zc, frows[-1], HEM, band_lo), (sx, 0, 0), True)
            for k in range(len(fz) - 1):
                M.f([low[k], low[k + 1], inn_low[k + 1], inn_low[k]], sh, (0, -1, 0))
            strip(inn_top, inn_low, lambda zc: sh, (-sx, 0, 0), False)
            for j, zz, sz, kf in ((0, z0, -1, 0), (len(cols) - 1, z1, 1, len(fz) - 1)):
                if (sz < 0 and s_['i'] == 0) or (sz > 0 and s_ is sheets[-1]): continue      # the end panel closes these
                idx = sorted((i for i, (k_, s2, a) in enumerate(prof) if k_ == 'f' and s2 == sx), key=lambda i: prof[i][2])
                outer = [grid[j][i] for i in idx] + [low[kf]]; rr = [prof[i][2] for i in idx] + [HEM]
                inner = [M.v(P(zz, sx, r, LN_T)) for r in rr[:-1]] + [inn_low[kf]]
                for i in range(len(outer) - 1):
                    M.f([outer[i], outer[i + 1], inner[i + 1], inner[i]], sh, (0, 0, sz))
        # end panel: the outer profile at the box end, filled in two columns of bands (gingham cells on the gingham)
        for zz, j, sz, kf in ((z0, 0, -1, 0), (z1, len(cols) - 1, 1, -1)):
            if not ((sz < 0 and s_['i'] == 0) or (sz > 0 and s_ is sheets[-1])): continue
            wl = M.v(P(zz, -1, HEM)); el = M.v(P(zz, 1, HEM))
            west = [wl] + [grid[j][i] for i in range(nr // 2 + 1)]; east = [el] + [grid[j][nr - 1 - i] for i in range(nr // 2 + 1)]
            mids = [M.v(((w.co.x + e.co.x) / 2, (w.co.z + e.co.z) / 2, zz)) for w, e in zip(west[:-1], east[:-1])] + [west[-1]]
            for i in range(len(west) - 1):
                yb = (west[i].co.z + west[i + 1].co.z) / 2
                if s_['kind'] == 'gingham':
                    rb = int((apex(zz) - roll_h(zz) - yb) / 0.75 + 1); cw, ce = ('Lav' if rb % 2 == 0 else 'LavL'), ('LavL' if rb % 2 == 0 else 'Daisy')
                elif i <= len(frows) - 1 + 0:
                    cw = ce = face_col(s_, yb, apex(zz) - roll_h(zz) - yb, 1)
                else:
                    cw = ce = roll_col(s_, 0, 1)
                M.f([west[i], west[i + 1], mids[i + 1], mids[i]], cw, (0, 0, sz))
                M.f([mids[i], mids[i + 1], east[i + 1], east[i]], ce, (0, 0, sz))
    M.done()
    # ---- posts, feet, cross arms and caps (today's sizes and places); the north foot of LaundryS has a cut corner
    wd = b.piece('Posts')
    for zp in (-pz, pz):
        post(wd, 0.0, zp, 0.0, 10.8, 0.8, 0.8, 'WoodS', side='WoodD', ch=0.06, top='Wood')
        post(wd, 0.0, zp, 10.74, 10.92, 0.96, 0.96, 'Wood', ch=0.05, top='WoodL')
        slab(wd, (0.0, 10.45, zp), (1, 0, 0), (0, 0, 1), (0, 1, 0), 3.4, 0.6, 0.5, 'WoodL', side='Wood', ch=0.07)
        cuts = {}
        for ci_, (cx, cz) in enumerate(((-0.7, zp - 0.7), (0.7, zp - 0.7), (0.7, zp + 0.7), (-0.7, zp + 0.7))):
            if s12_clear(tag, cx, cz) >= S12_NEED: continue
            ix, iz = -math.copysign(1.0, cx), -math.copysign(1.0, cz - zp); c_ = 0.05
            while c_ < 0.6 and min(s12_clear(tag, cx, cz + iz * c_), s12_clear(tag, cx + ix * c_, cz)) < S12_NEED + 0.02: c_ += 0.05
            cuts[ci_] = round(c_, 2)
        poly = rect_cut(-0.7, 0.7, zp - 0.7, zp + 0.7, cuts)
        bq_slab(wd, poly, 0.0, 0.4, lambda n, c: 'StoneL' if n[1] > 0.5 else 'StoneS', cht=0.06, chb=0.0)
        b.notes.setdefault('foot_cuts', []).append({k: round(v, 2) for k, v in cuts.items()})
    # ---- the line, sagging between the cross arms
    ln = b.piece('Line'); n = 22
    sweep(ln, [(0.0, ln_line_y(-pz + 2 * pz * i / n, pz), -pz + 2 * pz * i / n) for i in range(n + 1)], [LN_LINE_R] * (n + 1), 'Ink', sides=6, up=(1, 0, 0), caps=(False, False))
    # ---- pegs: two prongs either side of the line and a spring band, sitting on the cloth roll
    pg = b.piece('Pegs')
    for zp_, si, k in pegs:
        s_ = sheets[si]; ya = apex(zp_) + (0.03 if s_['over'] else 0.0); yl = ln_line_y(zp_, pz)
        for sx in (-1, 1):
            oprism(pg, (sx * 0.105, yl - 0.25, zp_), (0, 0, 1), (sx, 0, 0), (0, 1, 0), [(-0.12, -0.04), (0.12, -0.04), (0.1, 0.04), (-0.1, 0.04)], 0.85, 'Wood', side='WoodS', base='WoodS')
        obox(pg, (0.0, yl + 0.2, zp_), (1, 0, 0), (0, 0, 1), (0, 1, 0), 0.33, 0.26, 0.08, 'StoneS')
    b.notes['sheets'] = [{'kind': s_['kind'], 'z': [round(s_['z0'], 3), round(s_['z1'], 3)], 'over': s_['over'], 'folds': s_['nf']} for s_ in sheets]
    b.notes['line_low'] = round(ln_line_y(0.0, pz) - LN_LINE_R, 3)
    b.stage12 = 'laundry'
    return b

# ---- rose trellis
# Depth zones out from each long box face (x = -1 west, x = +1 east): core board -0.05 | tile leaves in three levels
# 0.05, 0.12, 0.19 (each raised 0.04 down its middle) | lattice slats one way 0.25..0.29, the other way 0.30..0.33 |
# a cream batten round the opening 0.235..0.32 | roses on a backing disc at 0.36, petal rings up to 0.85, closed at the
# back by a green cone | rose leaves 0.38..0.42.
TR_OPEN = (-8.65, 8.65, 1.0, 8.9)                                        # the opening between the posts and the rails (z, y)
TR_LEVELS = (0.05, 0.12, 0.19); TR_FOLD = 0.04
TR_ROSES = {1: ([(-7.0, 6.9), (-5.0, 3.0), (-2.6, 6.2), (-0.2, 2.6), (2.0, 7.2), (3.6, 4.0), (6.0, 6.6), (6.8, 2.4)],     # (local z, y)
                 [(-7.4, 4.6), (-3.6, 1.5), (-1.2, 4.5), (1.7, 1.5), (4.4, 7.9)]),
            -1: ([(-6.8, 3.0), (-5.6, 6.8), (-2.8, 4.0), (0.0, 7.0), (0.6, 2.4), (3.2, 4.6), (5.6, 2.2), (6.0, 7.4)],
                 [(-7.6, 5.0), (-4.4, 1.6), (-1.8, 6.6), (2.4, 7.6), (7.6, 4.4)])}
TR_OFF = 0.31                                                           # rose depths are measured from 0.31 out
# a rose: rings of cupped petals (count, petal half-width, (radius, angle share, height) for base, side, rim, tip and
# the raised middle, light and dark tone), outer to inner; then a tight centre
TR_RINGS = ((6, ((0.28, 0.85, 0.08), (0.78, 1.0, 0.15), (0.98, 0.6, 0.27), (1.02, 0.0, 0.24), (0.6, 0.0, 0.11)), ('T12RoseL', 'T12Rose')),
            (5, ((0.18, 0.85, 0.17), (0.52, 1.0, 0.23), (0.66, 0.6, 0.36), (0.69, 0.0, 0.33), (0.4, 0.0, 0.2)), ('T12Rose', 'T12RoseS')),
            (4, ((0.08, 0.85, 0.28), (0.34, 1.0, 0.34), (0.45, 0.6, 0.46), (0.47, 0.0, 0.44), (0.26, 0.0, 0.31)), ('T12RoseS', 'T12RoseD')))

def tr_leaf_rim(at, L, W, ang):
    """A pointed leaf from its stem end at (z, y), pointing along ang: six rim points (stem, left, left, tip, right, right)."""
    rim = [(0, 0), (-0.5 * W, -0.32 * L), (-0.4 * W, -0.68 * L), (0, -L), (0.4 * W, -0.68 * L), (0.5 * W, -0.32 * L)]
    return _rot(rim, ang, at), _rot([(0, -0.45 * L)], ang, at)[0]

def rose_trellis(seed=1203):
    """Rose trellis over cover box 2 x 9 x 19 (local x -1..1, z -9.5..9.5): today's cream posts, post caps, cap rail,
    bottom rail and kick board, and on both long faces a dense leaf fill (three levels of overlapping pointed leaf
    tiles, each tile's level different from its six neighbours), diagonal cream lattice in front of the leaves with a
    batten round the opening, eight layered roses (2.0 to 2.6 across) and five buds per face with two or three leaves
    each, irregular clumps of arched leaves over the cap rail and a few drooping leaves on the posts. A rose that would
    break the link rule below y 7 becomes a bud. The south post has its south-west corner cut for the link rule."""
    tag = 'RoseTrellis'; b = Build('GrandmasBackyard' + tag, front_az=-90.0); rng = Rng(seed); b.pivot_map = S12_PIVOT[tag]
    z0, z1, y0, y1 = TR_OPEN
    FP = lambda sx, z, y, d: (sx * (1.0 + d), y, z)
    # ---- frame
    fr_ = b.piece('Frame'); cuts_all = []
    pcol = lambda n, c: 'StoneL' if (n[1] > 0.5 or abs(n[2]) > 0.7) else 'Daisy'
    for zp in (-9.05, 9.05):
        cuts = {}
        for ci_, (cx, cz) in enumerate(((-1.25, zp - 0.4), (1.25, zp - 0.4), (1.25, zp + 0.4), (-1.25, zp + 0.4))):
            if s12_clear(tag, cx, cz) >= S12_NEED: cuts[ci_] = 0.06; continue
            ix, iz = -math.copysign(1.0, cx), -math.copysign(1.0, cz - zp); c_ = 0.06
            while c_ < 0.4 and min(s12_clear(tag, cx, cz + iz * c_), s12_clear(tag, cx + ix * c_, cz)) < S12_NEED + 0.01: c_ += 0.01
            cuts[ci_] = round(c_, 2)
        cuts_all.append({k: v for k, v in cuts.items() if v > 0.06})
        bq_slab(fr_, rect_cut(-1.25, 1.25, zp - 0.4, zp + 0.4, cuts), 0.0, 9.6, pcol, cht=0.06, chb=0.0)
        bq_slab(fr_, rect_cut(-1.45, 1.45, zp * 9.1 / 9.05 - 0.65, zp * 9.1 / 9.05 + 0.65, {0: 0.08, 1: 0.08, 2: 0.08, 3: 0.08}), 9.6, 10.0,
                lambda n, c: 'StoneL' if n[1] < 0.5 else 'Daisy', cht=0.08, chb=0.0)
    slab(fr_, (0.0, 9.15, 0.0), (0, 0, 1), (1, 0, 0), (0, 1, 0), 18.6, 2.4, 0.5, 'Daisy', side='StoneL', ch=0.08)
    slab(fr_, (0.0, 0.75, 0.0), (0, 0, 1), (1, 0, 0), (0, 1, 0), 17.4, 2.3, 0.5, 'Daisy', side='StoneL', ch=0.08)
    bq_slab(fr_, [(-1.05, -8.7), (1.05, -8.7), (1.05, 8.7), (-1.05, 8.7)], 0.0, 0.5, lambda n, c: 'StoneS' if n[1] > 0.5 else 'StoneL', cht=0.0, chb=0.0)
    b.notes['post_cuts'] = cuts_all
    # ---- core board behind the leaves (shade green, in the shadow of the leaves)
    core = b.piece('Core'); M = Mesh12(core)
    for sx in (-1, 1):
        M.f([M.v(FP(sx, z0 - 0.05, 0.9, -0.05)), M.v(FP(sx, z1 + 0.05, 0.9, -0.05)), M.v(FP(sx, z1 + 0.05, 8.95, -0.05)), M.v(FP(sx, z0 - 0.05, 8.95, -0.05))], 'SageD', (sx, 0, 0))
    M.done()
    # ---- leaf tiles: a triangular lattice of leaf centres, levels by (i - j) mod 3 so no two neighbours share a level
    lv = b.piece('Leaves'); M = Mesh12(lv); s = 0.8; made = [0, 0, 0]; skipped = 0
    TONES = ((('SageS', 'SageD'), 0.46), (('LeafM', 'SageS'), 0.2), (('Sage', 'SageS'), 0.2), (('LeafL', 'LeafM'), 0.14))
    def tone():
        r = rng.f(); a = 0.0
        for tn, p in TONES:
            a += p
            if r < a: return tn
        return TONES[0][0]
    for sx in (-1, 1):
        placed = {0: [], 1: [], 2: []}
        nj = int((y1 - y0 + 1.0) / (s * 0.866)) + 2
        for j in range(-1, nj):
            for i in range(-12, 40):
                cz = z0 - 0.3 + i * s + j * s / 2; cy = y0 - 0.25 + j * s * 0.866
                if not (z0 - 0.35 <= cz <= z1 + 0.35 and y0 - 0.35 <= cy <= y1 + 0.2): continue
                lev = (i - j) % 3; d = TR_LEVELS[lev]
                lim = (z0 - 0.35, z1 + 0.35, 0.6, 9.2) if lev == 0 else (z0, z1, y0, y1)
                cz += rng.r(-0.1, 0.1); cy += rng.r(-0.1, 0.1)
                if not (lim[0] <= cz <= lim[1] and lim[2] <= cy <= lim[3]): continue
                L = rng.r(1.1, 1.4); W = rng.r(0.7, 0.9); ang = math.pi + rng.r(-1.3, 1.3); ok = False
                for tries in range(5):
                    stem = _rot([(0, 0.45 * L)], ang, (cz, cy))[0]
                    rim, c2 = tr_leaf_rim(stem, L, W, ang)
                    hull = _hull(rim)
                    if not any(_convex_overlap(hull, h2, 0.0) for h2 in placed[lev]): ok = True; break
                    L *= 0.9; W *= 0.9; ang += rng.r(-0.6, 0.6)
                if not ok: skipped += 1; continue
                rim_c = _clip(rim, *lim) if lev else _clip(rim, *lim)
                if len(rim_c) < 3: continue
                placed[lev].append(hull); made[lev] += 1
                ta, tb = tone(); dd = s12_fit(tag, sx * 1.0, c2[0], sx, 0.0, d + TR_FOLD) - TR_FOLD
                C = M.v(FP(sx, c2[0], c2[1], dd + TR_FOLD)); vs = [M.v(FP(sx, z, y, dd)) for z, y in rim_c]
                ax = (c2[0] - stem[0], c2[1] - stem[1])
                for k in range(len(vs)):
                    a_, b2 = rim_c[k], rim_c[(k + 1) % len(rim_c)]; mz, my = (a_[0] + b2[0]) / 2 - stem[0], (a_[1] + b2[1]) / 2 - stem[1]
                    M.f([C, vs[k], vs[(k + 1) % len(vs)]], ta if ax[0] * my - ax[1] * mz > 0 else tb, (sx, 0, 0))
    M.done(); b.notes['tiles'] = made; b.notes['tiles_skipped'] = skipped
    # ---- lattice: 0.3 wide diagonal slats, diamond pitch 2.9 along z as today, inside a cream batten
    lt = b.piece('Lattice'); M = Mesh12(lt); LIM = (-8.4, 8.4, 1.25, 8.65); nsl = 0
    def prism(sx, poly, da, db, col):
        cz = sum(p[0] for p in poly) / len(poly); cy = sum(p[1] for p in poly) / len(poly)
        f = [M.v(FP(sx, z, y, db)) for z, y in poly]; bk = [M.v(FP(sx, z, y, da)) for z, y in poly]
        M.f(f, col, (sx, 0, 0))
        for k in range(len(poly)):
            a_, b2 = poly[k], poly[(k + 1) % len(poly)]; mz, my = (a_[0] + b2[0]) / 2 - cz, (a_[1] + b2[1]) / 2 - cy
            M.f([bk[k], bk[(k + 1) % len(poly)], f[(k + 1) % len(poly)], f[k]], col, (0, my, mz))
    for sx in (-1, 1):
        for slope, zc0, (da, db) in ((1, -2.35, (0.25, 0.29)), (-1, -3.15, (0.30, 0.33))):
            for k in range(-8, 9):
                zc = zc0 + 2.9 * k; ux, uy = slope / math.sqrt(2), 1 / math.sqrt(2); nx_, ny_ = -uy * 0.15, ux * 0.15
                strip = [(zc - ux * 12 + nx_, 4.95 - uy * 12 + ny_), (zc + ux * 12 + nx_, 4.95 + uy * 12 + ny_), (zc + ux * 12 - nx_, 4.95 + uy * 12 - ny_), (zc - ux * 12 - nx_, 4.95 - uy * 12 - ny_)]
                poly = _clip(strip, *LIM)
                if len(poly) >= 3 and abs(poly_area(poly)) > 0.02: prism(sx, poly, da, db, 'Daisy'); nsl += 1
        for poly in ([(z0, y0), (z1, y0), (z1, 1.25), (z0, 1.25)], [(z0, 8.65), (z1, 8.65), (z1, y1), (z0, y1)],
                     [(z0, 1.25), (-8.4, 1.25), (-8.4, 8.65), (z0, 8.65)], [(8.4, 1.25), (z1, 1.25), (z1, 8.65), (8.4, 8.65)]):
            prism(sx, poly, 0.235, 0.32, 'Daisy')
    M.done(); b.notes['slats'] = nsl
    # ---- roses and buds: rings of cupped petals on a backing disc, closed at the back, each with leaves
    rs = b.piece('Roses'); M = Mesh12(rs); nr = [0, 0]; per_face = {}; fell_back = []
    RP = lambda sx, z, y, d: (sx * (1.0 + TR_OFF + d), y, z)
    def rose_faces(sx, zc, yc, R, ph, bud):
        """Faces [(points, colour)] of one rose (or bud: the two inner rings only) in local axes, all facing out."""
        F = []; P = lambda r, a, h: RP(sx, zc + r * math.cos(a), yc + r * math.sin(a), h)
        rings = TR_RINGS[1:] if bud else TR_RINGS
        for ri, (n, pts, (ta, tb)) in enumerate(rings):
            w = math.pi / n; ph_r = ph + ri * 0.55
            for k in range(n):
                a0 = ph_r + 2 * math.pi * k / n; (rb, sb, hb), (rm, sm, hm), (rr_, sr, hr), (rt, st, ht), (rc, sc, hc) = pts
                ring_ = [P(rb * R, a0 - sb * w, hb), P(rm * R, a0 - sm * w, hm), P(rr_ * R, a0 - sr * w, hr), P(rt * R, a0, ht),
                         P(rr_ * R, a0 + sr * w, hr), P(rm * R, a0 + sm * w, hm), P(rb * R, a0 + sb * w, hb)]
                C = P(rc * R, a0, hc)
                for j in range(7):
                    F.append(([C, ring_[j], ring_[(j + 1) % 7]], ta if j < 3 else (tb if j < 6 else ta)))
        cr = [P(0.16 * R, ph + 2 * math.pi * k / 5 + 0.3 * (k % 2), 0.42 - 0.03 * (k % 2)) for k in range(5)]; top = P(0.0, 0.0, 0.54)
        for k in range(5): F.append(([top, cr[k], cr[(k + 1) % 5]], 'T12RoseD' if k % 2 else 'T12Bud'))
        rim_r = 0.69 if bud else 0.95; rim_h = 0.3 if bud else 0.26
        br, bh = (0.92, 0.05) if not bud else (0.62, 0.13)                  # a backing disc closes the gaps between petals
        bk = [P(br * R, ph + 2 * math.pi * k / 12, bh) for k in range(12)]; c0 = P(0.0, 0.0, bh)
        for k in range(12): F.append(([c0, bk[k], bk[(k + 1) % 12]], 'T12RoseS'))
        cone = [P(rim_r * R, ph + 2 * math.pi * (k + 0.5) / 12, rim_h) for k in range(12)]; apex = P(0.0, 0.0, -0.06)
        for k in range(12): F.append(([apex, cone[(k + 1) % 12], cone[k]], 'SageD', 'back'))
        return F
    def link_ok(F):
        return all(q[1] >= 7.0 or s12_clear(tag, q[0], q[2]) >= S12_NEED for f in F for q in f[0])
    def put(F, sx):
        for f in F:
            vs = [M.v(q) for q in f[0]]; o = (sx, 0, 0)
            if len(f) > 2:                                               # the back cone faces out and away from the rose
                c = [sum(q[i] for q in f[0]) / 3 for i in range(3)]; o = (sx * 0.2, c[1] - f[0][0][1], c[2] - f[0][0][2])
            M.f(vs, f[1], o)
    for sx in (-1, 1):
        opens, buds = TR_ROSES[sx]; discs = []; leaves = []; placed = []
        for kind, lst in (('rose', opens), ('bud', buds)):
            for (zr, yr) in lst:
                R = rng.r(1.0, 1.3) if kind == 'rose' else 0.65; ph = rng.r(0, 2 * math.pi)
                F = rose_faces(sx, zr, yr, R, ph, kind == 'bud')
                if not link_ok(F):
                    if kind == 'bud': continue
                    R = 0.65; F = rose_faces(sx, zr, yr, R, ph, True); kind = 'bud'; fell_back.append([sx, zr, yr])
                    if not link_ok(F): continue
                rd = R if kind == 'rose' else 0.69 * R
                if any(math.hypot(zr - z2, yr - y2) < rd + r2 + 0.05 for z2, y2, r2 in discs): continue
                put(F, sx); discs.append((zr, yr, rd)); placed.append((kind, zr, yr, rd))
                nr[kind == 'bud'] += 1; per_face[sx] = per_face.get(sx, 0) + 1
        for kind, zr, yr, rd in placed:                                   # leaves round each rose, in the gaps
            want = 2 + (rng.f() < 0.5) if kind == 'rose' else 2; a0 = rng.r(0, 2 * math.pi)
            for kk in range(12):
                if want == 0: break
                a_ = a0 + kk * 2.4; L = rng.r(1.3, 1.6) if kind == 'rose' else rng.r(0.75, 0.9); W = L * rng.r(0.5, 0.58)
                stem = (zr + (rd + 0.03) * math.cos(a_), yr + (rd + 0.03) * math.sin(a_))
                rim, c2 = tr_leaf_rim(stem, L, W, a_ + math.pi / 2)
                if not all(-8.6 <= z_ <= 8.6 and 0.6 <= y_ <= 8.95 for z_, y_ in rim): continue
                if any(min(math.hypot(z_ - z2, y_ - y2) for z_, y_ in rim + [((rim[1][0] + rim[2][0]) / 2, (rim[1][1] + rim[2][1]) / 2), ((rim[4][0] + rim[5][0]) / 2, (rim[4][1] + rim[5][1]) / 2)]) < r2 + 0.03 for z2, y2, r2 in discs): continue
                hull = _hull(rim)
                if any(_convex_overlap(hull, h2, 0.03) for h2 in leaves): continue
                d0 = 0.38 - TR_OFF; tn = ('LeafM', 'SageS') if rng.f() < 0.6 else ('LeafL', 'LeafM')
                F = [([RP(sx, c2[0], c2[1], d0 + 0.04), RP(sx, rim[j][0], rim[j][1], d0), RP(sx, rim[(j + 1) % 6][0], rim[(j + 1) % 6][1], d0)], tn[0] if j < 3 else tn[1]) for j in range(6)]
                if not link_ok(F): continue
                put(F, sx); leaves.append(hull); want -= 1
    M.done(); b.notes['roses'] = nr; b.notes['roses_and_buds_east_west'] = [per_face.get(1, 0), per_face.get(-1, 0)]
    if fell_back: b.notes['roses_made_buds_for_links'] = fell_back
    # ---- leaves over the cap rail: irregular clumps of arched leaves drooping down both sides; a few on the posts
    sp = b.piece('Spill'); sk = Sk(sp); ns = 0
    def arch_tris(base, phi, t1, t2, L, W, fold=0.05):
        """A leaf bent once: from base along azimuth phi (radians, in the x-z plane), the first part tilted t1 and the
        tip part t2 from straight up (degrees); a leaf outline round a raised midrib. Returns (triangle, outward normal) pairs."""
        h = Vector((math.cos(phi), 0.0, math.sin(phi))); up = Vector((0, 1, 0)); side = Vector((-math.sin(phi), 0.0, math.cos(phi)))
        s1 = h * math.sin(math.radians(t1)) + up * math.cos(math.radians(t1)); s2 = h * math.sin(math.radians(t2)) + up * math.cos(math.radians(t2))
        n1 = side.cross(s1); n2 = side.cross(s2)
        if n1.y < 0: n1 = -n1
        if n1.dot(n2) < 0: n2 = -n2
        nm = (n1 + n2).normalized()
        P0 = Vector(base); C1 = P0 + s1 * (0.25 * L); C2 = P0 + s1 * (0.45 * L); C3 = C2 + s2 * (0.3 * L); C4 = C2 + s2 * (0.55 * L)
        C = [P0, C1, C2, C3, C4]
        Lr = [C1 + side * 0.36 * W - n1 * fold, C2 + side * 0.5 * W - nm * fold, C3 + side * 0.36 * W - n2 * fold]
        Rr = [C1 - side * 0.36 * W - n1 * fold, C2 - side * 0.5 * W - nm * fold, C3 - side * 0.36 * W - n2 * fold]
        out = []
        for S in (Lr, Rr):
            for tri, nref in (((C[0], S[0], C[1]), n1), ((C[1], S[0], S[1]), n1), ((C[1], S[1], C[2]), n1),
                              ((C[2], S[1], S[2]), n2), ((C[2], S[2], C[3]), n2), ((C[3], S[2], C[4]), n2)):
                nrm = (tri[1] - tri[0]).cross(tri[2] - tri[0])
                if nrm.length < 1e-9: continue
                if nrm.dot(nref) < 0: nrm = -nrm
                out.append((tri, nrm.normalized()))
        return out
    def arch(base, phi, t1, t2, L, W, col, fold=0.05):
        for tri, nrm in arch_tris(base, phi, t1, t2, L, W, fold):
            q = [tuple(v) for v in tri]; sk.f(q, col, tuple(nrm)); sk.f(q, col, tuple(-nrm))
    def arch_fits(T):
        for tri, _ in T:
            for A, B_ in ((tri[0], tri[1]), (tri[1], tri[2]), (tri[2], tri[0])):
                for k in range(9):
                    q = A.lerp(B_, k / 8)
                    if q.y > 9.99 or abs(q.z) > 8.3 or abs(q.x) > 1.85: return False
                    if abs(q.x) < 1.23 and q.y < 9.385: return False          # over the rail it stays above the rail top
                    if abs(q.x) >= 1.23 and q.y < 8.95: return False
        return True
    clumps = (-7.0, -4.3, -1.1, 1.6, 4.5, 7.0); cols = ('LeafM', 'SageS', 'LeafL', 'Sage', 'LeafM', 'SageS', 'Sage')
    n_clump = []; planes = []
    def clash_planes(T):
        for tri, n_ in T:
            c = (tri[0] + tri[1] + tri[2]) / 3
            for n2, c2 in planes:
                if abs(n_.dot(n2)) > 0.97 and abs(n2.dot(c - c2)) < 0.04 and (c - c2).length < 1.6: return True
        return False
    for ci_, zc in enumerate(clumps):
        zc += rng.r(-0.3, 0.3); half = rng.r(0.6, 1.0); want = 8 + int(rng.f() * 4); got = 0
        for k in range(want):
            sx = 1 if k % 2 == 0 else -1
            for tries in range(40):
                L = rng.r(1.0, 1.9) * (0.94 ** (tries // 4)); W = L * rng.r(0.5, 0.62)
                base = (sx * rng.r(0.15, 0.95), 9.4, zc + rng.r(-half, half))
                phi = (0.0 if sx > 0 else math.pi) + sx * math.radians(rng.r(-38, 38))
                t1 = rng.r(30, 70); t2 = t1 + rng.r(65, 100)
                T = arch_tris(base, phi, t1, t2, L, W)
                if arch_fits(T) and not clash_planes(T): break
            else: continue
            planes.extend((n_, (tri[0] + tri[1] + tri[2]) / 3) for tri, n_ in T)
            arch(base, phi, t1, t2, L, W, cols[(ci_ * 3 + k) % len(cols)]); ns += 1; got += 1
        n_clump.append(got)
    b.notes['rail_clumps'] = n_clump
    for zp in (-9.05, 9.05):
        for sx in (-1, 1):
            for k, dz in enumerate((-0.22, 0.22)):
                phi = (0.0 if sx > 0 else math.pi) + sx * math.radians(rng.r(-8, 8)); L = rng.r(0.72, 0.8)
                arch((sx * 1.27, 9.5, zp + dz), phi, 140, 165, L, 0.3, ('LeafM', 'SageS')[k], fold=0.03); ns += 1
    sk.done(); b.notes['spill'] = ns
    b.stage12 = 'trellis'
    return b

# ---- canopy blossom clusters
CB_CENTRE = (-0.017, 30.527, 2.735); CB_SIZE = (41.965, 27.454, 39.530)     # the canopy MeshPart as placed in the map
CB_LANTERNS = ((2.995, 22.619, -16.988), (16.609, 21.619, -14.955), (20.935, 22.819, -2.2), (14.544, 21.419, 9.088), (7.901, 22.419, 21.707),
               (-5.623, 21.819, 19.61), (-19.109, 22.919, 14.93), (-19.538, 21.519, 0.682), (-19.538, 22.519, -14.195), (-5.315, 21.719, -16.358))
CB_LBOX = (2.3, 4.5625, 2.187); CB_GLOW_R = 1.35; CB_GLOW_DY = -0.45; CB_CLEAR = 0.6; CB_YMIN = 16.5
CB_PINKS = (('C12PinkL', 'C12Pink'), ('C12Pink', 'C12PinkD'), ('C12PinkD', 'BerryD'))

def cb_canopy():
    """The kit 1 canopy rebuilt, moved so its bounds centre sits where the map's MeshPart is. Returns the prop, the
    move (Roblox), its size, its twigs in map axes [(p0, p1)] and the tuft centres in map axes."""
    p = K.canopy(); xs = [v.co.x for v in p.bm.verts]; ys = [v.co.z for v in p.bm.verts]; zs = [-v.co.y for v in p.bm.verts]
    lo = (min(xs), min(ys), min(zs)); hi = (max(xs), max(ys), max(zs))
    off = tuple(CB_CENTRE[i] - (lo[i] + hi[i]) / 2 for i in range(3)); size = tuple(hi[i] - lo[i] for i in range(3))
    bmesh.ops.translate(p.bm, vec=B(off), verts=p.bm.verts)
    twigs = []
    for (a, y, r) in K.lantern_points():
        az = math.radians(a); dx, dz = math.sin(az), -math.cos(az)
        p0 = (dx * (r - 1.5) + off[0], y + off[1], dz * (r - 1.5) + off[2]); p1 = (dx * (r + 1.3) + off[0], y + 0.3 + off[1], dz * (r + 1.3) + off[2])
        twigs.append((p0, p1))
    tufts = []; k = 0
    for (x, y, z, rx, ry, rz) in K.CANOPY_PUFFS:
        for j in range(2):
            k += 1
            az = math.radians((k * 97) % 360); el = math.radians(18 + (k * 41) % 50)
            d = (math.cos(el) * math.sin(az), math.sin(el), -math.cos(el) * math.cos(az))
            px, py, pz = x + d[0] * rx * 0.97, y + d[1] * ry * 0.97, z + d[2] * rz * 0.97
            if py > 20 and not any(((px - cx) / (ax * 0.93)) ** 2 + ((py - cy) / (ay * 0.93)) ** 2 + ((pz - cz) / (az2 * 0.93)) ** 2 < 1
                                   for (cx, cy, cz, ax, ay, az2) in K.CANOPY_PUFFS if (cx, cy, cz) != (x, y, z)):
                tufts.append((px + off[0], py + off[1], pz + off[2]))
    return p, off, size, twigs, tufts

def cb_lantern_clear(q, twigs):
    """Smallest clearance of map point q from the lantern boxes, their glow balls and the twigs they hang from."""
    best = 1e9
    for (cx, cy, cz) in CB_LANTERNS:
        dx = max(abs(q[0] - cx) - CB_LBOX[0] / 2, 0.0); dy = max(abs(q[1] - cy) - CB_LBOX[1] / 2, 0.0); dz = max(abs(q[2] - cz) - CB_LBOX[2] / 2, 0.0)
        best = min(best, math.sqrt(dx * dx + dy * dy + dz * dz))
        best = min(best, math.dist(q, (cx, cy + CB_GLOW_DY, cz)) - CB_GLOW_R)
    for p0, p1 in twigs:
        a = Vector(p0); d = Vector(p1) - a; t = max(0.0, min(1.0, (Vector(q) - a).dot(d) / d.length_squared))
        best = min(best, (Vector(q) - (a + d * t)).length - 0.32)
    return best

def canopy_blossoms(seed=1204):
    """Blossom clusters for the kit 1 canopy (an add-on: the canopy itself is not changed), in map axes, pivot (0, 0, 0).
    Most clusters sit nearly touching in a ring along the lower rim band of every canopy ball (the band seen from the
    ground), a few on the flat undersides and 6 to 10 on the upper faces; never on the pale tufts or across a seam
    between balls, every part 0.6 clear of every lantern box, glow ball and twig (a gap is left round each lantern).
    Each cluster is about 6 to 9 studs wide: 4 to 6 five-petal blossoms 2.4 to 3.6 across (cupped faceted petals and
    a raised hexagonal cream centre) and 3 leaf tufts, each part sunk 0.05 into the surface and facing out along it."""
    tag = 'CanopyBlossoms'; b = Build('GrandmasBackyard' + tag, front_az=-35.0); rng = Rng(seed); b.pivot_map = S12_PIVOT[tag]
    cp, off, size, twigs, tufts = cb_canopy(); b.cb = (cp, off, size, twigs, tufts)
    bm = cp.bm; bm.normal_update(); tree = BVHTree.FromBMesh(bm)
    puffs = [(x + off[0], y + off[1], z + off[2], rx, ry, rz) for (x, y, z, rx, ry, rz) in K.CANOPY_PUFFS]; ycut = K.CANOPY_CUT + off[1]
    def implicit(q, skip=None):
        return min(((q[0] - cx) / rx) ** 2 + ((q[1] - cy) / ry) ** 2 + ((q[2] - cz) / rz) ** 2 for k, (cx, cy, cz, rx, ry, rz) in enumerate(puffs) if k != skip)
    def snap(q, n, reach=1.5, tol=0.35, dot=0.8):
        """The canopy surface under map point q along normal n: (point, normal) in map axes, or None."""
        o = B(tuple(Vector(q) + Vector(n) * reach)); loc, nrm, idx, dist = tree.ray_cast(o, -B(tuple(n)), 2 * reach + 1.0)
        if loc is None or abs(dist - reach) > tol: return None
        nr = Vector((nrm.x, nrm.z, -nrm.y))
        if nr.dot(Vector(n)) < dot: return None
        return Vector((loc.x, loc.z, -loc.y)), nr
    def height(q):
        """Signed height of map point q over the canopy surface (negative inside)."""
        loc, nrm, idx, dist = tree.find_nearest(B(tuple(q)))
        nr = Vector((nrm.x, nrm.z, -nrm.y)); lp = Vector((loc.x, loc.z, -loc.y))
        return dist if (Vector(q) - lp).dot(nr) >= 0 else -dist
    # ---- candidate spots
    cands = []
    for k, (cx, cy, cz, rx, ry, rz) in enumerate(puffs):
        N = 900
        for i in range(N):
            yy = 1 - 2 * (i + 0.5) / N; rr = math.sqrt(1 - yy * yy); th = math.pi * (3 - math.sqrt(5)) * i
            d = (rr * math.cos(th), yy, rr * math.sin(th)); q = (cx + rx * d[0], cy + ry * d[1], cz + rz * d[2])
            n = Vector((d[0] / rx, d[1] / ry, d[2] / rz)).normalized()
            if q[1] < ycut + 1.6 or implicit(q, k) < 1.5: continue
            if any(math.dist(q, t_) < 5.0 for t_ in tufts): continue
            band = 'top' if n.y >= 0.5 else None
            if band is None: continue
            s_ = snap(q, n)
            if s_ is None or cb_lantern_clear(tuple(s_[0]), twigs) < 1.4: continue
            cands.append((band, s_[0], s_[1], k))
    for k, (cx, cy, cz, rx, ry, rz) in enumerate(puffs):                  # the lower rim band: rings walked round each ball
        for lvl, ny in enumerate((-0.15, -0.38, -0.6, -0.8)):
            for i in range(180):
                az = 2 * math.pi * i / 180 + lvl * 0.03; ch = math.sqrt(1 - ny * ny); n = Vector((ch * math.cos(az), ny, ch * math.sin(az)))
                den = math.sqrt((rx * n.x) ** 2 + (ry * n.y) ** 2 + (rz * n.z) ** 2)
                q = (cx + rx * rx * n.x / den, cy + ry * ry * n.y / den, cz + rz * rz * n.z / den)
                if q[1] < ycut + 1.0 or implicit(q, k) < 1.2: continue
                if any(math.dist(q, t_) < 5.0 for t_ in tufts): continue
                s_ = snap(q, n)
                if s_ is None or cb_lantern_clear(tuple(s_[0]), twigs) < 3.0: continue
                cands.append(('rim', s_[0], s_[1], k))
    for k, (cx, cy, cz, rx, ry, rz) in enumerate(puffs):                  # the flat undersides, near their edges
        if cy - ry >= ycut: continue
        rc = math.sqrt(max(0.0, 1 - ((ycut - cy) / ry) ** 2))
        for i in range(48):
            a = 2 * math.pi * i / 48; f = 0.62 + 0.08 * (i % 2)
            q = (cx + rx * rc * f * math.cos(a), ycut, cz + rz * rc * f * math.sin(a))
            if implicit(q, k) < 1.15: continue
            s_ = snap(q, Vector((0, -1, 0)))
            if s_ is None or cb_lantern_clear(tuple(s_[0]), twigs) < 1.4: continue
            cands.append(('under', s_[0], s_[1], k))
    b.notes['candidates'] = {kk: sum(1 for c in cands if c[0] == kk) for kk in ('rim', 'top', 'under')}
    order = list(range(len(cands))); n_rim = sum(1 for c in cands if c[0] == 'rim')   # the rim rings keep their walk order
    for i in range(len(order) - 1, n_rim, -1):
        j = n_rim + int(rng.f() * (i + 1 - n_rim)); order[i], order[j] = order[j], order[i]
    # ---- build: rim first, then undersides, then upper faces; parts never overlap parts already kept
    cl = b.piece('Clusters'); M = Mesh12(cl); kept = []; placed = []        # placed: (centre, radius) of every kept part
    quota = {'rim': 999, 'under': 6, 'top': 9}; gap = {'rim': 5.8, 'under': 7.5, 'top': 8.5}; centres = []
    def frame(n):
        n = Vector(n).normalized(); a = Vector((0, 1, 0)) if abs(n.y) < 0.9 else Vector((1, 0, 0))
        u = a.cross(n).normalized(); w = n.cross(u); return u, w, n
    def blossom_pts(at, n, R, ph, hs, lift=0.0):
        """Faces [(points, tone index)] of one blossom: five cupped petals round a raised hexagonal centre."""
        u, w, n = frame(n); P = lambda r, a, h: at + u * (r * math.cos(a)) + w * (r * math.sin(a)) + n * (h * hs + lift * (r / R) ** 0.5)
        base = at - n * 0.05; F = []
        for i in range(5):
            a0 = ph + 2 * math.pi * i / 5; hw = 2 * math.pi / 5 * 0.5
            L1 = P(0.4 * R, a0 - hw * 1.0, 0.03); L2 = P(0.9 * R, a0 - hw * 0.85, 0.15); R2 = P(0.9 * R, a0 + hw * 0.85, 0.15); R1 = P(0.4 * R, a0 + hw * 1.0, 0.03)
            T = P(1.0 * R, a0, 0.2); C = P(0.58 * R, a0, 0.06); rim = [base, L1, L2, T, R2, R1]
            for j in range(6): F.append(([C, rim[j], rim[(j + 1) % 6]], 0 if j in (1, 2, 3) else 1))
        hx = [P(0.26 * R, ph + math.pi / 6 + 2 * math.pi * i / 6, 0.12) for i in range(6)]; top = P(0, 0, 0.24)
        for i in range(6): F.append(([top, hx[i], hx[(i + 1) % 6]], 2 + i % 2))
        return F, n
    def tuft_pts(at, n, dirv, L, W, hs):
        u, w, n = frame(n); d = (dirv - n * dirv.dot(n)).normalized(); s_ = n.cross(d)
        Q = lambda a, b_, h: at + d * a + s_ * b_ + n * (h * hs)
        rim = [Q(0, 0, -0.04), Q(0.32 * L, -0.5 * W, 0.04), Q(0.68 * L, -0.4 * W, 0.1), Q(L, 0, 0.14), Q(0.68 * L, 0.4 * W, 0.1), Q(0.32 * L, 0.5 * W, 0.04)]
        c = Q(0.45 * L, 0, 0.12)
        return [([c, rim[j], rim[(j + 1) % 6]], 0 if j < 3 else 1) for j in range(6)], n
    def part_ok(F, k, centre, rad, under):
        pts = [q for f in F for q in f[0]]
        if any(implicit(q, k) < 1.04 for q in pts): why['seam'] += 1; return False   # a part never reaches into a neighbouring ball
        if min(cb_lantern_clear(tuple(q), twigs) for q in pts) < CB_CLEAR + 0.03: why['lantern'] += 1; return False
        if min(q.y for q in pts) < CB_YMIN + 0.03: why['low'] += 1; return False
        hts = [height(q) for q in pts]
        if max(hts) > 1.12 or min(hts) < -0.12: why['height'] += 1; return False
        if any((centre - c2).length < rad + r2 + 0.12 for c2, r2 in placed): why['overlap'] += 1; return False
        return True
    def put(F, n, tones, col_of):
        for pts, ti in F: M.f([M.v(tuple(q)) for q in pts], col_of(tones, ti), tuple(n))
    n_parts = {'blossoms': 0, 'leaves': 0}; rej = {'snap': 0, 'part': 0, 'few': 0}; why = {'seam': 0, 'lantern': 0, 'low': 0, 'height': 0, 'overlap': 0}
    for band in ('rim', 'under', 'top'):
        for i in order + order:                                              # a second pass tries new layouts in the holes
            bnd, q, n, k = cands[i]
            if bnd != band or quota[band] <= 0: continue
            if any((q - c2).length < min(gap[band], gap[b2]) for c2, b2 in centres): continue
            u, w, _ = frame(n); under = band == 'under'
            nb = 4 + int(rng.f() * 3)
            # a bunch: the middle blossom lifted, the others tucked under its edge (alternately lifted so none meet)
            Rc = rng.r(1.5, 1.8); spots = [(0.0, 0.0, Rc, 0.34)]; nr_ = nb - 1; a0 = rng.r(0, 2 * math.pi)
            Rs = [rng.r(1.2, 1.5) for _ in range(nr_)]
            for j in range(nr_):
                a = a0 + 2 * math.pi * j / nr_ + rng.r(-0.1, 0.1); r = 0.78 * (Rc + Rs[j]) + (0.3 if nr_ >= 5 else 0.0)
                spots.append((r * math.cos(a), r * math.sin(a), Rs[j], 0.0 if j % 2 == 0 or (j == nr_ - 1 and nr_ % 2) else 0.16))
            parts = []                                                       # (faces, normal, tones, kind, centre, radius)
            for (x, y_, R_, lift) in spots:
                g = snap(tuple(q + u * x + w * y_), n, 3.0, 2.2, 0.7)
                if g is None: continue
                hs = 1.0 if under else R_ / 0.8
                F, nn = blossom_pts(g[0], g[1], R_, rng.r(0, 2 * math.pi), hs, 0.0 if under else lift)
                parts.append((F, nn, CB_PINKS[int(rng.f() * 3)], 'b', g[0], R_ * 0.98))
            if len(parts) < 4: rej['snap'] += 1; continue
            # three leaf tufts coming out between the outer blossoms, lying under their edges
            gaps_ = sorted(math.atan2(y_, x) for (x, y_, R_, lift) in spots[1:]); picks = []
            for j in range(len(gaps_)):
                a1, a2 = gaps_[j], gaps_[(j + 1) % len(gaps_)] + (2 * math.pi if j == len(gaps_) - 1 else 0)
                picks.append(((a1 + a2) / 2, a2 - a1))
            picks.sort(key=lambda t_: -t_[1])
            for a, _w in picks[:3]:
                L = rng.r(1.6, 2.1); W = L * rng.r(0.48, 0.58); dv = (math.cos(a), math.sin(a)); r0 = 0.62 * (Rc + 1.3)
                for st in [r0 + 0.12 * m for m in range(14)]:
                    sx_, sy_ = st * dv[0], st * dv[1]
                    if any(math.hypot(sx_ + dv[0] * L * t_ - x, sy_ + dv[1] * L * t_ - y_) < R_ + 0.08 for (x, y_, R_, lift) in spots for t_ in (0.45, 0.7, 1.0)): continue
                    g = snap(tuple(q + u * sx_ + w * sy_), n, 3.0, 2.2, 0.7)
                    if g is None: break
                    F, nn = tuft_pts(g[0], g[1], u * dv[0] + w * dv[1], L, W, 1.0)
                    c = g[0] + (u * dv[0] + w * dv[1]) * 0.6 * L
                    parts.append((F, nn, rng.pick((('SageS', 'SageD'), ('LeafM', 'SageS'), ('SageS', 'SageD'))), 'l', c, 0.42 * L))
                    break
            good = []
            for p_ in parts:
                F, nn, tones, kind, c, rad = p_
                if not part_ok(F, k, c, rad, under): rej['part'] += 1; continue
                good.append(p_)
            if sum(1 for p_ in good if p_[3] == 'b') < 4: rej['few'] += 1; continue
            for F, nn, tones, kind, c, rad in good:
                if kind == 'b': put(F, nn, tones, lambda t_, ti: (t_[0], t_[1], 'Daisy', 'DaisyS')[ti])
                else: put(F, nn, tones, lambda t_, ti: t_[ti])
                placed.append((c, rad)); n_parts['blossoms' if kind == 'b' else 'leaves'] += 1
            centres.append((q, band)); quota[band] -= 1
            kept.append({'band': band, 'at': [round(q.x, 2), round(q.y, 2), round(q.z, 2)], 'blossoms': sum(1 for p_ in good if p_[3] == 'b'),
                         'leaves': sum(1 for p_ in good if p_[3] == 'l')})
    M.done(); b.notes['clusters'] = len(kept); b.notes['by_band'] = {kk: sum(1 for c in kept if c['band'] == kk) for kk in ('rim', 'under', 'top')}
    b.notes['parts'] = n_parts; b.notes['rejected'] = dict(rej, **why)
    b.notes['canopy_size'] = [round(v, 3) for v in size]; b.notes['canopy_move'] = [round(v, 3) for v in off]
    b.cb_kept = kept; b.stage12 = 'canopy'
    return b

# ---- checks
S12_CAP = {'LaundryS': 6000, 'LaundryE': 5000, 'RoseTrellis': 10000, 'CanopyBlossoms': 12000}

def s12_check(b, close_lim=0.02, y_link=7.0, need=1.25):
    """Set 12 checks, printed and stored in b.notes['s12'] (with 'ok'). For the three box props: each visible box face
    (west, east, north, south, top) sampled on a 0.25 grid by rays from outside that skip faces turned away (as the
    game culls them): a spot is open if the first face met is more than 0.3 inside the box face or there is none; the
    proud range and share seen. On the laundry the side faces are sampled from y 0.6 up (the hem band, y 0.35 to 0.6,
    is built as the spec says with nothing under it) and the band under the hem is reported apart. For every prop:
    triangles against the cap, bounds, same-facing faces of different colours closer than close_lim, the nearest
    reserved colour, the plan distance of every vertex below y 7 to the bot links (map axes) with the worst vertex.
    For the canopy clusters: the cluster count, height over the canopy surface, clearance from the lanterns, their
    glow balls and twigs, and the lowest point."""
    tag = b.name[len('GrandmasBackyard'):]; pivot = S12_PIVOT[tag]
    bm = bmesh.new(); bm.faces.layers.int.new('col'); bm.faces.layers.int.new('sm')
    for p in b.pieces.values():
        me = bpy.data.meshes.new('t'); p.bm.to_mesh(me); bm.from_mesh(me); bpy.data.meshes.remove(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:]); bm.faces.ensure_lookup_table(); bm.normal_update(); cl = bm.faces.layers.int['col']
    tree = BVHTree.FromBMesh(bm); R = lambda v: (round(v.x, 3), round(v.z, 3), round(-v.y, 3))
    out = {'triangles': len(bm.faces), 'cap': S12_CAP[tag]}; ok = len(bm.faces) <= S12_CAP[tag]
    vs = [R(v.co) for v in bm.verts]
    out['bounds_local'] = [[min(v[i] for v in vs) for i in range(3)], [max(v[i] for v in vs) for i in range(3)]]
    def first_seen(o, d, lim):
        """First face a ray from o along d meets whose front faces the ray (Blender axes): (distance, normal) or None."""
        t0 = 0.0
        for _ in range(24):
            loc, nrm, idx, dist = tree.ray_cast(o + d * t0, d, lim - t0)
            if loc is None: return None
            if nrm.dot(d) < -1e-6: return t0 + dist
            t0 += dist + 1e-4
        return None
    if tag in S12_BOX:
        lo, hi = S12_BOX[tag]; cover = {}; laundry = tag.startswith('Laundry')
        for name, ax, sg in (('west', 0, -1), ('east', 0, 1), ('north', 2, -1), ('south', 2, 1), ('top', 1, 1)):
            o1, o2 = [k for k in range(3) if k != ax]; n = [0, 0, 0]; n[ax] = sg; dn = Vector(B(n))
            cells = lambda a, c_: [a + 0.125 + 0.25 * i for i in range(int(round((c_ - a) / 0.25)))]
            res = {'samples': 0, 'open': 0, 'outer': []}; under = {'samples': 0, 'open': 0}; first = None
            for a in cells(lo[o1], hi[o1]):
                for c_ in cells(lo[o2], hi[o2]):
                    q = [0, 0, 0]; q[ax] = hi[ax] if sg > 0 else lo[ax]; q[o1] = a; q[o2] = c_
                    hem = laundry and name != 'top' and q[1] < 0.6
                    hit = first_seen(Vector(B(q)) + dn * 20.0, -dn, 40.0)
                    proud = None if hit is None else 20.0 - hit
                    is_open = proud is None or proud < -0.3
                    e = under if hem else res; e['samples'] += 1
                    if is_open:
                        e['open'] += 1
                        if not hem and first is None: first = [round(v + pivot[i], 2) for i, v in enumerate(q)]
                    elif not hem: res['outer'].append(proud)
            o_ = res.pop('outer')
            res.update({'proud_min': round(min(o_), 3), 'proud_max': round(max(o_), 3), 'share_0.02_to_0.35': round(sum(1 for v in o_ if 0.0199 <= v <= 0.3501) / max(1, len(o_)), 3)})
            if first: res['first_open_map'] = first
            if laundry and name != 'top': res['under_hem_y0_to_0.6'] = under
            cover[name] = res; ok = ok and res['open'] == 0
        out['cover'] = cover
    close = {}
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
                g_ = bm.faces[idx]
                if nrm.dot(nn) > 0.98 and g_[cl] != f[cl]:
                    k = K.NAMES[f[cl]] + ' over ' + K.NAMES[g_[cl]]; e = close.setdefault(k, {'n': 0, 'at': R(p0), 'gap': round(t0 - 1e-3, 4)}); e['n'] += 1
    out['close_pairs'] = sum(e['n'] for e in close.values()); out['close'] = close; ok = ok and not close
    out['nearest_reserved'] = colour_report(b)['nearest_reserved']; ok = ok and out['nearest_reserved'][0] >= 70
    best = (1e9, None, None); nlow = 0
    if tag in S12_LINKS:
        for v in bm.verts:
            x, y, z = v.co.x + pivot[0], v.co.z + pivot[1], -v.co.y + pivot[2]
            if y >= y_link: continue
            nlow += 1
            for nm, a, b_ in S12_LINKS[tag]:
                dd = seg_dist(x, z, a, b_)
                if dd < best[0]: best = (dd, nm, (round(x, 3), round(y, 3), round(z, 3)))
        out['link'] = {'min': round(best[0], 4), 'link': best[1], 'worst_vertex_map': best[2], 'need': need, 'ok': best[0] >= need}
        ok = ok and best[0] >= need
    else:
        out['link'] = {'vertices_below_y7': sum(1 for v in bm.verts if v.co.z + pivot[1] < y_link), 'note': 'every vertex is above y 16.5, far over the links'}
    if tag == 'CanopyBlossoms':
        cp, off, size, twigs, tufts = b.cb; cbm = cp.bm; cbm.normal_update(); ct = BVHTree.FromBMesh(cbm)
        heights = []; lan = 1e9; glow = 1e9; twig = 1e9; hmax = (-1e9, None)
        for v in bm.verts:
            loc, nrm, idx, dist = ct.find_nearest(v.co); s_ = 1.0 if (v.co - loc).dot(nrm) >= 0 else -1.0; heights.append(s_ * dist)
            if s_ * dist > hmax[0]: hmax = (s_ * dist, R(v.co))
            q = R(v.co)
            for (cx, cy, cz) in CB_LANTERNS:
                dx = max(abs(q[0] - cx) - CB_LBOX[0] / 2, 0.0); dy = max(abs(q[1] - cy) - CB_LBOX[1] / 2, 0.0); dz = max(abs(q[2] - cz) - CB_LBOX[2] / 2, 0.0)
                lan = min(lan, math.sqrt(dx * dx + dy * dy + dz * dz)); glow = min(glow, math.dist(q, (cx, cy + CB_GLOW_DY, cz)) - CB_GLOW_R)
            for p0, p1 in twigs:
                a = Vector(p0); d = Vector(p1) - a; t = max(0.0, min(1.0, (Vector(q) - a).dot(d) / d.length_squared))
                twig = min(twig, (Vector(q) - (a + d * t)).length - 0.32)
        out['canopy'] = {'clusters': b.notes['clusters'], 'by_band': b.notes['by_band'], 'parts': b.notes.get('parts'), 'canopy_size': b.notes['canopy_size'], 'canopy_size_target': list(CB_SIZE),
                         'height_over_surface_min': round(min(heights), 3), 'height_over_surface_max': round(max(heights), 3), 'highest_at_map': hmax[1],
                         'lantern_box_min': round(lan, 3), 'glow_ball_min': round(glow, 3), 'twig_min': round(twig, 3), 'min_y': out['bounds_local'][0][1]}
        c_ = out['canopy']
        ok = ok and 25 <= c_['clusters'] <= 70 and c_['height_over_surface_max'] <= 1.2 and min(lan, glow, twig) >= CB_CLEAR and c_['min_y'] >= CB_YMIN
        ok = ok and all(abs(size[i] - CB_SIZE[i]) <= 0.05 for i in range(3))
    out['ok'] = ok
    print('S12', tag, 'triangles', out['triangles'], 'of', out['cap'], 'bounds (local)', out['bounds_local'])
    for nm, e in out.get('cover', {}).items(): print('S12 cover', tag, nm, e)
    print('S12', tag, 'coplanar pairs closer than', close_lim, ':', close if close else 'none')
    print('S12', tag, 'nearest reserved colour', out['nearest_reserved'])
    print('S12', tag, 'link clearance below y', y_link, ':', out['link'])
    if 'canopy' in out: print('S12', tag, 'canopy', out['canopy'])
    print('S12', tag, 'OK' if ok else 'FAIL')
    b.notes['s12'] = out; bm.free()
    return out

BUILDERS_12 = [lambda: laundry_line('LaundryS', 1201), lambda: laundry_line('LaundryE', 1202), rose_trellis, canopy_blossoms]

def render12(mods, mat, fmat):
    """QA renders of the set 12 props, written to <out>/qa12/<prop>_<view>.jpg. Laundry and trellis in their local
    axes on a floor at y 0; the canopy clusters with the canopy and the ten lanterns (render only) in map axes,
    including the two views from spawn 1 and from under the canopy."""
    sc = bpy.context.scene; cam = sc.camera; sun = bpy.data.objects['sun']
    LA = (-0.55, -0.7, 0.45); LB = (0.55, -0.7, 0.45); LC = (-0.5, -0.75, 0.4)
    shots = {'LaundryS': [('front', (31, 6.0, 0), (0, 5.6, 0), 30, (1400, 800), (-0.35, -0.6, 0.72)), ('near', (16, 5.5, 0), (0, 5.0, 0), 28, (1400, 800), (-0.35, -0.6, 0.72)), ('quarter', (11, 6.5, -21), (0, 5.0, -2), 30, (1200, 900), LA),
                          ('west', (-16, 5.5, 0), (0, 5.0, 0), 28, (1400, 800), LB), ('end', (3, 6, -20), (0, 6, -12), 35, (900, 1000), LA),
                          ('eye', (14, 5.2, 8), (0, 5.0, -2), 24, (1400, 900), LA)],
             'LaundryE': [('front', (25, 6.0, 0), (0, 5.6, 0), 30, (1400, 800), (-0.35, -0.6, 0.72)), ('near', (16, 5.5, 0), (0, 5.0, 0), 34, (1400, 800), (-0.35, -0.6, 0.72)), ('quarter', (11, 6.5, -18), (0, 5.0, -2), 30, (1200, 900), LA),
                          ('west', (-16, 5.5, 0), (0, 5.0, 0), 34, (1400, 800), LB), ('end', (3, 6, -17), (0, 6, -9), 35, (900, 1000), LA)],
             'RoseTrellis': [('front', (24, 5.5, 0), (0, 5.0, 0), 30, (1400, 800), (-0.6, -0.6, 0.4)), ('quarter', (10, 6.5, -17), (0, 5.0, -2), 32, (1200, 900), LA),
                             ('west', (-24, 5.5, 0), (0, 5.0, 0), 30, (1400, 800), (0.6, -0.6, 0.4)), ('close', (4.5, 5.5, -3), (0, 4.8, -1), 40, (1200, 900), LA),
                             ('top', (5, 12.5, -12), (0, 9.2, -6), 35, (1200, 900), LA),
                            ('rail', (6.5, 10.6, -5.5), (0, 9.3, -1.5), 32, (1400, 800), LA)],
             'CanopyBlossoms': [('spawn', (-59.9, 5.6, -44.3), (0, 22, 0), 30, (1400, 900), LC), ('under', (6, 5.6, -10), (0, 20, 0), 18, (1400, 900), LC),
                                ('front', (38, 14, -28), (0, 24, 0), 30, (1400, 900), LC), ('quarter', (16, 15, -24), (10, 21, -10), 35, (1200, 900), LC),
                                ('over', (50, 60, -50), (0, 25, 0), 30, (1400, 900), LC),
                               ('spawntight', (-59.9, 5.6, -44.3), (0, 28, 3), 55, (1400, 900), LC)]}
    for short, (m, b) in mods.items():
        obs = []; parts = [m.pieces[m.name]]
        if short == 'CanopyBlossoms':
            cp = b.cb[0]; cp.name = 'CanopyRender'; parts.append(cp)
            for (cx, cy, cz) in CB_LANTERNS:
                lp = K.lantern(); bmesh.ops.scale(lp.bm, vec=(1.25, 1.25, 1.25), verts=lp.bm.verts)
                bmesh.ops.translate(lp.bm, vec=B((cx, cy + CB_LBOX[1] / 2, cz)), verts=lp.bm.verts); parts.append(lp)
        for p in parts:
            ob = p.to_object(); ob.data.materials.append(mat); ob.data.set_sharp_from_angle(angle=math.radians(46)); obs.append(ob)
        gm = bpy.data.meshes.new('floor'); r = 120
        gm.from_pydata([B((-r, 0, -r)), B((r, 0, -r)), B((r, 0, r)), B((-r, 0, r))], [], [(0, 1, 2, 3)])
        fl = bpy.data.objects.new('floor', gm); sc.collection.objects.link(fl); gm.materials.append(fmat); obs.append(fl)
        for tag, eye, look, lens, res, light in shots[short]:
            sc.render.resolution_x, sc.render.resolution_y = res; cam.data.type = 'PERSP'
            cam.data.lens = lens; cam.location = B(eye); cam.rotation_euler = (B(look) - cam.location).to_track_quat('-Z', 'Y').to_euler()
            sun.rotation_euler = B(light).to_track_quat('-Z', 'Y').to_euler()
            sc.render.filepath = os.path.join(OUT, 'qa12', f'{short}_{tag}.jpg'); bpy.ops.render.render(write_still=True)
        for o in obs:
            me = o.data; bpy.data.objects.remove(o)
            if me.users == 0: bpy.data.meshes.remove(me)

T_TERRA = ('TerraL', 'Terra', 'TerraS', 'TerraD'); T_BERRY = ('BerryL', 'BerryL', 'Berry', 'BerryS')
BUILDERS = [log_store, woodpile, lambda: hedge(4, 22, '4x22', 3), lambda: hedge(3, 23, '3x23', 5), lambda: hedge(3, 16, '3x16', 7),
            paddling_pool, beach_ball, splash_puddle, watering_can, lambda: plant_pot('Large', 1.0, T_TERRA), lambda: plant_pot('Small', 0.68, T_BERRY),
            hose_reel, bird_feeder, mossy_stone, flower_bed, edging_run, runner_bean_row, bean_trellis, climbing_rose_row,
            lambda: veg_bed('VegBedCabbage', 'cabbage', 23), lambda: veg_bed('VegBedCarrot', 'carrot', 29), lambda: veg_bed('VegBedLettuce', 'lettuce', 31), picnic_table,
            wall_planter, hung_spade, hung_rake, climbing_vine, gnome, patio_table_top, blossom_trunk, picnic_table_tea,
            shed_spade, shed_fork, shed_watering_can, wheelbarrow, bird_bath, laundry_basket, potting_bench,
            garden_shed, wishing_well, swing_seat, bin_store, patio_bench, tree_bench, bbq]

# =============================================================== run
def setup_render(res=800):
    sc = bpy.context.scene
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    try: sc.render.engine = 'BLENDER_EEVEE'
    except TypeError: sc.render.engine = 'BLENDER_EEVEE_NEXT'
    sc.view_settings.view_transform = 'Standard'
    sc.render.resolution_x = sc.render.resolution_y = res
    sc.render.image_settings.file_format = 'JPEG'; sc.render.image_settings.quality = 92
    w = bpy.data.worlds.new('w'); sc.world = w; w.use_nodes = True
    bg = w.node_tree.nodes['Background']; bg.inputs[0].default_value = (0.95, 0.9, 0.84, 1); bg.inputs[1].default_value = 0.62
    sun = bpy.data.objects.new('sun', bpy.data.lights.new('sun', 'SUN')); sc.collection.objects.link(sun)
    sun.data.energy = 2.6; sun.data.angle = math.radians(8); sun.rotation_euler = (math.radians(50), 0, math.radians(200))
    m = bpy.data.materials.new('vc'); m.use_nodes = True; m.use_backface_culling = True
    bs = m.node_tree.nodes['Principled BSDF']; at = m.node_tree.nodes.new('ShaderNodeVertexColor'); at.layer_name = 'Col'
    m.node_tree.links.new(at.outputs['Color'], bs.inputs['Base Color'])
    bs.inputs['Roughness'].default_value = 0.9; bs.inputs['Specular IOR Level'].default_value = 0.1
    fm = bpy.data.materials.new('floor'); fm.use_nodes = True
    fm.node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = (0.93, 0.87, 0.8, 1)
    fm.node_tree.nodes['Principled BSDF'].inputs['Roughness'].default_value = 1.0
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam
    cam.data.lens = 50; cam.data.clip_end = 1000
    return cam, m, fm

def render(b, cam, mat, fmat, sub='qa2'):
    sc = bpy.context.scene; obs = []; sun = bpy.data.objects['sun']
    for p in b.pieces.values():
        ob = p.to_object(); ob.data.materials.append(mat); obs.append(ob)
        ob.data.set_sharp_from_angle(angle=math.radians(46))   # as arrays() splits normals for the GLB
    for sp_ in (b.stage() if getattr(b, 'stage', None) else []):         # render only: what the prop stands on or hangs from
        sp_.finish(); ob = sp_.to_object(); ob.data.materials.append(mat); obs.append(ob)
    c = (b.lo + b.hi) / 2; rad = (b.hi - b.lo).length / 2; sz = max(rad * 6, 30.0 if getattr(b, 'stage', None) else 0.0); fz = getattr(b, 'floor_y', None); fz = b.lo.z if fz is None else fz
    gm = bpy.data.meshes.new('floor'); gm.from_pydata([(c.x - sz, c.y - sz, fz), (c.x + sz, c.y - sz, fz), (c.x + sz, c.y + sz, fz), (c.x - sz, c.y + sz, fz)], [], [(0, 1, 2, 3)])
    fl = bpy.data.objects.new('floor', gm); sc.collection.objects.link(fl); gm.materials.append(fmat); obs.append(fl)
    shots = [('front', b.front_az, 20, c, rad), ('back', b.front_az + 180, 26, c, rad)]
    if b.detail: shots.append(('detail', b.front_az, 12, B(b.detail[0]), b.detail[1]))
    if getattr(b, 'detail2', None): shots.append(('detail2', b.front_az, 12, B(b.detail2[0]), b.detail2[1]))
    if getattr(b, 'top_shot', False): shots.append(('top', b.front_az, 45, c, rad))
    if getattr(b, 'end_shot', False): shots.append(('end', 166.0, 14, c + Vector((0, -(b.hi - b.lo).y / 2, 0)), 4.6))
    for tag, az, el, ctr, r in shots:
        a = math.radians(az); e = math.radians(el); d = r * 2.7
        sun.rotation_euler = (math.radians(52), 0, math.radians(az + getattr(b, 'sun_off', 215)))
        if tag == 'end': sun.rotation_euler = (math.radians(52), 0, math.radians(180 - az + 12))   # light the end face
        cam.location = ctr + B((math.sin(a) * math.cos(e) * d, math.sin(e) * d, -math.cos(a) * math.cos(e) * d))
        cam.rotation_euler = (ctr - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(OUT, sub, f'{b.name}_{tag}.jpg')
        bpy.ops.render.render(write_still=True)
    for tag, pos, look in getattr(b, 'eyes', []):                        # first person: eye height, FOV 70
        cam.data.lens = 18.0 / math.tan(math.radians(35)); sun.rotation_euler = (math.radians(45), 0, math.radians(b.front_az + getattr(b, 'sun_off', 215)))
        cam.location = B(pos); cam.rotation_euler = (B(look) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(OUT, sub, f'{b.name}_{tag}.jpg'); bpy.ops.render.render(write_still=True)
        cam.data.lens = 50
    for ob in obs:
        me = ob.data; bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)

def colour_report(b):
    used = set()
    for p in b.pieces.values():
        for f in p.bm.faces: used.add(f[p.col])
    worst = (999, None, None)
    for i in used:
        rgb = [round(v * 255) for v in K.RGB[i]]
        for nm, res in RESERVED.items():
            dist = math.sqrt(sum((rgb[k] - res[k]) ** 2 for k in range(3)))
            if dist < worst[0]: worst = (round(dist, 1), K.NAMES[i], nm)
    return {'colours': sorted(K.NAMES[i] for i in used), 'nearest_reserved': worst}

# Props the owner has accepted as pieces; only these are merged and exported.
APPROVED = ['LogStore', 'Woodpile', 'PaddlingPool', 'BeachBall', 'SplashPuddle', 'WateringCan2', 'PotLarge', 'PotSmall',
            'HoseReel', 'BirdFeeder', 'MossyStone', 'FlowerBed', 'EdgingRun']
APPROVED_03 = ['Hedge4x22', 'Hedge3x23', 'Hedge3x16']   # accepted after hedge redo 6; a separate upload
APPROVED_04 = ['RunnerBeanRow', 'BeanTrellis', 'ClimbingRoseRow']   # accepted after bean rows pass 2; a separate upload
APPROVED_05 = ['VegBedCabbage', 'VegBedCarrot', 'VegBedLettuce', 'PicnicTable']   # accepted after veg beds pass 2; a separate upload
APPROVED_06 = ['WallPlanter', 'HungSpade', 'HungRake', 'ClimbingVine', 'Gnome', 'PatioTableTop', 'BlossomTrunk', 'PicnicTableTea']   # the detail pass: Model GrandmasBackyardMapMeshes06, asset id 115140493350610
APPROVED_07 = ['ShedSpade', 'ShedFork', 'ShedWateringCan', 'Wheelbarrow', 'BirdBath', 'LaundryBasket', 'PottingBench']   # detail pass 2: Model GrandmasBackyardMapMeshes07, asset id 101352697391954
# set 07 mesh ids: ShedSpade 120420544665796, ShedFork 99138647840764, ShedWateringCan 139269820609649, Wheelbarrow 109514244853481, BirdBath 82026829366024, LaundryBasket 104711750733905, PottingBench 101754580469676
APPROVED_08 = ['Shed', 'WishingWell']   # buildings: Model GrandmasBackyardMapMeshes08, asset id 125828566309855 (revision 3)
APPROVED_09 = ['SwingSeat', 'BinStore', 'PatioBench', 'TreeBench']   # uploaded as asset 138947100661628
APPROVED_10 = ['BBQ']   # uploaded as asset 132950444354235
APPROVED_11 = ['FenceBayA', 'FenceBayB', 'FenceBayC', 'FencePost', 'FenceCornerPost', 'HouseSiding', 'HouseWindow',
               'WindowFlowerBoxA', 'WindowFlowerBoxB', 'WindowFlowerBoxC', 'BackDoor']   # modules, uploaded as asset 113874089403602
APPROVED_12 = ['LaundryS', 'LaundryE', 'RoseTrellis', 'CanopyBlossoms']   # style fix round, uploaded as asset 120461475351204

def merged(b):
    """The whole prop as one mesh: every piece's faces, colours and smoothing, nothing dropped."""
    m = Build(b.name, front_az=b.front_az, detail=b.detail); p = m.piece(b.name)
    for q in b.pieces.values():
        me = bpy.data.meshes.new('t'); q.bm.to_mesh(me); p.bm.from_mesh(me); bpy.data.meshes.remove(me)
    m.finish(); assert m.tris == b.tris, (b.name, m.tris, b.tris)
    return m

def export_main():
    import glb
    cam = mat = fmat = None
    if RENDER: cam, mat, fmat = setup_render()
    items = []; manifest = {'meshes': []}; bad = False; mods = {}
    for fn in (BUILDERS_12 if EXPORT == '12' else BUILDERS_11 if EXPORT == '11' else BUILDERS):
        b = fn(); short = b.name[len('GrandmasBackyard'):] if b.name.startswith('GrandmasBackyard') else b.name
        if short not in {'03': APPROVED_03, '04': APPROVED_04, '05': APPROVED_05, '06': APPROVED_06, '07': APPROVED_07, '08': APPROVED_08, '09': APPROVED_09, '10': APPROVED_10, '11': APPROVED_11, '12': APPROVED_12}.get(EXPORT, APPROVED): continue
        b.finish(); clip = clip_check(b); cr = colour_report(b); m = merged(b)
        bad = bad or bool(clip['hits']) or m.tris > PROP_BUDGET or cr['nearest_reserved'][0] < 70
        entry = {'name': m.name, 'triangles': m.tris, 'size': m.size, 'centre_from_origin': m.centre, 'pieces': len(b.pieces)}
        if EXPORT == '11':                              # modules: pivot and bounds in local axes, and the check results
            bad = bad or not b.notes['s11']['ok'] or m.tris > 20000
            lo, hi = m.lo, m.hi
            entry.update({'pivot_local': [0.0, 0.0, 0.0], 'pivot': b.pivot_note, 'pivot_map': list(getattr(b, 'map_pivot', ())) or None,
                          'local_axes': 'x along the wall, y up, +z out of the wall toward the garden; wall face z = 0',
                          'bounds_local': [[round(lo.x, 3), round(lo.z, 3), round(-hi.y, 3)], [round(hi.x, 3), round(hi.z, 3), round(-lo.y, 3)]],
                          'checks': b.notes['s11']})
            for h in clip['hits'][:12]: print('   CLIP', b.name, h)
            mods[short] = m
        if EXPORT == '12':                              # map axes: the pivot in the map, bounds and the set 12 checks
            chk = s12_check(b); bad = bad or not chk['ok']; pv = S12_PIVOT[short]; lo, hi = m.lo, m.hi
            bl = [[round(lo.x, 3), round(lo.z, 3), round(-hi.y, 3)], [round(hi.x, 3), round(hi.z, 3), round(-lo.y, 3)]]
            entry.update({'pivot_map': list(pv), 'placed': 'MeshPart pivot at pivot_map, no rotation, white part colour', 'bounds_local': bl,
                          'bounds_map': [[round(bl[k][i] + pv[i], 3) for i in range(3)] for k in (0, 1)],
                          'checks': chk, 'notes': {k: v for k, v in b.notes.items() if k != 's12'}})
            mods[short] = (m, b)
        manifest['meshes'].append(entry)
        items.append((m.name, m.pieces[m.name].arrays()))
        print(f'KIT2 export {m.name}: {len(b.pieces)} pieces -> 1 mesh, {m.tris} tris, size {m.size}, centre {m.centre}, clip hits {len(clip["hits"])}')
        if RENDER and EXPORT not in ('11', '12'):
            render(m, cam, mat, fmat, sub='qa' + EXPORT)
    if EXPORT == '11':
        asm = s11_assembly(mods); manifest['assembly'] = asm
        bad = bad or any(asm['overlaps'].values()) or any(v['close_across_modules'] for k, v in asm.items() if k != 'overlaps')
        if RENDER: render11(mods, mat, fmat)
    if EXPORT == '12' and RENDER: render12(mods, mat, fmat)
    assert not bad, 'clip hit, budget or colour problem: nothing written'
    path = os.path.join(OUT, f'grandmas_backyard_map_meshes_{EXPORT}.glb')
    glb.write_glb(path, items)
    manifest['glb'] = os.path.basename(path); manifest['glb_bytes'] = os.path.getsize(path)
    manifest['total_triangles'] = sum(e['triangles'] for e in manifest['meshes'])
    json.dump(manifest, open(os.path.join(OUT, f'manifest_{EXPORT}.json'), 'w'), indent=1)
    print('KIT2 export total', len(items), 'meshes', manifest['total_triangles'], 'tris', manifest['glb_bytes'], 'bytes')

def main():
    cam = mat = fmat = None
    if RENDER: cam, mat, fmat = setup_render()
    report = {'props': []}; bad = False
    for fn in BUILDERS + BUILDERS_11 + BUILDERS_12:
        b = fn()
        if ONLY and not any(o in b.name for o in ONLY): continue
        b.finish()
        clip = clip_check(b); cr = colour_report(b)
        entry = {'name': b.name, 'pieces': len(b.pieces), 'triangles': b.tris, 'size': b.size, 'centre_from_origin': b.centre,
                 'clip': clip, 'piece_names': list(b.pieces), **cr, **b.notes}
        report['props'].append(entry)
        over = b.tris > PROP_BUDGET
        bad = bad or over or bool(clip['hits']) or cr['nearest_reserved'][0] < 70
        print(f"KIT2 {b.name}: {len(b.pieces)} pieces, {b.tris} tris{' OVER BUDGET' if over else ''}, size {b.size}, centre {b.centre}, "
              f"clip {clip['pairs_tested']} pairs {len(clip['hits'])} hits, nearest reserved {cr['nearest_reserved']}, notes {b.notes}")
        for h in clip['hits'][:12]: print('   CLIP', h)
        if RENDER: render(b, cam, mat, fmat)
    if not ONLY:
        json.dump(report, open(os.path.join(OUT, 'kit2_report.json'), 'w'), indent=1)
    print('KIT2', 'PROBLEMS FOUND' if bad else 'ok')

export_main() if EXPORT else main()
