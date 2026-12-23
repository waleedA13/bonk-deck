"""The microwave: the hero of the map. World axes, not local ones: it stands at x -9.5 to 36.5, z -10.5 to 23.5, front to the south.
Its front lost the door, its back is torn open: the tunnel between the two is the fight. Outside of the cover boxes there are only
things a player cannot hide behind: torn flaps above y 9, a tea towel 0.3 thick, the tray on the roof."""
import math
from kit_lib import FACES, Mesh, area2, cbox, circle, inset, leaf, mix, rect, ring, rng, rot, rrect, star, stroke, turn, wobble
from kit_pics import (A, B, C, D, E, F, G, P, S, T, W, CARROT, at, boom, bowl, carrot, cup, darker, fish, flake, fruit, hoop, house, leaf_pair, lighter, lite, loaf, milk_drop,
                      popcorn, soup, sun, toy)

TAU = 2 * math.pi
GLOWC = (1.0, .905, .71)   # lamp light painted on the walls
X0, X1, Z0, Z1 = -9.5, 36.5, -10.5, 23.5
CX0, CX1, CY = -6.5, 24.5, 22.0
TOP = 29.2


def clip(p, x0, y0, x1, y1):
    """Sutherland and Hodgman: a polygon inside a rectangle"""
    for ax, lim, sg in ((0, x0, 1), (0, x1, -1), (1, y0, 1), (1, y1, -1)):
        o = []
        for a, b in zip(p, p[1:] + p[:1]):
            ia, ib = (a[ax] - lim) * sg >= 0, (b[ax] - lim) * sg >= 0
            if ia:
                o.append(a)
            if ia != ib:
                t = (lim - a[ax]) / (b[ax] - a[ax])
                o.append(tuple(a[k] + (b[k] - a[k]) * t for k in (0, 1)))
        p = o
        if len(p) < 3:
            return []
    return p


def face(side, x, y, z):
    """(u, out, -v) of a plaque -> the map: u to the right and v up as you look at that side"""
    n, u, v = FACES[side]
    o = (x, y, z)
    return lambda p: tuple(o[k] + u[k] * p[0] + n[k] * p[1] - v[k] * p[2] for k in range(3))


def plaque(m, fr, outline, h, top, side=None, ch=0.0, edge=None, polys=(), y0=0.0):
    """a flat shape standing out of a wall; outline and pictures in (u, v)"""
    f = lambda p: [(x, -y) for x, y in p]
    return m.slab(f(outline), y0, h, top, side, ch, edge, fr, [(f(p), c) for p, c in polys])


def knob(m, fr, prof, cols, n=20, u=0.0, v=0.0):
    return m.lathe(prof, None, n, cx=u, cz=-v, xf=fr, cols=cols)


def button(m, fr, u, v, w, h, icon, s, col=None, edge=None):
    plaque(m, fr, rrect(u - w / 2, v - h / 2, u + w / 2, v + h / 2, .35, 2), .24, col or E[0], E[2], .12, edge or E[1], at(icon, u, v, s))


def wall_strip(m, pts, a, b, col, inward=True):
    """the cut edge of a hole: joins an outline (list of 3D points) to the same outline moved"""
    n = len(pts)
    q = [a(p) for p in pts] + [b(p) for p in pts]
    F_ = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    t = Mesh().add(q, F_ if inward else [f[::-1] for f in F_], col, False)
    return m.join(t)


def jag(pts, r, lo, hi, step):
    """a torn line: walks along pts and throws every point sideways (to the left of the walk) by lo to hi"""
    out = []
    for (x0, y0), (x1, y1) in zip(pts, pts[1:]):
        d = math.hypot(x1 - x0, y1 - y0)
        k = max(1, round(d / step))
        nx, ny = -(y1 - y0) / d, (x1 - x0) / d
        for i in range(k):
            t = i / k
            w = (hi if len(out) % 2 else lo) * r.uniform(.7, 1.25)
            out.append((x0 + (x1 - x0) * t + nx * w, y0 + (y1 - y0) * t + ny * w))
    return out


def flap(m, a, b, out, up, l, curl, w1=.35, tone=0, seg=3, th=.16):
    """A torn strip of steel skin: rooted on the line a to b, leaving along `out`, bending toward `up`, l long, w1 = width of the tip."""
    from mathutils import Vector
    a, b, out, up = Vector(a), Vector(b), Vector(out).normalized(), Vector(up).normalized()
    mid, half = (a + b) / 2, (b - a) / 2
    L, p, ang = [], mid.copy(), 0.0
    for i in range(seg + 1):
        t = i / seg
        L.append((p.copy(), 1 - (1 - w1) * t ** 1.3, ang))
        d = out * math.cos(ang) + up * math.sin(ang)
        p = p + d * (l / seg)
        ang += math.radians(curl) / seg
    V, Fc, Cc = [], [], []
    for p, w, an in L:
        n = (up * math.cos(an) - out * math.sin(an)) * th / 2
        V += [p - half * w + n, p + half * w + n, p + half * w - n, p - half * w - n]
    ins, outs = (S[0], S[1], mix(S[0], S[1], .5))[tone % 3], E[1]
    for i in range(seg):
        q = 4 * i
        for k, c in ((0, ins), (1, S[2]), (2, outs), (3, S[2])):
            j = (k + 1) % 4
            Fc.append((q + k, q + j, q + 4 + j, q + 4 + k))
            Cc.append(c)
    Fc.append(tuple(4 * seg + k for k in range(4)))
    Cc.append(S[2])
    t = Mesh().add([tuple(v) for v in V], Fc, Cc, False)
    # turn every face outwards by looking at the strip's own middle
    F2 = []
    for k, f in enumerate(t.F):
        c = sum((Vector(t.V[i]) for i in f), Vector()) / len(f)
        nn = (Vector(t.V[f[1]]) - Vector(t.V[f[0]])).cross(Vector(t.V[f[2]]) - Vector(t.V[f[0]]))
        i = min(k // 4, seg - 1)
        mm = (L[i][0] + L[i + 1][0]) / 2
        F2.append(f if nn.dot(c - mm) > 0 else f[::-1])
        if F2[-1] is not f:
            t.C[k] = t.C[k][::-1]
    t.F = F2
    return m.join(t)


def star_():
    return [(star(0, 0, 1.05, 5, .5), A[1]), (star(0, 0, .7, 5, .5), A[0])]


def outline():
    """the case seen from the front: soft top corners, small feet corners, counter-clockwise"""
    def arc(cx, cy, r, a, n):
        return [(cx + r * math.cos(math.radians(a + 90 * i / n)), cy + r * math.sin(math.radians(a + 90 * i / n))) for i in range(n + 1)]
    return arc(X1 - 3, TOP - 3, 3, 0, 5) + arc(X0 + 3, TOP - 3, 3, 90, 5) + [(X0, 0), (X1, 0)]


SLOT = lambda x0, x1, y, h=.62: [(rrect(x0, y, x1, y + h, .3, 2), G[3]), (rrect(x0 + .1, y - .16, x1 - .1, y + .1, .1, 1), E[0])]


def slots(cu, y0, w, k, step=1.45):
    out = []
    for i in range(k):
        out += SLOT(cu - w / 2, cu + w / 2, y0 + step * i)
    return out


def pressed(x0, y0, x1, y1, r=1.4):
    """a panel stamped into the sheet: light below, shade above"""
    return [(rrect(x0, y0, x1, y1, r, 3), E[2]), (rrect(x0 + .1, y0 - .02, x1 - .0, y1 - .32, r, 3), E[0]), (rrect(x0 + .32, y0 + .3, x1 - .3, y1 - .32, r - .2, 3), mix(E[1], E[2], .22))]


def paper(m, fr, u, v, w, h, pics, deg=0.0, back=None, mag=None):
    """a sheet held by a magnet"""
    n0 = len(m.F)
    f = lambda p: turn(p, deg, u, v)
    plaque(m, fr, f(rect(-w / 2, -h / 2, w / 2, h / 2)), .1, back or P[0], P[3], polys=[(f(p), c) for p, c in pics])
    c = mag or B[1]
    x, y = turn([(0, h / 2 - .5)], deg, u, v)[0]
    knob(m, fr, [(.5, .1), (.5, .32), (.36, .45), (.01, .47)], [mix(c, (0, 0, 0), .25), c, lite(c)], 10, x, y)
    m.thin(n0)


def sticker(m, fr, u, v, pic, s):
    n0 = len(m.F)
    plaque(m, fr, circle(u, v, 1.25 * s + .12, 16), .16, E[0], E[2], .05, E[0], at(pic, u, v, s * .85))
    m.thin(n0)


def drops(notes, dots):
    """painted drop shadows for notes (u, v, w, h, turn) and stickers (u, v, s)"""
    d = darker(.13)
    return [([(x + .22, y - .3) for x, y in turn(rect(-w / 2, -h / 2, w / 2, h / 2), a, u, v)], d) for u, v, w, h, a in notes] + [(circle(u + .16, v - .24, 1.25 * s + .14, 16), d) for u, v, s in dots]


def burst(x, y, box, n, reach, r, turn_=0.0):
    """a comic burst round (x, y): n long spikes, uneven, that stop inside box = (x0, y0, x1, y1)"""
    out = []
    for i in range(2 * n):
        a = math.radians(turn_ + 180 * i / n + (r.uniform(-4, 4) if i % 2 else 0))
        ca, sa = math.cos(a), math.sin(a)
        q = reach * (r.uniform(.86, 1.12) if i % 2 == 0 else r.uniform(.5, .58))
        room = min([((box[2] if ca > 0 else box[0]) - x) / ca if abs(ca) > 1e-6 else 99, ((box[3] if sa > 0 else box[1]) - y) / sa if abs(sa) > 1e-6 else 99])
        q = min(q, room * (1 if i % 2 == 0 else .8))
        out.append((x + q * ca, y + q * sa))
    return out


def ribbon(pts, w):
    """a wide line as one shape (a stroke makes one box per step), ends cut round"""
    L, R_ = [], []
    for i, (x, y) in enumerate(pts):
        a, b = pts[max(0, i - 1)], pts[min(len(pts) - 1, i + 1)]
        d = math.hypot(b[0] - a[0], b[1] - a[1])
        nx, ny = -(b[1] - a[1]) / d * w / 2, (b[0] - a[0]) / d * w / 2
        k = .55 if i in (0, len(pts) - 1) else 1
        L.append((x + nx * k, y + ny * k)), R_.append((x - nx * k, y - ny * k))
    return L + R_[::-1]


def big_bowl(x, y, w, c, band, steam, high):
    """a steaming bowl w wide, foot at y, steam up to high"""
    h = .38 * w
    top = y + .06 * w + h
    arc = [(x - w / 2 + w * i / 18, y + .06 * w + h * (1 - math.sin(math.pi * i / 18) ** .62)) for i in range(19)]
    out = [([(x - .2 * w, y + .09 * w), (x + .2 * w, y + .09 * w), (x + .23 * w, y), (x - .23 * w, y)], c), (arc[::-1], c)]
    if band:
        out.append(([(x - .487 * w, top - .08 * w), (x + .487 * w, top - .08 * w), (x + .45 * w, top - .18 * w), (x - .45 * w, top - .18 * w)], band))
    for k in (-1, 0, 1):
        y0, y1 = top + .75, high - (0 if k == 0 else 1.6)
        line = [(x + k * .28 * w + .07 * w * math.sin(t * .8 + (0 if k else math.pi)), y0 + (y1 - y0) * t / 10) for t in range(11)]
        out.append((ribbon(line, .11 * w), steam))
    return out


def sign(x0, y0, x1, y1, main, rim, dark, pic):
    """an outer wall painted in its own colour, with one huge picture and the shade that picture throws. pic(dx, dy, colour)"""
    out = [(rrect(x0 - .3, y0 - .3, x1 + .3, y1 + .3, 2.2, 4), E[3]), (rrect(x0 - .22, y0 - .12, x1 + .22, y1 + .3, 2.1, 4), E[0]), (rrect(x0, y0, x1, y1, 1.9, 4), rim), (rrect(x0 + .75, y0 + .75, x1 - .75, y1 - .75, 1.4, 4), main)]
    return out + pic(.38, -.42, dark) + pic(0, 0, None)


def body():
    m = Mesh()
    r = rng(5)
    o = outline()
    ch = .55
    q = [(x * 1.0, y) for x, y in o]
    qi = []
    for x, y in o:   # the front face is a little smaller than the case
        cx, cy = min(max(x, X0 + 3), X1 - 3), min(y, TOP - 3)
        dx, dy = x - cx, y - cy
        d = math.hypot(dx, dy) or 1
        qi.append((x - dx / d * ch, y - dy / d * ch) if dy > 0 or abs(dx) > 0 else (x, y))
    qi[-2], qi[-1] = (X0 + ch, 0), (X1 - ch, 0)
    n = len(o)
    warm = lambda c, t: mix(c, A[0], t)
    # skin round the case: corners and roof edges by hand, the two sides as painted sheets
    F_, V_, C_ = [], [], []
    zs = [Z1, Z1 - ch, Z0 + ch, Z0]
    ringz = [[(x, y, zs[0]) for x, y in qi], [(x, y, zs[1]) for x, y in q], [(x, y, zs[2]) for x, y in q], [(x, y, zs[3]) for x, y in qi]]
    for b in range(3):
        for i in range(n - 1):   # the last side is the floor
            j = i + 1
            if i == n - 2:
                continue
            side = b == 1 and i in (11, n - 1)
            if side:
                continue
            col = E[0] if b != 1 else (E[0] if 1 <= i <= 10 and i != 5 else E[1])
            i0 = len(V_)
            V_ += [ringz[b][i], ringz[b][j], ringz[b + 1][j], ringz[b + 1][i]]
            F_.append((i0, i0 + 3, i0 + 2, i0 + 1))
            C_.append(col)
        # right side: from the last point (X1, 0) up to the first (X1, TOP - 3)
        if b != 1:
            i0 = len(V_)
            V_ += [ringz[b][n - 1], ringz[b][0], ringz[b + 1][0], ringz[b + 1][n - 1]]
            F_.append((i0, i0 + 3, i0 + 2, i0 + 1))
            C_.append(E[0])
    t = Mesh().add(V_, F_, C_, True)
    m.join(t)
    foot = lambda a, b: [(rect(a, 0, b, .9), E[3]), (rect(a, .9, b, 1.15), E[2])]
    # ---- west side: coordinates (z, y)
    a, b, hh = Z0 + ch, Z1 - ch, TOP - 3
    band = lambda a, b: [(rect(a, 24.9, b, 25.75), B[1]), (rect(a, 25.75, b, 26.0), B[0]), (rect(a, 1.15, b, 1.5), B[1])]
    even = lambda a_, b_: [((a_ + (b_ - a_) * i / 8, 0), (a_ + (b_ - a_) * i / 8, hh)) for i in range(1, 8)] + [((a_, y), (b_, y)) for y in (3.4, 6.8, 10.2, 13.6, 17, 20.4, 23.6)]
    # the two outer walls must never be mixed up: west, the fridge side, is blueberry with popcorn that bursts; east, the toaster side, is
    # apricot, broken open at eye height, with a hot bowl over it
    r2 = rng(41)
    bx = (a + 2.3, 3.7, b - 2.3, 23.0)
    west = [(rect(a, 0, b, hh), E[1])] + foot(a, b) + sign(a + 1.3, 2.7, b - 1.3, 24.0, B[1], B[0], B[2], lambda dx, dy, c: [])
    west += [([(x + .35, y - .4) for x, y in burst(12.6, 8.4, (bx[0], bx[1] + .4, bx[2] - .35, bx[3]), 13, 13.5, rng(42), 7)], B[2]), (burst(12.6, 8.4, bx, 13, 13.5, rng(42), 7), A[1]), (burst(12.6, 8.2, (4, 4.6, 20.2, 18), 11, 8.6, r2, 21), A[0])]
    for x, y, s_, g in ((12.4, 7.6, 3.5, -8), (4.2, 13.4, 1.7, 24), (18.6, 15.8, 1.75, -30), (10.6, 19.4, 2.1, 12), (-3.6, 7.4, 1.5, 40), (.6, 19.9, 1.3, -20)):
        west += at([(popcorn(12 if s_ > 3 else 8)[0][0], B[2])], x + .12 * s_, y - .14 * s_, s_, g) + at(popcorn(12 if s_ > 3 else 8), x, y, s_, g)
    for x, y, g in ((-4.6, 13.6, 30), (20.0, 20.2, -40), (5.4, 21.6, 70), (-6.0, 4.8, -20), (3.4, 5.6, 15)):   # seeds that did not pop
        west += [(leaf(x + .1, y - .12, 1.5, .95, g), B[2]), (leaf(x, y, 1.5, .95, g), D[2]), (leaf(x - .1, y + .1, .8, .4, g), D[0])]
    west += band(a, b)
    m.sheet(west, (X0, 0, 0), (0, 0, 1), (0, 1, 0), even(a, b))
    # ---- east side: coordinates (-z, y)
    bowl_ = lambda dx, dy, c: big_bowl(-6.5 + dx, 13.1 + dy, 10.6, c or E[0], None if c else T[1], c or E[0], 23.0 + dy)
    east = [(rect(-b, 0, -a, hh), E[1])] + foot(-b, -a) + sign(-b + 1.3, 2.7, -a - 1.3, 24.0, mix(A[0], A[1], .62), A[0], A[2], bowl_)
    for i in range(4):   # big air slots; the last one hangs off its left end
        g, x_, y_ = (-13, -20.0, 5.6) if i == 0 else (0, -20.0, 4.0 + 2.05 * i)
        f_ = lambda p: turn([(x - x_, y - y_) for x, y in p], g, x_, y_)
        east += [(f_(rrect(x_, y_ - .1, x_ + 11.4, y_ + 1.25, .5, 3)), G[2]), (f_(rrect(x_ + .1, y_ - .45, x_ + 11.3, y_ + .3, .3, 2)), A[0]), (f_(rrect(x_ + .1, y_ - .45, x_ + 11.3, y_ - .18, .12, 2)), A[2])]
    # the hole: soot, a bright torn edge, and what sits behind it, so it reads as broken and never as open
    HOLE = (2.0, 6.7)
    r3 = rng(77)
    east += [(burst(*HOLE, (-8.2, 2.9, 10.0, 13.6), 11, 9.0, r3, 12), lambda c: mix(c, C[1], .34)), (burst(*HOLE, (-6.4, 3.0, 10.0, 12.6), 10, 6.9, r3, 30), lambda c: mix(c, C[2], .5))]
    torn = [(HOLE[0] + (4.6 if i % 2 else 3.35) * r3.uniform(.88, 1.12) * math.cos(TAU * i / 22), HOLE[1] + (3.7 if i % 2 else 2.7) * r3.uniform(.88, 1.1) * math.sin(TAU * i / 22)) for i in range(22)]
    sm = lambda p, k: [(HOLE[0] + (x - HOLE[0]) * k, HOLE[1] + (y - HOLE[1]) * k) for x, y in p]
    east += [(torn, S[0]), (sm(torn, .9), S[2]), (sm(torn, .82), G[2])]
    guts = [(rrect(-.2, 7.0, 4.2, 9.2, .2, 2), T[2]), (rrect(.0, 7.2, 4.0, 9.0, .2, 2), T[1])] + [(circle(x, y, .22, 7), A[0]) for x, y in ((.6, 7.7), (1.5, 8.5), (3.4, 7.7))] + [(rrect(1.9, 7.6, 3.0, 8.4, .1, 1), G[2])]
    for k_, pts in ((A[1], [(-.6, 6.2), (.8, 6.9), (2.2, 5.6), (4.6, 6.2)]), (E[0], [(-.2, 5.2), (1.4, 5.9), (3.0, 4.9), (4.6, 5.3)]), (B[0], [(1.0, 9.0), (.2, 7.4), (-.9, 7.9)])):
        guts.append((ribbon(smooth(pts, 2), .32), k_))
    east += guts
    for x, y, s_, g in ((3.9, 5.6, 1.25, 15), (.5, 5.2, .95, -25)):   # popcorn blew in
        east += at([(popcorn(9)[0][0], C[2])], x + .12, y - .14, s_, g) + at(popcorn(9), x, y, s_, g)
    east += band(-b, -a)
    m.sheet(east, (X1, 0, 0), (0, 0, -1), (0, 1, 0), even(-b, -a))
    for k, (g, w_, l) in enumerate(((20, 1.9, 2.3), (78, 1.6, 1.9), (128, 2.0, 2.6), (196, 1.7, 2.2), (252, 1.8, 1.7), (318, 1.9, 2.1))):   # skin peeled back round the hole, never more than half a stud out
        c_, s_ = math.cos(math.radians(g)), math.sin(math.radians(g))
        u, v = HOLE[0] + 3.75 * c_, HOLE[1] + 3.0 * s_
        flap(m, (X1 + .13, v + w_ / 2 * c_, -(u - w_ / 2 * s_)), (X1 + .13, v - w_ / 2 * c_, -(u + w_ / 2 * s_)), (.03, s_, -c_), (1, 0, 0), l, 17, (.2, .35, .15, .3, .25, .2)[k], k, 2)
    # ---- roof
    m.sheet([(rect(X0 + 3, -(Z1 - ch), X1 - 3, -(Z0 + ch)), E[1])], (0, TOP, 0), (1, 0, 0), (0, 0, -1))
    # ---- front: a trim band round the mouth, stubs of the hinges, the control panel
    hole = rect(CX0, -1, CX1, CY)
    band = lambda d: [(CX0 - d, -1), (CX1 + d, -1), (CX1 + d, CY + d * .8), (CX0 - d, CY + d * .8)]
    pan = rrect(25.55, 1.5, 35.6, 27.2, 1.2, 3)
    front = [(qi, E[1])] + foot(X0, X1) + [(band(1.35), E[0]), (band(1.1), B[1]), (band(.5), B[0]), (band(.28), S[2]), (rrect(25.35, 1.3, 35.8, 27.4, 1.3, 3), E[3]), (pan, None), (hole, None)]
    front += slots(6.0, 25.0, 13, 2, 1.5)
    # torn enamel where the hinges were
    for y in (3.6, 18.6):
        front.insert(-2, (wobble(-8.15, y, 1.15, r, 11, .25, 1.7), S[2]))
        front.insert(-2, (wobble(-8.15, y, .8, r, 9, .25, 1.3), S[3]))
    m.sheet(front, (0, 0, Z1), (1, 0, 0), (0, 1, 0))
    fs = face('S', 0, 0, Z1)
    for y in (3.6, 18.6):
        m.rbox(-8.15, y - .8, Z1 - .1, .9, 1.6, .5, S[1], .12, 1, .1, S[0], S[0], foot=False)
        m.tube([(-8.15, y - 1.15, Z1 + .12), (-8.15, y + 1.15, Z1 + .12)], .3, S[1], 8)
    # control panel: sunk 0.3, dark glass
    wall_strip(m, [(x, y) for x, y in pan], lambda p: (p[0], p[1], Z1), lambda p: (p[0], p[1], Z1 - .3), G[3])
    m.sheet([(pan, G[2]), (rrect(26.05, 2.0, 35.1, 26.7, .9, 3), G[1]), (rrect(26.25, 2.2, 34.9, 26.5, .8, 3), G[2])], (0, 0, Z1 - .3), (1, 0, 0), (0, 1, 0))
    fp = face('S', 0, 0, Z1 - .3)
    # the lit window's frame; the light itself is its own Neon mesh
    fr_ = rrect(26.7, 20.6, 34.45, 25.9, .7, 3)
    plaque(m, fp, fr_, .22, G[3], G[3], .08, G[1])
    # dial with a ring of little pictures
    dc = (30.55, 15.6)
    knob(m, fp, [(3.55, .0), (3.55, .1), (3.45, .16), (.01, .16)], [G[1], S[2], G[1]], 28, *dc)
    knob(m, fp, [(2.75, .1), (2.75, .3), (2.55, .45), (.01, .45)], [B[2], B[0], B[1]], 24, *dc)
    plaque(m, fp, turn(rrect(-.55, -2.5, .55, 2.5, .5, 3), -38, *dc), .3, B[0], B[2], .1, mix(B[0], (1, 1, 1), .4), [(turn(rrect(-.18, 1.3, .18, 2.2, .15, 2), -38, *dc), E[0])], y0=.42)
    for k in range(9):
        t = math.radians(230 - 35 * k)
        x, y = dc[0] + 3.1 * math.cos(t), dc[1] + 3.1 * math.sin(t)
        knob(m, fp, [(.17, .15), (.17, .22), (.01, .22)], [E[0], E[0]], 7, x, y)
    icons = ((popcorn(), .62), (at(bowl(T[1], T[0]), 0, .1, .95) + [(q, B[1]) for x in (-.4, 0, .4) for q in stroke([(x, .35), (x + .14, .6), (x - .06, .85)], .14)], .55), (loaf(D[2]), .62), (fish(B[1], B[0]), .5), (milk_drop(B[1], F[0]), .58), (cup(T[1], E[0]), .48), (carrot(), .56), (flake(B[1]), .58), (fruit(), .58))
    for k, (pic, s) in enumerate(icons):
        button(m, fp, 27.55 + 3.0 * (k % 3), 10.55 - 2.1 * (k // 3), 2.65, 1.8, pic, s)
    plaque(m, fp, rrect(26.4, 2.6, 34.7, 4.7, .5, 3), .28, T[1], T[3], .14, T[0], [(rrect(28.2, 3.35, 32.9, 3.95, .25, 2), T[0])])
    # ---- back: torn open. Coordinates (-x, y)
    neg = lambda p: [(-x, y) for x, y in p]
    # the skin stops at a torn line; steel shows round the mouth, soot is painted into the enamel
    tear = [(CX0 - .0, 0)] + jag([(CX0, 0), (CX0, CY), (CX1, CY), (CX1, 0)], r, .5, 1.7, 1.9) + [(CX1, 0)]
    tear = [(max(X0 + .75, min(x, 26.0)), max(0, y)) for x, y in tear]
    tear[0], tear[-1] = (CX0, -1), (CX1, -1)
    lip = [(x + (.22 if x < CX0 + .1 else -.22 if x > CX1 - .1 else 0), y - (.25 if y > CY else 0)) for x, y in tear]
    rec = [(26.6, 2.0), (28.2, 1.5), (30.4, 2.2), (32.6, 1.4), (35.0, 2.4), (35.4, 6.0), (34.9, 9.0), (35.6, 12.0), (35.0, 15.5), (35.5, 18.5), (34.2, 22.6), (31.8, 21.7), (29.8, 23.2), (27.4, 22.0),
           (26.7, 18.2), (27.3, 14.4), (26.5, 10.6), (27.2, 6.4)]
    grow = lambda p, k, cx, cy: [(cx + (x - cx) * k, cy + (y - cy) * k) for x, y in p]
    skin = [(neg(qi), E[1])] + [(neg(p), c) for p, c in foot(X0, X1)]
    for _ in range(5):
        skin.append((neg(wobble(r.uniform(-7, 24), r.uniform(25.2, 27.6), r.uniform(.4, 1.0), r, 10, .3)), E[2]))
    skin += [(neg(grow(rec, 1.07, 31, 12)), S[0]), (neg(rec), None), (neg(grow(tear, 1.012, 9, 11)), S[0]), (neg(tear), S[2]), (neg(lip), S[3]), (neg(rect(CX0, -1, CX1, CY)), None)]
    soot = lambda p, c: c

    def shade(p, c):
        x, y = -p[0], p[1]
        d = max(CX0 - x, x - CX1, y - CY, 0)
        d2 = min(math.hypot(x - a_, y - b_) for a_, b_ in rec)
        t = max(0, 1 - d / 3.4) * .62 + max(0, 1 - d2 / 1.8) * .3
        return mix(c, C[1], min(.75, t)) if c[0] > .8 else c
    grid_ = [((-X1, y), (-X0, y)) for y in (4, 8, 12, 16, 20, 23.2, 24.4, 25.8)] + [((x, 0), (x, TOP)) for x in (-29, -25.9, -20, -14, -9, -4, 1, 6.4, 8.2)]
    m.sheet(skin, (0, 0, Z0), (-1, 0, 0), (0, 1, 0), grid_, shade=shade)
    # the open side of the control block
    dz = .95
    wall_strip(m, neg(rec), lambda p: (-p[0], p[1], Z0), lambda p: (-p[0], p[1], Z0 + dz), S[2], area2(neg(rec)) > 0)
    m.sheet([(neg(rect(24.9, .1, 36.1, 24.6)), G[2]), (neg(rrect(27.4, 13.2, 34.6, 21.4, .4, 2)), T[3]), (neg(rrect(27.7, 13.5, 34.3, 21.1, .3, 2)), T[2])]
            + [(q, T[1]) for pts in ([(28.4, 14.2), (28.4, 17), (30, 18.6), (30, 20.6)], [(29.2, 14), (29.2, 16.4), (31.4, 18.4)], [(33.6, 14.2), (33.6, 18.8), (32, 20.4)]) for q in stroke(neg(pts), .2)]
            + [(neg(circle(x, y, .3, 8)), D[1]) for x, y in ((28.4, 14.2), (30, 20.6), (31.4, 18.4), (33.6, 14.2), (32, 20.4), (29.2, 14))], (0, 0, Z0 + dz), (-1, 0, 0), (0, 1, 0))
    fb = face('N', 0, 0, Z0 + dz)
    u, v = -31.0, 6.3
    knob(m, fb, [(3.7, 0), (3.7, .75), (3.35, .85), (3.1, .75), (3.1, .1), (.01, .1)], [S[2], S[0], S[1], S[3], G[3]], 24, u, v)
    for k in range(6):
        t = 60 * k
        bl = turn([(.5, -.35), (2.8, -1.05), (3.0, .5), (.6, .5)], t, u, v)
        plaque(m, fb, bl, .3 + .1 * (k % 2), S[1] if k % 2 else S[0], S[2])
    knob(m, fb, [(.95, .1), (.95, .6), (.7, .8), (.01, .8)], [B[2], B[0], B[1]], 14, u, v)
    # coil, capacitor, chip, wires
    cbox(m, 29.3, 17.2, Z0 + dz - .42, 2.9, 3.4, .84, S[2], .15, S[1], skip='BS')
    for k in range(4):
        cbox(m, 29.3, 17.55 + .72 * k, Z0 + dz - .46, 3.3, .5, .9, D[2], .12, D[1], skip='S')
    m.tube([(33.0, 15.0, Z0 + .52), (33.0, 19.2, Z0 + .52)], .5, B[1], 10)
    m.tube([(33.0, 15.7, Z0 + .52), (33.0, 16.1, Z0 + .52)], .56, E[0], 10)
    for c, pts in ((T[0], [(30.4, 17.2), (31.6, 13.6), (30.6, 12.2), (31.4, 10.2)]), (A[1], [(33, 15), (33.6, 12.8), (32.6, 11.6), (33.0, 9.6)]), (E[0], [(28.6, 17.2), (27.9, 14.6), (28.8, 12.4), (28.3, 9.4)])):
        P_ = smooth(pts, 3)
        m.tube([(x, y, Z0 + .42) for x, y in P_], .2, c, 6)
    # torn flaps: high ones stand well out, low ones stay flat on the wall
    for k, (xa, xb, l, cu) in enumerate(((-6.2, -2.2, 3.6, 80), (-1.6, 3.6, 5.0, 95), (4.2, 8.0, 3.2, 70), (8.8, 14.2, 5.6, 100), (15.0, 18.4, 3.4, 80), (19.2, 24.2, 4.6, 92))):
        flap(m, (xb, CY + .25, Z0), (xa, CY + .55 * (k % 2) + .2, Z0), (0, .12, -1), (0, 1, 0), l, cu, (.35, .2, .5, .28, .4, .3)[k], k)
    for k, (ya, yb, l, cu) in enumerate(((9.5, 13.0, 1.9, 75), (13.8, 18.4, 2.6, 95), (19.0, 21.6, 1.7, 80))):
        flap(m, (CX0 - .15, ya, Z0), (CX0 - .15, yb, Z0), (0, 0, -1), (-1, 0, 0), l, cu, .3, k + 1)
        flap(m, (CX1 + .15, yb - .6, Z0), (CX1 + .15, ya - .3, Z0), (0, 0, -1), (1, 0, 0), l * .9, cu, .4, k)
    # ---- inside
    lampx, lampz = 9, 6.5

    def glow(x, y, z, c):
        """the lamp's light on the walls: a bright pool under it, then a clear step down to toasted corners"""
        d = math.sqrt(((x - lampx) / 1.35) ** 2 + ((y - 21.5) * 1.1) ** 2 + ((z - lampz) * .92) ** 2)
        k = max(0.0, min(1.0, 1 - (d - 11) / 15))
        k = k * k * (3 - 2 * k)
        c = mix(mix(c, mix(D[1], D[2], .3), (1 - k) * .18), GLOWC, .8 * k)
        return mix(c, A[0], .5 * max(0, 1 - y / 7) * max(0, 1 - abs(z - lampz) / 12)) if y < 7 else c   # the lit floor shines back up
    inner = D[0]
    gl = [((u_, 0), (u_, CY)) for u_ in range(-23, 24, 3)] + [((-30, v_), (30, v_)) for v_ in (2.5, 5, 7.5, 10, 12.5, 15, 17, 19, 20.5)]

    def side(sgn, x):
        k = lambda p: [(sgn * z, y) for z, y in p]   # pictures drawn in (z, y)
        pol = [(k(rect(Z0, 0, Z1, CY)), inner), (k(rect(Z0, 0, Z1, .8)), D[2])]
        for y in (8.2, 14.6):
            pol += [(k(rrect(-8.5, y, 21.5, y + 1.1, .5, 2)), D[2]), (k(rrect(-8.5, y + .35, 21.5, y + 1.2, .45, 2)), P[1])]
        for _ in range(10):
            z, y, q = r.uniform(-6, 21), r.uniform(1.6, 13), r.uniform(.25, .8)
            c = r.choice((D[2], C[0], mix(D[2], D[3], .5), D[2]))   # browns only: the colour guard turns apricot and carrot red here, and red splats are blood
            pol.append((k(wobble(z, y, q * 1.25, r, 11, .28, q * .8)), c))
            for _ in range(3 + int(q * 4)):   # what flew off it
                g, d = r.uniform(0, TAU), q * r.uniform(1.6, 2.7)
                pol.append((k(circle(z + d * math.cos(g), max(1.0, y + d * .8 * math.sin(g)), r.uniform(.08, .2), 6)), c))
        # the cone of the lamp, drawn as two steps of light: outside of it the wall is toasted
        for w0, w1, t in ((6.6, 13.2, .2), (4.8, 10.6, .22)):
            for sg in (-1, 1):
                e = Z1 + 1 if sg > 0 else Z0 - 1
                pol.append((k(clip([(lampz + sg * w0, CY), (e, CY), (e, 0), (lampz + sg * w1, 0)], Z0, 0, Z1, CY)), lambda c, t=t: mix(c, C[0], t)))
        # scorch at the blown end
        pol.append((k([(Z0, 0), (Z0 + 2.6, 0), (Z0 + 1.6, 3), (Z0 + 3.2, 6), (Z0 + 1.9, 9), (Z0 + 3.4, 12.5), (Z0 + 2.0, 16), (Z0 + 3.4, 19), (Z0 + 2.6, CY), (Z0, CY)]), lambda c: mix(c, C[1], .38)))
        pol.append((k([(Z0, 0), (Z0 + 1.0, 0), (Z0 + .7, 4), (Z0 + 1.6, 7), (Z0 + .8, 11), (Z0 + 1.7, 15), (Z0 + .8, 18), (Z0 + 1.2, CY), (Z0, CY)]), lambda c: mix(c, C[2], .5)))
        return pol
    ps = side(-1, CX0)
    m.sheet(ps, (CX0, 0, 0), (0, 0, -1), (0, 1, 0), gl, shade=lambda p, c: glow(CX0, p[1], -p[0], c))
    ps = side(1, CX1)
    ps += [(rrect(1.5, 9.8, 11.5, 14.0, .5, 2), E[3])] + [(circle(2.6 + 1.13 * i, 10.8 + 1.1 * j, .33, 7), G[3]) for i in range(8) for j in range(3)]
    m.sheet(ps, (CX1, 0, 0), (0, 0, 1), (0, 1, 0), gl, shade=lambda p, c: glow(CX1, p[1], p[0], c))
    ce = [(rect(CX0, Z0, CX1, Z1), D[0]), (rrect(-2.4, 2.2, 20.4, 10.8, 1.0, 3), D[2]), (rrect(-2.0, 2.6, 20.0, 10.4, .8, 3), GLOWC)]
    gc = [((x, Z0), (x, Z1)) for x in range(-3, 24, 3)] + [((CX0, z), (CX1, z)) for z in range(-8, 23, 3)]
    m.sheet(ce, (0, CY, 0), (1, 0, 0), (0, 0, 1), gc, shade=lambda p, c: glow(p[0], CY, p[1], c))
    for i in range(6):   # bars under the lamp
        m.tube([(-1.2 + 4.08 * i, CY - .02, 2.4), (-1.2 + 4.08 * i, CY - .75, 3.0), (-1.2 + 4.08 * i, CY - .75, 10.0), (-1.2 + 4.08 * i, CY - .02, 10.6)], .17, S[1], 6)
    for z in (4.6, 8.4):
        m.tube([(-1.6, CY - .81, z), (19.6, CY - .81, z)], .13, S[0], 6)
    return m


def smooth(pts, k):
    """a rounder line through the points"""
    out = []
    P_ = [pts[0]] + list(pts) + [pts[-1]]
    for i in range(1, len(P_) - 2):
        a, b, c, d = P_[i - 1:i + 3]
        for j in range(k):
            t = j / k
            out.append(tuple(.5 * (2 * b[q] + (c[q] - a[q]) * t + (2 * a[q] - 5 * b[q] + 4 * c[q] - d[q]) * t * t + (3 * b[q] - a[q] - 3 * c[q] + d[q]) * t ** 3) for q in range(len(b))))
    return out + [tuple(pts[-1])]


def lamp():
    m = Mesh()
    m.rbox(9, CY - .52, 6.5, 19.5, .5, 6.6, (1.0, 1.0, 1.0), 1.0, 2, .12, bottom=True)
    return m


def window():
    """the lit window: a bowl of popcorn as a cut-out, so one Neon colour is enough"""
    base = rrect(27.0, 20.9, 34.15, 25.6, .5, 3)
    cut = [(p, None) for p, _ in at(bowl(), 30.6, 22.4, 1.55)[:1]]
    cut += [(circle(30.6 + x, 23.35 + y, q, 9), None) for x, y, q in ((-1.05, .1, .62), (0, .35, .72), (1.05, .1, .62), (-.5, .95, .5), (.55, .95, .5))]
    dots = [(circle(30.6 + x, 23.35 + y, .1, 6), (1., 1., 1.)) for x, y in ((-1.05, .15), (0, .4), (1.05, .15))]
    dots += [(rect(29.3, 21.95, 31.9, 22.2), (1., 1., 1.))]
    return Mesh().sheet([(base, (1., 1., 1.))] + cut + dots, (0, 0, Z1 - .3 + .27), (1, 0, 0), (0, 1, 0)).thicken((0, 0, 1))


def roof_tray():
    """an oven tray on top, with a folded cloth: never a place to stand, it only gives the roof a finish"""
    m = Mesh()
    m.rbox(13.5, TOP, 6.5, 41, 2.5, 29, S[1], 2.0, 2, .4, S[0], S[2], base=S[2], base_h=.7)
    for x in (-7.6, 34.6):
        m.rbox(x, TOP + 1.7, 6.5, 2.2, .5, 9, S[2], .8, 2, .12, S[0], bottom=True)
    return m


def towel():
    """hangs from under the tray over the west side"""
    m = Mesh()
    r = rng(3)
    n, k = 12, 7
    za, zb = -8.6, -.4
    ytop, ylow = TOP + .3, 11.4
    fold = lambda i, y: .16 * math.sin(i * 1.7) * min(1, (ytop - y) / 5)
    V, Fc, Cc = [], [], []
    rows = [(X0 + 3.4, TOP + .22), (X0 + 1.6, TOP + .1), (X0 + .25, TOP - 1.4), (X0 - .28, TOP - 3.2), (X0 - .3, 22), (X0 - .3, 18.5), (X0 - .3, 15), (X0 - .3, 13.2), (X0 - .3, 12.7), (X0 - .3, ylow)]
    for x, y in rows:
        for i in range(n + 1):
            z = za + (zb - za) * i / n
            V.append((x + (fold(i, y) if y < TOP - 2 else 0), y - (.35 * math.sin(i * .8) if y == ylow else 0), z))
    for j in range(len(rows) - 1):
        for i in range(n):
            q = j * (n + 1) + i
            Fc.append((q, q + n + 1, q + n + 2, q + 1))
            band = j in (6,) or i in (1, n - 2)
            Cc.append(T[1] if j == 7 else B[1] if (j == 5 or i in (2, n - 3)) else E[0] if (i + j) % 2 else E[0])
    m.add(V, Fc, Cc, True)
    # hem and sides so it is a cloth, not a film
    return m


PARTS = dict(MicrowaveBody=body, MicrowaveLamp=lamp, MicrowaveWindow=window, MicrowaveTray=roof_tray, MicrowaveTowel=towel)
