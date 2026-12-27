"""Mesh tools for the Microwave Kitchen kit (I-100, task 4). Runs inside headless Blender (needs mathutils).

Roblox space in every call: x east, y up, z south, 1 unit = 1 stud = 1 cm. A Mesh is lists of points, faces and one colour
per face corner (sRGB numbers 0 to 1, stored as they are, like the other map meshes). Faces turn counter-clockwise seen
from outside. smooth = True blends normals with neighbours up to SMOOTH_DEG apart, so round things are smooth and every
chamfer (45 degrees) stays crisp.

paint() is the flat painter: pictures, tiles and floor marks are cut into one plane, so there are never two faces of
different colours on top of each other and nothing can flicker."""
import math, random
from mathutils import Vector
from mathutils.geometry import delaunay_2d_cdt

SMOOTH_DEG = 40.0
PUFF_DEG = 80.0   # smooth = 2: soft lumps (foam), blended over every edge; 3: the same for popcorn, with warm painted shade


def hx(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def mix(a, b, t):
    return tuple(x * (1 - t) + y * t for x, y in zip(a, b))


def mul(c, k):
    if isinstance(k, (int, float)):
        k = (k, k, k)
    return tuple(min(1.0, x * y) for x, y in zip(c, k))


class Frame:
    """A place on the map: centre, bottom height, yaw in degrees clockwise seen from above (as plan/layout.py)."""

    def __init__(self, x=0.0, z=0.0, yaw=0.0, y=0.0):
        self.x, self.y, self.z, self.yaw = x, y, z, yaw
        self.c, self.s = math.cos(math.radians(yaw)), math.sin(math.radians(yaw))

    def __call__(self, p):
        x, y, z = p
        return (self.x + x * self.c - z * self.s, self.y + y, self.z + x * self.s + z * self.c)


def rot(p, rx=0.0, ry=0.0, rz=0.0, at=(0, 0, 0)):
    """Turn a point about x, then y, then z (degrees, right-handed) round `at`."""
    x, y, z = p[0] - at[0], p[1] - at[1], p[2] - at[2]
    if rx:
        c, s = math.cos(math.radians(rx)), math.sin(math.radians(rx))
        y, z = y * c - z * s, y * s + z * c
    if ry:
        c, s = math.cos(math.radians(ry)), math.sin(math.radians(ry))
        x, z = x * c + z * s, -x * s + z * c
    if rz:
        c, s = math.cos(math.radians(rz)), math.sin(math.radians(rz))
        x, y = x * c - y * s, x * s + y * c
    return (x + at[0], y + at[1], z + at[2])


# ---- flat shapes: lists of (u, v), any turning direction ---------------------------------------------------------------
def circle(cx, cy, r, n=16, ry=None, a0=0.0):
    ry = r if ry is None else ry
    return [(cx + r * math.cos(a0 + 2 * math.pi * i / n), cy + ry * math.sin(a0 + 2 * math.pi * i / n)) for i in range(n)]


def rect(x0, y0, x1, y1):
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def rrect(x0, y0, x1, y1, r, n=3):
    r = min(r, (x1 - x0) / 2, (y1 - y0) / 2)
    out = []
    for cx, cy, a in ((x1 - r, y1 - r, 0), (x0 + r, y1 - r, 90), (x0 + r, y0 + r, 180), (x1 - r, y0 + r, 270)):
        for i in range(n + 1):
            t = math.radians(a + 90 * i / n)
            out.append((cx + r * math.cos(t), cy + r * math.sin(t)))
    return out


def star(cx, cy, r, k=5, inner=0.5, a0=90.0):
    out = []
    for i in range(2 * k):
        t = math.radians(a0 + 180 * i / k)
        q = r if i % 2 == 0 else r * inner
        out.append((cx + q * math.cos(t), cy + q * math.sin(t)))
    return out


def heart(cx, cy, r, n=16):
    out = []
    for i in range(n):
        t = 2 * math.pi * i / n
        out.append((cx + r * math.sin(t) ** 3, cy + r * (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)) / 16))
    return out


def leaf(cx, cy, l, w, deg, n=5):
    out = []
    for s in (1, -1):
        for i in range(n):
            t = i / n if s == 1 else 1 - i / n
            out.append((l * (t - 0.5), s * w / 2 * math.sin(math.pi * t) ** 0.8))
    return turn(out, deg, cx, cy)


def drop(cx, cy, r, n=14):
    """a drop, tip up"""
    out = []
    for i in range(n):
        t = 2 * math.pi * i / n
        k = 1.0 if math.cos(t) < 0.2 else 1.0
        out.append((cx + r * math.sin(t) * (1 - 0.75 * max(0, math.cos(t)) ** 1.0), cy + r * k * (math.cos(t) * (1.55 if math.cos(t) > 0 else 1.0))))
    return out


def wobble(cx, cy, r, rnd, n=14, k=0.18, ry=None):
    ry = r if ry is None else ry
    f = [rnd.uniform(1 - k, 1 + k) for _ in range(n)]
    return [(cx + r * f[i] * math.cos(2 * math.pi * i / n), cy + ry * f[i] * math.sin(2 * math.pi * i / n)) for i in range(n)]


def turn(pts, deg, cx=0.0, cy=0.0, s=1.0):
    c, q = math.cos(math.radians(deg)), math.sin(math.radians(deg))
    return [(cx + s * (x * c - y * q), cy + s * (x * q + y * c)) for x, y in pts]


def stroke(pts, w):
    """A line of width w through the points, one quad per piece with a round-ish joint."""
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        d = math.hypot(x1 - x0, y1 - y0) or 1.0
        nx, ny = -(y1 - y0) / d * w / 2, (x1 - x0) / d * w / 2
        out.append([(x0 + nx, y0 + ny), (x0 - nx, y0 - ny), (x1 - nx, y1 - ny), (x1 + nx, y1 + ny)])
    for x, y in pts[1:-1]:
        out.append(circle(x, y, w / 2, 8))
    return out


def span(p):
    return max(max(q[k] for q in p) - min(q[k] for q in p) for k in (0, 1))


def area2(p):
    return sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(p, p[1:] + p[:1])) / 2


LEAKS = []   # (number of the polygon, area it was painted on, its own area): must stay empty, check_kit.py reads it


def paint(polys, lines=(), eps=1e-4, clip=True):
    """polys = [(points, colour)], later ones lie on top. colour: rgb, None (cut a hole) or a function of the colour below.
    The first one is the canvas: with clip, nothing is drawn outside it.
    Returns (points, triangles, colour per triangle) with every overlap cut away.
    A polygon without area (clipping at a tile edge leaves some) has no inside: the cutter then calls the whole sheet its inside. Those are dropped."""
    polys = [q for i, q in enumerate(polys) if i == 0 or abs(area2(q[0])) > (.002 if span(q[0]) > .2 else .0002)]
    V, E, F = [], [], []
    for pts, _ in polys:
        if area2(pts) < 0:
            pts = pts[::-1]
        i0 = len(V)
        V += [Vector(p) for p in pts]
        F.append(list(range(i0, i0 + len(pts))))
    for a, b in lines:
        E.append((len(V), len(V) + 1))
        V += [Vector(a), Vector(b)]
    v, _, f, _, _, of = delaunay_2d_cdt(V, E, F, 1, eps)
    tris, cols = [], []
    on = [0.0] * len(polys)
    for t, ids in zip(f, of):
        a = abs((v[t[1]] - v[t[0]]).cross(v[t[2]] - v[t[0]])) / 2
        for i in ids:
            on[i] += a
        c = None
        if clip and 0 not in ids:
            continue
        for i in sorted(ids):
            k = polys[i][1]
            c = k(c) if callable(k) else k
        if c is None:
            continue
        p = [v[i] for i in t]
        if abs((p[1] - p[0]).cross(p[2] - p[0])) < 1e-7:
            continue
        tris.append(tuple(t))
        cols.append(c)
    LEAKS.extend((i, round(a, 1), round(abs(area2(polys[i][0])), 3)) for i, a in enumerate(on) if a > 2.2 * abs(area2(polys[i][0])) + .3)
    return [tuple(p) for p in v], tris, cols


class Mesh:
    def __init__(self):
        self.V, self.F, self.C, self.S = [], [], [], []

    # ---- basics
    def add(self, verts, faces, cols, smooth=False, xf=None):
        """cols: one colour, one per face, or per face a list with one per corner."""
        i0 = len(self.V)
        self.V += [tuple(xf(p)) if xf else tuple(p) for p in verts]
        one = isinstance(cols, tuple) and isinstance(cols[0], (int, float))
        for k, f in enumerate(faces):
            c = cols if one else cols[k]
            self.F.append(tuple(i + i0 for i in f))
            self.C.append(list(c) if isinstance(c[0], (tuple, list)) else [c] * len(f))
            self.S.append(smooth[k] if isinstance(smooth, list) else smooth)
        return self

    def join(self, other, xf=None):
        i0 = len(self.V)
        self.V += [tuple(xf(p)) if xf else p for p in other.V]
        self.F += [tuple(i + i0 for i in f) for f in other.F]
        self.C += [list(c) for c in other.C]
        self.S += list(other.S)
        return self

    def moved(self, xf):
        return Mesh().join(self, xf)

    def tint(self, fn):
        """fn(point, colour) -> colour, for every corner"""
        for k, f in enumerate(self.F):
            self.C[k] = [fn(self.V[i], c) for i, c in zip(f, self.C[k])]
        return self

    def bounds(self):
        used = {i for f in self.F for i in f}
        P = [self.V[i] for i in used]
        return tuple(min(p[k] for p in P) for k in range(3)), tuple(max(p[k] for p in P) for k in range(3))

    def tris(self):
        return sum(len(f) - 2 for f in self.F)

    # ---- solids
    def loft(self, rings, cols, smooth=True, caps=(None, None), xf=None, closed=True):
        """rings = lists of points, each ring counter-clockwise seen from the end of the stack. cols = one per band (a colour, or a
        list with one colour per side). caps = colours of the first and last end (None = open)."""
        n = len(rings[0])
        V = [p for r in rings for p in r]
        F, C, S = [], [], []
        for k in range(len(rings) - 1):
            for i in range(n if closed else n - 1):
                j = (i + 1) % n
                q = (k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i)
                c = cols[k] if isinstance(cols, list) else cols
                if c is None:
                    continue
                F.append(q)
                C.append(c[i] if isinstance(c, list) else c)
                S.append(smooth)
        if caps[0] is not None:
            F.append(tuple(range(n - 1, -1, -1)))
            C.append(caps[0])
            S.append(False)
        if caps[1] is not None:
            F.append(tuple((len(rings) - 1) * n + i for i in range(n)))
            C.append(caps[1])
            S.append(False)
        return self.add(V, F, C, S, xf)

    def rbox(self, cx, y0, cz, sx, sy, sz, col, r=0.4, seg=1, ch=0.3, edge=None, top=None, base=None, base_h=0.0, bottom=False,
             foot=True, loops=(), xf=None, side_cols=None, open_top=False):
        """A box with cut edges: plan corners of radius r in `seg` steps, a chamfer ch at the top (and at the foot). edge = colour of
        the chamfers (one step lighter), base = colour of a band base_h high at the foot, loops = extra heights."""
        edge = edge or col
        top = top or col

        def ring(y, i):
            hx_, hz_ = sx / 2 - i, sz / 2 - i
            q = max(r - i, 0.02)
            out = []
            # counter-clockwise seen from above = x to -z
            for ax, az, a in ((1, -1, 0), (-1, -1, 90), (-1, 1, 180), (1, 1, 270)):
                for s in range(seg + 1):
                    t = math.radians(a + 90 * s / seg)
                    out.append((cx + ax * (hx_ - q) + q * math.cos(t), y0 + y, cz + az * (hz_ - q) - q * math.sin(t)))
            return out

        def band(c, corner):
            out = []
            for _ in range(4):
                out += [corner] * seg + [c]
            return out

        rings, cols = [], []
        fc = min(ch, 0.25) if foot else 0.0
        if foot:
            rings.append(ring(0, fc))
            cols.append(base or col)
        rings.append(ring(fc, 0))
        ys = sorted({y for y in loops if fc < y < sy - ch} | ({base_h} if base and base_h > fc else set()))
        prev = fc
        for y in ys + [sy - ch]:
            c = base if (base and y <= base_h + 1e-6) else col
            cn = edge if seg == 1 and not (base and y <= base_h + 1e-6) else c
            if side_cols and c is col:
                b = []
                for q_ in range(4):
                    b += [cn] * seg + [side_cols[q_]]
                cols.append(b)
            else:
                cols.append(band(c, cn))
            rings.append(ring(y, 0))
            prev = y
        rings.append(ring(sy, ch))
        cols.append(edge)
        return self.loft(rings, cols, True, (col if bottom else None, None if open_top else top), xf)

    def lathe(self, prof, col, n=24, caps=(None, None), xf=None, cx=0.0, cz=0.0, smooth=True, a0=0.0, cols=None):
        """prof = [(radius, y)] from the bottom up. cols = one per band."""
        prof = [(0.0 if r <= .011 else r, y) for r, y in prof]   # .01 means: close to a point
        rings = [[(cx + r * math.cos(a0 + 2 * math.pi * i / n), y, cz - r * math.sin(a0 + 2 * math.pi * i / n)) for i in range(n)] for r, y in prof]
        return self.loft(rings, cols if cols else [col] * (len(prof) - 1), smooth, caps, xf)

    def tube(self, pts, r, col, n=8, caps=True, xf=None, smooth=True, cols=None):
        """A pipe through 3D points. r = one radius or one per point."""
        P = [Vector(p) for p in pts]
        R = r if isinstance(r, (list, tuple)) else [r] * len(P)
        rings, up = [], None
        for i, p in enumerate(P):
            d = ((P[i + 1] - p).normalized() if i + 1 < len(P) else Vector()) + ((p - P[i - 1]).normalized() if i else Vector())
            d = d.normalized() if d.length > 1e-6 else Vector((0, 1, 0))
            if up is None:
                up = Vector((0, 1, 0)) if abs(d.y) < 0.9 else Vector((1, 0, 0))
            a = d.cross(up)
            a = a.normalized() if a.length > 1e-6 else Vector((1, 0, 0))
            b = a.cross(d).normalized()
            up = b
            rings.append([tuple(p + a * (R[i] * math.cos(2 * math.pi * k / n)) - b * (R[i] * math.sin(2 * math.pi * k / n))) for k in range(n)])
        # rings run clockwise or counter-clockwise by construction: check with the first band
        c = (col, col) if caps else (None, None)
        m = Mesh().loft(rings, cols if cols else col, smooth, c)
        if m.volume() < 0:
            m.flip()
        return self.join(m, xf)

    def ball(self, c, r, col, sub=1, xf=None, scale=(1, 1, 1), smooth=True, cut=None, cols=None):
        """An icosphere. cols = (light, base, shade) by height of the face."""
        V, F = ICO[sub]
        P = [(c[0] + v[0] * r * scale[0], c[1] + v[1] * r * scale[1], c[2] + v[2] * r * scale[2]) for v in V]
        if cut is not None:
            F = [f for f in F if max(P[i][1] for i in f) > cut]
        if cols:
            k = []
            for f in F:
                h = sum(V[i][1] for i in f) / 3
                k.append(cols[0] if h > 0.45 else cols[1] if h > -0.35 else cols[2])
        else:
            k = [col] * len(F)
        return self.add(P, F, k, smooth, xf)

    def sheet(self, polys, o, u, v, lines=(), xf=None, shade=None, smooth=False):
        """A painted flat sheet: point = o + u * U + v * V; U x V must point out of the surface."""
        P, T, C = paint(polys, lines)
        pts = [tuple(o[k] + p[0] * u[k] + p[1] * v[k] for k in range(3)) for p in P]
        if shade:
            C = [[shade(P[i], c) for i in t] for t, c in zip(T, C)]
        return self.add(pts, T, C, smooth, xf)

    def wrap(self, polys, fmap, lines=(), xf=None, smooth=True, shade=None):
        """A painted sheet bent by fmap(u, v) -> point. Lines cut it where it has to bend."""
        P, T, C = paint(polys, lines)
        pts = [fmap(*p) for p in P]
        if shade:
            C = [[shade(P[i], c) for i in t] for t, c in zip(T, C)]
        return self.add(pts, T, C, smooth, xf)

    def slab(self, outline, y0, h, top, side=None, ch=0.0, edge=None, xf=None, polys=None, smooth=True, bottom=None):
        """A flat shape (x, z outline) with thickness: painted top (polys in x, z), cut edge ch."""
        o = outline if area2(outline) < 0 else outline[::-1]  # counter-clockwise seen from above (z points south)
        side = side or top
        rings, cols = [[(x, y0, z) for x, z in o]], []
        inner = o
        if ch:
            rings.append([(x, y0 + h - ch, z) for x, z in o])
            cols.append(side)
            inner = inset(o, ch)
            rings.append([(x, y0 + h, z) for x, z in inner])
            cols.append(edge or top)
        else:
            rings.append([(x, y0 + h, z) for x, z in o])
            cols.append(side)
        self.loft(rings, cols, smooth, (bottom, None), xf)
        return self.sheet([([(x, -z) for x, z in inner], top)] + [([(x, -z) for x, z in p], c) for p, c in (polys or [])],
                          (0, y0 + h, 0), (1, 0, 0), (0, 0, -1), xf=xf)

    def thin(self, n0):
        """Faces from number n0 on are notes and stickers: they get painted drop shadows, so they throw no baked shade."""
        self.S[n0:] = [int(s) % 10 + 10 for s in self.S[n0:]]
        return self

    def thicken(self, n, d=.04):
        """A flat sheet gets a rim d deep behind it, so no mesh is without depth (an exact 0 is trouble for the importer)."""
        n = Vector(n)
        edge = {}
        for k, f in enumerate(self.F):
            for i in range(len(f)):
                a, b = f[i], f[(i + 1) % len(f)]
                e = (key(self.V[a]), key(self.V[b]))
                if (e[1], e[0]) in edge:
                    del edge[(e[1], e[0])]
                else:
                    edge[e] = (a, b, self.C[k][i], self.S[k])
        for a, b, c, s in edge.values():
            i0 = len(self.V)
            e = Vector(self.V[b]) - Vector(self.V[a])
            into = n.cross(e).normalized() * .02 if e.length > 1e-6 else n * 0   # a hair inward, so the rim shares no plane with a wall beside it
            self.V += [tuple(Vector(self.V[i]) - n * d + into) for i in (a, b)]
            self.F.append((a, i0, i0 + 1, b))
            self.C.append([c] * 4)
            self.S.append(int(s) // 10 * 10)
        return self

    # ---- upkeep
    def volume(self):
        t = 0.0
        for f in self.F:
            a = Vector(self.V[f[0]])
            for i in range(1, len(f) - 1):
                t += a.dot(Vector(self.V[f[i]]).cross(Vector(self.V[f[i + 1]])))
        return t / 6

    def flip(self):
        self.F = [f[::-1] for f in self.F]
        self.C = [c[::-1] for c in self.C]
        return self

    def triangulate(self):
        F, C, S = [], [], []
        for f, c, s in zip(self.F, self.C, self.S):
            if len(f) == 3:
                F.append(f), C.append(c), S.append(s)
                continue
            if len(f) == 4:  # the shorter diagonal
                a, b, d, e = (Vector(self.V[i]) for i in f)
                k = 0 if (a - d).length <= (b - e).length + 1e-6 else 1
                for q in ((0, 1, 2), (0, 2, 3)):
                    q = [(i + k) % 4 for i in q]
                    F.append(tuple(f[i] for i in q)), C.append([c[i] for i in q]), S.append(s)
                continue
            for t in ear(self.V, f):
                F.append(tuple(f[i] for i in t)), C.append([c[i] for i in t]), S.append(s)
        self.F, self.C, self.S = F, C, S
        return self.clean()

    def drop_facing(self, n, t):
        """leave out the faces that look more than t along n: sides nobody can see"""
        keep = []
        for k, f in enumerate(self.F):
            a, b, c = (Vector(self.V[i]) for i in f[:3])
            q = (b - a).cross(c - a)
            if q.length < 1e-9 or q.normalized().dot(Vector(n)) < t:
                keep.append(k)
        self.F, self.C, self.S = [self.F[k] for k in keep], [self.C[k] for k in keep], [self.S[k] for k in keep]
        return self

    def clean(self):
        """drop triangles without area"""
        keep = []
        for k, f in enumerate(self.F):
            a, b, c = (Vector(self.V[i]) for i in f)
            if (b - a).cross(c - a).length > 1e-7:
                keep.append(k)
        self.F, self.C, self.S = [self.F[k] for k in keep], [self.C[k] for k in keep], [self.S[k] for k in keep]
        return self

    def normals(self):
        """One normal per face corner."""
        lims = {1: math.cos(math.radians(SMOOTH_DEG)), 2: math.cos(math.radians(PUFF_DEG))}
        lims[3] = lims[2]
        fn, at = [], {}
        for k, f in enumerate(self.F):
            a, b, c = (Vector(self.V[i]) for i in f)
            n = (b - a).cross(c - a)
            ar = n.length
            n = n / ar if ar else Vector((0, 1, 0))
            fn.append((n, ar))
            if self.S[k] % 10:
                for i, p, q, r in ((f[0], a, b, c), (f[1], b, c, a), (f[2], c, a, b)):
                    w = (q - p).angle(r - p, 0.0)
                    at.setdefault(key(self.V[i]), []).append((n, ar * w))
        out = []
        for k, f in enumerate(self.F):
            n = fn[k][0]
            if not self.S[k] % 10:
                out.append([tuple(n)] * 3)
                continue
            row, lim = [], lims[self.S[k] % 10]
            for i in f:
                t = Vector()
                for m, w in at[key(self.V[i])]:
                    if m.dot(n) > lim:
                        t += m * w
                row.append(tuple(t.normalized()) if t.length > 1e-9 else tuple(n))
            out.append(row)
        return out


def key(p):
    return (round(p[0], 3), round(p[1], 3), round(p[2], 3))


def ear(V, f):
    """Triangles of a flat polygon, as corner numbers."""
    P = [Vector(V[i]) for i in f]
    n = Vector()
    for i in range(1, len(P) - 1):
        n += (P[i] - P[0]).cross(P[i + 1] - P[0])
    n = n.normalized() if n.length else Vector((0, 1, 0))
    u = n.orthogonal().normalized()
    w = n.cross(u)
    v2 = [Vector((p.dot(u), p.dot(w))) for p in P]
    v, _, t, ov, _, _ = delaunay_2d_cdt(v2, [], [list(range(len(P)))], 1, 1e-6)
    return [tuple(ov[i][0] for i in q) for q in t if all(ov[i] for i in q)]


FACES = {  # u to the right and v up as a viewer sees that side of a box centred on the origin
    'S': ((0, 0, 1), (1, 0, 0), (0, 1, 0)), 'N': ((0, 0, -1), (-1, 0, 0), (0, 1, 0)),
    'E': ((1, 0, 0), (0, 0, -1), (0, 1, 0)), 'W': ((-1, 0, 0), (0, 0, 1), (0, 1, 0)),
    'T': ((0, 1, 0), (1, 0, 0), (0, 0, -1)), 'B': ((0, -1, 0), (1, 0, 0), (0, 0, 1))}


def cbox(m, cx, y0, cz, sx, sy, sz, col, ch=0.35, edge=None, art=None, skip='B', xf=None, lines=None, shade=None, low=None):
    """A box with all 12 edges cut at 45 degrees and a painted sheet on every side. art = {'S': polys, ...} in (u, v) with (0, 0) at the
    middle of that side's foot (top: the middle). low = colour of the foot edge."""
    edge = edge or col
    art, lines = art or {}, lines or {}
    hx_, hy, hz_ = sx / 2, sy / 2, sz / 2
    q = lambda p: (cx + p[0], y0 + hy + p[1], cz + p[2])
    f = (lambda p: xf(q(p))) if xf else q
    for s, (n, u, v) in FACES.items():
        if s in skip:
            continue
        o = (n[0] * hx_, n[1] * hy, n[2] * hz_)
        w = hx_ if u[0] else hz_
        h = hy if v[1] else hz_
        base = 0 if s in 'TB' else h
        c = col[s] if isinstance(col, dict) else col
        polys = [(rect(-w + ch, -h + ch + base, w - ch, h - ch + base), c)] + list(art.get(s, []))
        m.sheet(polys, tuple(o[k] - v[k] * base for k in range(3)), u, v, lines.get(s, ()), f, shade)
    ends = [(a, b, c) for a in (-1, 1) for b in (-1, 1) for c in (-1, 1)]
    P = {}
    for a, b, c in ends:
        P[(a, b, c, 0)] = (a * hx_, b * (hy - ch), c * (hz_ - ch))
        P[(a, b, c, 1)] = (a * (hx_ - ch), b * hy, c * (hz_ - ch))
        P[(a, b, c, 2)] = (a * (hx_ - ch), b * (hy - ch), c * hz_)

    def put(pts, colour):
        c = Vector((sum(p[0] for p in pts), sum(p[1] for p in pts), sum(p[2] for p in pts)))
        nn = Vector()
        for i in range(1, len(pts) - 1):
            nn += (Vector(pts[i]) - Vector(pts[0])).cross(Vector(pts[i + 1]) - Vector(pts[0]))
        if nn.dot(c) < 0:
            pts = pts[::-1]
        m.add(pts, [tuple(range(len(pts)))], colour, False, f)
    for a in (-1, 1):
        for b in (-1, 1):
            k = (low or edge) if a < 0 else edge
            put([P[(b, a, -1, 0)], P[(b, a, 1, 0)], P[(b, a, 1, 1)], P[(b, a, -1, 1)]], k)   # along z
            put([P[(-1, a, b, 1)], P[(1, a, b, 1)], P[(1, a, b, 2)], P[(-1, a, b, 2)]], k)   # along x
            put([P[(a, -1, b, 0)], P[(a, 1, b, 0)], P[(a, 1, b, 2)], P[(a, -1, b, 2)]], edge)  # upright
    for a, b, c in ends:
        put([P[(a, b, c, i)] for i in range(3)], edge)
    return m


def ring(cx, cy, r1, r0, n=16, ry=1.0):
    """a flat ring as two halves"""
    out = []
    for h in (0, 1):
        a = [math.pi * (h + i / (n // 2)) for i in range(n // 2 + 1)]
        out.append([(cx + r1 * math.cos(t), cy + ry * r1 * math.sin(t)) for t in a] + [(cx + r0 * math.cos(t), cy + ry * r0 * math.sin(t)) for t in reversed(a)])
    return out


def inset(p, d):
    """Move the sides of a closed outline inwards by d (outline either way round)."""
    s = 1 if area2(p) > 0 else -1
    out = []
    n = len(p)
    for i in range(n):
        a, b, c = p[i - 1], p[i], p[(i + 1) % n]
        e1 = (b[0] - a[0], b[1] - a[1])
        e2 = (c[0] - b[0], c[1] - b[1])
        l1, l2 = math.hypot(*e1) or 1, math.hypot(*e2) or 1
        n1, n2 = (-e1[1] / l1 * s, e1[0] / l1 * s), (-e2[1] / l2 * s, e2[0] / l2 * s)
        k = 1 + n1[0] * n2[0] + n1[1] * n2[1]
        k = max(k, 0.35)
        out.append((b[0] + d * (n1[0] + n2[0]) / k, b[1] + d * (n1[1] + n2[1]) / k))
    return out


def _ico():
    t = (1 + 5 ** 0.5) / 2
    V = [Vector(p).normalized() for p in ((-1, t, 0), (1, t, 0), (-1, -t, 0), (1, -t, 0), (0, -1, t), (0, 1, t), (0, -1, -t), (0, 1, -t), (t, 0, -1), (t, 0, 1), (-t, 0, -1), (-t, 0, 1))]
    F = [(0, 11, 5), (0, 5, 1), (0, 1, 7), (0, 7, 10), (0, 10, 11), (1, 5, 9), (5, 11, 4), (11, 10, 2), (10, 7, 6), (7, 1, 8), (3, 9, 4), (3, 4, 2), (3, 2, 6), (3, 6, 8), (3, 8, 9), (4, 9, 5), (2, 4, 11), (6, 2, 10), (8, 6, 7), (9, 8, 1)]
    out = {0: ([tuple(v) for v in V], list(F))}
    for s in (1, 2, 3):
        mid, G = {}, []

        def m(a, b):
            k = (min(a, b), max(a, b))
            if k not in mid:
                mid[k] = len(V)
                V.append(((V[a] + V[b]) / 2).normalized())
            return mid[k]
        for a, b, c in F:
            x, y, z = m(a, b), m(b, c), m(c, a)
            G += [(a, x, z), (b, y, x), (c, z, y), (x, y, z)]
        F = G
        out[s] = ([tuple(v) for v in V], list(F))
    return out


ICO = _ico()


def rng(seed):
    return random.Random(seed)
