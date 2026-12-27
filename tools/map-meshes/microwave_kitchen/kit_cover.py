"""The cover pieces of the Microwave Kitchen kit, except the microwave (kit_microwave.py) and the fridge door (kit_room.py).
Every function returns one Mesh in its cover's own axes: footprint centre at x 0, z 0, foot at y 0, turned by layout.py's yaw later.
Nothing leaves the cover box, and the box is filled: what you see is what stops you."""
import math
from kit_lib import FACES, Mesh, area2, cbox, circle, drop, hx, inset, leaf, mix, rect, ring, rng, rrect, rot, star, stroke, turn, wobble
from kit_pics import (A, B, C, D, E, F, G, P, S, T, W, at, bowl, cup, fish, fruit, hoop, leaf_pair, lighter, darker, milk_drop, popcorn, soup, spoon, flake,
                      gem_dots, boom, lite, loaf, CARROT)
from kit_microwave import clip, face, keep, knob, ribbon, screw, skin

TAU = 2 * math.pi


def grid(u0, u1, nu, v0, v1, nv):
    """cutting lines for a sheet that will be bent"""
    out = [((u0 + (u1 - u0) * i / nu, v0), (u0 + (u1 - u0) * i / nu, v1)) for i in range(1, nu)]
    return out + [((u0, v0 + (v1 - v0) * j / nv), (u1, v0 + (v1 - v0) * j / nv)) for j in range(1, nv)]


def round_wrap(m, prof, polys, n=24, rows=4, xf=None, cx=0.0, cz=0.0, bands=()):
    """Paint round a drum: u = 0 to 1 turn (as arc length / radius, 0 to TAU, seen from outside left to right), v = height.
    prof(v) = radius at that height."""
    v0, v1 = min(p[1] for p in polys[0][0]), max(p[1] for p in polys[0][0])
    L = [((TAU * i / n, v0), (TAU * i / n, v1)) for i in range(1, n)] + [((0, v0 + (v1 - v0) * j / rows), (TAU, v0 + (v1 - v0) * j / rows)) for j in range(1, rows)]
    L += [((0, b), (TAU, b)) for b in bands]
    m.wrap(polys, lambda u, v: (cx + prof(v) * math.cos(u), v, cz - prof(v) * math.sin(u)), L, xf)
    return m


def round_pics(k, r, v, s, pic, u0=0.0):
    """k copies of a picture round a drum of radius r at height v, s studs per unit"""
    out = []
    for i in range(k):
        u = u0 + TAU * (i + 0.5) / k
        out += [([(u + x * s / r, v + y * s) for x, y in p], c) for p, c in pic]
    return out


# ---- relief on a skin f(u, v, h): u to the right and v up as you look at it, h = studs over it, below 0 = sunk ------------------------------
def steps(m, f, o, prof, cols, top=None, polys=(), lines=(), sm=True):
    """The outline o walks over a skin: prof = [(how far inward, how high)], one colour per step. top closes it, pictures on it."""
    o = o if area2(o) > 0 else o[::-1]
    at_ = lambda d: inset(o, d) if d else o
    m.loft([[f(u, v, h) for u, v in at_(d)] for d, h in prof], list(cols), sm)
    if top is not None:
        d, h = prof[-1]
        m.wrap([(at_(d), top)] + list(polys), lambda u, v: f(u, v, h), lines)
    return m


def pit(m, f, o, d, wall, floor, h=0.0, slope=.3):
    """a sunk hole; the sheet round it has the outline o cut out (colour None)"""
    q = min(max(a[k] for a in o) - min(a[k] for a in o) for k in (0, 1)) / 2
    return steps(m, f, o, [(0, h), (q * slope, h - d)], [wall], floor)


def lens(x, y, l, w, deg=0.0, n=4):
    """a slim cut as its two banks (left, right), from tip to tip"""
    t = [i / n for i in range(n + 1)]
    return [turn([(l * (a - .5), s * w / 2 * math.sin(math.pi * a) ** .8) for a in t], deg, x, y) for s in (1, -1)]


def slit(x0, y0, x1, y1, w):
    d = math.hypot(x1 - x0, y1 - y0)
    nx, ny = -(y1 - y0) / d * w / 2, (x1 - x0) / d * w / 2
    P_ = [(x0 + (x1 - x0) * t, y0 + (y1 - y0) * t) for t in (0, min(.4, w / d), 1 - min(.4, w / d), 1)]
    return [[(x + s * nx, y + s * ny) for x, y in P_] for s in (1, -1)]


def hole(b):
    """the banks of a cut as the shape to leave out of the sheet"""
    L, R_ = b
    a = 1 if math.dist(L[0], R_[0]) < 1e-6 else 0
    e = -1 if math.dist(L[-1], R_[-1]) < 1e-6 else None
    return (list(L) + list(R_[a:e])[::-1], None)


def vee(m, f, b, d, c, h=0.0):
    """the groove under such a cut: two walls that meet d deep and rise to nothing at both ends"""
    from mathutils import Vector
    L, R_ = b
    n = len(L)
    M = [((a[0] + c_[0]) / 2, (a[1] + c_[1]) / 2, h if i in (0, n - 1) else h - d) for i, (a, c_) in enumerate(zip(L, R_))]
    V = [f(*p, h) for p in L] + [f(*p) for p in M] + [f(*p, h) for p in R_]
    F_ = []
    for i in range(n - 1):
        F_ += [(i, n + i, n + i + 1, i + 1), (n + i, 2 * n + i, 2 * n + i + 1, n + i + 1)]
    up = Vector(f(*L[n // 2], h + 1)) - Vector(f(*L[n // 2], h))
    out = []
    for q in F_:
        q = [i for k, i in enumerate(q) if math.dist(V[i], V[q[k - 1]]) > 1e-6]
        if len(q) < 3:
            continue
        a, b_, c_ = (Vector(V[i]) for i in q[:3])
        out.append(tuple(q) if (b_ - a).cross(c_ - a).dot(up) > 0 else tuple(q[::-1]))
    m.add(V, out, c, False)
    return m


KL, KB, KS = hx('#FFF0C8'), hx('#F4DCB2'), mix(D[0], D[1], .5)   # butter on cream on toast: white puffs are cotton balls
KC = mix(D[1], D[2], .5)   # the creases
CORE = hx('#E6A380')   # the pale heart of a carrot slice


def puffs(L, sub, hearts):
    """A popped kernel from its lobes. L = [(centre, radius, number of the lobe)]: puffs with one number share a lobe, with a shallow notch
    between them; two lobes meet in a clear brown crease. hearts = [(centre, radius)], the burst hull that shows between them."""
    m = Mesh()
    lo_, hi_ = min(c[1] - q for c, q, _ in L), max(c[1] + q for c, q, _ in L)
    for i, (c, q, own) in enumerate(L):
        t = Mesh().ball(c, q, KB, sub, smooth=3)
        keep = []
        for k, f in enumerate(t.F):
            if any(j != i and all(math.dist(t.V[v], oc) < .95 * oq for v in f) for j, (oc, oq, _) in enumerate(L)):
                continue   # wholly inside another puff
            keep.append(k)
            row = []
            for v in f:
                p = t.V[v]
                near = lambda same: min((math.dist(p, oc) / oq for j, (oc, oq, o2) in enumerate(L) if j != i and (o2 == own) == same), default=9)
                up = .5 * (p[1] - c[1]) / q + (p[1] - lo_) / (hi_ - lo_) - .3
                col = mix(KB, KL, min(1, up / .4)) if up > 0 else mix(KB, KS, min(1, -up / .5))
                col = mix(col, KB, max(0.0, min(.7, (1.14 - near(True)) * 4)))
                row.append(mix(col, KC, max(0.0, min(1.0, (1.32 - near(False)) * 4))))
            t.C[k] = row
        t.F, t.C, t.S = [t.F[k] for k in keep], [t.C[k] for k in keep], [t.S[k] for k in keep]
        m.join(t)
    # crinkles: no lobe is a clean ball
    m.V = [(x + .045 * math.sin(6.1 * y + 3.3 * z), y + .05 * math.sin(5.7 * x + 4.1 * z + 1), z + .045 * math.sin(6.3 * x + 3.7 * y + 2)) for x, y, z in m.V]
    for c, q in hearts:
        m.ball(c, q * 1.08, D[2], 1, cols=(D[2], mix(D[2], C[0], .35), C[0]), smooth=2)
    return m


def kernel(seed=0, s=1.0, sub=2):
    """One popped kernel that lies on its own, about 2.8 across, foot at y 0: the bag's picture made round. Three or four big lobes and a crown
    round a dark golden heart."""
    r = rng(seed * 7 + 3)
    n = (3, 4, 3)[seed % 3]
    a0 = r.uniform(0, TAU)
    L = []

    def lobe(k, a, d, y, q, lift):
        ca, sa = math.cos(a), math.sin(a)
        for side, f in ((-1, 1), (1, .9)):
            w = side * q * .36
            L.append(((ca * d - sa * w, y + side * lift * q, sa * d + ca * w), q * f, k))
    for i in range(n):
        q = (r.uniform(.68, .74) if n == 3 else r.uniform(.56, .6)) * (1.16, .8, 1.0, .88)[(i + seed) % 4]   # uneven lobes: even ones make a flower
        lobe(i, a0 + TAU * i / n + r.uniform(-.22, .22), .8, .66 + (.12 if i % 2 else 0), q, r.uniform(.12, .3) * (1 if i % 2 else -1))
    h_ = a0 + TAU * .5 / n
    lobe(n, h_ + math.pi, .2, 1.42, .66, .16)   # the crown leans away from the heart
    b = h_ + math.pi + r.choice((-1, 1)) * r.uniform(.7, 1.1)   # one small knob on top
    L.append(((.62 * math.cos(b), 1.62, .62 * math.sin(b)), .36, n + 1))
    # the burst hull: one big piece in the heart, a scale in every other crease
    hull = [((.68 * math.cos(h_), 1.04, .68 * math.sin(h_)), .4)] + [((.98 * math.cos(h_ + TAU * k / n), .8, .98 * math.sin(h_ + TAU * k / n)), .24) for k in range(1, n)]
    m = puffs(L, sub, hull)
    lo = min(p[1] for p in m.V)
    m.V = [(x * s, (y - lo) * s, z * s) for x, y, z in m.V]
    return m


def bloom(seed=0, s=1.0, sub=1):
    """The kernel for heaps: four lobes round the heart, which faces +y. Middle at 0, about 2.5 across."""
    r = rng(seed * 11 + 5)
    L = [((0, -.42, 0), .66, 9)]
    a0 = r.uniform(0, TAU)
    for i in range(4):
        a, q = a0 + TAU * i / 4 + r.uniform(-.24, .24), (.78, .6, .7, .54)[(i + seed) % 4] + r.uniform(-.03, .03)   # uneven lobes, or it is a flower
        y = r.uniform(-.1, .2)
        L.append(((.66 * math.cos(a), y, .66 * math.sin(a)), q, i))
        if i % 2 == seed % 2:   # every other lobe is split
            b = a + r.choice((-.5, .5))
            L.append(((.74 * math.cos(b), y + .12, .74 * math.sin(b)), q * .84, i))
    m = puffs(L, sub, [((0, .32, 0), .34)])
    m.V = [(x * s, y * s, z * s) for x, y, z in m.V]
    return m


def smoother(pic, k=1.7):
    """the same picture with more corners on its round parts, for where it stands large"""
    out = []
    for p, c in pic:
        q = [math.dist(a, (sum(x for x, _ in p) / len(p), sum(y for _, y in p) / len(p))) for a in p]
        if len(p) > 7 and max(q) - min(q) < .02 * max(q):
            x, y = sum(x for x, _ in p) / len(p), sum(y for _, y in p) / len(p)
            p = circle(x, y, q[0], round(len(p) * k))
        out.append((p, c))
    return out


def heap(places, seed=3, sub=1):
    """places = (x, y, z of the middle, size, direction the heart looks in)"""
    from mathutils import Vector
    m = Mesh()
    for i, (x, y, z, s, d) in enumerate(places):
        q = Vector((0, 1, 0)).rotation_difference(Vector(d).normalized())
        o = Vector((x, y, z))
        m.join(bloom(seed + i, s, sub), lambda p, q=q, o=o: tuple(q @ Vector(p) + o))
    m.V = [(x, max(0.0, y), z) for x, y, z in m.V]
    return m


# ---- tall cover --------------------------------------------------------------------------------------------------------------
def panel(m, side, o, y0, d, th, col, back, polys=(), edge=None):
    """An upright board, th thick, whose outer face stands d from the middle: outline o in (u, v), pictures on the outer face."""
    n, u, v = FACES[side]
    p3 = lambda p, k: tuple(n[q] * (d - k) + u[q] * p[0] + v[q] * p[1] + (0, y0, 0)[q] for q in range(3))
    o = o if area2(o) > 0 else o[::-1]
    m.sheet([(o, col)] + list(polys), p3((0, 0), 0), u, v)
    m.sheet([([(-x, y) for x, y in o], back)], p3((0, 0), th), tuple(-c for c in u), v)
    k = len(o)
    m.add([p3(p, 0) for p in o] + [p3(p, th) for p in o], [(i, k + i, k + (i + 1) % k, (i + 1) % k) for i in range(k)], edge or back, False)


def tins():
    """8 x 10 x 16: two food tins in a tall shop tray. Its four corners go up to y 9.5 and the card between the tins to y 9.2, so nobody,
    standing or jumping, is seen past the round tins and missed."""
    m = Mesh()
    n = 26
    r = 3.68
    for z, body, band, pic, k in ((-4, B[0], B[2], smoother(fruit()), 5), (4, T[1], T[3], fish(B[1], B[0]), 4)):
        wave = [(TAU * i / 48, 3.0 + .28 * math.sin(i * TAU / 8)) for i in range(49)]
        wave2 = [(TAU * i / 48, 7.0 + .28 * math.sin(i * TAU / 8)) for i in range(49)]
        polys = [(rect(0, .8, TAU, 9.2), body), (wave + wave2[::-1], E[0]), (rect(0, 8.75, TAU, 9.0), band)]
        polys += round_pics(k, r, 5.1, 1.25, pic, .3 if z < 0 else 0)
        round_wrap(m, lambda v: r, polys, n, 2, cz=z, bands=(3.5,))
        for y in (7.62, 8.24):   # two ribs pressed round the tin
            m.join(keep(Mesh().lathe([(r - .02, y), (r + .12, y + .16), (r - .02, y + .36)], None, n, cz=z, cols=[band, lite(body, .3)]), lambda x, _, c: abs(c) > 1.6))   # the side to the card never shows
        m.lathe([(r, 9.14), (3.88, 9.34), (3.88, 9.82), (3.7, 10), (3.46, 10), (3.3, 9.62), (2.5, 9.72), (0.01, 9.72)], None, n, cz=z, cols=[S[3], S[1], S[0], S[0], S[2], S[0], S[1]])
        m.tube([(.2 + .98 * math.cos(TAU * i / 12), 9.84, z + 1.1 + .78 * math.sin(TAU * i / 12)) for i in range(13)], .13, S[0], 4, False)
        m.rbox(0, 9.7, z + .1, .7, .2, .9, S[2], .2, 1, .06, S[1])
    # the card between them
    cbox(m, 0, .3, 0, 7.5, 8.9, 3.4, B[2], .2, B[1], art={s: at(star_pic(), 0, 7.0, 1.0) for s in 'EW'})
    # the tray: a window in front of every tin, tall posts at the corners, a low one between the tins; the cut edge shows the bare board
    soft = lambda t: t * t * (3 - 2 * t)

    def rim(w, dips):
        out = []
        for d in dips:
            for sg in (-1, 1):
                post = (6.2 if sg * d < 0 else 9.5) if len(dips) == 2 else 9.5
                line = [(d + sg * (1.7 + .75 * t), 2.9 + (post - 2.9) * soft(t)) for t in (0, .1, .25, .4, .55, .7, .86, 1)]
                out += line if sg > 0 else line[::-1]
        out = [(-w, 9.5)] + out + [(w, 9.5)]
        return [(-w, 0), (w, 0)] + out[::-1]
    board = mix(D[0], D[1], .5)
    for s, w, dips, d in (('E', 7.73, (-4, 4), 3.92), ('W', 7.73, (-4, 4), 3.92), ('N', 3.92, (0,), 7.98), ('S', 3.92, (0,), 7.98)):
        o = rim(w, dips)
        long_ = len(dips) == 2
        pic = [(rect(-9, -1, 9, .7), B[2]), (rect(-9, .7, 9, 1.0), B[0])]
        pic += [(circle(x, y, .2, 10), B[0]) for x, y in ((a * (w - (.62 if long_ else .8)), b) for a in (-1, 1) for b in (2.0, 3.4, 4.8, 6.2, 7.6))]
        f, n0 = skin(s, *{'E': (d, 0, 0), 'W': (-d, 0, 0), 'N': (0, 0, -d), 'S': (0, 0, d)}[s]), len(m.F)
        if long_:
            pic += [(circle(0, y, .2, 10), B[0]) for y in (2.0, 3.4, 4.8)]
            for a in (-1, 1):   # a tab folded round every corner, its tongue pushed through a slot
                x = a * 7.3
                tab = [(a * 7.72, 1.3), (a * 7.72, 9.2), (a * 6.95, 8.75), (a * 6.95, 1.75)]
                pic = [q for q in pic if abs(q[0][0][0] - x) > .7 or len(q[0]) != 10]
                steps(m, f, tab, [(0, 0), (.04, .075)], [board], mix(B[1], B[0], .35), [(circle(x, y, .2, 10), B[0]) for y in (2.4, 3.8, 6.6, 8.0)] + [(rect(x - .3, 4.72, x + .3, 5.7), B[3]), (rect(x - .22, 4.72, x + .22, 5.55), B[0])])
        m.thin(n0)   # the tabs stand out by a hair: no painted shade, it streaked the board
        panel(m, s, o, 0, d, .24, B[1], B[3], pic, board)
        n0 = len(m.F)
        for u in dips:   # the star, pressed up out of the board
            steps(m, f, circle(u, 1.95, .66, 18), [(0, 0), (.08, .07)], [B[2]], E[0], at(star_pic(), u, 1.95, .44))
        m.thin(n0)
    m.sheet([(rect(-3.78, -7.78, 3.78, 7.78), B[3])], (0, .3, 0), (1, 0, 0), (0, 0, -1))
    return m


def star_pic():
    return [(star(0, 0, 1.05, 8, .7), E[0]), (circle(0, 0, .5, 12), A[1])]


def popcorn_bag():
    """12 x 10 x 28 (long along z): a popped paper bag on its side, torn open at the south end toward the microwave. Its corners are nearly
    square, so the paper is where the cover is. The north end stands against the wall tiles, so there is nothing on it."""
    m = Mesh()
    # half width, half height, centre height along the bag
    st = [(-13.7, 5.5, 4.55, 4.75), (-13.4, 5.88, 4.9, 4.95), (-12.4, 5.94, 4.97, 4.98), (-8.0, 5.98, 5.0, 5.0), (-3.5, 5.92, 4.94, 4.95), (2.0, 5.98, 5.0, 5.0),
          (6.5, 5.92, 4.95, 4.96), (10.0, 5.96, 4.96, 4.98), (13.95, 5.92, 4.92, 4.95)]

    def sec(z):
        for a, b in zip(st, st[1:]):
            if a[0] <= z <= b[0]:
                t = (z - a[0]) / (b[0] - a[0])
                t = t * t * (3 - 2 * t)
                return [a[i] + (b[i] - a[i]) * t for i in (1, 2, 3)]
        return list((st[0] if z < st[0][0] else st[-1])[1:])
    # u = the way round the paper in studs, from the middle of the east side up; a rectangle with corners of radius q
    q, hw, hh = 1.0, 6.0, 5.0
    side = [2 * (hh - q), math.pi * q / 2, 2 * (hw - q), math.pi * q / 2] * 2
    PER = sum(side)

    def unit(u):
        u = (u + hh - q) % PER
        for i, l in enumerate(side):
            if u <= l or i == 7:
                break
            u -= l
        c, s = ((1, 0), (0, 1), (-1, 0), (0, -1))[i // 2]
        a, b = (hw, hh) if i // 2 % 2 == 0 else (hh, hw)   # reach along the outward and the walking direction
        if i % 2 == 0:
            o, w = a, u - (b - q)
        else:
            o, w = a - q + q * math.cos(u / q), b - q + q * math.sin(u / q)
        return (c * o - s * w) / hw, (s * o + c * w) / hh
    # creases the paper kept from being folded and from bursting: (u, z) to (u, z), how deep. East side round u 0, west side round PER / 2
    WM = PER / 2
    CREASE = [((-3.7, 12.0), (-1.2, 5.4), .16), ((3.4, 12.0), (1.5, 7.2), .14), ((-3.6, -12.2), (-1.0, -7.6), .15), ((3.7, -11.6), (2.0, -6.2), .13), ((-1.6, 9.6), (2.6, 4.2), .1)]
    folds = [((a[0] % PER, a[1]), (b[0] % PER if (a[0] < 0) == (b[0] < 0) else b[0] % PER, b[1]), d) for a, b, d in CREASE[:4]]
    folds += [((WM + a[0], a[1]), (WM + b[0], b[1]), d) for a, b, d in CREASE]
    wide = .85

    def dent(u, z):
        """how far the paper lies under its round form: the opened gusset along both sides, and the creases"""
        g = min(abs(u), abs(u - PER), abs(u - WM))
        d = .14 * max(0.0, 1 - g / 1.5) * min(1.0, max(0.0, abs(z + 1.8) - 3.6) / 5.0)
        for a, b, k in folds:
            l = math.dist(a, b)
            t = ((u - a[0]) * (b[0] - a[0]) + (z - a[1]) * (b[1] - a[1])) / l / l
            if 0 < t < 1:
                e = abs((u - a[0]) * (b[1] - a[1]) - (z - a[1]) * (b[0] - a[0])) / l
                d += .7 * k * max(0.0, 1 - e / wide) * min(1, 4 * t, 4 * (1 - t))
        return d

    def f(u, z, k0=1.0):
        w, h, y = sec(z)
        x, v = unit(u)
        k = 1 + .014 * math.sin(.9 * u + z * .5) * math.sin(z * .55 + 1) if -12 < z < 12 else 1
        crimp = .06 * (1 - abs((z - 11.7) % .75 - .375) * 5.3) if 11.7 < z < 13.2 else 0   # two ribs of the seal that burst
        d = dent(u % PER, z) + max(0.0, crimp)
        return (k0 * w * x * min(k, 1.0) - (d if x > 0 else -d) * (abs(x) > .9), max(0.0, y + k0 * h * v * min(k, 1.0)), z)
    # v runs along the bag; the torn end was cut with pinking shears, and it ripped twice
    z0, z1, nt = -13.7, 13.95, 46
    rip = lambda t: .8 * max(0.0, 1 - abs(t - .19) / .05) + 1.1 * max(0.0, 1 - abs(t - .345) / .045)   # both over head height: lower down a player's outline would show in them
    top = [(PER * i / nt, z1 - (.02 if i % 2 else .42) - rip(i / nt)) for i in range(nt + 1)]
    top[-1] = (PER, top[0][1])
    polys = [([(PER, z0), (0, z0)] + top, E[1])]
    k = 16
    polys += [(rect(PER * (i + .1) / k, z0 - 1, PER * (i + .9) / k, z1 + 1), A[1]) for i in range(0, k, 2)]
    polys.append((rect(0, 11.7, PER, 13.2), lighter(.16)))
    for u0, sg in ((0.0, 1), (PER, 1), (PER / 2, -1)):   # +1: east side, seen with south on the left
        for pic in ([(circle(0, 0, 3.8, 32), B[1]), (circle(0, 0, 3.4, 32), B[2])] + at(popcorn(), 0, 0, 2.1)):
            polys.append(([(u0 + sg * y, -1.8 - sg * x) for x, y in pic[0]], pic[1]))
    r = rng(12)
    for u, z, a in ((WM - 2.7, 6.6, .95), (WM - 3.4, 4.9, .5), (2.6, 6.2, .8), (PER - 3.0, -9.0, .7)):   # butter soaked through
        polys += [(wobble(u, z, a, r, 13, .12, a * 1.25), lambda c: mix(c, D[1], .34)), (wobble(u + .06, z, a * .72, r, 11, .12, a * .9), lambda c: mix(c, D[1], .22))]
    polys.append((rect(0, -13.1, PER, -12.8), B[1]))
    for u in (0.0, PER, WM):   # the fold of the gusset, pressed flat toward the picture
        polys += [(leaf(u, z, l, .24, 90, 4), darker(.2)) for z, l in ((8.4, 9.4), (-9.6, 6.6))]
    L = []
    for a, b, d in folds:   # a crease shows as a thin line of shade, and the paper bends on it and beside it
        l = math.dist(a, b)
        nx, ny = -(b[1] - a[1]) / l, (b[0] - a[0]) / l
        polys.append((leaf((a[0] + b[0]) / 2 + .08 * nx, (a[1] + b[1]) / 2 + .08 * ny, l * .96, .2, math.degrees(math.atan2(b[1] - a[1], b[0] - a[0])), 3), darker(.2)))
        polys.append((leaf((a[0] + b[0]) / 2 - .14 * nx, (a[1] + b[1]) / 2 - .14 * ny, l * .8, .16, math.degrees(math.atan2(b[1] - a[1], b[0] - a[0])), 3), lighter(.3)))
        L += [((a[0] + e * nx, a[1] + e * ny), (b[0] + e * nx, b[1] + e * ny)) for e in (0, -wide, wide)]
    zs = [-13.4, -12.8, -11.0, -8.6, -5.4, -1.8, 1.8, 5, 8.2, 11.0] + [11.7 + .375 * i for i in range(5)]
    us, u = [], -(hh - q)
    for i, l in enumerate(side):
        us += [(u + l * j / 3) % PER for j in range(3)]
        u += l
    us = sorted(us + [1.5, PER - 1.5, WM - 1.5, WM, WM + 1.5])
    m.wrap(polys, f, L + [((u, z0), (u, z1 + 1)) for u in us if u > .01] + [((0, z), (PER, z)) for z in zs])
    # the paper seen from inside, behind the teeth, and its cut edge
    m.wrap([([(-PER, 10.6), (0, 10.6)] + [(-a, b) for a, b in top], E[2])], lambda u, v: f(-u, v, .985), [((-u, 9), (-u, 15)) for u in us if u > .01])
    n = len(top)
    m.add([f(*p) for p in top] + [f(*p, .985) for p in top], [(i, i + 1, n + i + 1, n + i) for i in range(n - 1)], E[0], False)
    m.sheet([([(-p[0], p[1]) for p in (f(u, z0) for u in us)][::-1], E[2])], (0, 0, z0), (-1, 0, 0), (0, 1, 0))
    # packed with popcorn: eleven big kernels in no rows, the dark of the bag behind them
    m.sheet([([p[:2] for p in (f(u, 11.0, .992) for u in us)], D[2])], (0, 0, 11.0), (1, 0, 0), (0, 1, 0))
    r = rng(5)
    pl = [(-4.2, 1.3, 12.5, 1.25), (-1.4, 1.7, 12.8, 1.7), (1.9, 1.2, 12.8, 1.35), (4.4, 2.1, 12.4, 1.55), (-3.4, 4.3, 12.2, 1.6), (.5, 4.6, 12.4, 1.3), (3.0, 5.0, 12.1, 1.65), (-4.7, 6.9, 11.8, 1.2),
          (-1.6, 7.3, 12.0, 1.55), (1.5, 7.9, 11.7, 1.15), (4.6, 7.7, 11.7, 1.25)]
    pl = [(x, y, z - .42, s, (r.uniform(-1, 1), r.uniform(-.4, 1.3), r.uniform(.25, 1))) for x, y, z, s in pl]   # every kernel turned its own way
    t = heap(pl, 2, 1).drop_facing((0, 0, -1), .35)   # packed in the bag: their backs never show
    t.V = [(max(-5.7, min(5.7, x)), max(.14, min(9.66, y)), z) for x, y, z in t.V]
    for n_ in ((0, -1, 0), (0, 1, 0), (1, 0, 0), (-1, 0, 0)):   # nor does what the paper presses flat
        t.drop_facing(n_, .999)
    m.join(t)
    m.V = [(max(-6, min(6, x)), max(0.0, min(y_, 10.0)), z if z < 13.5 else 13.98 - .48 * math.exp((13.5 - z) / .48)) for x, y_, z in m.V]
    return m


def loaf_piece():
    """11 x 10 x 18 (long along z): a tin loaf that is half cut. Four slices stand to the north, no two quite in line, with crumb in the gaps; the
    southern half with the heel is still whole: pale sides, a crease where the tin ended, a dark crown that burst open along its shoulders."""
    m = Mesh()
    r = rng(8)
    half = [(5.2, 0), (5.45, .35), (5.44, 3.0), (5.34, 5.2), (5.43, 5.85), (5.5, 6.7), (5.46, 7.9), (5.16, 8.85), (4.45, 9.45), (3.1, 9.86), (1.5, 9.99)]
    base = half + [(-x, y) for x, y in half[::-1]]
    S_ = [0.0]
    for a, b in zip(base, base[1:]):
        S_.append(S_[-1] + math.dist(a, b))
    LEN = S_[-1]
    small = lambda d: [(x * (1 - d / 5.5), d + y * (1 - d / 5)) for x, y in base]   # the outline d studs further in: moving its sides in would cross them at the foot
    at_y = lambda y: next(S_[i] + (S_[i + 1] - S_[i]) * (y - base[i][1]) / (base[i + 1][1] - base[i][1]) for i in range(10) if base[i][1] <= y <= base[i + 1][1])
    height = lambda s: next((base[i][1] + (base[i + 1][1] - base[i][1]) * (s - S_[i]) / (S_[i + 1] - S_[i]) for i in range(len(base) - 1) if s <= S_[i + 1] + 1e-6), 0)   # the height of a point of the crust
    side, crown, burnt = mix(D[1], D[0], .15), D[2], mix(D[2], D[3], .4)
    edge_ = [mix(side, D[0], .35) if max(base[k][1], base[k + 1][1]) < 5.9 else mix(crown, D[0], .3) for k in range(len(base) - 1)]   # the crust's cut edge

    def round_(s, z, h=0.0):
        """a point of the crust: s = the way over the loaf from the east foot to the west foot"""
        i = min(max(sum(1 for q in S_ if q <= s) - 1, 0), len(base) - 2)
        t = (s - S_[i]) / (S_[i + 1] - S_[i])
        x, y = (base[i][k] + (base[i + 1][k] - base[i][k]) * t for k in (0, 1))
        a = math.atan2(max(0.0, y - 6.2) * 1.25, x)
        return (x + h * math.cos(a), y + h * math.sin(a), z)

    brown = lambda y, c: mix(c, crown, .8 * max(0.0, 1 - y / 2.6) ** 2)   # the foot of the wall browned on the tin
    baked = lambda p, c: brown(height(p[0]), c) if c == side else c
    low = [s for y in (.8, 1.7, 2.6) for s in (at_y(y), LEN - at_y(y))]

    def slab(z0, th, xf):
        w = .2
        i = small(w)
        for z, sg in ((z0, 1), (z0 + th, -1)):
            rings = [[xf((x, y, z)) for x, y in i], [xf((x, y, z + sg * w)) for x, y in base]]
            m.loft(rings[::sg], [edge_], True, closed=False)
        za, zb, a = z0 + w, z0 + th - w, at_y(5.5)
        wave = lambda s, k: [(s + r.uniform(-k, k), za), (s + r.uniform(-k, k), (za + zb) / 2), (s + r.uniform(-k, k), zb)]
        lid = lambda y, k, c: (wave(at_y(y), k) + [(LEN - s, z) for s, z in wave(at_y(y), k)[::-1]], c)
        polys = [(rect(0, za, LEN, zb), side), lid(5.6, .22, crown), lid(7.9, .3, burnt)]
        cuts = []
        for q in (0, 1):   # the crust tore while it rose: pale fissures over both shoulders
            s = at_y(r.uniform(7.0, 7.9))
            cuts.append(lens(LEN - s if q else s, (za + zb) / 2 + r.uniform(-.25, .25), r.uniform(1.7, 2.7), r.uniform(.34, .5), r.uniform(-16, 16), 4))
        cuts.append(lens(LEN / 2 + r.uniform(-3, 3), (za + zb) / 2 + r.uniform(-.2, .2), 1.9, .4, r.uniform(-20, 20), 3))
        f = lambda s, z, h=0.0: xf(round_(s, z, h))
        m.wrap(polys + [hole(b) for b in cuts], f, [((s, za), (s, zb)) for s in S_[1:-1] + low], shade=baked)
        for b in cuts:
            vee(m, f, b, .13, mix(D[0], D[1], .5))

    def lean(dx, k, tilt, yaw, z):
        """a slice stands a hair out of line: moved sideways, a touch smaller, tipped, turned"""
        return lambda p: (lambda q: (q[0] + dx, max(0.0, q[1]), q[2]))(rot((p[0] * k, p[1] * (k if p[1] > 1 else 1), p[2]), tilt, yaw, 0, (0, 0, z)))
    LEAN = ((0, 1, 0, 0), (.06, .99, .3, -.6), (-.07, .995, -.4, .5), (.03, .985, .3, .8))
    for j, q in enumerate(LEAN):
        slab(-9 + 2.02 * j, 1.84, lean(*q, -8.1 + 2.02 * j))
    for _ in range(100):   # the holes of the cut face stay where they were
        r.random()
    # the uncut half: one crust from the cut to the heel, its brown line a slow wave; it burst along both shoulders
    z0, z1, w = -.92, 8.1, .2
    m.loft([[(x, y, z0) for x, y in small(w)], [(x, y, z0 + w) for x, y in base]], [edge_], True, closed=False)
    z0 += w
    q = rng(81)
    wave = lambda y, a, k, i: y + (a * math.sin(.52 * i + k) + .4 * a * math.sin(1.15 * i + 2 * k)) * min(1, (16 - i) / 4)   # level where it meets the heel
    line = lambda y, a, k: [(at_y(wave(y, a, k, i)), z0 + (z1 - z0) * i / 16) for i in range(17)]
    lid = lambda y, a, k, c: (line(y, a, k) + [(LEN - s, z) for s, z in line(y, a, k + 2.2)[::-1]], c)
    polys = [(rect(0, z0, LEN, z1), side)]
    for e in (0, 1):   # blisters and pores in the crust
        for _ in range(13):
            y, z, d = q.uniform(1.4, 4.9), q.uniform(z0 + .4, z1 - .5), q.uniform(.05, .16)
            polys.append((circle(LEN - at_y(y) if e else at_y(y), z, d, 6, d * q.uniform(1, 1.7), q.uniform(0, 3)), lambda c: mix(c, crown, .34)))
    polys += [lid(5.35, .3, .4, mix(D[1], D[2], .45)), lid(5.85, .36, .4, crown), lid(7.9, .4, 1.4, burnt)]
    for e, row in ((0, (.5, .8, 1.3, 4.3, 4.75, 6.6)), (1, (.1, 2.6, 2.95, 3.5, 6.2, 6.5))):   # it tore loose from the tin here and there
        for z in row:
            y, l = wave(5.6, .33, .4 + 2.2 * e, 16 * (z - z0) / (z1 - z0)), q.uniform(.5, 1.25)
            polys.append((leaf(LEN - at_y(y) if e else at_y(y), z, l, l * .17, q.uniform(4, 16), 4), mix(D[0], D[1], .35)))
    # torn, not cut: one long split a side, wide toward the cut and running out toward the heel
    tear = lambda s0, z_, l, w_, deg, bend: [[turn([(l * (t - .5), sg * w_ * math.sin(math.pi * t ** .72) * k + bend * math.sin(TAU * t))], deg, s0, z_)[0] for t, k in zip([i / 8 for i in range(9)], ks)]
                                             for sg, ks in ((1, (0, .5, .34, .52, .42, .54, .38, .5, 0)), (-1, (0, .4, .52, .38, .55, .4, .5, .42, 0)))]
    cuts = [tear(at_y(7.35), 3.2, 6.9, .86, 88, .1), tear(LEN - at_y(7.2), 3.7, 6.2, .8, 93, -.12), lens(LEN / 2 + .6, 4.4, 4.6, .8, 97, 5)]
    m.wrap(polys + [hole(b) for b in cuts], round_, [((s, z0), (s, z1)) for s in S_[1:-1] + low] + [((0, z), (LEN, z)) for z in (2.0, 5.0)], shade=baked)
    for b in cuts:
        vee(m, round_, b, .24, D[0])
    # the cut face to the north: a ring of crust, the crumb sunk behind it, full of holes
    z0 = -9.0
    f = lambda u, v, h=0.0: (-u, v, z0 - h)
    i, c_ = ([(-x, y) for x, y in small(d)] for d in (.2, .58))
    m.sheet([(i, crown), (c_, None)], (0, 0, z0), (-1, 0, 0), (0, 1, 0))
    mirror = lambda d: [(-x, y) for x, y in small(d)]
    holes, polys = [], [(mirror(1.0), mix(D[0], P[1], .14)), (mirror(1.9), mix(D[0], P[1], .26))]
    while len(holes) < 11:
        x, y, q = r.uniform(-4.2, 4.2), r.uniform(.9, 8.9), r.uniform(.16, .4)
        if all(math.hypot(x - a, y - b) > q + c + .35 for a, b, c in holes):
            holes.append((x, y, q))
    pores = [circle(x, y, q, 9 if q > .25 else 7, q * r.uniform(.6, .8), r.uniform(0, 3)) for x, y, q in holes]
    for _ in range(16):
        x, y, q = r.uniform(-4.4, 4.4), r.uniform(.8, 9.0), r.uniform(.08, .15)
        if all(math.hypot(x - a, y - b) > q + c + .1 for a, b, c in holes):
            polys.append((circle(x, y, q, 6, q * .7, r.uniform(0, 3)), D[1]))
    steps(m, f, c_, [(0, 0), (.1, -.14)], [D[1]], D[0], polys + [(o, None) for o in pores])
    for o in pores:
        pit(m, f, o, .16, D[1], mix(D[1], D[2], .5), -.14)
    # the heel: it rounds off in three steps; three slashes with raised lips, floured
    prof = [(8.1, 0), (8.5, .13), (8.76, .38), (8.87, .8)]
    ys = [y for _, y in base]
    tone = lambda a, b, c: [[brown(y, a) for y in (ys[k], ys[k + 1], ys[k + 1], ys[k])] if max(ys[k:k + 2]) < 5.9 else b if max(ys[k:k + 2]) < 8 else c for k in range(len(ys) - 1)]
    m.loft([[(x, y, z) for x, y in small(d)] for z, d in prof], [tone(side, crown, burnt), tone(mix(D[1], D[2], .4), burnt, burnt), tone(D[1], crown, crown)], True, closed=False)
    e = small(.8)
    f = lambda u, v, h=0.0: (u, v, 8.87 + h)
    cut = [leaf(x, 4.75 + y, l, 1.25, 76, 6) for x, y, l in ((-2.35, -.2, 5.2), (.05, .2, 6.2), (2.4, 0, 5.4))]
    dust = [(wobble(x, y, q, r, 11, .28, q * .8), lambda c, t=t: mix(c, P[1], t)) for x, y, q, t in ((-1.0, 6.6, 1.9, .12), (-1.2, 6.5, 1.2, .14), (-1.3, 6.4, .6, .16), (1.6, 2.6, 1.3, .12), (1.7, 2.5, .7, .14))]
    dust += [(leaf(x, 4.75 + y, l + .7, 1.9, 76, 5), lambda c: c) for x, y, l in ((-2.35, -.2, 5.2), (.05, .2, 6.2), (2.4, 0, 5.4))]   # corners close to the cuts, for their shade
    m.sheet([(e, D[2]), (small(1.2), mix(D[1], D[2], .3)), (small(1.9), mix(D[1], D[0], .1))] + dust, (0, 0, 8.87), (1, 0, 0), (0, 1, 0))
    for o in cut:
        steps(m, f, o, [(0, 0), (.07, .1), (.2, .13), (.33, .045)], [D[2], D[1], mix(D[0], D[1], .5)], D[0])
    # a filler so no gap between the slices lets you look through: crumb in the shade, not a black stripe
    m.loft([[(x * .955, y * .965 + .1, z) for x, y in base] for z in (-8.7, -.6)], mix(D[2], D[1], .4), True, closed=False)
    m.V = [(max(-5.5, min(5.5, x)), max(0.0, min(10.0, y)), max(-9.0, min(9.0, z))) for x, y, z in m.V]
    return m


def milk_carton():
    """10 x 10 x 23 (long along z): a milk carton that fell on its side, in three clear bands that run round it: teal foot with glued flaps to the
    south, a white middle with one big drop, blueberry top with the folded seam and the cap to the north."""
    m = Mesh()
    zs, zn, hw = 11.2, -11.15, 4.94   # the flaps take .3, the seam and the cap .35; what is raised on the long sides .06
    L, zc = zs - zn, (zs + zn) / 2

    def side(seed, h):
        """h = +1: the carton's top is at +u. u along the carton, v up. First the bands, then what lies on them"""
        q = rng(seed)
        wave = lambda x, a: [(h * (x + a * math.sin(i * 1.9 + seed)), -1 + 12 * i / 12) for i in range(13)]
        foot_, top_ = wave(-5.6, .35), wave(5.3, .3)
        out = [(foot_ + [(-h * 12, 11), (-h * 12, -1)], T[1]), ([(x + h * .5, y) for x, y in foot_] + [(x, y) for x, y in foot_[::-1]], T[0])]
        out += [(top_ + [(h * 12, 11), (h * 12, -1)], B[1]), ([(x - h * .5, y) for x, y in top_] + [(x, y) for x, y in top_[::-1]], B[0])]
        return out
    wavy = lambda y, a, s: [(-5 + 10 * i / 14, y + a * math.sin(i * 1.05 + s)) for i in range(15)]
    # what stands out of the two long sides: the round picture with its drop, an ear folded over at the top, the glue seam along the west side
    cy, art, cuts = 4.55, {}, {}
    for s, h in (('E', 1), ('W', -1)):
        art[s] = side(1 if h > 0 else 2, h) + [(circle(-h * .1, cy, 4.35, 20), lambda c: c), (circle(-h * .1, cy, 3.42, 28), None)]
        art[s] += [(circle(h * -8.1, y, .5, 12), T[0]) for y in (1.9, 4.7, 7.5)]
        cuts[s] = [slit(h * x, .5, h * x, 9.4 if s == 'E' else 8.4, .2) for x in (-9.6, 6.7)]
        art[s] += [hole(b) for b in cuts[s]]
    art['T'] = [([(-(y - 5), x) for x, y in p], c) for p, c in side(3, 1)] + [(circle(0, 0, 4.1, 26), T[2]), (circle(0, 0, 3.6, 26), T[0])] + at(milk_drop(E[0], F[1]), 0, -.45, 2.35)
    foot = [(rect(-5, -1, 5, 11), T[2])]
    top = [(rect(-5, -1, 5, 11), B[1]), (wavy(2.6, .42, 0) + [(5, -1), (-5, -1)], B[2]), (wavy(2.2, .42, 0) + [(5, -1), (-5, -1)], E[0]), (wavy(1.0, .3, 2) + [(5, -1), (-5, -1)], F[1])]
    cbox(m, 0, 0, zc, 2 * hw, 10, L, E[1], .3, E[0], dict(art, S=foot, N=top), lines={s: grid(-10.4, 10.4, 5, .4, 9.6, 2) for s in 'EW'})
    for s, h in (('E', 1), ('W', -1)):
        f, n0 = skin(s, h * hw, 0, zc), len(m.F)
        for b in cuts[s]:
            vee(m, f, b, .1, mix(E[3], B[2] if b is cuts[s][1] else T[3], .75))
        steps(m, f, circle(-h * .1, cy, 3.86, 28), [(0, 0), (.08, .06), (.38, .06), (.5, -.12)], [T[3], T[2], T[3]], T[0], [(drop(-h * .1, cy - .5, 2.35, 14), lambda c: c)])
        steps(m, f, drop(-h * .1, cy - .5, 1.95, 18), [(0, -.12), (.1, 0)], [T[0]], E[0], [(leaf(-h * .1 - .85, cy - .9, 1.5, .55, 105, 5), F[1])])
        ear = [(h * 10.55, 1.1), (h * 10.55, 8.0), (h * 7.3, 4.75), (h * 7.3, 4.35)]
        steps(m, f, ear, [(0, 0), (.06, .06)], [B[2]], mix(B[1], B[0], .3), [(circle(h * 9.6, 4.55, .42, 12), B[1])])
        m.thin(n0)   # what stands out by a hair throws no painted shade: it lay on the flat walls as wedges and streaks
    f, n0 = skin('W', -hw, 0, zc), len(m.F)
    steps(m, f, rect(-10.75, 8.62, 10.75, 9.62), [(0, 0), (.05, .06)], [E[3]], E[1], side(2, -1))
    m.thin(n0)
    # the top end: the paper folds into one crimped seam, the cap sits under it on its collar, and a drop falls into the milk
    f, fr = skin('N', 0, 0, zn), face('N', 0, 0, zn)
    steps(m, f, rect(-4.5, 8.3, 4.5, 9.6), [(0, 0), (0, .2), (.09, .3)], [B[3], B[0]], mix(B[1], B[0], .35), [(rect(-4.25 + .5 * i, 8.5, -4.05 + .5 * i, 9.4), B[1]) for i in range(18)])
    for sg in (-1, 1):   # the paper pulls in under the seam
        tri = [(sg * 4.45, 8.25), (sg * 4.45, 4.6), (sg * 1.0, 8.25)]
        steps(m, f, tri, [(0, 0), (.09, .09)], [B[2]], mix(B[1], B[0], .16 if sg > 0 else .3))
    steps(m, f, drop(-1.95, 4.6, 1.42, 18), [(0, 0), (.1, .12)], [B[2]], E[0], [(leaf(-2.5, 4.2, 1.1, .42, 105, 5), F[1])])
    u, v = 2.5, 5.35
    knob(m, fr, [(1.95, 0), (1.95, .07), (1.72, .13), (1.5, .13)], [B[3], T[0], T[2]], 22, u, v)
    n = 32
    grip = lambda q, h: [f(u + (q + (.07 if i % 2 else -.05)) * math.cos(TAU * i / n), v + (q + (.07 if i % 2 else -.05)) * math.sin(TAU * i / n), h) for i in range(n)]
    m.loft([grip(1.5, .08), grip(1.5, .27)], [[T[1] if i % 2 else T[2] for i in range(n)]], False)
    knob(m, fr, [(1.58, .27), (1.3, .35), (1.0, .35), (.9, .29), (.01, .29)], [T[0], T[1], T[2], T[1]], 18, u, v)
    loop = [(u - 1.2 + .52 * math.cos(TAU * i / 10), v - 1.95 + .62 * math.sin(TAU * i / 10)) for i in range(11)]   # the pull tab of the seal
    m.tube([f(a, b, .12) for a, b in loop], .1, E[0], 5, False)
    # the foot, folded as a carton is: the far flap, two triangles over it, the picture flap across them, glue squeezed out along its edge
    f = skin('S', 0, 0, zs)
    n0 = len(m.F)
    steps(m, f, [(4.5, .7), (4.5, 9.3), (.6, 5.2), (.6, 4.8)], [(0, 0), (.06, .06)], [T[2]], mix(T[1], T[2], .5))
    for sg in (-1, 1):
        steps(m, f, [(-.6, 5 + sg * 4.45), (4.5, 5 + sg * 4.45), (.2, 5 + sg * .1), (-.6, 5 + sg * .1)], [(0, .02), (.0, .1), (.08, .14)], [mix(T[2], T[3], .5), T[2]], mix(T[1], T[0], .25))
    edge = [(1.5, .5), (2.1, 1.0), (2.3, 1.9), (2.3, 3.4), (2.3, 5.0), (2.3, 6.6), (2.3, 8.1), (2.1, 9.0), (1.5, 9.5)]
    steps(m, f, edge + [(x + d, y) for (x, y), d in zip(edge, (.02, .12, .13, .24, .11, .2, .12, .14, .02))][::-1], [(0, .1), (0, .24)], [E[2]], E[0])
    m.thin(n0)
    o = [(-4.6, .5), (1.5, .5), (2.1, 1.0), (2.3, 1.9), (2.3, 8.1), (2.1, 9.0), (1.5, 9.5), (-4.6, 9.5)]
    steps(m, f, o, [(0, .08), (0, .23), (.09, .31)], [T[3], T[0]], T[1], [(wavy(2.5, .4, 1) + [(5, -1), (-5, -1)], T[0]), (drop(-.75, 5.0, 2.3, 18), T[2]), (drop(-.75, 5.05, 1.98, 18), E[0]), (leaf(-1.55, 4.5, 1.6, .55, 105, 5), F[1])])
    return m


def tea_box():
    """9 x 10 x 14: a tea caddy with a rolled lid, two hinges on the west side, a clasp on the east side, and one tag hanging out."""
    m = Mesh()
    hx_, hz_ = 4.35, 6.85

    def dots(w):
        """the pattern, clear of the round picture"""
        out = []
        for j in range(4):
            for i in range(9):
                x, y = -7.2 + 1.8 * i + (.9 if j % 2 else 0), 1.35 + 1.5 * j
                if abs(x) < w / 2 - .45 and math.hypot(x, y - 3.65) > 3.3:
                    out.append((circle(x, y, .24, 12), B[0]))
        return out
    cbox(m, 0, 0, 0, 2 * hx_, 7.5, 2 * hz_, B[1], .3, B[0], {s: dots(13.4 if s in 'EW' else 8.4) for s in 'EWSN'}, skip='BT', low=B[2], lines={s: [((-9, v), (9, v)) for v in (6.75, 7.05)] for s in 'EWSN'})
    for s, o, w in (('E', (hx_, 0, 0), 1), ('W', (-hx_, 0, 0), 1), ('S', (0, 0, hz_), 1), ('N', (0, 0, -hz_), 1)):   # the picture stands in a pressed ring, its leaves are folded along the rib
        f, n0 = skin(s, *o), len(m.F)
        near = [(leaf(1.42 * c, 2.75 + 1.42 * q, 3.2, 1.95, g, 5), lambda c: c) for g in (56, 124) for c, q in ((math.cos(math.radians(g)), math.sin(math.radians(g))),)]
        steps(m, f, circle(0, 3.65, 2.95, 30), [(0, 0), (.1, .1), (.36, .1), (.46, .04)], [B[2], E[0], E[1]], A[0], [(circle(0, 3.65, 2.1, 26), mix(A[0], E[0], .5))] + near)
        f1 = lambda u, v, h=0.0, f=f: f(u, v, h + .05)
        steps(m, f1, stroke([(0, 1.7), (0, 3.0)], .24)[0], [(0, 0), (.03, .06)], [T[2]], T[2])
        for g, sg in ((56, 1), (124, -1)):
            c, q = math.cos(math.radians(g)), math.sin(math.radians(g))
            b = lens(1.42 * c + .06 * sg, 2.75 + 1.42 * q, 2.9, 1.5, g, 6)
            vee(m, f1, b, -.2, T[2])
        m.thin(n0)   # flat relief: no painted shade, it streaked the wall
    # the lid: a bead rolled round its foot, a sunk top
    rnd = lambda d: [(x, -z) for x, z in rrect(-4.5 + d, -7 + d, 4.5 - d, 7 - d, .5, 2)]
    m.loft([[(x, y, z) for x, z in rnd(d)] for d, y in ((.2, 7.2), (.02, 7.3), (0, 7.55), (.1, 7.72), (.03, 7.8), (.03, 9.65), (.28, 9.92), (.56, 9.96), (.68, 9.78))],
           [B[3], B[2], B[0], B[2], B[0], mix(B[0], E[0], .45), mix(B[0], E[0], .45), B[2]], True)
    m.sheet([([(x, -z) for x, z in rnd(.68)], B[0]), (rrect(-3.0, -5.4, 3.0, 5.4, .7), B[1]), (rrect(-2.7, -5.1, 2.7, 5.1, .6), B[0])] + at(leaf_pair(T[2], T[1]), 0, 0, 2.0), (0, 9.78, 0), (1, 0, 0), (0, 0, -1))
    for s in 'EWSN':
        f, w = skin(s, *{'E': (4.47, 0, 0), 'W': (-4.47, 0, 0), 'S': (0, 0, 6.97), 'N': (0, 0, -6.97)}[s]), 6.3 if s in 'EW' else 3.8
        n0 = len(m.F)
        steps(m, f, rect(-w, 8.35, w, 8.85), [(0, 0), (.06, .045)], [A[2]], A[1])   # a painted hoop round the lid
        m.thin(n0)
    # the clasp, and the hinges with their pins
    f, fr = skin('E', 4.47, 0, 0), face('E', 4.47, 0, 0)
    steps(m, f, rrect(-1.0, 6.7, 1.0, 9.1, .35, 3), [(0, -.1), (0, .08), (.08, .13)], [S[3], S[0]], S[1])
    steps(m, f, rrect(-.62, 6.3, .62, 8.2, .3, 3), [(0, .1), (.0, .2), (.12, .27)], [S[2], S[0]], S[1], [(rrect(-.32, 6.65, .32, 7.0, .14, 2), S[3])])
    for u in (-.68, .68):
        knob(m, fr, [(.17, .12), (.12, .19), (.01, .2)], [S[2], S[0]], 8, u, 8.78)
    fr, f = face('W', -4.47, 0, 0), skin('W', -4.47, 0, 0)
    for z in (-5.0, 5.0):
        steps(m, f, rrect(z - .8, 6.5, z + .8, 8.3, .2, 2), [(0, -.1), (0, .05), (.05, .09)], [S[3], S[0]], S[1])
        m.tube([(-4.5, 7.45, z - .9), (-4.5, 7.45, z + .9)], .17, S[1], 8)
        for a, b in ((-.5, 6.8), (.5, 6.8), (-.5, 8.05), (.5, 8.05)):
            knob(m, fr, [(.13, .08), (.08, .15), (.01, .15)], [S[2], S[3]], 6, z + a, b)
    # the tag and its string on the west side, clear of the microwave
    m.tube([(-4.4, 7.25, 2.4), (-4.45, 5.9, 2.55), (-4.5, 4.6, 2.35), (-4.5, 3.45, 2.5)], .07, E[0], 5)
    t = Mesh()
    cbox(t, 0, 0, 0, .14, 2.6, 2.2, A[1], .06, A[0], {'W': [(rrect(-.8, .3, .8, 2.2, .3), E[0])] + at(leaf_pair(), 0, 1.25, .6)}, skip='BE')
    m.join(t, lambda p: rot((p[0] - 4.53, p[1] + .95, p[2] + 2.5), 6, 0, 0, (-4.53, 3.45, 2.5)))
    return m


def cereal_box():
    """8 x 33 x 18: the tall box by pad 5. A bowl of hoops, no name. The bowl and the big hoops are pressed up out of the board."""
    m = Mesh()
    h = 30.6
    hx_, hz_ = 3.85, 8.85
    cols = (D[2], T[1], A[2], B[1])

    def oval(q, r, r0, n=18):
        """a flat hoop: its two halves and a shine"""
        return [(p, q) for p in ring(0, 0, r, r0, n)] + [(p, lite(q, .4)) for p in ring(-.03 * r, .05 * r, r * .86, r * .66, n)[:1]]

    def big(sg):
        u = lambda x: x * sg
        out = []
        for i in range(12):
            a, b = TAU * i / 12 + .1, TAU * (i + .5) / 12 + .1
            out.append(([(0, 14.5), (40 * math.cos(a), 14.5 + 40 * math.sin(a)), (40 * math.cos(b), 14.5 + 40 * math.sin(b))], mix(A[1], A[0], .55)))
        wave = [(-9.5 + 19 * i / 16, 5.6 + .55 * math.sin(i * TAU / 8 + .5)) for i in range(17)]
        out += [([(x, y + .8) for x, y in wave] + [(9.5, -1), (-9.5, -1)], B[0]), (wave + [(9.5, -1), (-9.5, -1)], B[1])]
        out += [(turn(p, 0, 0, 2.6), B[0]) for p, _ in gem_dots(18, 4.4, 1.7, .22, None)]
        for x, y, s in ((-5.2, 17.0, .55), (5.4, 17.5, .6), (-2.6, 17.6, .45), (2.9, 18.8, .5)):   # the splash
            out += at(milk_drop(P[0], F[1]), u(x), y, s)
        for x, y, s, k in ((2.4, 26.9, 1.25, 1), (-5.4, 27.2, 1.2, 0), (6.6, 27.6, .9, 2)):   # the small hoops in the air, flat
            out += at(oval(cols[k], 1, .42), u(x), y, s, 12 * k)
        return out

    def relief(f, sg):
        # the bowl: one plaque, its band cut from the bowl itself, so it ends where the bowl ends
        w, top = 6.7, 13.9
        arc = [(-w + 2 * w * i / 22, top - 7.0 * math.sin(math.pi * i / 22) ** .62) for i in range(23)]
        steps(m, f, [(-2.7, 6.0), (2.7, 6.0), (2.2, 8.1), (-2.2, 8.1)], [(0, 0), (.08, .1)], [E[3]], mix(E[1], E[2], .5))
        back = [(w * math.cos(math.pi * i / 16), top + 1.7 * math.sin(math.pi * i / 16)) for i in range(1, 16)]
        o = arc + back
        pic = [(clip(o, -9, 10.2, 9, 11.9), B[1]), (clip(o, -9, 9.75, 9, 9.95), B[0])] + [(circle(x, 11.05, .42, 16), E[0]) for x in (-4.4, -2.2, 0, 2.2, 4.4)]
        pic += [(circle(0, top, w - .16, 30, 1.54), E[2]), (circle(0, top + .1, w - .55, 30, 1.25), P[0])]
        for x, y, s, k in ((-4.1, 14.0, .95, 0), (4.2, 14.1, .95, 3), (-.9, 14.75, .9, 3), (1.6, 14.8, .85, 1)):
            pic += [([(x + p_[0] * s, y + p_[1] * s * .6) for p_ in q], c) for q, c in oval(cols[k], 1, .42)]
        steps(m, f, o, [(0, 0), (.0, .05), (.09, .14)], [E[3], E[1]], E[0], pic)
        # hoops stand out of the board: three that swim in front, four in the air
        for x, y, s, k, fl in ((-2.0, 13.4, 1.15, 1, .62), (.3, 14.1, 1.1, 2, .62), (2.35, 13.45, 1.15, 0, .62), (-4.6, 21.2, 1.75, 1, 1), (.4, 20.3, 1.55, 0, 1), (4.6, 22.6, 1.8, 3, 1), (-1.6, 24.6, 1.5, 2, 1)):
            h0 = .14 if fl < 1 else 0
            x = x if fl < 1 else x * sg
            rg = lambda q, k_: [f(x + s * q * math.cos(TAU * i / 20), y + s * fl * q * math.sin(TAU * i / 20), h0 + k_) for i in range(20)]
            c = cols[k]
            m.loft([rg(1, 0), rg(.9, .1), rg(.64, .1), rg(.42, 0)], [mix(c, (0, 0, 0), .22), lite(c, .32) if fl == 1 else c, mix(c, (0, 0, 0), .15)], True)

    def small(glued):
        out = [(rect(-5, -1, 5, 5.2), B[1]), (rect(-5, 5.2, 5, 5.9), B[0]), (rrect(-2.7, 7.4, 2.7, 28.4, .8), E[0])]
        for y, pic, s in ((25.0, bowl(E[2]), 1.5), (20.4, oval(T[1], 1, .42), 1.4), (15.9, milk_drop(B[0], E[0]), 1.5), (11.2, oval(D[2], 1, .42), 1.4)):
            out += at(pic, 0, y, s)
        for y in (22.8, 18.2, 13.6):
            out += [(circle(x, y, .22, 12), A[1]) for x in (-1.2, 0, 1.2)]
        out += [(turn(p, 0, 0, 2.6), B[0]) for p, _ in gem_dots(7, 4.4, 1.7, .22, None)]
        return out
    Lw = grid(-8.6, 8.6, 4, .4, h - .4, 6)
    foot_ = [slit(-w, .82, w, .82, .16) for w in (8.2, 3.2)]   # where the bottom flaps are glued behind the sides
    crumple = {'W': [lens(-6.9, 3.4, 5.2, .22, 58, 4), lens(-7.3, 5.6, 2.6, .18, 12, 3)], 'E': [lens(7.0, 27.2, 4.6, .2, 50, 4)], 'S': [], 'N': []}
    cuts = {s: crumple[s] + [foot_[0 if s in 'EW' else 1]] for s in 'EWSN'}
    art = {'W': big(1), 'E': big(-1), 'S': small(1), 'N': small(0)}
    cbox(m, 0, 0, 0, 2 * hx_, h, 2 * hz_, A[1], .4, A[0], {s: art[s] + [hole(b) for b in cuts[s]] for s in art}, skip='BT',
         lines={'W': Lw, 'E': Lw, 'S': grid(-3.5, 3.5, 2, .4, h - .4, 6), 'N': grid(-3.5, 3.5, 2, .4, h - .4, 6)}, low=B[2])
    F_ = {'W': skin('W', -hx_, 0, 0), 'E': skin('E', hx_, 0, 0), 'S': skin('S', 0, 0, hz_), 'N': skin('N', 0, 0, -hz_)}
    for s in cuts:
        for b in cuts[s]:
            vee(m, F_[s], b, .1, B[3] if b is cuts[s][-1] else mix(B[1], B[2], .6) if s == 'W' else A[2])
    relief(F_['W'], 1), relief(F_['E'], -1)
    for s in 'SN':   # the long glue flap beside one edge, the colours run on across it. It ends on the flat side (3.45): past that the corner slants away
        o = [(2.72, .5), (3.42, .5), (3.42, h - .5), (2.72, h - 1.3)]
        steps(m, F_[s], o, [(0, 0), (0, .05), (.05, .1)], [A[3], A[0]], mix(A[1], A[0], .25), small(0)[:2])
    # the inner bag and four open flaps
    m.rbox(0, h - 1.2, 0, 6.6, 2.6, 16.4, E[2], .5, 1, .5, E[0], E[1], foot=False)
    for s in (-1, 1):
        f = Mesh()
        cbox(f, 0, 0, 0, .3, 2.9, 17.0, A[2] if s > 0 else A[2], .1, A[0], {'E' if s > 0 else 'W': [(rect(-9, -.5, 9, 4), A[1])]}, skip='')
        m.join(f, lambda p, s=s: rot((p[0] + s * 3.45, p[1] + h - .5, p[2]), 0, 0, 9 * s, (s * 3.45, h - .5, 0)))
        f = Mesh()
        cbox(f, 0, 0, 0, 6.4, 2.5, .3, A[2], .1, A[0], {'S' if s > 0 else 'N': [(rect(-9, -.5, 9, 4), A[1])]}, skip='')
        m.join(f, lambda p, s=s: rot((p[0], p[1] + h - .5, p[2] + s * 8.45), -7 * s, 0, 0, (0, h - .5, s * 8.45)))
    return m


def bowl_stack():
    """15 across, 10 tall: four breakfast bowls, one in the other. One closed skin: steep walls, thick lips with a turned groove, a dark gap under
    every lip, petals pressed round the third bowl, and one chip where somebody was careless."""
    m = Mesh()
    n = 32
    wall = lambda v: 7.0 + .42 * min(1, max(0, (v - 1.0) / 3.0)) ** .8
    m.lathe([(6.4, 0), (6.8, .22), (6.8, .62), (6.62, .74), (6.72, .9), (7.0, 1.0)], None, n, cols=[E[3], E[2], E[3], E[3], E[1]])
    wave = [(TAU * i / 72, 2.35 + .42 * math.sin(i * TAU / 6)) for i in range(73)]
    polys = [(rect(0, 1.0, TAU, 4.05), E[0]), (wave + [(TAU, 0), (0, 0)], B[1]), ([(u, v + .22) for u, v in wave] + wave[::-1], B[0]), (rect(0, 1.0, TAU, 1.2), B[2])]
    for i in range(12):
        u = TAU * (i + .27) / 12
        polys += [(circle(u, 3.45 if i % 2 else 3.2, .062, 14, .4), A[1] if i % 2 else T[1])]
    round_wrap(m, wall, polys, n, 2, bands=(3.1,))
    dark = lambda c, t: mix(c, E[3], t)

    def lip(y, c, turned):
        if not turned:
            return [(7.42, y), (7.5, y + .12), (7.5, y + .5), (7.36, y + .64)], [dark(c, .3), c, mix(c, (1, 1, 1), .5)]
        return [(7.42, y), (7.5, y + .1), (7.5, y + .22), (7.42, y + .27), (7.5, y + .33), (7.5, y + .5), (7.36, y + .64)], [dark(c, .3), c, B[2], B[1], c, mix(c, (1, 1, 1), .5)]
    prof, cols = lip(4.05, E[0], True)
    y = prof[-1][1]
    walls = []
    for c, w, tr in ((T[1], T[0], False), (E[1], B[1], False), (B[1], B[0], True)):
        walls.append((y + .16, y + .98))
        prof += [(7.06, y - .02), (7.06, y + .1), (7.24, y + .16), (7.34, y + .62), (7.38, y + .98)]
        cols += [mix(c, G[2], .55), mix(c, G[2], .55), w, c, c]
        p, k = lip(y + .98, E[0], tr)
        prof += p
        cols += [c] + k
        y = prof[-1][1]
    k = (10.0 - 4.05) / (y - 4.05)
    m.lathe([(r, 4.05 + (v - 4.05) * k) for r, v in prof], None, n, cols=cols)
    v0, v1 = (4.05 + (v - 4.05) * k for v in walls[1])
    f = lambda u, v, h=0.0: ((7.26 + .1 * (v - v0) / (v1 - v0) + h) * math.cos(u), v, -(7.26 + .1 * (v - v0) / (v1 - v0) + h) * math.sin(u))
    for i in range(24):   # petals round the third bowl, none where it touches the wall
        u = TAU * (i + .5) / 24
        if math.cos(u) < .9:
            q = .085 if i % 2 else -.085
            vee(m, f, [[(u + s * .075 * math.sin(math.pi * t) + q * (t - .5), v0 + .12 + (v1 - v0 - .2) * t) for t in (0, .3, .65, 1)] for s in (1, -1)], -.1, T[1] if i % 2 else B[1], .04)
    m.lathe([(7.36, 10.0), (6.95, 9.9), (6.4, 9.0), (5.2, 8.0), (3.0, 7.5), (.01, 7.4)], None, n, cols=[E[0], E[1], E[1], E[2], E[2]])
    # the chip: a bite out of the top lip that shows the bare clay
    a = TAU * 10 / 32   # toward pad 3
    hit = set()
    for i, (x, v, z) in enumerate(m.V):
        q = math.hypot(x, z)
        d = abs(math.remainder(math.atan2(-z, x) - a, TAU))
        if q > 7.2 and v > 9.45 and d < .25:
            deep = 1 - d / .3
            m.V[i] = (x * (1 - .045 * deep), v - .42 * deep * (v > 9.7), z * (1 - .045 * deep))
            hit.add(i)
    clay = mix(D[0], P[2], .4)
    m.C = [[clay] * len(q) if sum(i in hit for i in q) >= 3 or (sum(i in hit for i in q) == 2 and all(m.V[i][1] > 9.4 for i in q)) else c for q, c in zip(m.F, m.C)]
    m.V = [(min(x, 7.17), v, z) for x, v, z in m.V]   # its box touches the wall: flat against the tiles there, full everywhere else
    return m


def salt_shaker():
    """9 across, 10 tall: glazed clay with raised lozenges, a knurled screw cap, seven real holes."""
    m = Mesh()
    n = 28
    body = lambda v: 4.44 if v < 5.6 else 4.44 - .2 * ((v - 5.6) / 1.4) ** 1.6
    m.lathe([(4.0, 0), (4.32, .2), (4.32, .5), (4.5, .75), (4.5, 1.85), (4.44, 2.0)], None, n, cols=[B[3], B[2], B[2], B[1], B[0]])
    polys = [(rect(0, 2.0, TAU, 7.0), E[0])] + [(circle(TAU * (i + 1) / 10, 4.2, .058, 10, .26), B[1]) for i in range(10)]
    round_wrap(m, body, polys, n, 4, bands=(5.6, 6.35))
    m.V = [(min(x, 4.11), y, z) for x, y, z in m.V]   # the side pressed on the wall: under the rings that go round it
    flat = lambda *y: lambda p: (min(p[0], 4.08), *p[1:]) if any(abs(p[1] - v) < .01 for v in y) else p   # on that side these edges of a ring lie behind its neighbour, or you see through
    m.lathe([(4.3, 5.98), (4.49, 6.12), (4.49, 6.3), (4.2, 6.46)], None, n, cols=[B[1], B[1], B[0]], xf=flat(5.98, 6.46))
    f = lambda u, v, h=0.0: ((4.44 + h) * math.cos(u), v, -(4.44 + h) * math.sin(u))
    n0 = len(m.F)
    for i in range(10):
        u, c = TAU * (i + .5) / 10, (T if i % 2 else A)
        steps(m, f, [(u - .18, 4.2), (u, 3.05), (u + .18, 4.2), (u, 5.35)], [(0, 0), (.02, .075)], [c[2] if c is A else T[2]], c[1], (), [((TAU * k / n, 0), (TAU * k / n, 9)) for k in range(1, n) if abs(TAU * k / n - u) < .17])
    m.thin(n0)   # they stand out by a hair: painted shade beside them lay on the wall as wedges
    # the cap: a rolled skirt, 30 ribs to grip, a dome
    m.lathe([(4.2, 6.98), (4.46, 7.08), (4.46, 7.26), (4.3, 7.35)], None, n, cols=[S[3], S[1], S[0]], xf=flat(6.98))
    k = 30
    rib = lambda y, q0, q1: [((q0 if i % 2 else q1) * math.cos(math.pi * i / k), y, -(q0 if i % 2 else q1) * math.sin(math.pi * i / k)) for i in range(2 * k)]
    m.loft([[flat(7.26)(p) for p in rib(7.26, 4.24, 4.24)], rib(7.45, 4.32, 4.5), rib(8.06, 4.32, 4.5), rib(8.2, 4.32, 4.36)], [S[2], [S[1] if i % 2 else S[2] for i in range(2 * k)], S[0]], False)
    m.lathe([(4.28, 8.14), (4.46, 8.3), (4.44, 8.5), (4.08, 9.32), (3.05, 9.79)], None, n, cols=[S[0], S[1], S[1], S[0]], xf=flat(8.14))
    top = lambda u, v, h=0.0: (u, 9.79 + .21 * (1 - math.hypot(u, v) / 3.05) + h, -v)
    pores = [circle(1.9 * math.cos(TAU * i / 6), 1.9 * math.sin(TAU * i / 6), .36, 8) for i in range(6)] + [circle(0, 0, .36, 8)]
    m.wrap([(circle(0, 0, 3.05, n), S[0])] + [(o, None) for o in pores], top)
    for o in pores:
        steps(m, top, o, [(0, 0), (.08, -.28)], [S[3]], G[3])
    m.V = [(min(x, 4.17), y, z) for x, y, z in m.V]   # as the bowls: flat against the wall tiles
    return m


def jam_jar():
    """9 across, 10 tall: apricot jam in a thick glass, a clear band over it, a checked cloth tied on with string."""
    m = Mesh()
    n = 28
    glass, shine = mix(F[1], T[0], .35), mix(F[0], T[0], .12)
    m.lathe([(3.7, 0), (4.22, .12), (4.42, .42), (4.42, .8), (4.26, 1.0), (4.36, 1.2)], None, n, cols=[T[1], glass, shine, mix(glass, T[1], .4), glass])
    wall = lambda v: 4.36 if v < 6.2 else 4.36 - .3 * ((v - 6.2) / 1.0) ** 1.5
    jam, deep, pale = mix(A[2], A[1], .35), A[2], mix(A[1], A[0], .2)
    polys = [(rect(0, 1.2, TAU, 7.2), glass), (rect(0, 1.2, TAU, 5.95), jam), (rect(0, 1.2, TAU, 1.5), pale)]
    for u, v, q, a in ((3.05, 4.85, .19, 1.3), (2.74, 3.75, .15, -1.1), (3.1, 2.35, .16, .35), (5.7, 4.7, .17, -1.2), (6.08, 3.3, .19, 1.2), (5.75, 2.15, .13, .3)):   # no level pair, none curved side down: that is a face
        q_ = [(u + q * (c * math.cos(a) - d * math.sin(a)), v + 4.3 * q * (c * math.sin(a) + d * math.cos(a))) for c, d in ((math.cos(TAU * k / 16), math.sin(TAU * k / 16) - .4) for k in range(9))]
        polys += [(q_, deep), ([(u + (x - u) * .76, v + .05 + (y - v) * .76) for x, y in q_], mix(pale, jam, .3))]   # halves of fruit against the glass, in the two gaps between the labels
    line = lambda h, k: [(TAU * i / 24, h + k * math.sin(i * TAU / 6)) for i in range(25)]
    polys += [(line(6.1, .05) + line(5.8, .05)[::-1], mix(A[0], A[1], .5)), (line(5.8, .05) + line(5.66, .05)[::-1], deep)]   # the jam climbs a hair up the glass
    for u in (.2, 3.35):   # light on the glass: a broad pane and a thin one beside it
        polys += [(rrect(u, 1.75, u + .2, 6.75, .09, 2), lambda c: mix(c, A[0] if c[0] > c[2] + .1 else (1, 1, 1), .55)), (rrect(u + .27, 1.75, u + .33, 6.75, .03, 1), lambda c: mix(c, A[0] if c[0] > c[2] + .1 else (1, 1, 1), .4))]
    f = lambda u, v, h=0.0: ((wall(v) + h) * math.cos(u), v, -(wall(v) + h) * math.sin(u))
    round_wrap(m, wall, polys, n, 2, bands=(6.2, 6.7))
    # two paper labels, .07 thick, one corner come loose and curled
    for u0 in (1.45, 4.6):
        lab = [(u0 - .95 + 1.9 * i / 14, 1.7 + .09 * math.sin(i * 1.8)) for i in range(15)] + [(u0 + .95 - 1.9 * i / 14, 5.55 + .09 * math.sin(i * 1.8)) for i in range(15)]
        o = [p for p in lab if not (p[0] > u0 + .6 and p[1] < 2.6)]
        k = next(i for i, p in enumerate(o) if p[1] > 5)
        o = o[:k] + [(u0 + .56, 1.72), (u0 + .95, 3.0)] + o[k:]
        pic = [([(u0 + (x - u0) * .93, 3.62 + (y - 3.62) * .84) for x, y in o], T[0])]
        for x0, y0, s_, c in ((0, 3.4, 1.35, fruit()), (-.56, 3.0, .72, fruit(A[2], A[1], A[3])), (.56, 3.7, .72, fruit(A[2], A[1], A[3]))):
            pic += [([(u0 + x0 + x * s_ * 1.1 / 4.4, y0 + y * s_) for x, y in p], c_) for p, c_ in smoother(c, 1.4)]
        L = [((TAU * i / n, 0), (TAU * i / n, 9)) for i in range(1, n) if abs(TAU * i / n - u0) < .95]
        steps(m, f, o, [(0, 0), (0, .06), (.02, .085)], [mix(E[3], A[3], .3), E[0]], E[0], pic, L)
        a, b = (u0 + .56, 1.72), (u0 + .95, 3.0)
        bent = lambda k: [f(a[0] + (b[0] - a[0]) * w + .23 * t * (1 - .5 * w), a[1] + (b[1] - a[1]) * w - .62 * t * w - .1 * t, .085 + h + k) for t, h in ((0, 0), (.4, .03), (.75, .1), (1, .2)) for w in (0, .5, 1)]
        q4 = [(3 * j + i, 3 * j + i + 1, 3 * j + i + 4, 3 * j + i + 3) for j in range(3) for i in range(2)]
        m.add(bent(-.05), q4, E[2], True)
        m.add(bent(0), [q[::-1] for q in q4], [E[0], E[0], E[1], E[1], E[2], E[2]], True)
    # the cloth: a checked top with the lid's edge under it, two turns of string, and a skirt in 32 folds with a hem
    k = 32
    ck = lambda i, j: (T[0] if (i // 2 + j) % 2 else E[0]) if (i // 2) % 2 or j % 2 else T[1]
    cap = [[(q * math.cos(TAU * i / k), y, -q * math.sin(TAU * i / k)) for i in range(k)] for q, y in ((4.06, 7.6), (4.3, 7.98), (4.32, 8.75), (4.1, 9.4), (3.6, 9.78), (2.2, 9.93), (.0, 10))]
    m.loft(cap, [[ck(i, j) for i in range(k)] for j in (0, 0, 1, 2, 3, 4)], True)
    ring_ = lambda q, y, w, d: [((q + (w if i % 2 else -w)) * math.cos(TAU * i / (2 * k)), y + (d if i % 2 else 0) + .1 * math.sin(i * .59), -(q + (w if i % 2 else -w)) * math.sin(TAU * i / (2 * k))) for i in range(2 * k)]
    sk = [ring_(4.34, 6.52, .11, -.1), ring_(4.36, 6.7, .1, -.08), ring_(4.3, 7.15, .08, 0), ring_(4.08, 7.58, .03, 0)]
    dim = lambda c, i: c if i % 2 else mix(c, T[2], .16)
    m.loft([ring_(4.2, 6.62, .09, -.1)] + sk, [[T[2]] * 2 * k, [dim(T[1], i) for i in range(2 * k)]] + [[dim(ck(i // 2, j), i) for i in range(2 * k)] for j in (1, 0)], True)
    twist = lambda a: [A[1] if (i + a) % 2 else A[2] for i in range(24)]
    m.lathe([(4.0, 7.36), (4.24, 7.48), (4.13, 7.62), (4.24, 7.74), (4.0, 7.86)], None, 24, cols=[twist(0), twist(1), twist(0), twist(1)])
    # the bow, on the side pad 2 looks at
    c0 = math.pi / 2 - .25
    b = lambda u, v, h: ((4.3 + h) * math.cos(c0 + u), v, -(4.3 + h) * math.sin(c0 + u))
    for sg in (-1, 1):
        m.tube([b(sg * u, v, h) for u, v, h in ((0, 7.6, .02), (.09, 7.86, .1), (.22, 7.9, .12), (.29, 7.62, .13), (.22, 7.34, .12), (.09, 7.4, .1), (0, 7.6, .02))], .085, A[1], 5, False)
        m.tube([b(sg * u, v, h) for u, v, h in ((0, 7.55, .02), (.07, 7.1, .1), (.12 + .05 * (sg > 0), 6.6, .12), (.1 + .1 * (sg > 0), 6.05, .13))], .08, A[2], 5)
    m.ball(b(0, 7.6, .08), .2, A[1], 1, scale=(1, .9, .8), cols=(A[0], A[1], A[2]))
    return m


# ---- low cover ---------------------------------------------------------------------------------------------------------------
def foam(m, L, cut):
    """Soap foam: (x, y, z, radius) each. Pale aqua bubbles, white on top, each with one small glint, so they never read as stones in the shade."""
    lo, top = mix(F[1], T[0], .42), mix(F[0], T[0], .08)
    for x, y, z, q in L:
        t = Mesh().ball((x, y, z), q, F[0], 2 if q > .45 else 1, smooth=2, scale=(1, .94, 1), cut=cut)
        for k, f in enumerate(t.F):
            row = []
            for v in f:
                a, b, c = (t.V[v][0] - x) / q, (t.V[v][1] - y) / q, (t.V[v][2] - z) / q
                g = a * -.42 + b * .75 + c * .5
                row.append((1., 1., 1.) if g > .9 else mix(lo, top, max(0.0, min(1.0, .5 + .6 * b))))
            t.C[k] = row
        m.join(t)
    return m


def sponge():
    """11 x 2.5 x 7: a washing-up sponge, soft side up, full of open holes, glued on its thin green scouring pad, with a heap of foam."""
    m = Mesh()
    r = rng(21)
    body, hi, lo, deep = mix(A[0], A[1], .8), mix(A[0], A[1], .25), A[1], A[2]   # apricot, not cream: a cream block with holes is cheese

    def spots(w, h0, h1, k, qs):
        out = []
        while len(out) < k:
            q = r.uniform(*qs)
            x, y = r.uniform(-w / 2 + q + .4, w / 2 - q - .4), r.uniform(h0 + q, h1 - q)
            if all(math.hypot(x - a, y - b) > q + c + .12 for a, b, c in out):
                out.append((x, y, q))
        return out
    y0, h = .72, 1.78
    art, wells, sunk = {}, spots(10.6, -3.3, 3.3, 23, (.24, .72)), {}
    for s in 'SNEW':   # holes in the sides: the big ones are open, the small ones only a shade
        w = 10.8 if s in 'SN' else 6.8
        L = spots(w, .24, h - .32, 13 if s in 'SN' else 8, (.1, .42))
        sunk[s] = [circle(x, y, q, 9, q * r.uniform(.72, .9), r.uniform(0, 1)) for x, y, q in L if q > .22]
        art[s] = [(circle(x, y, q, 7, q * .85), lo) for x, y, q in L if q <= .22] + [(o, None) for o in sunk[s]]
    art['T'] = [(circle(x, y, q * 1.12, 12), lo) for x, y, q in wells] + [(circle(x, y, q, 12), None) for x, y, q in wells]
    cbox(m, 0, y0, 0, 10.9, h, 6.9, body, .34, hi, art, skip='B', low=lo, lines={'T': grid(-5.1, 5.1, 4, -3.1, 3.1, 3)})
    for x, y, q in wells:   # real holes: the pores are cut into the top
        d = min(.62, q * 1.1)
        m.lathe([(q, h + y0), (q * .72, h + y0 - d), (.01, h + y0 - d)], None, 12, cx=x, cz=-y, cols=[deep, A[3]])
    for s, o in (('S', (0, y0, 3.45)), ('N', (0, y0, -3.45)), ('E', (5.45, y0, 0)), ('W', (-5.45, y0, 0))):
        for c in sunk[s]:
            pit(m, skin(s, *o), c, .32, deep, A[3])

    def edge(q, dx, dz, k):
        """a ragged line round the block, k studs from corner to corner"""
        e = []
        for (a0, b0), (a1, b1) in zip(((-dx, -dz), (dx, -dz), (dx, dz), (-dx, dz)), ((dx, -dz), (dx, dz), (-dx, dz), (-dx, -dz))):
            c = round(math.dist((a0, b0), (a1, b1)) / k)
            for i in range(c):
                j = r.uniform(-q, q) * (1 if i % 2 else -.6)
                e.append((a0 + (a1 - a0) * i / c + (j if a0 == a1 else 0), b0 + (b1 - b0) * i / c + (j if b0 == b1 else 0)))
        return [(max(-5.5, min(5.5, x)), max(-3.5, min(3.5, z))) for x, z in e]
    # the scouring pad: thin, dark green, its edge all loose fibres
    e = edge(.13, 5.36, 3.36, .62)
    e = e if area2(e) < 0 else e[::-1]
    hair = lambda a: [r.choice((T[2], T[2], mix(T[2], T[1], .45), mix(T[2], T[3], .5))) for i in range(len(e))]
    lift = [r.uniform(-.09, .09) for _ in e]
    m.loft([[(x * .985, 0, z * .985) for x, z in e], [(x, .22 + k, z) for (x, z), k in zip(e, lift)], [(x * .985, .5 + k * .6, z * .985) for (x, z), k in zip(e[1:] + e[:1], lift[2:] + lift[:2])], [(x * .96, .62, z * .96) for x, z in e[1:] + e[:1]]], [T[3], hair(0), T[1]], False)
    # the glue between the two, squeezed out here and there
    g = edge(.04, 5.36, 3.36, 1.5)
    g = g if area2(g) < 0 else g[::-1]
    m.loft([[(x * .95, .58, z * .95) for x, z in g], [(x * .985, .68, z * .985) for x, z in g], [(x * .97, .8, z * .97) for x, z in g]], [T[2], T[1]], True)
    # foam: one heap on the corner and a run of it down the side
    for x, y, z, q in ((-4.0, 2.45, -2.2, .95), (-2.75, 2.42, -2.55, .72), (-4.55, 2.4, -1.1, .66), (-3.2, 2.42, -1.35, .6), (-1.75, 2.4, -2.8, .44), (4.4, 2.42, 2.55, .5), (3.75, 2.4, 2.85, .34)):
        foam(m, [(x, y, z, q)], 2.3)
    return m


def butter():
    """10 x 3.5 x 7: butter in half-open foil on a dish. Scored where the slices go, one slice cut and leaning, a curl scraped off the top."""
    m = Mesh()
    r = rng(2)
    # the dish: foot ring, a rim that turns up, a blue line in the well
    dish = lambda d, y: [(x, y, -z) for x, z in rrect(-5 + d, -3.5 + d, 5 - d, 3.5 - d, max(.4, 2.0 - d), 4)]
    m.loft([dish(d, y) for d, y in ((1.15, 0), (1.15, .16), (.5, .3), (.06, .56), (0, .7), (.1, .8), (.34, .76), (.7, .5))], [E[3], E[2], E[2], E[1], E[0], E[0], E[1]], True)
    well = lambda d: [(x, -z) for x, _, z in dish(d, 0)]
    m.sheet([(well(.7), E[1]), (well(.8), B[1]), (well(1.0), E[1])], (0, .5, 0), (1, 0, 0), (0, 0, -1))
    # the block, scored for four slices
    y0, h, zz = .5, 2.74, 2.75
    x0, x1 = -1.8, 4.1
    marks = (.75, 1.75, 2.75)
    cx = (x0 + x1) / 2
    top_ = [slit(x - cx, -2.4, x - cx, 2.4, .2) for x in marks]
    scoop = lens(-.55 - cx + .3, -.9, 1.5, .7, 78, 5)
    sides = {s: [lens((x - cx) * (1 if s == 'S' else -1), 1.72 + .1 * (x % 1), 1.3, .2, 90, 3) for x in marks] for s in 'SN'}
    faint = [(q, P[1]) for y in (.75, 1.45) for q in stroke([(-3, y), (3, y + .1)], .16)]
    cbox(m, cx, y0, 0, x1 - x0, h, 2 * zz, P[2], .3, P[1], {'T': [hole(b) for b in top_ + [scoop]], **{s: faint + [hole(b) for b in sides[s]] for s in 'SN'}}, skip='BW')
    f = skin('T', cx, y0 + h, 0)
    for b in top_:
        vee(m, f, b, .16, P[3])
    vee(m, f, scoop, .2, mix(P[1], P[2], .4))
    for s in 'SN':
        for b in sides[s]:
            vee(m, skin(s, cx, y0, zz if s == 'S' else -zz), b, .14, P[3])
    # the cut slice: the wire left a fine ripple on it, and it sits in what has melted
    s = Mesh()
    rip = [lens(u, v, l, .17, a, 5) for u, v, l, a in ((-.9, 2.05, 2.7, 9), (1.1, 1.6, 2.2, 6), (-.4, .95, 3.4, 8))]
    cbox(s, 0, 0, 0, .62, 2.72, 5.3, P[2], .16, P[1], {'E': [hole(b) for b in rip]}, skip='B')
    for b in rip:
        vee(s, skin('E', .31, 0, 0), b, .06, mix(P[2], P[3], .5))
    m.join(s, lambda p: rot((p[0] + 4.55, p[1] + .5, p[2] + .06), 0, 0, 6, (4.55, .5, 0)))
    m.slab([(max(-4.2, min(4.45, x + 3.0)), z) for x, z in wobble(0, 0, 1.6, r, 18, .14, 2.95)], .5, .12, P[0], P[2], .05, P[1])
    # the foil: a pleated sleeve on the other half, a printed stripe round it, its torn end flared open
    n = 26
    cs = [(-3.0, .5), (-3.0, 3.1), (-2.75, 3.36), (2.75, 3.36), (3.0, 3.1), (3.0, .5)]   # (z, y) from the north foot over the top to the south foot
    S_ = [0.0]
    for a, b in zip(cs, cs[1:]):
        S_.append(S_[-1] + math.dist(a, b))

    def at_(t):
        s_ = t * S_[-1]
        i = min(sum(1 for q in S_ if q <= s_) - 1, len(cs) - 2)
        k = (s_ - S_[i]) / (S_[i + 1] - S_[i])
        return [cs[i][q] + (cs[i + 1][q] - cs[i][q]) * k for q in (0, 1)]

    def ring_(x, k, j, tear=0.0):
        out = []
        for i in range(n + 1):
            z, y = at_(i / n)
            w = (j if i % 2 else -j) * (0 if i in (0, n) else 1)
            out.append((x + (tear * r.uniform(.2, 1) * (1 if i % 2 else -1)), max(.5, min(3.5, .5 + (y - .5) * (k + w * .3))), max(-3.4, min(3.4, z * (k + w * .33)))))
        return out
    st = [ring_(-4.62, .84, .02), ring_(-4.35, .97, .06), ring_(-3.3, 1.0, .1), ring_(-2.7, .99, .06), ring_(-1.75, .99, .06), ring_(-1.3, 1.0, .1), ring_(-.3, .985, .05), ring_(.38, 1.03, .1, .42)]
    tone = lambda: [r.choice((S[0], S[0], mix(S[0], S[1], .5), S[1])) for _ in range(n + 1)]
    t = Mesh().loft(st, [tone(), tone(), tone(), [B[1] if i % 2 else mix(B[1], B[0], .4) for i in range(n + 1)], tone(), tone(), tone()], False, closed=False)
    m.join(t.flip() if t.volume() < 0 else t)
    lip_ = [(x - .02, y - .03, z * .99) for x, y, z in st[-1]]
    back = ring_(-.25, .95, 0)
    t = Mesh().loft([lip_, back], S[2], False, closed=False)
    m.join(t)
    # its closed end is folded like a parcel: two ears in, one flap down over them
    f = skin('W', -4.62, .5, 0)
    end = [(z * .84, (y - .5) * .84) for z, y in cs]
    m.sheet([(end, S[1])], (-4.62, .5, 0), (0, 0, 1), (0, 1, 0))
    for sg in (-1, 1):
        steps(m, f, [(sg * 2.45, .08), (sg * 2.45, 2.25), (sg * .5, 1.1)], [(0, 0), (.05, .08)], [S[3]], mix(S[0], S[1], .6))
    steps(m, f, [(-2.3, 2.36), (2.3, 2.36), (.9, .55), (-.9, .55)], [(0, .06), (.05, .16)], [S[2]], S[0], [(circle(0, 1.55, .42, 16), B[1])])
    return m


def tuna_tin():
    """8.5 across, 3.5 tall."""
    m = Mesh()
    n = 30
    r = 4.12
    m.lathe([(3.95, 0), (4.25, .18), (4.25, .5), (r, .62)], None, n, cols=[S[2], S[1], S[3]])
    wave = [(TAU * i / 48, 1.45 + .2 * math.sin(i * TAU / 8)) for i in range(49)]
    polys = [(rect(0, .62, TAU, 2.88), T[0]), (wave + [(TAU, .5), (0, .5)], B[1])] + round_pics(6, r, 2.05, .62, fish(E[0], E[1]))
    round_wrap(m, lambda v: r, polys, n, 1)
    m.lathe([(r, 2.88), (4.25, 3.0), (4.25, 3.32), (4.05, 3.5), (3.8, 3.5), (3.7, 3.22), (3.0, 3.22), (2.9, 3.32), (2.3, 3.32), (2.2, 3.22), (.01, 3.22)], None, n,
            cols=[S[3], S[1], S[0], S[0], S[2], S[1], S[0], S[1], S[2], S[1]])
    for p in ring(0, 0, .95, .5, 14):
        m.slab([(1.7 + x, z) for x, z in p], 3.24, .16, S[0], S[2])
    m.rbox(.55, 3.22, 0, 1.5, .24, .7, S[2], .2, 1, .06, S[1])
    m.lathe([(.32, 3.2), (.32, 3.5), (.01, 3.5)], S[1], 8)
    return m


def cookies():
    """7 across, 3.5 tall: four cookies."""
    m = Mesh()
    r = rng(14)
    n = 22
    for i in range(4):
        y = .875 * i
        cx, cz = (.1, -.05, .12, -.08)[i], (.06, .1, -.08, .02)[i]
        w = [r.uniform(-.09, .05) for _ in range(n)]
        base = (D[2], D[1], D[2], D[1])[i]

        def rg(q, h):
            return [(cx + (q + w[k]) * math.cos(TAU * k / n), y + h, cz - (q + w[k]) * math.sin(TAU * k / n)) for k in range(n)]
        m.loft([rg(3.05, .02), rg(3.36, .2), rg(3.38, .5), rg(3.1, .8), rg(2.6, .87)], [D[3], base, base, D[1]], True, (None, None if i == 3 else D[1]))
        for k in range(7):
            a = TAU * (k + r.uniform(-.25, .25)) / 7 + i
            m.ball((cx + 3.26 * math.cos(a), y + .5, cz + 3.26 * math.sin(a)), .3, C[2], 0, scale=(.7, .8, .7))
    m.lathe([(2.95, .3), (2.95, 3.0)], D[3], 14)   # no light between two cookies
    m.V = [(x, y_ * .97, z) for x, y_, z in m.V]
    y = 3.3952
    polys = [([(p[0], -p[2]) for p in rg(2.6, 0)], D[1])]
    for _ in range(7):
        polys.append((wobble(r.uniform(-1.8, 1.8), r.uniform(-1.8, 1.8), r.uniform(.25, .5), r, 8), D[2]))
    m.sheet(polys, (0, y - .005, 0), (1, 0, 0), (0, 0, -1))
    for x, z, q in ((0, .9, .42), (1.5, -.8, .4), (-1.4, -1.0, .45), (-1.3, 1.5, .36), (1.4, 1.5, .4), (.2, -1.9, .36), (-2.2, .2, .34), (2.3, .5, .3)):
        m.slab(turn([(-q, -.5 * q), (-.2 * q, -q), (.9 * q, -.6 * q), (q, .4 * q), (.1 * q, q), (-.8 * q, .7 * q)], 90 * x, x, z), 3.38, .11, C[1], C[2], .04, C[0])
    return m


def rolling_pin():
    """26 x 3.5 x 3.5, long along x: a barrel with its grain, flour on it, turned handles on steel pins."""
    m = Mesh()
    n = 20
    r = rng(6)
    polys = [(rect(0, -9.4, TAU, 9.4), D[1])]
    for i in range(13):   # long grain
        u, l = r.uniform(.1, TAU - .1), r.uniform(4, 10)
        v = r.uniform(-9.2 + l / 2, 9.2 - l / 2)
        polys.append((leaf(u, v, l, r.uniform(.05, .13), 90 + r.uniform(-.6, .6), 4), mix(D[1], D[2], .75) if i % 3 else mix(D[1], D[0], .6)))
    for u, v in ((.7, -5.2), (TAU - .9, 3.6)):
        for k in (0, 1, 2):   # arches of the grain, open at one end: a closed knot is an eye
            polys.append((ribbon([(u + t * (.11 + .1 * k), v + (1.5 + .75 * k) * (1 - 2 * t * t)) for t in (-1, -.7, -.35, 0, .35, .7, 1)], .05), mix(D[1], D[2], .65)))
    for u, v, q in ((.35, -2.4, 1.0), (TAU - .45, 5.6, .8), (.2, 7.2, .6), (TAU - .5, -7.0, .7)):   # flour, rubbed thin at its ends
        polys.append((wobble(u, v, .4 * q, r, 13, .16, 1.7 * q), mix(D[0], P[1], .35)))
        for k in (-1, 1):
            polys.append((wobble(u + .1 * k * q, v + .55 * k * q, .2 * q, r, 10, .2, .8 * q), mix(P[1], D[0], .3)))
    L = [((TAU * i / n, -9.4), (TAU * i / n, 9.4)) for i in range(1, n)]
    m.wrap(polys, lambda u, v: (v, 1.75 + 1.745 * math.cos(u), -1.745 * math.sin(u)), L)
    if m.volume() < 0:
        m.flip()
    for s in (-1, 1):
        # rounded barrel end, steel washer, handle with two turned grooves, a wooden plug let into its end
        p = [(1.745, 9.4), (1.6, 9.64), (1.2, 9.7), (1.2, 9.9), (1.55, 10.0), (1.7, 10.4), (1.68, 10.68), (1.56, 10.78), (1.7, 10.9), (1.74, 11.5), (1.68, 12.02), (1.56, 12.12), (1.66, 12.24), (1.4, 12.78), (.8, 12.98), (.74, 12.84), (.01, 12.84)]
        c = [D[0], D[2], S[3], S[0], B[1], B[1], B[3], B[0], B[1], B[1], B[3], B[0], B[1], B[0], B[3], D[1]]
        q = lambda p_, s=s: (s * p_[1], 1.75 + p_[0], p_[2])
        t = Mesh().lathe(p, None, 18, xf=q, cols=c)
        if t.volume() < 0:
            t.flip()
        m.join(t)
        f = lambda u, v, h=0.0, s=s: (s * (12.88 + h), 1.75 + v, -s * u)
        for o in (ring(0, 0, .46, .36, 10),):   # rings of the wood in the plug
            for a in o:
                m.wrap([(a, D[2])], f)
    return m


def brownie():
    """10 x 3 x 6: two brownies side by side, a cut between them: cracked shiny top, crumb on the sides, nuts and chips. No icing lines."""
    m = Mesh()
    r = rng(31)
    for k, (cx, yaw) in enumerate(((-2.52, 1.2), (2.52, -1.4))):
        t = Mesh()
        w, d, h = 4.78, 5.86, 2.55 if k == 0 else 2.48

        def crumb(wd):
            out = []
            for _ in range(int(wd * 3)):
                q = r.uniform(.09, .26)
                out.append((wobble(r.uniform(-wd / 2 + .35, wd / 2 - .35), r.uniform(.3, 1.75), q, r, 6, .28), C[2] if r.random() < .62 else C[0]))
            return out + [(wobble(r.uniform(-wd / 2 + .6, wd / 2 - .6), r.uniform(.5, 1.5), .3, r, 6, .25), D[1])] + [(rect(-9, 1.95, 9, 3), mix(C[0], D[2], .35))]
        cbox(t, 0, 0, 0, w, h - .3, d, C[1], .16, C[0], {s: crumb(w if s in 'SN' else d) for s in 'SNEW'}, skip='BT', low=C[2])
        # the crust: a thin paler plate with an uneven edge, cracked like dry ground
        e = []
        for (x0, z0), (x1, z1) in zip(((-1, -1), (1, -1), (1, 1), (-1, 1)), ((1, -1), (1, 1), (-1, 1), (-1, -1))):
            for i in range(5):
                f = i / 5
                e.append(((x0 + (x1 - x0) * f) * w / 2 * r.uniform(.955, 1), (z0 + (z1 - z0) * f) * d / 2 * r.uniform(.965, 1)))
        crust, gap = mix(C[0], D[2], .42), C[1]
        cr = [(-.3, .5), (.9, -1.1)] if k == 0 else [(.4, .9), (-.8, -1.0)]
        polys = []
        for (x, z), arms in zip(cr, ((10, 95, 170, 250, 320), (35, 140, 215, 300))):
            for a in arms:
                q = [(x, z)]
                for i in range(3):
                    b = math.radians(a + r.uniform(-26, 26))
                    q.append((q[-1][0] + .85 * math.cos(b), q[-1][1] + .85 * math.sin(b)))
                polys += [(s, gap) for s in stroke(q, .13)]
        for _ in range(5):
            x, z = r.uniform(-1.8, 1.8), r.uniform(-2.3, 2.3)
            polys.insert(0, (wobble(x, z, r.uniform(.5, .9), r, 9, .2), mix(crust, D[1], .22)))
        t.slab(e, h - .34, .34, crust, C[0], .12, mix(crust, D[1], .4), polys=polys)
        for x, z, a in (((-1.2, -1.5, 20), (1.1, 1.4, 100), (-.9, 1.9, 60)), ((1.2, -1.7, 130), (-1.2, .6, 10), (1.1, 2.0, 70)))[k]:   # half nuts
            for s in (-.24, .24):
                t.ball((x + s * math.cos(math.radians(a)), h, z + s * math.sin(math.radians(a))), .42, D[1], 1, scale=(1, .62, .85), cols=(D[0], D[1], D[2]), cut=h - .05)
        for x, z, a in (((.9, -.6, 10), (-1.6, .4, 50)), ((-.2, -2.2, 30), (.9, .2, 75)))[k]:   # chips
            t.slab(turn(rect(-.3, -.3, .3, .3), a, x, z), h - .02, .3, C[2], C[3], .08, C[1])
        m.join(t, lambda p, cx=cx, yaw=yaw: (lambda q: (max(-5, min(5, q[0] + cx)), q[1], max(-3, min(2.94, q[2]))))(rot(p, 0, yaw, 0)))
    return m


def chopping_board():
    """20 x 2.5 x 14: the whole foreground of pad 3. Seven staves glued side by side: long grain on top and along the sides, end grain on the two
    short ones; a real juice groove, a hand hole, cuts from the knife."""
    m = Mesh()
    r = rng(17)
    ch = .36
    h = 2.5
    staves = []
    z = -7.0
    tones = [mix(D[0], D[1], .8), D[1], mix(D[0], D[1], .5), mix(D[1], D[2], .35), mix(D[0], D[1], .7), D[1], mix(D[1], D[2], .2)]
    joints = ((-3.1, 5.2), (-6.4, 1.5), (3.3, 8.1), (-1.0, 6.6), (-7.3, 2.7), (-4.0, 4.4), (.6, 7.7))
    for i in range(7):
        staves.append((rect(-10, z, 10, z + 2), tones[i]))
        z += 2.0
    top = staves[:]
    for i in range(1, 7):
        top.append((rect(-10, -7 + 2 * i - .05, 10, -7 + 2 * i + .05), D[2]))
    for i in range(7):       # joints and grain
        for x in joints[i]:
            top.append((rect(x - .05, -7 + 2 * i, x + .05, -5 + 2 * i), D[2]))
        for _ in range(4):
            top.append((leaf(r.uniform(-8.5, 8.5), -6 + 2 * i + r.uniform(-.6, .6), r.uniform(2, 4.5), .13, r.uniform(-3, 3), 3), darker(.1)))
    top += [(wobble(-4.6, 1.6, 2.1, r, 16, .2, 1.5), lambda c: mix(c, A[1], .35)), (wobble(-1.2, 2.8, 1.0, r, 12, .2, .8), lambda c: mix(c, A[1], .3))]
    for _ in range(26):   # chopped herbs, thickest by the sprigs
        top.append((leaf(3.4 + r.gauss(0, 1.9), -1.8 + r.gauss(0, 1.8), r.uniform(.35, .7), .24, r.uniform(0, 180), 3), r.choice((T[1], T[2]))))
    for _ in range(7):   # light scratches
        top.append((leaf(r.uniform(-6, 4), r.uniform(-4, 4), r.uniform(1.4, 3.2), .09, r.uniform(60, 120), 3), D[2]))
    cuts = [lens(x, y, l, .2, a, 3) for x, y, l, a in ((-5.6, -2.6, 2.6, 84), (-4.7, -2.9, 2.1, 90), (-3.9, -2.2, 2.9, 81), (-2.6, -3.0, 1.8, 97), (.4, 3.6, 2.4, 72), (1.3, 3.2, 1.9, 78), (4.4, 1.2, 2.2, 104))]
    # the juice groove: the sheet is left out along it
    o_, i_ = rrect(-8.75, -5.75, 6.35, 5.75, 1.2, 4), rrect(-8.15, -5.15, 5.75, 5.15, .75, 4)
    n = len(o_)
    top += [([o_[k], o_[(k + 1) % n], i_[(k + 1) % n], i_[k]], None) for k in range(n)]
    grip = rrect(7.05, -2.6, 8.75, 2.6, .85, 5)   # the hand hole at the east end
    top += [hole(b) for b in cuts] + [(grip, None)]
    f = lambda u, v, k=0.0: (u, h + k, -v)
    at_ = lambda t, k: [f(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t, k) for a, b in zip(o_, i_)]
    m.loft([at_(0, 0), at_(.2, -.14), at_(.75, -.14), at_(1, 0)], [D[2], mix(D[1], D[2], .5), D[2]], True)
    for b in cuts:
        vee(m, f, b, .08, D[2])
    steps(m, f, grip, [(0, 0), (.16, -.1), (.22, -.26), (.24, -1.6)], [D[0], D[1], mix(D[1], D[2], .5)], W[3])
    # the block: outline with round corners, cut edge on top
    o = rrect(-10, -7, 10, 7, 1.8, 5)   # (x, -z), counter-clockwise from above
    q = inset(o, ch)
    m.sheet([(q, D[0])] + top, (0, h, 0), (1, 0, 0), (0, 0, -1))
    n = len(o)
    S_ = [0.0]
    for i in range(n):
        S_.append(S_[-1] + math.dist(o[i], o[(i + 1) % n]))

    def rim(u, v):
        """the side of the board unrolled: u = the way round it, v = height; over h - ch it is the cut edge"""
        i = min(max(sum(1 for a in S_ if a <= u + 1e-9) - 1, 0), n - 1)
        t = (u - S_[i]) / (S_[i + 1] - S_[i])
        k = max(0.0, (v - h + ch) / ch)
        a, b = ([c[0] + (d[0] - c[0]) * k, c[1] + (d[1] - c[1]) * k] for c, d in ((o[i], q[i]), (o[(i + 1) % n], q[(i + 1) % n])))
        return (a[0] + (b[0] - a[0]) * t, v, -(a[1] + (b[1] - a[1]) * t))
    along = {}   # where the straight sides start: u of the corner points that lie on them
    for i in range(n):
        a, b = o[i], o[(i + 1) % n]
        if math.dist(a, b) > 5:
            along['E' if a[0] > 9.9 and b[0] > 9.9 else 'W' if a[0] < -9.9 and b[0] < -9.9 else 'N' if a[1] > 6.9 else 'S'] = (S_[i], a, b)
    end = mix(D[1], D[2], .3)
    side = [(rect(0, .6, S_[-1], h), end)]
    for s, sg in (('E', 1), ('W', -1)):   # end grain: a block per stave, with the arcs of its rings
        u0, a, _ = along[s]
        for i in range(7):
            v0 = max(-5.2, min(5.2, 7 - 2 * i - 2))
            v1 = max(-5.2, min(5.2, 7 - 2 * i))
            c = (tones[i], mix(tones[i], D[2], .3))[i % 2]
            ua, ub = sorted((u0 + sg * (v0 - a[1]), u0 + sg * (v1 - a[1])))
            if i in (0, 6):   # the outer staves run on round the corners
                ua, ub = (ua - 2.8, ub) if (i == 0) == (s == 'W') else (ua, ub + 2.8)
            box = (max(0.0, ua), .6, min(S_[-1], ub), h)
            side.append((rect(*box), mix(c, D[2], .22)))
            mid_, up, half_ = (ua + ub) / 2 + r.uniform(-.6, .6), r.choice((1, -1)), (ub - ua) / 2 + .7
            for k in range(4):   # wide arcs of the tree's rings, closer together toward the bark
                q_ = 2.35 + .52 * k - .03 * k * k + r.uniform(-.05, .05)
                arc = [(mid_ + half_ * t, -1.35 + math.sqrt(max(.04, q_ * q_ - (half_ * t) ** 2 * .7))) for t in (-1, -.66, -.33, 0, .33, .66, 1)]
                arc = ribbon([(x, y if up > 0 else 3.05 - y) for x, y in arc], .08)
                arc = clip(arc, box[0] + .08, .66, box[2] - .08, h - .08)
                if len(arc) > 2:
                    side.append((arc, mix(c, D[2], .7)))
            if i:
                e = u0 + sg * (7 - 2 * i - a[1])
                side.append((rect(e - .06, .6, e + .06, h), D[2]))
    for s, i, sg in (('N', 0, -1), ('S', 6, 1)):   # the long sides: the stave's own grain and joints
        u0, a, b = along[s]
        l = math.dist(a, b)
        side.append((rect(u0 + .9, .6, u0 + l - .9, h), mix(tones[i], D[2], .12)))
        for k in range(8):
            g = r.uniform(3, 7)
            side.append((leaf(r.uniform(u0 + 1.2 + g / 2, u0 + l - 1.2 - g / 2), r.uniform(.9, 1.95), g, r.uniform(.1, .2), r.uniform(-1, 1), 4), mix(D[1], D[2], r.choice((.55, .8)))))
        for x in joints[i]:
            e = u0 + sg * (x - a[0])
            side.append((rect(e - .06, .6, e + .06, h), D[2]))
    side.append((rect(0, h - ch, S_[-1], h), lambda c: mix(c, mix(D[0], E[0], .3), .62)))   # the cut edge catches the light, the staves run on over it
    m.wrap(side, rim, [((a, .6), (a, h)) for a in S_[1:-1]] + [((0, h - ch), (S_[-1], h - ch))])
    m.loft([[(x, .36, -v) for x, v in inset(o, .32)], [(x, .6, -v) for x, v in o]], D[3], True)
    for s in (-1, 1):   # four rubber feet
        for z_ in (-5.35, 5.35):
            m.lathe([(.95, 0), (1.05, .1), (1.05, .45)], None, 14, cx=s * 8.35, cz=z_, cols=[G[3], G[1]])
    # one carrot with its leaves, cut from the thick end: the slices still lie in line behind it
    whole_carrot(m, -3.4, h + .02, .5, 24)
    slice_(m, 2.2, h + .02, -2.15, 1.28, .5)
    slice_(m, 3.7, h + .02, -3.7, 1.22, .45)
    slice_(m, 4.9, h + .02, -1.4, 1.14, .4)
    sprig(m, 3.4, h + .03, 2.6, 30)
    sprig(m, 1.4, h + .03, 4.4, 100, .9)
    return m


def slice_(m, x, y, z, r, h=.45, xf=None):
    """a carrot slice: rind, flesh, and the pale core"""
    c0, c1, c2 = CARROT
    m.lathe([(r * .94, y), (r, y + .1), (r, y + h - .1), (r * .92, y + h)], None, 16, cx=x, cz=z, cols=[c2, c1, c2], xf=xf)
    m.sheet([(circle(0, 0, r * .92, 16), c1), (circle(0, 0, r * .52, 9, a0=.2), c0), (star(0, 0, r * .4, 7, .6), CORE)], (x, y + h, z), (1, 0, 0), (0, 0, -1), xf=xf)


def whole_carrot(m, x, y, z, deg):
    """a carrot halved lengthwise, flat side down (Low art may only stand 1 above the board): a long taper with rings, a thin tail, leaves
    at the thick end. 8 long without the leaves; the tip points along +x, turned by deg."""
    f = lambda p: (lambda q: (x + q[0], y + q[1], z + q[2]))(rot(p, 0, deg, 0))
    t = Mesh()
    c0, c1, c2 = CARROT
    st = [(-3.7, .55, .4), (-3.55, .98, .74), (-3.1, 1.22, .9), (-1.6, 1.2, .9), (.4, .96, .76), (2.2, .64, .54), (3.6, .3, .28), (4.5, .06, .08)]   # along, half width, height
    n = 12
    rings = [[(a, b * math.sin(math.pi * k / n), -w * math.cos(math.pi * k / n)) for k in range(n + 1)] for a, w, b in st]
    t.loft(rings, [c1, c1, c0, c1, c1, c1, c0], True, closed=False)
    if t.volume() < 0:
        t.flip()
    t.add([rings[0][k] for k in range(n + 1)], [tuple(range(n + 1))], c2, False)
    for a, w, b in ((-2.4, 1.22, .91), (-1.0, 1.11, .86), (.7, .92, .74), (1.9, .7, .58)):   # growth rings, never all the way round
        s = .3 if a in (-2.4, .7) else -.3
        t.tube([(a + .02 * k, b * math.sin(math.pi * (.5 + s + .1 * k)), -w * math.cos(math.pi * (.5 + s + .1 * k))) for k in range(-2, 3)], .055, c2, 4)
    m.join(t, f)
    for k, (a, l) in enumerate(((168, 2.4), (186, 2.9), (205, 2.4), (150, 2.0))):   # the leaves
        ca, sa = math.cos(math.radians(a)), math.sin(math.radians(a))
        st_ = Mesh().tube([(-3.5, .4 + .05 * k, .05 * k), (-3.5 + .5 * l * ca, .5 + .06 * k, .5 * l * sa), (-3.5 + l * ca, .3, l * sa)], [.17, .12, .07], T[1], 5)
        for u, sd in ((.45, 1), (.45, -1), (.68, 1), (.68, -1), (.9, 1), (.9, -1), (1.0, 0)):
            px, pz, b = -3.5 + u * l * ca, u * l * sa, math.radians(a + sd * 42)
            q = .95 - .35 * u
            P_ = [(0, 0, 0), (q * .5, .12, q * .34), (q, 0, 0), (q * .5, .12, -q * .34)]
            st_.add([(px + p[0] * math.cos(b) - p[2] * math.sin(b), .42 + .06 * k + p[1], pz + p[0] * math.sin(b) + p[2] * math.cos(b)) for p in P_], [(0, 1, 2), (0, 2, 3)], [T[1], T[2]] if sd >= 0 else [T[2], T[1]], False)
            st_.add([(px + p[0] * math.cos(b) - p[2] * math.sin(b), .42 + .06 * k + p[1], pz + p[0] * math.sin(b) + p[2] * math.cos(b)) for p in P_], [(0, 2, 1), (0, 3, 2)], T[2], False)
        m.join(st_, f)


def sprig(m, x, y, z, deg, s=1.0):
    """a sprig of herb: flat folded leaves"""
    t = Mesh()
    t.tube([(-1.5, .1, 0), (-.3, .16, .1), (.9, .12, 0)], .09, T[2], 5)
    for px, a, l in ((-.7, 48, 1.1), (-.6, -50, 1.05), (.1, 42, 1.15), (.15, -40, 1.15), (.9, 26, 1.1), (.9, -24, 1.1), (1.05, 0, 1.3)):
        c, q = math.cos(math.radians(a)), math.sin(math.radians(a))
        P_ = [(0, .12, 0), (l * .45, .34, .3), (l, .16, 0), (l * .45, .34, -.3), (l * .5, .16, 0)]
        P_ = [(px + p[0] * c - p[2] * q, p[1], p[0] * q + p[2] * c) for p in P_]
        t.add(P_, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], [T[1], T[1], T[2], T[2]], False)
    m.join(t, lambda p: (lambda q: (x + s * q[0], y + s * q[1], z + s * q[2]))(rot(p, 0, deg, 0)))


def chip(m, n, d, c):
    """breaks off what lies past the plane n . p = d and closes the wound with colour c (for one convex body)"""
    far = lambda p: sum(a * b for a, b in zip(n, p)) - d
    V, F_, C_, S__, cut = [], [], [], [], []
    for f, k, s in zip(m.F, m.C, m.S):
        P_ = [(m.V[i], q) for i, q in zip(f, k)]
        out = []
        for (a, q), (b, _) in zip(P_, P_[1:] + P_[:1]):
            x, y = far(a), far(b)
            if x <= 0:
                out.append((a, q))
            if x * y < 0:
                p = tuple(u + (v - u) * x / (x - y) for u, v in zip(a, b))
                out.append((p, q))
                cut.append(p)
        if len(out) > 2:
            F_.append(tuple(range(len(V), len(V) + len(out))))
            V += [p for p, _ in out]
            C_.append([q for _, q in out]), S__.append(s)
    from mathutils import Vector
    w = Vector(n).normalized()
    o = sum((Vector(p) for p in cut), Vector()) / len(cut)
    u = w.orthogonal().normalized()
    v = w.cross(u)
    ring_ = []
    for p in sorted(cut, key=lambda p: math.atan2((Vector(p) - o).dot(v), (Vector(p) - o).dot(u))):
        if not ring_ or min(math.dist(p, ring_[-1]), math.dist(p, ring_[0])) > .01:
            ring_.append(p)
    m.V, m.F, m.C, m.S = V, F_, C_, S__
    return m.add(ring_ + [tuple(o - w * .05)], [(i, (i + 1) % len(ring_), len(ring_)) for i in range(len(ring_))], c, False)


def sugar_cubes():
    """7 x 3.5 x 7: an open paper box of sugar cubes, one corner torn down, the lid ripped off but for a flap, cubes on top in a loose heap."""
    m = Mesh()
    r = rng(40)
    top, side, low = (1., 1., 1.), mix((1., 1., 1.), F[0], .55), mix(F[0], F[1], .45)   # cold white: warm white turns to stone in the shade
    a = .6

    def cube(x, y, z, yaw=0.0, open_='SNEW', off=None, grains=0):
        """crisp edges, a few faint grains; open_ = the sides one can see, off = the top corner that broke away, as its signs in x and z"""
        t = Mesh()
        c = .07
        at_ = lambda d: [(u, v) for u, v in ((-a + d, -a + d), (a - d, -a + d), (a - d, a - d), (-a + d, a - d))]
        for s in 'T' + open_:
            f = skin(s, *{'T': (0, a, 0), 'S': (0, 0, a), 'N': (0, 0, -a), 'E': (a, 0, 0), 'W': (-a, 0, 0)}[s])
            m_ = top if s == 'T' else side
            t.sheet([(at_(c), m_)] + [(circle(r.uniform(-.44, .44), r.uniform(-.44, .44), r.uniform(.04, .07), 5, None, r.uniform(0, 3)), mix(F[0], F[1], .5)) for _ in range(grains)], f(0, 0), *FACES[s][1:])
        b = a - c   # the cut edges: four round the top, four upright
        k4 = ((1, 1), (-1, 1), (-1, -1), (1, -1))
        for (p, q), (p1, q1) in zip(k4, k4[1:] + k4[:1]):
            n_ = ((p + p1) / 2, (q + q1) / 2)
            A_, B_ = (p * b, a, q * b), (p1 * b, a, q1 * b)
            C_, D_ = ((p1 * b + n_[0] * c, b, q1 * b + n_[1] * c), (p * b + n_[0] * c, b, q * b + n_[1] * c))
            t.add([A_, B_, C_, D_], [(0, 1, 2, 3)], top, False)
            E_ = (p1 * b + (p1 if n_[0] == 0 else 0) * c, b, q1 * b + (q1 if n_[1] == 0 else 0) * c)
            t.add([B_, C_, E_], [(0, 2, 1)], top, False)
            if open_:
                t.add([C_, E_, (E_[0], -a, E_[2]), (C_[0], -a, C_[2])], [(0, 1, 2, 3)], top, False)
        if off:
            chip(t, (off[0], 1, off[1]), 3 * a - .52, F[0])
        m.join(t, lambda p: (lambda q: (q[0] + x, q[1] + y, q[2] + z))(rot(p, 0, yaw, 0)))
    # the paper box: 2.9 high, the north-west corner torn down to 1.6; the walls stand a hair in, so the hanging flap stays inside the outline
    w = 3.4
    deco = lambda u0, u1: [(rect(-9, 1.7, 9, 9), T[1]), (rect(-9, 1.55, 9, 1.7), E[0]), (rect(-9, 2.62, 9, 2.72), T[0])] + [(turn(rect(-.36, -.36, .36, .36), 45, x, .85), E[0]) for x in (-2.25, -.75, .75, 2.25)]
    hi = 2.9
    paper = mix(E[1], D[0], .3)
    torn = [(3.4, 1.75), (3.15, 1.5), (2.9, 1.62), (2.7, 1.95), (2.45, 2.0), (2.2, 1.78), (1.95, 1.95), (1.7, 2.3), (1.45, 2.32), (1.15, 2.5), (.9, 2.42), (.65, 2.62), (.4, 2.6), (.2, hi)]
    panel(m, 'S', rect(-w, 0, w, hi), 0, w, .16, B[1], paper, deco(-w, w), E[0])
    panel(m, 'E', rect(.17 - w, 0, w - .17, hi), 0, w, .16, B[1], paper, deco(-w, w), E[0])
    panel(m, 'N', [(-w, 0), (w, 0)] + torn + [(-w, hi)], 0, w, .16, B[1], paper, deco(-w, w), E[0])
    panel(m, 'W', [(.17 - w, 0), (w - .17, 0), (w - .17, hi)] + [(-u, v) for u, v in torn[::-1]][:-1] + [(.17 - w, 1.75)], 0, w, .16, B[1], paper, deco(-w, w), E[0])
    for s, u0, u1 in (('E', -3.2, .9), ('N', -3.2, -.7)):   # what is left of the lid hangs down outside, its white back to you
        f = skin(s, *{'E': (w, 0, 0), 'N': (0, 0, -w)}[s])
        n = max(6, round((u1 - u0) / .36))
        rag = [(u1 - (u1 - u0) * i / n, 2.42 + (.15 if i % 2 else -.13) + r.uniform(-.09, .09) - .42 * math.sin(math.pi * i / n * 1.6) ** 2) for i in range(n + 1)]
        o = [(u0, 2.98), (u1 + .02, 2.98)] + rag
        steps(m, lambda u, v, k=0.0, f=f: f(u, v, k + .04 * (2.98 - v)), o, [(0, 0), (0, .05), (.03, .08)], [P[3], E[0]], paper)
    m.rbox(0, .05, 0, 6.5, .9, 6.5, P[3], .1, 1, .05)
    # two layers stand in rows; one cube is gone from the torn corner, so the lower layer shows there
    g = [-2.6 + 1.3 * i for i in range(5)]
    y1, y2 = .98, 1.62
    cube(g[0], y1 - .02, g[0], 0, 'NW'), cube(g[1], y1 - .02, g[0], 2, 'N')
    free = {(1, 0), (0, 1)}
    for i, x in enumerate(g):
        for j, z in enumerate(g):
            if i + j > 0:
                see = 'NW' if (i, j) in free else ('N' if j == 0 and i < 4 else '') + ('W' if i == 0 and j < 3 else '')
                cube(x + r.uniform(-.03, .03), y2 + r.uniform(-.05, .05), z + r.uniform(-.03, .03), r.uniform(-4, 4), see)
    for x, z, yw, off in ((1.75, 1.75, 22, None), (.2, 1.9, -14, (1, 1)), (2.1, -.35, 8, None), (.45, .15, 38, None), (-1.55, 2.1, 12, None), (1.5, -2.0, 30, (1, -1)), (-.95, -1.2, -20, (-1, -1))):
        cube(x, y2 + 1.24, z, yw, 'SNEW', off, 3)
    m.V = [(max(-3.5, min(3.5, x)), max(0, min(3.5, y)), max(-3.5, min(3.5, z))) for x, y, z in m.V]
    return m


def popcorn_drift():
    """7 across, 3 tall: the heap in front of the north mouth. Seven big kernels, not a pile of small ones."""
    m = Mesh()
    m.lathe([(2.9, 0), (2.9, .5), (2.2, 1.7), (.01, 2.0)], KC, 16)
    c, q = (lambda i: math.cos(TAU * i / 6 + .57)), (lambda i: math.sin(TAU * i / 6 + .57))
    pl = [(2.3 * c(i), 1.1 + .55 * (i % 2), 2.3 * q(i), 1.2 + .06 * (i % 2), (c(i), .42 - .2 * (i % 2), q(i))) for i in range(6)] + [(.1, 2.3, -.1, 1.15, (-.45, .75, -.8))]   # two hearts look at pad 2
    t = heap(pl, 1, 2).drop_facing((0, -1, 0), .9)
    keep = [k for k, f in enumerate(t.F) if any(math.hypot(t.V[i][0], t.V[i][2]) > 1.9 or t.V[i][1] > 1.6 for i in f)]   # the inside of the heap
    t.F, t.C, t.S = [t.F[k] for k in keep], [t.C[k] for k in keep], [t.S[k] for k in keep]
    m.join(t)
    soft = lambda v, a, k: v if v < a else a + k * (1 - math.exp((a - v) / k))   # bends in what would leave the round box
    out = []
    for x, y, z in m.V:
        q = math.hypot(x, z)
        f = soft(q, 3.3, .2) / q if q else 1
        out.append((x * f, max(0, soft(y, 2.95, .45)), z * f))
    m.V = out
    return m


COVER_MESH = dict(Tins=tins, PopcornBag=popcorn_bag, Loaf=loaf_piece, MilkCarton=milk_carton, TeaBox=tea_box, CerealBox=cereal_box, BowlStack=bowl_stack,
                  SaltShaker=salt_shaker, JamJar=jam_jar, Sponge=sponge, Butter=butter, TunaTin=tuna_tin, CookieStack=cookies, RollingPin=rolling_pin, Brownie=brownie,
                  ChoppingBoard=chopping_board, SugarCubes=sugar_cubes, PopcornDrift=popcorn_drift)
