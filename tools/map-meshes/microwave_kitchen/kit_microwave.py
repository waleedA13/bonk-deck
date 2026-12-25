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


def keep(m, fn):
    """only the faces whose middle fn wants"""
    ok = [k for k, f in enumerate(m.F) if fn(*(sum(m.V[i][a] for i in f) / len(f) for a in range(3)))]
    m.F, m.C, m.S = ([L[k] for k in ok] for L in (m.F, m.C, m.S))
    return m


def skin(side, x, y, z):
    """one flat side as f(u, v, h): u to the right and v up as you look at it, h = studs over it"""
    fr = face(side, x, y, z)
    return lambda u, v, h=0.0: fr((u, h, -v))


def screw(m, fr, u, v, r=.4, deg=30.0, h=.16, c=None):
    """a domed head with a slot"""
    c = c or S
    knob(m, fr, [(r, 0), (r, h * .5), (r * .6, h), (.01, h)], [c[2], c[0], c[1]], 10, u, v)
    m.add([fr((x, h + .04, -y)) for x, y in turn(rect(-r * .6, -r * .14, r * .6, r * .14), deg, u, v)], [(0, 1, 2, 3)], c[3], False)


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


def flap(m, a, b, out, up, l, curl, w1=.35, tone=0, seg=3, th=.16, burnt=None):
    """A torn strip of steel skin: rooted on the line a to b, leaving along `out`, bending toward `up`, l long, w1 = width of the tip,
    burnt = colour of the inside of its first piece."""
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
            Cc.append([burnt, burnt, c, c] if burnt and i == 0 and k == 0 else c)
    Fc.append(tuple(4 * seg + k for k in range(4)))
    Cc.append(S[2])
    if burnt:   # its root shows from inside the hole: closed too
        Fc.append((0, 1, 2, 3))
        Cc.append(burnt)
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


SLOT = lambda x0, x1, y, h=.62: [(rrect(x0, y, x1, y + h, .3, 2), G[3])]   # the pressed hoods over the slots are in trim()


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


def steam(x, y, w, high):
    """One wide veil that rises off the whole mouth of the bowl, with three streaks of different length in it that all lean the same way.
    Loose wavy lines are out: side by side they read as letters and digits."""
    H = high - y
    sway = lambda t: .05 * w * math.sin(5.2 * t + .4)
    edge = lambda sg, k: [(x + sg * w * (.4 - .1 * t) * k + sway(t), y + H * t * (.8 if sg < 0 else .7)) for t in (i / 8 for i in range(9))]
    veil = lambda k: edge(1, k) + [(x + .24 * w * k + sway(.9), y + H * .83), (x + .12 * w * k, y + H * .9), (x + .03 * w, y + H * .99), (x - .1 * w * k, y + H * .98), (x - .2 * w * k, y + H * .89)] + edge(-1, k)[::-1]
    out = [(veil(1), lambda c: mix(c, E[0], .34)), (veil(.72), lambda c: mix(c, E[0], .34))]
    for k, l, b in ((-.2, .62, .07), (.02, .84, .085), (.22, .5, .06)):
        t = [i / 9 for i in range(10)]
        mid_ = [(x + k * w + .09 * w * math.sin(2.6 * q), y - .02 * H + l * H * q) for q in t]
        wide = [b * w * .5 * (1 - q) ** .7 * min(1, .35 + 3 * q) for q in t]
        out.append(([(a + c, b_) for (a, b_), c in zip(mid_, wide)] + [(a - c, b_) for (a, b_), c in zip(mid_[:-1], wide)][::-1], E[0]))
    return out


def big_bowl(x, y, w, c, band, high):
    """a bowl w wide, foot at y; high = how far up it steams (None: a shade throws none)"""
    h = .38 * w
    top = y + .06 * w + h
    arc = [(x - w / 2 + w * i / 18, y + .06 * w + h * (1 - math.sin(math.pi * i / 18) ** .62)) for i in range(19)]
    out = [([(x - .2 * w, y + .09 * w), (x + .2 * w, y + .09 * w), (x + .23 * w, y), (x - .23 * w, y)], c), (arc[::-1], c)]
    if band:
        out.append((clip(arc[::-1], x - w, top - .18 * w, x + w, top - .08 * w), band))   # cut from the bowl, so it ends where the bowl ends
    return (steam(x, top - .1, w, high) if high else []) + out


def sign(x0, y0, x1, y1, main, rim, dark, pic):
    """an outer wall painted in its own colour, with one huge picture and the shade that picture throws. pic(dx, dy, colour)"""
    out = [(rrect(x0, y0, x1, y1, 1.9, 4), rim), (rrect(x0 + .75, y0 + .75, x1 - .75, y1 - .75, 1.4, 4), main)]   # its raised frame is in trim()
    return out + pic(.38, -.42, dark) + pic(0, 0, None)


HINGES = (3.6, 18.6)   # the door's two torn arms have the same heights over its lower edge (kit_room.py)
RAILS = (8.2, 14.6)
AIR = [(-20.0, 4.0 + 2.05 * i) for i in range(4)]
LAMP_AT = (9, 6.5)


def glow(x, y, z, c):
    """the lamp's light on the walls: a bright pool under it, then a clear step down to toasted corners"""
    d = math.sqrt(((x - LAMP_AT[0]) / 1.35) ** 2 + ((y - 21.5) * 1.1) ** 2 + ((z - LAMP_AT[1]) * .92) ** 2)
    k = max(0.0, min(1.0, 1 - (d - 11) / 15))
    k = k * k * (3 - 2 * k)
    c = mix(mix(c, mix(D[1], D[2], .3), (1 - k) * .18), GLOWC, .8 * k)
    return mix(c, A[0], .5 * max(0, 1 - y / 7) * max(0, 1 - abs(z - LAMP_AT[1]) / 12)) if y < 7 else c   # the lit floor shines back up


HOLE, DEEP = (2.0, 6.7), 1.2   # the blown hole in the east wall, in (-z, y), and how far its dark back lies behind the skin
_r = rng(77)
TORN = [(HOLE[0] + (4.6 if i % 2 else 3.35) * _r.uniform(.88, 1.12) * math.cos(TAU * i / 22), HOLE[1] + (3.7 if i % 2 else 2.7) * _r.uniform(.88, 1.1) * math.sin(TAU * i / 22)) for i in range(22)]
around = lambda p, k: [(HOLE[0] + (x - HOLE[0]) * k, HOLE[1] + (y - HOLE[1]) * k) for x, y in p]


def blast(p, c):
    """soot round the hole: dark at the edge, gone after a few studs, in uneven plumes that rise. No edge anywhere"""
    if c in (S[0], E[1]) or c[2] > c[0] or p[1] < 2.69:
        return c
    x, y = (p[0] - HOLE[0]) / 4.2, (p[1] - HOLE[1]) / 3.5
    a = math.atan2(y, x)
    d = math.hypot(x, y) / (1.0 + .16 * math.sin(3 * a + .8) + .12 * math.sin(7 * a + 2) + .2 * max(0, math.sin(a)))
    k = max(0.0, min(1.0, 1.9 - .92 * d))
    return mix(c, mix(C[1], C[2], .25), .66 * k * k * (3 - 2 * k))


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
        west += at([(popcorn(20 if s_ > 3 else 8)[0][0], B[2])], x + .12 * s_, y - .14 * s_, s_, g) + at(popcorn(20 if s_ > 3 else 8), x, y, s_, g)
    for x, y, g in ((-4.6, 13.6, 30), (20.0, 20.2, -40), (5.4, 21.6, 70), (-6.0, 4.8, -20), (3.4, 5.6, 15)):   # seeds that did not pop
        west += [(leaf(x + .1, y - .12, 1.5, .95, g), B[2]), (leaf(x, y, 1.5, .95, g), D[2]), (leaf(x - .1, y + .1, .8, .4, g), D[0])]
    west += band(a, b)
    m.sheet(west, (X0, 0, 0), (0, 0, 1), (0, 1, 0), even(a, b))
    # ---- east side: coordinates (-z, y)
    bowl_ = lambda dx, dy, c: big_bowl(-6.5 + dx, 13.1 + dy, 10.6, c or E[0], None if c else T[1], None if c else 23.0)
    east = [(rect(-b, 0, -a, hh), E[1])] + foot(-b, -a) + sign(-b + 1.3, 2.7, -a - 1.3, 24.0, mix(A[0], A[1], .62), A[0], A[2], bowl_)
    for i in range(4):   # big air slots; the hoods over them are in trim(), and the last one hangs off its left end
        x_, y_ = AIR[i]
        east += [(rrect(x_, y_ - .1, x_ + 11.4, y_ + 1.25, .5, 3), G[2])]
    # the hole: a real one, DEEP into the hollow control block, with a dark box behind the skin, so nobody looks or shoots into the oven. What hangs
    # in it (board, wires, a popcorn) and the skin peeled back round it are in trim()
    for k in (1.2, 1.5, 1.85, 2.3):   # corners for the soot, which has no edge
        east.append((clip(circle(*HOLE, 4.2 * k, 22, 3.5 * k, TAU / 44), -b + 1.3, 2.7, 9.2, 24.0), lambda c: c))
    east += [(TORN, mix(S[2], C[1], .3)), (around(TORN, .88), S[0]), (around(TORN, .84), None)]
    east += band(-b, -a)
    m.sheet(east, (X1, 0, 0), (0, 0, -1), (0, 1, 0), even(-b, -a), shade=blast)
    fe = lambda u, v, h=0.0: (X1 + h, v, -u)
    rim_, pit_ = around(TORN, .84), rrect(HOLE[0] - 4.6, HOLE[1] - 3.75, HOLE[0] + 4.5, HOLE[1] + 3.6, 1.2, 2)
    m.loft([[fe(u, v, h) for u, v in rim_] for h in (0, -.2)], S[2], False)   # the cut edge of the sheet
    m.loft([[fe(u, v, h) for u, v in pit_] for h in (-.2, -DEEP)], [[[S[3], S[3], G[3], G[3]]] * len(pit_)], True)
    m.sheet([(pit_, G[2]), (rrect(-1.6, 3.9, 5.5, 9.4, .6, 2), G[1]), (rrect(-1.3, 4.2, 5.2, 9.1, .5, 2), G[2]), (rect(-1.3, 6.5, 5.2, 6.75), G[1])], fe(0, 0, -DEEP), (0, 0, -1), (0, 1, 0))
    # ---- roof
    m.sheet([(rect(X0 + 3, -(Z1 - ch), X1 - 3, -(Z0 + ch)), E[1])], (0, TOP, 0), (1, 0, 0), (0, 0, -1))
    # ---- front: a trim band round the mouth, stubs of the hinges, the control panel
    hole = rect(CX0, -1, CX1, CY)
    band = lambda d: [(CX0 - d, -1), (CX1 + d, -1), (CX1 + d, CY + d * .8), (CX0 - d, CY + d * .8)]
    pan = rrect(25.55, 1.5, 35.6, 27.2, 1.2, 3)
    front = [(qi, E[1])] + foot(X0, X1) + [(band(1.35), E[0]), (band(1.1), B[1]), (band(.5), B[0]), (band(.28), S[2]), (rrect(25.35, 1.3, 35.8, 27.4, 1.3, 3), E[3]), (pan, None), (hole, None)]
    front += slots(6.0, 25.0, 13, 2, 1.5)
    rh = rng(43)
    for _ in range(40):   # r goes on where it always did: it shapes the torn back edge
        r.uniform(0, 1)
    for y in HINGES:   # torn enamel round the hinges; what is left of the hinges is in trim()
        front.insert(-2, (wobble(-7.95, y, 1.6, rh, 13, .2, 3.05), mix(E[1], C[1], .45)))   # scorched, not steel: the grey leaf has to stand out from it
        front.insert(-2, (wobble(-8.0, y, 1.35, rh, 11, .16, 2.55), C[2]))
    m.sheet(front, (0, 0, Z1), (1, 0, 0), (0, 1, 0))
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
    lampz = LAMP_AT[1]
    inner = D[0]
    gl = [((u_, 0), (u_, CY)) for u_ in range(-23, 24, 3)] + [((-30, v_), (30, v_)) for v_ in (2.5, 5, 7.0, 7.95, 9.6, 10.6, 12.5, 14.35, 16.0, 17, 19, 20.5)]   # some close to the shelf rails, for their shade

    def side(sgn, x):
        k = lambda p: [(sgn * z, y) for z, y in p]   # pictures drawn in (z, y)
        pol = [(k(rect(Z0, 0, Z1, CY)), inner), (k(rect(Z0, 0, Z1, .8)), D[2])]
        for y in RAILS:   # the shade under the shelf rails
            pol.append((k(rrect(-8.4, y - .3, 21.4, y + .5, .3, 2)), D[2]))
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


def bead(m, f, o, w, h, cols, closed=True):
    """a raised rib along an outline on a skin f(u, v, h): up, flat, down"""
    o = o if area2(o) > 0 else o[::-1]
    prof = ((0, 0), (w * .22, h), (w * .7, h), (w, 0))
    ring_ = lambda d: inset(o, d) if d else o
    return m.loft([[f(u, v, k) for u, v in ring_(d)] for d, k in prof], list(cols), True, closed=closed)


def hood(m, f, x0, x1, y0, y1, h, c, sag=0.0):
    """a slot's lip pressed out of the sheet: rooted at y1, its free edge h out at y0. sag: how far the right end hangs"""
    q = lambda x, y, k: f(x, y - sag * (x - x0) / (x1 - x0), k)
    e = min(.3, (x1 - x0) * .1)
    P_ = [q(x0, y1, 0), q(x1, y1, 0), q(x1 - e, y0 + .16, h), q(x0 + e, y0 + .16, h), q(x1 - e, y0, h * .86), q(x0 + e, y0, h * .86), q(x1 - .05, y0 + .3, 0), q(x0 + .05, y0 + .3, 0)]
    m.add(P_, [(3, 2, 1, 0), (5, 4, 2, 3), (7, 6, 4, 5), (0, 7, 5, 3), (2, 4, 6, 1)], [c[0], c[1], c[2], c[0], c[0]], False)


def blown(m):
    """what the hole in the east wall shows: a circuit board that hangs askew, wires torn off it, a popcorn stuck in the lower edge, and the skin
    peeled outward round it, never more than half a stud"""
    from kit_cover import bloom
    f = skin('E', X1 - DEEP, 0, 0)

    def fb(p):
        """the board's own axes: middle at 0, turned 12 degrees, its upper edge leaning out"""
        u, o, v = p[0], p[1], -p[2]
        c, s = math.cos(math.radians(-12)), math.sin(math.radians(-12))
        return f(2.3 + u * c - v * s, 8.15 + u * s + v * c, .3 + o + .11 * (v + 1.1))
    snapped = [(-2.1, -1.1), (1.0, -1.1), (1.25, -.75), (1.6, -.8), (1.7, -.35), (2.1, -.2), (2.1, 1.1), (-2.1, 1.1)]
    lines = [([(-1.7, -.6), (-1.0, -.6), (-.6, -.2)], .12), ([(-1.7, .2), (-.6, .2)], .12), ([(.75, .1), (1.2, .1), (1.7, .6)], .12), ([(-1.7, .75), (-.9, .75), (-.6, .5)], .12)]
    pic = [(q, T[0]) for p, w in lines for q in stroke(p, w)[:len(p) - 1]] + [(circle(x, y, .19, 7), A[0]) for x, y in ((-1.7, -.6), (-1.7, .2), (-1.7, .75), (1.7, .6))]
    plaque(m, fb, snapped, .25, T[1], T[2], .05, T[0], pic)
    cbox(m, .08, .25, -.15, 1.1, .3, .84, G[2], .07, G[0], skip='B', xf=fb)
    for sg in (-1, 1):   # the chip's legs
        for u in (-.28, .08, .44):
            z = -.15 + sg * .42
            m.add([fb(q) for q in ((u - .08, .42, z), (u + .08, .42, z), (u + .08, .4, z + sg * .16), (u - .08, .4, z + sg * .16), (u + .08, .26, z + sg * .2), (u - .08, .26, z + sg * .2))],
                  [(0, 1, 2, 3)[::sg], (3, 2, 4, 5)[::sg]], S[0], False)
    for c, pts in ((A[1], [(-.6, 9.6, .3), (-1.5, 8.2, .75), (-1.2, 6.2, .95), (.2, 5.3, 1.0), (1.2, 5.9, 1.15), (1.5, 6.6, 1.3)]), (E[0], [(.7, 7.6, .6), (.45, 6.4, .85), (.6, 5.2, .9), (1.5, 4.6, .95), (2.2, 5.0, 1.25)]),
                   (B[0], [(3.9, 9.4, .4), (5.0, 8.3, .7), (5.0, 6.9, .8), (4.2, 6.3, 1.05), (3.6, 6.7, 1.3)])):
        q = smooth(pts, 2)
        m.tube([f(*p) for p in q], .16, c, 6)
        d = [b_ - a_ for a_, b_ in zip(q[-2], q[-1])]
        l = math.hypot(*d)
        m.tube([f(*q[-1]), f(*(b_ + .34 * k / l for b_, k in zip(q[-1], d)))], [.08, .07], S[0], 5)
    m.join(bloom(4, .84, 1), lambda p: (lambda q: f(3.72 + q[0], 4.85 + q[1], DEEP - .52 + q[2]))(rot(p, 48, 0, 50)))
    # the skin, torn along the spikes of the hole: every tongue is rooted on the edge between two of them
    for i, w, l in ((2, 1.7, 1.35), (4, 1.3, 1.15), (8, 1.6, 1.4), (12, 1.7, 1.3), (14, 1.2, 1.1), (16, 1.5, 1.35), (20, 1.8, 1.4)):
        u, v = around(TORN, .84)[i]
        a, e = TORN[(i + 1) % 22], TORN[i - 1]
        d = math.dist(a, e)
        t = ((a[0] - e[0]) / d, (a[1] - e[1]) / d)   # along the edge
        flap(m, f(u - t[0] * w / 2, v - t[1] * w / 2, DEEP + .02), f(u + t[0] * w / 2, v + t[1] * w / 2, DEEP + .02), (0, -t[0], -t[1]), (1, 0, 0), l, 45, (.3, .2, .35, .25)[i % 4], 0, 4, .2, mix(S[0], C[2], .72))


def trim():
    """Everything that stands out of the case, in a mesh of its own because the body is near the 20,000 of one upload: what the blast left of the
    door's hinges, the latch slots, the frames of the two outer walls, hoods over the air slots, feet, and inside the shelf rails and the cover
    of the wave guide. World axes. Nothing stands further out than .55."""
    m = Mesh()
    r = rng(61)
    on = lambda *a: (face(*a), skin(*a))
    # ---- front: two torn hinges on the west jamb, a steel lip round the mouth, two latch slots on the east jamb
    fr, f = on('S', 0, 0, Z1)
    lip = [(CX1 + .5, 0), (CX1 + .5, CY + .45), (CX0 - .5, CY + .45), (CX0 - .5, 0)]
    into = [(CX1, 0), (CX1, CY), (CX0, CY), (CX0, 0)]
    mid_ = lambda t: [(a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t) for a, b in zip(lip, into)]
    m.loft([[f(*p, h) for p in mid_(t)] for t, h in ((0, 0), (.2, .16), (.62, .16), (1, .05))], [S[2], S[0], S[1]], False, closed=False)
    for k, y in enumerate(HINGES):   # the other half of the door's hinge: the same leaf, screws, barrel and pin (lost_door in kit_room.py has the two outer knuckles)
        x, z = -8.86, Z1 - .2
        n0, gone = len(m.F), circle(-7.72, y - 1.25, .28, 10)
        plaque(m, fr, rrect(x, y - 2, -6.62, y + 2, .4, 1), .3, S[0], S[3], .12, S[2], [(gone, None)] if k else [])
        for u, v in ((-7.72, 1.25), (-7.12, 0), (-7.72, -1.25))[:3 - k]:   # one bolt of the upper hinge flew off
            knob(m, fr, [(.42, .25), (.42, .42), (.34, .5), (.19, .5), (.17, .36), (.01, .36)], [S[3], S[2], S[1], G[3], G[3]], 10, u, y + v)
        if k:
            m.loft([[f(u, v, h) for u, v in gone] for h in (.3, .04)], [G[3]], True, (None, None))
            m.sheet([(gone, G[3])], f(0, 0, .04), (1, 0, 0), (0, 1, 0))
        t = Mesh().lathe([(.34, y - .72), (.6, y - .6), (.6, y + .6), (.34, y + .72)], None, 14, (S[3], S[3]), cx=x, cz=z, cols=[S[0], S[1], S[0]])
        m.join(t.drop_facing((0, 0, -1), .75))
        up = (1, -1)[k]   # the pin: snapped off at one end, bent out at the other
        m.tube([(x, y - 1.5 * up, z), (x, y + 1.0 * up, z), (x + .1, y + 1.6 * up, z + .02), (x + .5, y + 2.3 * up, z + .04), (x + 1.1, y + 2.8 * up, z + .05)], .3, S[2], 7)
        flap(m, (x - .3, y - .5, z + .3), (x - .3, y + .5, z + .3), (-1, 0, .02), (0, up, .02), (.6, .5)[k], (80, 100)[k], .4, k, 3, .22)
        for a_, b_, l, g in ((-7.0, 2.75, .8, 60), (-7.9, -2.9, .7, -80)):   # enamel that came away with it
            g = math.radians(g)
            flap(m, (a_ - .35 * math.sin(g), y + b_ + .35 * math.cos(g), Z1 + .02), (a_ + .35 * math.sin(g), y + b_ - .35 * math.cos(g), Z1 + .02), (math.cos(g), math.sin(g), .05), (0, 0, 1), l * .8, 40, .3, k, 2, .1)
        m.thin(n0)   # no painted shade from bolts and pin on the leaf: it lay there as diagonal wedges
    for y in LATCH:
        o, i = rrect(24.56, y - 1.45, 25.5, y + 1.45, .2, 2), rrect(24.8, y - .95, 25.26, y + .95, .16, 2)
        m.loft([[f(*p, h) for p in (inset(o, d) if d else o)] for d, h in ((0, 0), (0, .2), (.05, .27))], [S[2], S[0]], True)
        m.wrap([(inset(o, .05), S[1]), (i, None)], lambda u, v: f(u, v, .27))
        m.loft([[f(*p, h) for p in i] for h in (.27, .05)], [G[2]], True)
        m.wrap([(i, G[3]), (rect(24.7, y - .75, 25.3, y - .25), S[2])], lambda u, v: f(u, v, .05))
        for v in (-1.2, 1.2):
            knob(m, fr, [(.13, .27), (.09, .33), (.01, .33)], [S[2], S[3]], 7, 25.03, y + v)
    # the slots over the mouth, a pressed lip over each
    for y in (25.0, 26.5):
        hood(m, f, -.35, 12.35, y + .12, y + .82, .3, (E[0], E[1], E[3]))
    # ---- the two outer walls: a pressed frame with screws in its corners, hoods over the slots
    wide = mix(A[0], A[1], .62)
    for side, x, sg in (('W', X0, 1), ('E', X1, -1)):
        fr, f = on(side, x, 0, 0)
        a, b = sorted((sg * (Z0 + 1.85), sg * (Z1 - 1.85)))
        bead(m, f, rrect(a - .32, 2.38, b + .32, 24.32, 2.2, 5), .72, .2, [E[2], E[0], E[1]])
        for u in (a - .06, b + .06):
            for v in (1.98, 24.6):
                if side == 'W' and u < 0 and v > 9:   # under the tea towel
                    continue
                screw(m, fr, u, v, .3, r.uniform(0, 180), .16)
        if side == 'E':
            for i, (x_, y_) in enumerate(AIR):
                hood(m, f, x_ + (.25 if i else 4.3), x_ + 11.2, y_ + .2, y_ + 1.3, .34, (mix(A[0], A[1], .3), A[0], A[2]))   # the lowest one tore off its left end
                if i == 0:
                    q = lambda p, x_=x_, y_=y_: turn([(p[0], p[1])], 24, x_ + 4.3, y_ + 1.2)[0]
                    hood(m, lambda u, v, h=0.0: f(*q((u - x_ - 4.3, v - y_ - 1.2)), h + .05), x_ + .1, x_ + 3.9, y_ + .2, y_ + 1.3, .34, (mix(A[0], A[1], .3), A[0], A[2]))
    blown(m)
    # ---- feet: rubber, one under every corner, wrapped round it
    for x, z in ((X0 + 1.35, Z1 - 1.35), (X1 - 1.35, Z1 - 1.35), (X0 + 1.35, Z0 + 1.35), (X1 - 1.35, Z0 + 1.35)):
        t = Mesh().lathe([(1.55, 0), (1.68, .1), (1.68, .28), (1.61, .35), (1.68, .42), (1.68, .62), (1.55, .76), (1.2, .78)], None, 22, cx=x, cz=z, cols=[G[3], G[2], G[3], G[3], G[2], G[1], G[1]])
        keep(t, lambda a, _, c: not (X0 + .02 < a < X1 - .02 and Z0 + .02 < c < Z1 - .02))   # what is inside the case never shows
        m.join(t)
    # ---- inside: four shelf rails, pressed out of the walls, and the plate over the wave guide
    for side, x, sg in (('E', CX0, -1), ('W', CX1, 1)):
        fr, f = on(side, x, 0, 0)
        for y in RAILS:
            a, b = sorted((sg * -8.5, sg * 21.5))
            prof = ((0, .0), (.28, .3), (.78, .3), (1.15, .0))
            us = [a, a + .7] + [a + .7 + (b - a - 1.4) * i / 8 for i in range(1, 8)] + [b - .7, b]
            V_ = [f(u, y + (v if a < u < b else .35 + .4 * v), h if a < u < b else 0) for u in us for v, h in prof]
            Fc, Cc = [], []
            for i in range(len(us) - 1):
                for j in range(3):
                    q = 4 * i + j
                    Fc.append((q, q + 4, q + 5, q + 1))
                    c = (D[1], mix(P[1], E[1], .5), P[1])[j]
                    Cc.append([glow(*V_[k], c) for k in Fc[-1]])
            m.add(V_, Fc, Cc, True)
    fr, f = on('W', CX1, 0, 0)
    shade = lambda p, c: glow(CX1, p[1], p[0], c)
    o = rrect(1.5, 9.75, 11.5, 14.05, .5, 2)
    lit = lambda c: [[glow(CX1, (o[i][1] + o[(i + 1) % len(o)][1]) / 2, o[i][0], c)][0] for i in range(len(o))]
    m.loft([[f(*p, h) for p in (inset(o, d) if d else o)] for d, h in ((0, 0), (0, .18), (.12, .26))], [lit(S[2]), lit(S[0])], True)
    slots_ = [(rrect(3.05 + 1.02 * i, 10.75, 3.6 + 1.02 * i, 13.05, .27, 2), G[3]) for i in range(7)]
    m.wrap([(inset(o, .12), S[1]), (rrect(2.6, 10.4, 10.4, 13.4, .4, 2), S[2]), (rrect(2.7, 10.4, 10.4, 13.3, .4, 2), mix(S[1], S[0], .4))] + slots_ + [(circle(10.95, 10.3, .22, 9), G[3])], lambda u, v: f(u, v, .26), [((u, 9), (u, 15)) for u in (4.5, 6.5, 8.5)], shade=shade)
    for u, v in ((2.05, 10.3), (2.05, 13.5), (10.95, 13.5)):   # the fourth one is on the floor somewhere
        screw(m, lambda p: fr((p[0], p[1] + .26, p[2])), u, v, .27, r.uniform(0, 180), .12)
    return m


LATCH = (9.0, 20.3)   # where the hooks on the door's free edge go in (lost_door)


def roof_tray():
    """an oven tray on the roof, hollow, with a rolled rim and two wire handles: never a place to stand, it only gives the roof a finish"""
    m = Mesh()
    o = [(x, -z) for x, z in rrect(-20.5, -14.5, 20.5, 14.5, 2.2, 3)]
    o = [(x + 13.5, z + 6.5) for x, z in (o if area2(o) < 0 else o[::-1])]   # counter-clockwise from above
    prof = ((1.0, 0, S[2]), (.75, .25, S[2]), (.32, 1.55, S[1]), (.3, 1.85, S[0]), (0, 2.05, S[0]), (0, 2.35, S[0]), (.3, 2.5, S[1]), (.62, 2.35, S[2]), (.85, 1.1, S[3]))
    m.loft([[(x, TOP + y, z) for x, z in (inset(o, d) if d else o)] for d, y, _ in prof], [c for _, _, c in prof[1:]], True)
    m.sheet([([(x, -z) for x, z in inset(o, .85)], S[2]), ([(x, -z) for x, z in inset(o, 2.2)], S[1])], (0, TOP + 1.1, 0), (1, 0, 0), (0, 0, -1))
    for sg in (-1, 1):
        x = 13.5 + sg * 20.2
        m.tube([(x, TOP + 1.9, 2.2), (x + sg * 1.3, TOP + 2.0, 2.5), (x + sg * 2.0, TOP + 2.05, 3.6), (x + sg * 2.0, TOP + 2.05, 9.4), (x + sg * 1.3, TOP + 2.0, 10.5), (x, TOP + 1.9, 10.8)], .32, S[0], 7, False)
        for z in (2.2, 10.8):
            m.ball((x + sg * .1, TOP + 1.85, z), .55, S[1], 1, scale=(.7, .9, 1.1))
    return m


def towel():
    """hangs from under the tray over the west side: folds that grow downwards, a stitched hem, a fringe"""
    m = Mesh()
    n = 18
    za, zb = -8.6, -.4
    ylow = 12.3
    XT = X0 - .4   # the raised frame of the wall is under it
    fold = lambda i, y: .115 * math.sin(i * 1.25 + .4) * min(1, (TOP - y) / 7)
    rows = [(X0 + 3.4, TOP + .22), (X0 + 1.6, TOP + .1), (X0 + .15, TOP - 1.4), (XT + .02, TOP - 3.2), (XT, 22), (XT, 19.0), (XT, 16.4), (XT, 15.6), (XT, 14.6), (XT, 13.9), (XT, 13.0), (XT - .03, 12.9), (XT - .03, ylow)]
    z_ = lambda i: za + (zb - za) * i / n
    low = lambda i: .16 * math.sin(i * .55)
    V = [(x + (fold(i, y) if y < TOP - 2 else 0), y - (low(i) if y < 14 else 0), z_(i)) for x, y in rows for i in range(n + 1)]
    Fc, Cc = [], []
    for j in range(len(rows) - 1):
        for i in range(n):
            q = j * (n + 1) + i
            Fc.append((q, q + n + 1, q + n + 2, q + 1))
            Cc.append(E[0] if j >= 10 else T[1] if j == 8 else B[1] if (j == 6 or i in (2, 3, n - 4, n - 3)) else E[0] if i % 4 < 2 else E[1])
    m.add(V, Fc, Cc, True)
    x = lambda i, y: XT - .03 + fold(i, y)
    for i in range(1, n, 2):   # stitches over the hem
        m.add([(x(i, 13) - .05, 12.78 - low(i), z_(i)), (x(i, 13) - .05, 12.62 - low(i), z_(i)), (x(i, 13) - .05, 12.62 - low(i), z_(i) + .3), (x(i, 13) - .05, 12.78 - low(i), z_(i) + .3)], [(0, 1, 2, 3)], B[1], False)
    r = rng(3)
    for i in range(2 * n):   # the fringe: little tails with a knot of colour every third one
        a, l = i / 2 + .06, r.uniform(.72, 1.0)
        z0, z1, zm, y = z_(a), z_(a + .38), z_(a + .19 + r.uniform(-.1, .1)), ylow - low(a) + .02
        m.add([(x(a, 12), y, z0), (x(a, 12) - .04, y - .6 * l, z0 + .02), (x(a, 12), y - l, zm), (x(a, 12) - .04, y - .6 * l, z1 - .02), (x(a, 12), y, z1)], [(0, 1, 3, 4), (1, 2, 3)], [T[1] if i % 3 == 0 else E[0], T[2] if i % 3 == 0 else E[1]], False)
    return m


PARTS = dict(MicrowaveBody=body, MicrowaveTrim=trim, MicrowaveLamp=lamp, MicrowaveWindow=window, MicrowaveTray=roof_tray, MicrowaveTowel=towel)
