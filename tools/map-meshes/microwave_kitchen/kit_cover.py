"""The cover pieces of the Microwave Kitchen kit, except the microwave (kit_microwave.py) and the fridge door (kit_room.py).
Every function returns one Mesh in its cover's own axes: footprint centre at x 0, z 0, foot at y 0, turned by layout.py's yaw later.
Nothing leaves the cover box, and the box is filled: what you see is what stops you."""
import math
from kit_lib import FACES, Mesh, area2, cbox, circle, drop, hx, inset, leaf, mix, rect, ring, rng, rrect, rot, star, stroke, turn, wobble
from kit_pics import (A, B, C, D, E, F, G, P, S, T, W, at, bowl, cup, fish, fruit, hoop, leaf_pair, lighter, darker, milk_drop, popcorn, soup, spoon, flake,
                      gem_dots, boom, lite, loaf, CARROT)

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
    n = 28
    r = 3.7
    for z, body, band, pic, k in ((-4, B[0], B[2], fruit(), 5), (4, T[1], T[3], fish(B[1], B[0]), 4)):
        m.lathe([(r, .3), (r, .8)], S[3], n, cz=z)
        wave = [(TAU * i / 40, 3.0 + .28 * math.sin(i * TAU / 8)) for i in range(41)]
        wave2 = [(TAU * i / 40, 7.2 + .28 * math.sin(i * TAU / 8)) for i in range(41)]
        polys = [(rect(0, .8, TAU, 9.2), body), (wave + wave2[::-1], E[0]), (rect(0, 1.5, TAU, 1.9), band), (rect(0, 8.1, TAU, 8.5), band)]
        polys += round_pics(k, r, 5.1, 1.25, pic, .3 if z < 0 else 0)
        round_wrap(m, lambda v: r, polys, n, 3, cz=z)
        m.lathe([(r, 9.2), (3.85, 9.38), (3.85, 9.78), (3.62, 10), (3.36, 10), (3.26, 9.72), (2.5, 9.72), (2.4, 9.82), (0.01, 9.82)], None, n, cz=z,
                cols=[S[3], S[1], S[0], S[0], S[2], S[1], S[0], S[1]])
        m.lathe([(.95, 9.82), (.95, 9.98), (.5, 9.98), (.5, 9.82)], None, 10, cz=z + 1.2, cols=[S[2], S[0], S[2]], xf=None)
    # the card between them
    cbox(m, 0, .3, 0, 7.5, 8.9, 3.4, B[2], .2, B[1], art={s: at(star_pic(), 0, 7.0, 1.0) for s in 'EW'})
    # the tray: a window in front of every tin, tall posts at the corners, a low one between the tins
    soft = lambda t: t * t * (3 - 2 * t)

    def rim(w, dips):
        out = []
        for d in dips:
            for sg in (-1, 1):
                post = (6.2 if sg * d < 0 else 9.5) if len(dips) == 2 else 9.5
                line = [(d + sg * (1.7 + .75 * t), 2.9 + (post - 2.9) * soft(t)) for t in (0, .12, .25, .4, .55, .7, .85, 1)]
                out += line if sg > 0 else line[::-1]
        out = [(-w, 9.5)] + out + [(w, 9.5)]
        return [(-w, 0), (w, 0)] + out[::-1]
    for s, w, dips, d in (('E', 7.79, (-4, 4), 4.0), ('W', 7.79, (-4, 4), 4.0), ('N', 4.0, (0,), 8.0), ('S', 4.0, (0,), 8.0)):
        o = rim(w, dips)
        pic = [(rect(-9, -1, 9, .7), B[2]), (rect(-9, .7, 9, 1.0), B[0])] + [(circle(u, 1.95, .62, 14), E[0]) for u in dips] + [(q, c) for u in dips for q, c in at(star_pic(), u, 1.95, .42)]
        pic += [(circle(x, y, .2, 7), B[0]) for x, y in ((a * (w - .8), b) for a in (-1, 1) for b in (2.0, 3.4, 4.8, 6.2, 7.6))]
        if len(dips) == 2:
            pic += [(circle(0, y, .2, 7), B[0]) for y in (2.0, 3.4, 4.8)]
        panel(m, s, o, 0, d, .22, B[1], B[3], pic, B[0])
    m.sheet([(rect(-3.78, -7.78, 3.78, 7.78), B[3])], (0, .3, 0), (1, 0, 0), (0, 0, -1))
    return m


def star_pic():
    return [(star(0, 0, 1.05, 8, .7), E[0]), (circle(0, 0, .5, 12), A[1])]


def popcorn_bag():
    """12 x 10 x 28 (long along z): a popped block-bottom bag on its side, torn open at the south end toward the microwave. Its corners are
    nearly square, so the paper is where the cover is."""
    m = Mesh()
    n = 40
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

    def f(u, z, k0=1.0):
        w, h, y = sec(z)
        x, v = unit(u)
        k = 1 + .014 * math.sin(.9 * u + z * .5) * math.sin(z * .55 + 1) if -12 < z < 12 else 1
        return (k0 * w * x * min(k, 1.0), max(0.0, y + k0 * h * v * min(k, 1.0)), z)
    # v runs along the bag; the torn end has teeth
    z0, z1 = -13.7, 13.95
    top = [(PER * i / 26, z1 - (0 if i % 2 else .62 + .34 * math.sin(i * 1.7))) for i in range(27)]
    top[-1] = (PER, top[0][1])
    polys = [([(PER, z0), (0, z0)] + top, E[1])]
    k = 16
    polys += [(rect(PER * (i + .1) / k, z0 - 1, PER * (i + .9) / k, z1 + 1), A[1]) for i in range(0, k, 2)]
    for u0, sg in ((0.0, 1), (PER, 1), (PER / 2, -1)):   # +1: east side, seen with south on the left
        for pic in ([(circle(0, 0, 3.8, 30), B[1]), (circle(0, 0, 3.4, 30), B[2])] + at(popcorn(), 0, 0, 2.1)):
            polys.append(([(u0 + sg * y, -1.8 - sg * x) for x, y in pic[0]], pic[1]))
    polys.append((rect(0, -13.1, PER, -12.8), B[1]))
    zs = [-13.4, -12.8, -11.0, -8, -5, -2, 1, 4, 7, 10]
    us, u = [], -(hh - q)
    for i, l in enumerate(side):
        us += [(u + l * j / 3) % PER for j in range(3)]
        u += l
    us = sorted(us)
    m.wrap(polys, f, [((u, z0), (u, z1 + 1)) for u in us if u > .01] + [((0, z), (PER, z)) for z in zs])
    # the paper seen from inside, behind the teeth
    m.wrap([([(-PER, 10.6), (0, 10.6)] + [(-a, b) for a, b in top], E[2])], lambda u, v: f(-u, v, .985), [((-u, 9), (-u, 15)) for u in us if u > .01])
    # the block bottom: folded like an envelope, with a round seal
    cap = [(-p[0], p[1]) for p in (f(u, z0) for u in us)]
    y0 = 4.75
    folds = [([(-5.3, y0 + s * 4.3), (5.3, y0 + s * 4.3), (1.9, y0 + s * .9), (-1.9, y0 + s * .9)], c) for s, c in ((1, E[0]), (-1, E[2]))]
    lines = [(l, E[3]) for s in (1, -1) for t in (1, -1) for l in stroke([(t * 5.3, y0 + s * 4.3), (t * 1.9, y0 + s * .9)], .14)]
    m.sheet([(cap[::-1], E[1])] + folds + lines + [(circle(0, y0, 2.75, 22), B[2]), (circle(0, y0, 2.4, 22), B[1])] + at(popcorn(), 0, y0, 1.35), (0, 0, z0), (-1, 0, 0), (0, 1, 0))
    # packed with popcorn: eleven big kernels in no rows, the dark of the bag behind them
    m.sheet([([p[:2] for p in (f(u, 11.0, .992) for u in us)], D[2])], (0, 0, 11.0), (1, 0, 0), (0, 1, 0))
    r = rng(5)
    pl = [(-4.2, 1.3, 12.5, 1.25), (-1.4, 1.7, 12.8, 1.7), (1.9, 1.2, 12.8, 1.35), (4.4, 2.1, 12.4, 1.55), (-3.4, 4.3, 12.2, 1.6), (.5, 4.6, 12.4, 1.3), (3.0, 5.0, 12.1, 1.65), (-4.7, 6.9, 11.8, 1.2),
          (-1.6, 7.3, 12.0, 1.55), (1.5, 7.9, 11.7, 1.15), (4.6, 7.7, 11.7, 1.25)]
    pl = [(x, y, z - .42, s, (r.uniform(-1, 1), r.uniform(-.4, 1.3), r.uniform(.25, 1))) for x, y, z, s in pl]   # every kernel turned its own way
    t = heap(pl, 2, 1).drop_facing((0, 0, -1), .35)   # packed in the bag: their backs never show
    t.V = [(max(-5.72, min(5.72, x)), max(.14, min(9.66, y)), z) for x, y, z in t.V]
    for n_ in ((0, -1, 0), (0, 1, 0), (1, 0, 0), (-1, 0, 0)):   # nor does what the paper presses flat
        t.drop_facing(n_, .999)
    m.join(t)
    m.V = [(max(-6, min(6, x)), max(0.0, min(y_, 10.0)), z if z < 13.5 else 13.98 - .48 * math.exp((13.5 - z) / .48)) for x, y_, z in m.V]
    return m


def loaf_piece():
    """11 x 10 x 18 (long along z): a sliced loaf, crust end to the south."""
    m = Mesh()
    r = rng(8)
    base = [(-5.15, 0), (5.15, 0), (5.36, .4), (5.36, 5.6), (5.49, 6.5), (5.4, 8.1), (4.5, 9.35), (2.5, 9.97), (-2.5, 9.97), (-4.5, 9.35), (-5.4, 8.1), (-5.49, 6.5), (-5.36, 5.6), (-5.36, .4)]
    zs = [-9 + 2.02 * i for i in range(8)]

    def slab(z0, th, k, tone, end=False):
        o = [(x * k, y * (k if y > 1 else 1)) for x, y in base]
        i = inset(o, .28)
        front = lambda p, z: (p[0], p[1], z)
        # rings must run counter-clockwise seen from the far end (south, +z)
        rings = [[front(p, z0) for p in i], [front(p, z0 + .26) for p in o], [front(p, z0 + th - .26) for p in o], [front(p, z0 + th) for p in i]]
        side = [D[2] if 2 <= j <= 11 else D[1] for j in range(len(o))]
        m.loft(rings, [tone, side, tone], True)
        for z, u in ((z0, -1), (z0 + th, 1)):
            polys = [([(x * u, y) for x, y in i], D[2]), ([(x * u * .885, (y - 4.9) * .875 + 4.9) for x, y in o], D[0])]
            for _ in range(13):
                x, y = r.uniform(-3.9, 3.9), r.uniform(1, 8.8)
                q = r.uniform(.12, .3)
                polys.append((circle(x, y, q, 6, q * r.uniform(.6, 1), r.uniform(0, 3)), D[1]))
            m.sheet(polys, (0, 0, z), (u, 0, 0), (0, 1, 0))
    for j, z in enumerate(zs):
        slab(z, 1.9, 1 - .012 * (j % 3), D[1])
    # the crust end: a rounder block with three cuts on top
    z0 = 7.16
    o = base
    prof = [(z0, .28), (z0 + .3, 0), (8.3, .0), (8.75, .22), (9.0, .62)]
    sh = lambda i: [(x * (1 - i / 5.4), (y - 4.6) * (1 - i / 4.8) + 4.6) for x, y in o]
    m.loft([[(x, y, z) for x, y in sh(i)] for z, i in prof], [D[1], D[2], D[2], D[1]], True)
    e = sh(.62)
    polys = [(e, D[2]), ([(x * .93, (y - 4.6) * .93 + 4.6) for x, y in e], D[1])] + [(leaf(x, 4.8, 5.6, .95, 78), D[0]) for x in (-2.3, 0, 2.3)]
    m.sheet(polys, (0, 0, 9.0), (1, 0, 0), (0, 1, 0))
    # a dark filler so no gap between the slices lets you look through
    m.loft([[(x * .93, y * .95 + .15, z) for x, y in base] for z in (-8.7, 8.0)], D[3], True)
    return m


def milk_carton():
    """10 x 10 x 23 (long along z): a milk carton that fell on its side, in three clear bands that run round it: teal foot with two folded
    ears to the south, a white middle with one big drop, blueberry top with the cap to the north."""
    m = Mesh()
    zs, zn = 11.26, -11.2   # the ears take .18, the seal .24, the cap .3
    L, zc = zs - zn, (zs + zn) / 2

    def side(seed, h):
        """h = +1: the carton's top is at +u. u along the carton, v up"""
        q = rng(seed)
        wave = lambda x, a: [(h * (x + a * math.sin(i * 1.9 + seed)), -1 + 12 * i / 12) for i in range(13)]
        foot_, top_ = wave(-5.6, .35), wave(5.3, .3)
        out = [(foot_ + [(-h * 12, 11), (-h * 12, -1)], T[1]), ([(x + h * .5, y) for x, y in foot_] + [(x, y) for x, y in foot_[::-1]], T[0])]
        out += [(top_ + [(h * 12, 11), (h * 12, -1)], B[1]), ([(x - h * .5, y) for x, y in top_] + [(x, y) for x, y in top_[::-1]], B[0])]
        out += [(circle(-h * .1, 5, 4.1, 26), T[2]), (circle(-h * .1, 5, 3.6, 26), T[0])] + at(milk_drop(E[0], F[1]), h * -.1, 4.55, 2.35)
        out += [(circle(h * -8.4, y, .5, 9), T[0]) for y in (2.0, 5, 8.0)] + [(circle(h * 8.4, y, .5, 9), B[0]) for y in (2.0, 5, 8.0)]
        return out
    wavy = lambda y, a, s: [(-5 + 10 * i / 14, y + a * math.sin(i * 1.05 + s)) for i in range(15)]
    # the top end: a big drop falls into the milk, the cap small in a corner, the seam of the fold above
    top = [(rect(-5, -1, 5, 11), B[1]), (wavy(3.0, .42, 0) + [(5, -1), (-5, -1)], B[2]), (wavy(2.6, .42, 0) + [(5, -1), (-5, -1)], E[0]), (wavy(1.2, .3, 2) + [(5, -1), (-5, -1)], F[1])]
    top += [(rect(-5, 9.1, 5, 9.4), B[0])] + at([(drop(0, -.1, .92), B[2])], -1.75, 5.55, 2.0) + at(milk_drop(E[0], F[1]), -1.75, 5.6, 2.0)
    top += [(circle(2.75, 6.9, 1.72, 20), B[2])]
    # the foot: teal, one wide flap glued across it with the same drop, printer's dots beside it
    foot = [(rect(-5, -1, 5, 11), T[2]), (rect(3.55, -1, 3.75, 11), T[1])] + [(circle(4.35, y, .32, 9), c) for y, c in ((2.6, A[1]), (3.7, B[1]), (4.8, E[0]))]
    art = {'E': side(1, 1), 'W': side(2, -1), 'T': [([(-(y - 5), x) for x, y in p], c) for p, c in side(3, 1)[:-9]] + [([(x, y - .55) for x, y in p], c) for p, c in at(milk_drop(E[0], F[1]), 0, 0, 2.35)], 'S': foot, 'N': top}
    cbox(m, 0, 0, zc, 10, 10, L, E[1], .32, E[0], art, lines={s: grid(-10.4, 10.4, 5, .4, 9.6, 2) for s in 'EW'})
    fl = lambda P_: [([(x, -y) for x, y in p][::-1], c) for p, c in P_]
    o = [(-4.7, .45), (2.2, .45), (3.3, 1.7), (3.3, 8.3), (2.2, 9.55), (-4.7, 9.55)]
    m.slab([(x, -y) for x, y in o][::-1], 0, .18, T[1], T[3], .06, T[0], lambda p: (p[0], -p[2], zs + p[1]),
           polys=fl([(wavy(2.7, .4, 1)[:12] + [(3.0, .7), (-4.5, .7)], T[0])] + at([(drop(0, -.1, .92), T[2])], -.75, 5.3, 2.35) + at(milk_drop(E[0], F[1]), -.75, 5.35, 2.35)))
    # the cap, a third of the end across, with grips
    q = lambda p: (p[0] - 2.75, 6.9 + p[2], zn - p[1])
    m.lathe([(1.45, -.02), (1.45, .2), (1.3, .3)], None, 18, (None, T[1]), q, cols=[T[2], T[0]])
    return m


def tea_box():
    """9 x 10 x 14: tea bags, with one tag hanging out."""
    m = Mesh()
    leafy = lambda w: [(p, B[0]) for p in ([c for c, _ in gem_dots(w, 5.8, 1.5, .24, None)])]

    def art(w):
        base = [(turn(p, 0, 0, 3.6), B[0]) for p, _ in gem_dots(w, 6.4, 1.55, .22, None)]
        return base + [(circle(0, 3.7, 2.95, 24), E[0]), (circle(0, 3.7, 2.55, 24), A[0])] + at(leaf_pair(T[2], T[1]), 0, 3.75, 1.55)
    cbox(m, 0, 0, 0, 8.7, 7.6, 13.7, B[1], .3, B[0], {'E': art(13), 'W': art(13), 'S': art(8), 'N': art(8)}, skip='BT', low=B[2])
    lid = {s: [(rect(-7, .7, 7, 1.15), A[1])] for s in 'EWSN'}
    cbox(m, 0, 7.35, 0, 9, 2.65, 14, B[0], .32, mix(B[0], (1, 1, 1), .35),
         {**lid, 'T': [(rrect(-3.4, -5.8, 3.4, 5.8, .8), B[1]), (rrect(-3.1, -5.5, 3.1, 5.5, .7), B[0])] + at(leaf_pair(T[2], T[1]), 0, 0, 2.2)}, skip='')
    # the tag and its string on the west side, clear of the microwave
    m.tube([(-4.38, 7.5, 3.6), (-4.42, 5.6, 3.75), (-4.42, 4.2, 3.55), (-4.42, 3.4, 3.7)], .07, E[0], 5)
    t = Mesh()
    cbox(t, 0, 0, 0, .14, 2.6, 2.2, A[1], .06, A[0], {'W': [(rrect(-.8, .3, .8, 2.2, .3), E[0])] + at(leaf_pair(), 0, 1.25, .6)}, skip='BE')
    m.join(t, lambda p: rot((p[0] - 4.42, p[1] + .9, p[2] + 3.7), 6, 0, 0, (-4.42, 3.4, 3.7)))
    return m


def cereal_box():
    """8 x 33 x 18: the tall box by pad 5. A bowl of hoops, no name."""
    m = Mesh()
    h = 30.6

    def big(sg):
        u = lambda x: x * sg
        out = []
        for i in range(12):
            a, b = TAU * i / 12 + .1, TAU * (i + .5) / 12 + .1
            out.append(([(0, 14.5), (40 * math.cos(a), 14.5 + 40 * math.sin(a)), (40 * math.cos(b), 14.5 + 40 * math.sin(b))], mix(A[1], A[0], .55)))
        wave = [(-9.5 + 19 * i / 16, 5.6 + .55 * math.sin(i * TAU / 8 + .5)) for i in range(17)]
        out += [([(x, y + .8) for x, y in wave] + [(9.5, -1), (-9.5, -1)], B[0]), (wave + [(9.5, -1), (-9.5, -1)], B[1])]
        out += [(turn(p, 0, 0, 2.6), B[0]) for p, _ in gem_dots(18, 4.4, 1.7, .22, None)]
        # bowl
        w = 6.7
        arc = [(-w + 2 * w * i / 16, 13.9 - 7.0 * math.sin(math.pi * i / 16) ** .62) for i in range(17)]
        out += [([(-2.6, 7.4), (2.6, 7.4), (2.9, 5.9), (-2.9, 5.9)], E[2]), (arc, E[0])]
        out.append(([(-6.45, 11.9), (6.45, 11.9), (5.95, 10.2), (-5.95, 10.2)], B[1]))
        out += [(circle(x, 11.05, .42, 8), E[0]) for x in (-4.4, -2.2, 0, 2.2, 4.4)]
        out += [(circle(0, 13.9, w, 26, 1.7), E[2]), (circle(0, 14.0, w - .5, 26, 1.35), P[0])]
        cols = (D[2], T[1], A[2], B[1])
        for i, (x, y, s, k) in enumerate(((-4.1, 14.1, 1.0, 0), (-2.0, 13.6, 1.1, 1), (.2, 14.3, 1.05, 2), (2.3, 13.7, 1.1, 0), (4.2, 14.2, 1.0, 3), (-.9, 14.9, .95, 3), (1.6, 15.0, .9, 1))):
            out += [([(x + p_[0] * s, y + p_[1] * s * .62) for p_ in q], c) for q, c in hoop(cols[k])]
        # the splash and the hoops in the air
        for x, y, s in ((-5.2, 17.0, .55), (5.4, 17.5, .6), (-2.6, 17.6, .45), (2.9, 18.8, .5)):
            out += at(milk_drop(P[0], F[1]), u(x), y, s)
        for x, y, s, k in ((-4.6, 21.2, 1.75, 1), (.4, 20.3, 1.55, 0), (4.6, 22.6, 1.8, 3), (-1.6, 24.6, 1.5, 2), (2.4, 26.9, 1.25, 1), (-5.4, 27.2, 1.2, 0), (6.6, 27.6, .9, 2)):
            out += at(hoop(cols[k]), u(x), y, s, 12 * k)
        return out

    def small():
        out = [(rect(-5, -1, 5, 5.2), B[1]), (rect(-5, 5.2, 5, 5.9), B[0]), (rrect(-2.9, 7.4, 2.9, 28.4, .8), E[0])]
        for y, pic, s in ((25.0, bowl(E[2]), 1.5), (20.4, hoop(T[1]), 1.4), (15.9, milk_drop(B[0], E[0]), 1.5), (11.2, hoop(D[2]), 1.4)):
            out += at(pic, 0, y, s)
        for y in (22.8, 18.2, 13.6):
            out += [(circle(x, y, .22, 7), A[1]) for x in (-1.2, 0, 1.2)]
        out += [(turn(p, 0, 0, 2.6), B[0]) for p, _ in gem_dots(7, 4.4, 1.7, .22, None)]
        return out
    Lw = grid(-8.6, 8.6, 4, .4, h - .4, 6)
    cbox(m, 0, 0, 0, 7.9, h, 17.9, A[1], .4, A[0], {'W': big(1), 'E': big(-1), 'S': small(), 'N': small()}, skip='BT',
         lines={'W': Lw, 'E': Lw, 'S': grid(-3.5, 3.5, 2, .4, h - .4, 6), 'N': grid(-3.5, 3.5, 2, .4, h - .4, 6)}, low=B[2])
    # the inner bag and four open flaps
    m.rbox(0, h - 1.2, 0, 6.6, 2.6, 16.4, E[2], .5, 1, .5, E[0], E[1], foot=False)
    for s in (-1, 1):
        f = Mesh()
        cbox(f, 0, 0, 0, .3, 2.9, 17.0, A[2] if s > 0 else A[2], .1, A[0], {'E' if s > 0 else 'W': [(rect(-9, -.5, 9, 4), A[1])]}, skip='')
        m.join(f, lambda p, s=s: rot((p[0] + s * 3.55, p[1] + h - .5, p[2]), 0, 0, 9 * s, (s * 3.55, h - .5, 0)))
        f = Mesh()
        cbox(f, 0, 0, 0, 6.4, 2.5, .3, A[2], .1, A[0], {'S' if s > 0 else 'N': [(rect(-9, -.5, 9, 4), A[1])]}, skip='')
        m.join(f, lambda p, s=s: rot((p[0], p[1] + h - .5, p[2] + s * 8.55), -7 * s, 0, 0, (0, h - .5, s * 8.55)))
    return m


def bowl_stack():
    """15 across, 10 tall: four breakfast bowls, one in the other. One closed skin: steep walls, a thick lip, a short dark groove under every lip."""
    m = Mesh()
    n = 36
    wall = lambda v: 7.0 + .42 * min(1, max(0, (v - 1.0) / 3.0)) ** .8
    m.lathe([(6.5, 0), (6.85, .25), (6.85, .75), (7.0, 1.0)], None, n, cols=[E[3], E[2], E[2]])
    wave = [(TAU * i / 72, 2.35 + .42 * math.sin(i * TAU / 6)) for i in range(73)]
    polys = [(rect(0, 1.0, TAU, 4.05), E[0]), (wave + [(TAU, 0), (0, 0)], B[1]), ([(u, v + .22) for u, v in wave] + wave[::-1], B[0])]
    for i in range(12):
        u = TAU * (i + .27) / 12
        polys += [(circle(u, 3.45 if i % 2 else 3.2, .062, 9, .4), A[1] if i % 2 else T[1])]
    round_wrap(m, wall, polys, n, 2, bands=(1.6, 3.1))
    lip = lambda y, c: ([(7.42, y), (7.5, y + .12), (7.5, y + .5), (7.36, y + .64)], [mix(c, E[3], .3), c, mix(c, (1, 1, 1), .5)])
    prof, cols = lip(4.05, E[0])
    y = prof[-1][1]
    for c, w in ((T[1], T[0]), (E[1], B[1]), (B[1], B[0])):
        prof += [(7.06, y - .02), (7.06, y + .1), (7.24, y + .16), (7.34, y + .62), (7.38, y + .98)]
        cols += [mix(c, G[2], .55), mix(c, G[2], .55), w, c, c]
        p, k = lip(y + .98, E[0])
        prof += p
        cols += [c] + k
        y = prof[-1][1]
    k = (10.0 - 4.05) / (y - 4.05)
    m.lathe([(r, 4.05 + (v - 4.05) * k) for r, v in prof], None, n, cols=cols)
    m.lathe([(7.36, 10.0), (6.95, 9.9), (6.4, 9.0), (5.2, 8.0), (3.0, 7.5), (.01, 7.4)], None, n, cols=[E[0], E[1], E[1], E[2], E[2]])
    m.V = [(min(x, 7.17), v, z) for x, v, z in m.V]   # its box touches the wall: flat against the tiles there, full everywhere else
    return m


def bow(c, k):
    """a pasta bow, 2 across: two pleated fans and a pinch"""
    out = [([(x * 1.1, y * 1.13) for x, y in BOW], mix(D[2], D[3], .35)), (BOW, c)]
    for s in (-1, 1):
        out += [([(s * .16, a * .3), (s * .95, a + .13), (s * .95, a - .1)], k) for a in (.3, -.27)]
    return out + [(rect(-.15, -.26, .15, .26), mix(c, P[1], .6))]


BOW = [(-1.02, .7), (-.88, .35), (-1.0, .02), (-.88, -.33), (-1.02, -.7), (-.15, -.2), (.15, -.2), (1.02, -.7), (.88, -.35), (1.0, -.02), (.88, .33), (1.02, .7), (.15, .2), (-.15, .2)]


def pasta_jar():
    """11 across, 32 tall: a storage jar half full of pasta bows, each twice as wide as a player, under a blueberry lid. A label at eye height and
    the empty glass over the pasta say jar, not pillar. Solid: the glass is painted on."""
    m = Mesh()
    n = 26
    r = rng(12)
    gl, gl2 = mix(T[0], E[0], .45), mix(T[0], F[0], .7)
    m.lathe([(5.0, 0), (5.46, .3), (5.46, 1.1), (5.25, 1.5)], None, n, cols=[T[1], T[0], gl])
    dark = mix(D[2], D[1], .3)
    line = [(TAU * i / 48, 16.6 + .7 * math.sin(i * TAU / 8) + .35 * math.sin(i * TAU / 48 * 9)) for i in range(49)]
    polys = [(rect(0, 1.5, TAU, 26.6), gl2)]
    for i in range(4):   # light through the empty glass: pale bands, a teal edge
        u = TAU * i / 4 + .35
        polys += [(rect(u, 15.4, u + .5, 26.6), mix(gl2, E[0], .55)), (rect(u + .95, 15.4, u + 1.12, 26.6), T[0])]
    polys += [(rect(0, 25.4, TAU, 26.6), T[0]), (line + [(TAU, 1.5), (0, 1.5)], dark)]
    tones = (D[0], mix(P[2], D[0], .45), mix(D[0], D[1], .5), D[0], D[1])
    R0 = 5.25
    for j in range(5):
        for i in range(6):
            u = TAU * (i + (.5 if j % 2 else 0) + r.uniform(-.08, .08)) / 6
            v = 3.3 + 2.95 * j + r.uniform(-.3, .3)
            hid = min(abs(u - TAU / 4), abs(u - 3 * TAU / 4)) * R0 < 2.4 and 4.4 < v < 10.4   # behind a label
            c = tones[(i * 3 + j * 2 + r.randrange(2)) % 5]
            a = r.choice((-24, -10, 12, 26, 48, -46))
            for p, k in () if hid else bow(c, mix(c, D[2], .7)):
                q = [(u + x / R0, y) for x, y in turn(p, a, 0, v, 2.5)]
                for d in (-TAU, 0, TAU):   # the picture closes round the jar
                    if any(0 <= x + d <= TAU for x, _ in q):
                        polys.append(([(x + d, y) for x, y in q], k))
    # painted reflections
    for u, w, t in ((.32, .2, .6), (.6, .07, .6), (2.62, .1, .5), (3.46, .2, .6), (3.74, .07, .6), (5.76, .1, .5)):
        polys.append((rect(u, 2.4, u + w, 25.0), lambda c, t=t: mix(c, E[0], t)))
    for u in (TAU / 4, 3 * TAU / 4):   # a label to pad 2 and one to the tunnel
        lab = lambda d: [(u + x / R0, y) for x, y in rrect(-3.9 - d, 3.4 - d, 3.9 + d, 11.4 + d, 1.3 + d, 4)]
        polys += [(lab(.32), T[2]), (lab(0), E[0]), (lab(-.4), A[0]), (lab(-.62), E[0])]
        for p, k in bow(D[1], D[2]):
            polys.append(([(u + x / R0, y) for x, y in turn(p, 12, 0, 7.4, 2.5)], k))
    round_wrap(m, lambda v: R0, polys, n, 2)
    m.lathe([(R0, 26.6), (5.46, 26.9), (5.46, 27.6), (5.1, 27.9)], None, n, cols=[gl, T[0], T[1]])
    m.lathe([(5.2, 27.7), (5.2, 28.3)], A[1], n)
    m.lathe([(5.1, 28.2), (5.46, 28.5), (5.46, 30.9), (5.0, 31.4), (2.2, 31.4), (2.2, 31.7), (1.9, 32), (.01, 32)], None, n, cols=[B[3], B[1], B[0], B[1], B[2], B[0], B[0]])
    for i in range(0, n, 2):   # grip ribs on the lid
        a = TAU * (i + .5) / n
        m.sheet([([(-.17, 0), (.17, 0), (.17, 1.7), (-.17, 1.7)], B[2])], (5.475 * math.cos(a), 28.85, -5.475 * math.sin(a)), (-math.sin(a), 0, -math.cos(a)), (0, 1, 0))
    return m


def salt_shaker():
    """9 across, 10 tall."""
    m = Mesh()
    n = 28
    body = lambda v: 4.46 if v < 5.6 else 4.46 - .24 * ((v - 5.6) / 1.4) ** 1.6
    m.lathe([(4.0, 0), (4.3, .25), (4.3, .7), (4.46, 1.0)], None, n, cols=[B[3], B[2], B[1]])
    polys = [(rect(0, 1.0, TAU, 7.0), E[0]), (rect(0, 1.0, TAU, 1.9), B[1]), (rect(0, 1.9, TAU, 2.2), B[0])]
    for i in range(10):
        u = TAU * (i + .5) / 10
        polys.append(([(u - .17, 4.2), (u, 3.1), (u + .17, 4.2), (u, 5.3)], T[1] if i % 2 else A[1]))
        polys.append((circle(u + TAU / 20, 4.2, .055, 7, .24), B[1]))
    polys.append((rect(0, 6.2, TAU, 6.5), B[1]))
    round_wrap(m, body, polys, n, 5)
    m.lathe([(4.22, 7.0), (4.42, 7.15), (4.42, 8.1), (4.3, 8.5), (3.9, 9.3), (3.0, 9.8), (1.2, 10), (.01, 10)], None, n, cols=[S[3], S[1], S[0], S[1], S[0], S[1], S[0]])
    for i in range(n):
        if i % 2 == 0 and math.cos(TAU * (i + .5) / n) < .88:   # none where the cap is pressed flat on the wall
            a = TAU * (i + .5) / n
            m.sheet([([(-.16, 0), (.16, 0), (.16, .55), (-.16, .55)], S[2])], (4.455 * math.cos(a), 7.3, -4.455 * math.sin(a)), (-math.sin(a), 0, -math.cos(a)), (0, 1, 0))
    for r_, k in ((1.95, 7), (.0, 1)):
        for i in range(k):
            a = TAU * i / k
            m.lathe([(.33, 9.97 if r_ else 10.02), (.33, 10.03), (.01, 10.03)], G[3], 8, cx=r_ * math.cos(a), cz=r_ * math.sin(a), xf=lambda p, r_=r_: (p[0], min(10.0, p[1] - (.02 if r_ else .02)), p[2]))
    m.V = [(min(x, 4.17), y, z) for x, y, z in m.V]   # as the bowls: flat against the wall tiles
    return m


def jam_jar():
    """9 across, 10 tall: apricot jam under a checked cloth."""
    m = Mesh()
    n = 28
    m.lathe([(3.9, 0), (4.25, .3), (4.4, .9)], None, n, cols=[A[3], A[2]])
    jam = mix(A[2], A[1], .35)
    polys = [(rect(0, .9, TAU, 6.6), jam)]
    r = rng(3)
    for _ in range(16):
        polys.append((circle(r.uniform(0, TAU), r.uniform(1.2, 6.2), r.uniform(.05, .1), 7, r.uniform(.2, .4)), A[2]))
    for u in (.35, 3.5):
        polys.append((rect(u, 1.1, u + .13, 6.3), lambda c: mix(c, A[0], .7)))
    # two wavy paper labels
    for u0 in (1.25, 4.39):
        lab = [(u0 - .95 + 1.9 * i / 14, 1.75 + .12 * math.sin(i * 1.8)) for i in range(15)]
        polys.append((lab + [(x, 7.55 - y) for x, y in reversed(lab)], E[0]))
        inn = [(u0 - .86 + 1.72 * i / 14, 2.1) for i in range(15)]
        polys.append((inn + [(x, 7.2 - y) for x, y in reversed(inn)], T[0]))
        polys += [([(u0 + x * 1.55 / 4.4 + dx, 3.45 + y * 1.4) for x, y in p], c) for dx in (0,) for p, c in fruit()]
        polys += [([(u0 + x * .7 / 4.4 + dx, 3.0 + y * .7) for x, y in p], c) for dx in (-.55, .55) for p, c in fruit(A[2], A[1], A[3])]
    round_wrap(m, lambda v: 4.4 if v < 6 else 4.4 - .25 * (v - 6), polys, n, 3)
    # the cloth: checked top, a string, a skirt with points
    ck = lambda c0, c1, i, j: c0 if (i + j) % 2 else c1
    k = 28
    skirt = [(4.15, 7.55), (4.5, 6.6)]
    rings = []
    for q, (rr, y, wv) in enumerate(((4.42, 6.25, .34), (4.44, 6.95, .16), (4.02, 7.6, .0), (4.32, 8.2, 0), (4.3, 8.9, 0), (3.85, 9.6, 0), (2.4, 9.95, 0), (.02, 10, 0))):
        rings.append([(rr * math.cos(TAU * i / k), y - (wv if i % 2 else -wv * .4), -rr * math.sin(TAU * i / k)) for i in range(k)])
    cols = [[(T[0] if ((i // 2) + j) % 2 else E[0]) if (i // 2) % 2 or j % 2 else T[1] for i in range(k)] for j in range(7)]
    m.loft(rings, cols, True)
    m.lathe([(4.1, 7.42), (4.24, 7.62), (4.1, 7.82)], A[1], n)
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
    """11 x 2.5 x 7: a washing-up sponge, soft side up, full of open holes, on its thin green scouring pad, with a heap of foam."""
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
    art, wells = {}, spots(10.6, -3.3, 3.3, 23, (.24, .72))
    for s in 'SNEW':
        w = 10.8 if s in 'SN' else 6.8
        art[s] = [(circle(x, y, q, 9, q * .85), deep if q > .22 else lo) for x, y, q in spots(w, .22, h - .3, 12 if s in 'SN' else 7, (.12, .42))]
    art['T'] = [(circle(x, y, q * 1.12, 11), lo) for x, y, q in wells] + [(circle(x, y, q, 11), None) for x, y, q in wells]
    cbox(m, 0, y0, 0, 10.9, h, 6.9, body, .34, hi, art, skip='B', low=lo, lines={'T': grid(-5.1, 5.1, 4, -3.1, 3.1, 3)})
    for x, y, q in wells:   # real holes: the pores are cut into the top
        d = min(.62, q * 1.1)
        m.lathe([(q, h + y0), (q * .72, h + y0 - d), (.01, h + y0 - d)], None, 11, cx=x, cz=-y, cols=[deep, A[3]])
    # the scouring pad: thin, dark green, with a ragged edge
    e = []
    for (x0, z0), (x1, z1) in zip(((-5.35, -3.35), (5.35, -3.35), (5.35, 3.35), (-5.35, 3.35)), ((5.35, -3.35), (5.35, 3.35), (-5.35, 3.35), (-5.35, -3.35))):
        k = 11 if x0 != x1 else 7
        e += [(x0 + (x1 - x0) * i / k + r.uniform(-.1, .13) * (z0 != z1 or 0), z0 + (z1 - z0) * i / k + r.uniform(-.1, .13) * (x0 != x1)) for i in range(k)]
    e = [(max(-5.5, min(5.5, x)), max(-3.5, min(3.5, z))) for x, z in e]
    m.slab(e, 0, .74, T[2], T[2], .1, T[1])
    # foam: one heap on the corner and a run of it down the side
    for x, y, z, q in ((-4.0, 2.45, -2.2, .95), (-2.75, 2.42, -2.55, .72), (-4.55, 2.4, -1.1, .66), (-3.2, 2.42, -1.35, .6), (-1.75, 2.4, -2.8, .44), (4.4, 2.42, 2.55, .5), (3.75, 2.4, 2.85, .34)):
        foam(m, [(x, y, z, q)], 2.3)
    return m


def butter():
    """10 x 3.5 x 7: butter in half-open foil on a dish."""
    m = Mesh()
    m.rbox(0, 0, 0, 10, .55, 7, E[0], 1.4, 3, .16, E[0], E[1])
    m.sheet([(rrect(-4.6, -3.1, 4.6, 3.1, 1.2), B[1]), (rrect(-4.4, -2.9, 4.4, 2.9, 1.1), E[1])], (0, .6, 0), (1, 0, 0), (0, 0, -1))
    bt = (P[1], P[2])
    marks = [(p, P[2]) for y in (.9, 1.7) for p in stroke([(-3, y), (3, y + .1)], .07)]
    cbox(m, 1.35, .5, 0, 6.3, 2.72, 5.6, P[2], .3, P[1], {'T': [(p, P[3]) for x in (-1.4, -.2, 1.0) for p in stroke([(x, -2.9), (x + .05, 2.9)], .07)],
                                                       'S': marks, 'N': marks}, skip='B')
    # two cut slices leaning on the open end
    s = Mesh()
    cbox(s, 0, 0, 0, .7, 2.75, 5.3, P[2], .18, P[1], skip='')
    m.join(s, lambda p: rot((p[0] + 4.72, p[1] + .5, p[2] + .1), 0, 0, 7, (4.72, .5, 0)))
    # foil: a crinkled sleeve on the other half, with a torn, folded edge
    r = rng(2)
    n = 7
    x0 = [-4.55, -3.5, -2.3, -1.1, -.2, .45]
    ringp = []
    for i, x in enumerate(x0):
        o = [(-2.95, .5), (2.95, .5), (3.02, 1.5), (3.0, 3.34), (1.2, 3.44), (-1.2, 3.42), (-3.0, 3.34), (-3.02, 1.6)]
        k = .86 if i == 0 else 1.0
        j = .07 if 0 < i < 5 else 0
        e = [0, 0, .25, -.35, .3, -.3, .35, -.3] if i == 5 else [0] * 8
        ringp.append([(x + e[q], max(.5, y * k + r.uniform(-j, j)), z * k + r.uniform(-j, j)) for q, (z, y) in enumerate(o)])
    fo = (S[0], S[0], mix(S[0], S[1], .5), S[1])
    t = Mesh().loft(ringp, [[S[0]] * 8 for j in range(5)], False, (S[1], None)).triangulate()
    t.C = [[r.choice(fo)] * 3 for _ in t.F]
    m.join(t.flip())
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
    """26 x 3.5 x 3.5, long along x."""
    m = Mesh()
    n = 20
    q = lambda p: (p[1], 1.75 + p[0], p[2])
    r = rng(6)
    polys = [(rect(0, -9.4, TAU, 9.4), D[1])]
    for i in range(16):
        u, v, l = r.uniform(0, TAU), r.uniform(-7, 7), r.uniform(2.5, 6)
        polys.append((leaf(u, v, l, .1, 90, 4), D[2] if i % 3 else D[0]))
    for i in range(9):   # flour stuck on the top
        polys.append((wobble(r.uniform(-.5, .5), r.uniform(-7, 7), .3, r, 8, .3, r.uniform(.5, 1.3)), P[2]))
    L = [((TAU * i / n, -9.4), (TAU * i / n, 9.4)) for i in range(1, n)]
    m.wrap(polys, lambda u, v: (v, 1.75 + 1.745 * math.cos(u), -1.745 * math.sin(u)), L)
    if m.volume() < 0:
        m.flip()
    for s in (-1, 1):
        p = [(1.745, 9.4), (1.6, 9.65), (1.25, 9.65), (1.25, 9.95), (1.6, 10.15), (1.7, 10.9), (1.66, 12.3), (1.3, 12.9), (.01, 13)]
        t = Mesh().lathe(p, None, n, xf=lambda p_, s=s: (s * p_[1], 1.75 + p_[0], p_[2]), cols=[D[0], D[2], S[1], S[0], B[1], B[1], B[2], B[0]])
        if t.volume() < 0:
            t.flip()
        m.join(t)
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
    """20 x 2.5 x 14: the whole foreground of pad 3."""
    m = Mesh()
    r = rng(17)
    ch = .36
    h = 2.5
    staves = []
    z = -7.0
    tones = [mix(D[0], D[1], .8), D[1], mix(D[0], D[1], .5), mix(D[1], D[2], .35), mix(D[0], D[1], .7), D[1], mix(D[1], D[2], .2)]
    for i in range(7):
        staves.append((rect(-10, z, 10, z + 2), tones[i]))
        z += 2.0
    top = [(rrect(-9.5, -6.5, 9.5, 6.5, 1.3, 3), D[0])] + staves
    for i in range(1, 7):
        top.append((rect(-10, -7 + 2 * i - .05, 10, -7 + 2 * i + .05), D[2]))
    for i in range(7):       # joints and grain
        for x in ((-3.1, 5.2), (-6.4, 1.5), (3.3, 8.1), (-1.0, 6.6), (-7.3, 2.7), (-4.0, 4.4), (.6, 7.7))[i]:
            top.append((rect(x - .05, -7 + 2 * i, x + .05, -5 + 2 * i), D[2]))
        for _ in range(4):
            top.append((leaf(r.uniform(-8.5, 8.5), -6 + 2 * i + r.uniform(-.6, .6), r.uniform(2, 4.5), .13, r.uniform(-3, 3), 3), darker(.1)))
    # juice groove
    o, i_ = rrect(-8.7, -5.7, 6.3, 5.7, 1.1, 3), rrect(-8.3, -5.3, 5.9, 5.3, .8, 3)
    n = len(o)
    for k in range(n):
        top.append(([o[k], o[(k + 1) % n], i_[(k + 1) % n], i_[k]], D[2]))
    # knife marks and carrot stain
    for _ in range(11):
        x, y, a = r.uniform(-6, 4), r.uniform(-4, 4), r.uniform(60, 120)
        top.append((leaf(x, y, r.uniform(1.4, 3.2), .09, a, 3), D[2]))
    for _ in range(26):   # chopped herbs, thickest by the sprigs
        top.append((leaf(3.4 + r.gauss(0, 1.9), -1.8 + r.gauss(0, 1.8), r.uniform(.35, .7), .24, r.uniform(0, 180), 3), r.choice((T[1], T[2]))))
    top += [(wobble(-4.6, 1.6, 2.1, r, 12, .2, 1.5), lambda c: mix(c, A[1], .35)), (wobble(-1.2, 2.8, 1.0, r, 10, .2, .8), lambda c: mix(c, A[1], .3))]
    # the hand hole at the east end
    top += [(rrect(7.05, -2.6, 8.75, 2.6, .85, 4), D[2]), (rrect(7.25, -2.4, 8.55, 2.4, .65, 4), D[3])]
    # body: big cut edge, staves drawn on the sides
    o = rrect(-10, -7, 10, 7, 1.8, 3)
    o = [(x, -y) for x, y in o]
    q = inset(o, ch)
    m.loft([[(x, .35, z) for x, z in inset(o, .3)], [(x, .65, z) for x, z in o], [(x, h - ch, z) for x, z in o], [(x, h, z) for x, z in q]], [D[3], D[1], mix(D[0], E[0], .15)], True)
    m.sheet([([(x, -z) for x, z in q], D[0])] + top[1:], (0, h, 0), (1, 0, 0), (0, 0, -1))
    # stave ends as slim lines on the two short sides, and four feet
    for s in (-1, 1):
        for i in range(1, 7):
            zz = -7 + 2 * i
            if abs(zz) < 5.1:
                m.sheet([(rect(-.06, .7, .06, h - ch - .05), D[2])], (s * 10.04, 0, zz), (0, 0, -s), (0, 1, 0))
        for z_ in (-5, 5):
            m.lathe([(1.0, 0), (1.0, .5)], G[2], 10, cx=s * 7.6, cz=z_)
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


def sugar_cubes():
    """7 x 3.5 x 7: an open paper box of sugar cubes, one side torn down, cubes on top in a loose heap."""
    m = Mesh()
    r = rng(40)
    top, side, low = (1., 1., 1.), mix((1., 1., 1.), F[0], .45), mix(F[0], F[1], .6)   # cold white: warm white turns to stone in the shade

    def cube(x, y, z, yaw=0.0, tx=0.0, tz=0.0, s=1.0, skip='B'):
        t = Mesh()
        sp = lambda k: [(rect(u, v, u + .1, v + .1), c) for u, v, c in ((r.uniform(-.42, .32), r.uniform(-.42, .32) + (0 if k == 'T' else .6), r.choice(((1., 1., 1.), F[2], F[1], (1., 1., 1.)))) for _ in range(3))]
        cbox(t, 0, -.6 * s, 0, 1.2 * s, 1.2 * s, 1.2 * s, {'T': top, 'S': side, 'N': side, 'E': side, 'W': side, 'B': side}, .13, (1., 1., 1.), {k: sp(k) for k in 'TSNEW'}, skip, low=low)
        m.join(t, lambda p: (lambda q: (q[0] + x, q[1] + y, q[2] + z))(rot(p, tx, yaw, tz)))
    # the paper box: 2.9 high, the north-west corner torn down to 1.6
    w = 3.5
    deco = lambda wd: [(rect(-9, 1.7, 9, 9), T[1]), (rect(-9, 1.55, 9, 1.7), E[0])] + [(turn(rect(-.36, -.36, .36, .36), 45, x, .85), E[0]) for x in (-2.25, -.75, .75, 2.25)]
    hi = 2.9
    panel(m, 'S', rect(-w, 0, w, hi), 0, w, .16, B[1], B[0], deco(7), E[0])
    panel(m, 'E', rect(.17 - w, 0, w - .17, hi), 0, w, .16, B[1], B[0], deco(7), E[0])
    panel(m, 'N', [(-w, 0), (w, 0), (w, 1.75), (2.9, 1.55), (2.3, 2.1), (1.7, 1.9), (1.1, 2.5), (.6, 2.35), (.2, hi), (-w, hi)], 0, w, .16, B[1], B[0], deco(7), E[0])
    panel(m, 'W', [(.17 - w, 0), (w - .17, 0), (w - .17, hi), (-.2, hi), (-.6, 2.35), (-1.1, 2.5), (-1.7, 1.9), (-2.3, 2.1), (-2.9, 1.55), (.17 - w, 1.75)], 0, w, .16, B[1], B[0], deco(7), E[0])
    m.rbox(0, .05, 0, 6.6, 1.7, 6.6, P[3], .1, 1, .05)
    # one cube is gone from the torn corner, the lower layer shows there; more lie loose on top
    g = [-2.62 + 1.31 * i for i in range(5)]
    cube(g[0], 1.3, g[0])
    for a, x in enumerate(g):
        for b, z in enumerate(g):
            if a + b > 0:
                cube(x + r.uniform(-.03, .03), 2.42 + r.uniform(-.04, .04), z + r.uniform(-.03, .03), r.uniform(-4, 4))
    for x, z, yw, tx, tz in ((1.9, 1.6, 22, 0, 0), (.1, 2.3, -14, 8, 0), (2.2, -.5, 8, 0, 10), (.5, .3, 38, 0, 0), (-1.6, 2.2, 12, 0, -9), (1.6, -2.1, 30, 12, 8)):
        cube(x, 2.92, z, yw, tx, tz, .97)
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


COVER_MESH = dict(Tins=tins, PopcornBag=popcorn_bag, Loaf=loaf_piece, MilkCarton=milk_carton, TeaBox=tea_box, CerealBox=cereal_box, BowlStack=bowl_stack, PastaJar=pasta_jar,
                  SaltShaker=salt_shaker, JamJar=jam_jar, Sponge=sponge, Butter=butter, TunaTin=tuna_tin, CookieStack=cookies, RollingPin=rolling_pin, Brownie=brownie,
                  ChoppingBoard=chopping_board, SugarCubes=sugar_cubes, PopcornDrift=popcorn_drift)
