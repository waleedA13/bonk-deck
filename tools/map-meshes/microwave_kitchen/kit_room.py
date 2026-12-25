"""Toaster, fridge, walls, guard and the kitchen behind the glass. Repeated pieces are built round their own foot, facing south (+z)."""
import math
from mathutils import Vector
from kit_lib import Mesh, cbox, circle, inset, leaf, mix, rect, ring, rng, rot, rrect, star, stroke, turn, wobble
from kit_pics import (A, B, C, CARROT, D, E, F, G, P, R, S, T, W, at, boom, carrot, cup, darker, fish, flake, fruit, hoop, house, leaf_pair, lighter, loaf,
                      milk_drop, popcorn, sun, toy)
from kit_cover import steps
from kit_microwave import clip, drops, face, flap, keep, knob, paper, plaque, skin, slots, smooth, star_, sticker, wall_strip

TAU = 2 * math.pi
WHITE = (1.0, 1.0, 1.0)
COILS = (2.85, 3.7, 4.55)   # the heights of the toaster's three heating rods


# ---- toaster (local: centre x 0, z 0, 27 x 19 x 17, front to the south) ------------------------------------------------------
OPEN = (9.0, 9.0, 9.0)   # the colour of a face that is only there to be left out


def leave_out(m):
    keep = [k for k, c in enumerate(m.C) if c[0] != OPEN]
    m.F, m.C, m.S = [m.F[k] for k in keep], [m.C[k] for k in keep], [m.S[k] for k in keep]
    return m


def stepped(m, sheet_at, hole, d, col, bevel=.35):
    """the edge of a panel pressed d deep into a sheet: the hole's outline, moved in and pulled together. sheet_at(point, depth) -> the map.
    Returns the outline at the bottom"""
    low = inset(hole, bevel) if bevel else hole
    n = len(hole)
    cx, cy = sum(x for x, _ in hole) / n, sum(y for _, y in hole) / n
    F_, C_ = [], []
    for i in range(n):
        j = (i + 1) % n
        F_.append((i, j, n + j, n + i))
        up = (hole[i][1] + hole[j][1]) / 2 - cy
        flat = abs(hole[i][1] - hole[j][1]) < abs(hole[i][0] - hole[j][0])
        C_.append(col[0] if flat and up < 0 else col[2] if flat else col[1])   # the lower edge catches the light, the upper one is in shade
    t = Mesh().add([sheet_at(p, 0) for p in hole] + [sheet_at(p, d) for p in low], F_, C_, False)
    # right way round: the bottom edge has to look up
    k = min(range(n), key=lambda i: hole[i][1] + hole[(i + 1) % n][1])
    f = t.F[k]
    nn = (Vector(t.V[f[1]]) - Vector(t.V[f[0]])).cross(Vector(t.V[f[2]]) - Vector(t.V[f[0]]))
    m.join(t if nn.y > 0 else t.flip())
    return low


def toaster_side(m, sg, xs, z0, z1):
    """one end of the toaster, drawn in (z, y), u = the way you see it: a pressed panel with a grip and five air slots, screws, and the crumb
    tray in its slot at the foot. Everything is sunk: the body fills its cover box"""
    fr = face('E' if sg > 0 else 'W', xs, 0, 0)
    into = lambda p, d: fr((p[0], -d, -p[1]))
    u = lambda z: -sg * z
    a, b = sorted((u(z0), u(z1)))
    c0 = u(.2)
    panel_ = rrect(c0 - 6.0, 4.7, c0 + 6.0, 13.9, 1.0, 3)
    crumb = rrect(c0 - 4.9, 1.95, c0 + 4.9, 3.75, .3, 2)
    skin = [(rect(a, 1.5, b, 15.1), E[1]), ([(x + (.12 if x > c0 else -.12), y + (.14 if y > 9 else -.16)) for x, y in panel_], E[0]), (panel_, None), ([(x, y - .12) for x, y in crumb], E[0]), (crumb, None)]
    screws = [(c0 + sx * 6.75, y) for sx in (-1, 1) for y in (5.2, 13.4)]
    skin += [(circle(x + .08, y - .12, .42, 10), mix(E[1], E[2], .8)) for x, y in screws]
    m.sheet(skin, fr((0, 0, 0)), tuple(p - q for p, q in zip(fr((1, 0, 0)), fr((0, 0, 0)))), (0, 1, 0), [((a, y), (b, y)) for y in (4.2, 9)])
    for k, (x, y) in enumerate(screws):
        knob(m, fr, [(.36, -.02), (.36, .1), (.24, .16), (.01, .16)], [S[2], S[0], S[1]], 10, x, y)
        m.sheet([(turn(rect(-.05, -.24, .05, .24), 35 + 50 * k, x, y), S[3])], into((0, 0), -.165), *axes(fr))
    # the panel, .4 deep; in it the slots and the grip
    low = stepped(m, into, panel_, .4, (E[0], E[1], E[2]), .3)
    grip = rrect(c0 - 3.5, 11.5, c0 + 3.5, 13.1, .75, 3)
    slot = [rrect(c0 - 3.1, 5.55 + 1.08 * i, c0 + 3.1, 6.1 + 1.08 * i, .26, 2) for i in range(5)]
    m.sheet([(low, mix(E[1], E[2], .22)), ([(x, y - .16) for x, y in grip], E[0]), (grip, None)] + [([(x, y - .13) for x, y in q], E[0]) for q in slot] + [(q, None) for q in slot], into((0, 0), .4), *axes(fr))
    lg = stepped(m, lambda p, d: into(p, .4 + d), grip, .75, (E[1], E[2], E[3]), .15)
    m.sheet([(lg, S[2]), (rrect(c0 - 3.1, 11.75, c0 + 3.1, 12.1, .15, 1), S[1])], into((0, 0), 1.15), *axes(fr))
    for q in slot:
        lq = stepped(m, lambda p, d: into(p, .4 + d), q, .4, (E[2], E[3], G[2]), .06)
        m.sheet([(lq, G[3])], into((0, 0), .8), *axes(fr))
    # the crumb tray: a steel front in its slot, a half-round notch for a finger
    lt = stepped(m, into, crumb, .3, (E[1], E[2], E[3]), .02)
    m.sheet([(lt, G[3])], into((0, 0), .3), *axes(fr))
    notch = [(c0 + 1.3 * math.cos(math.radians(g)), 3.52 + .78 * math.sin(math.radians(g))) for g in range(180, 361, 30)]
    lip = [(c0 - 4.65, 2.1), (c0 + 4.65, 2.1), (c0 + 4.65, 3.52)] + notch[::-1] + [(c0 - 4.65, 3.52)]
    plaque(m, lambda p: fr((p[0], p[1] - .3, p[2])), lip, .34, S[1], S[2], .08, S[0], [(rect(c0 - 4.4, 2.25, c0 + 4.4, 2.45), S[2])])


def axes(fr):
    """the u and v of a wall frame"""
    o = fr((0, 0, 0))
    return tuple(p - q for p, q in zip(fr((1, 0, 0)), o)), tuple(q - p for p, q in zip(fr((0, 0, 1)), o))


def panelled(m, fr, x0, y0, x1, y1, h, rim, sink, c, hi, lo, ch=.1, b=.25, f=1.2, up=0.0):
    """a cupboard front h thick: cut edges, a frame rim wide, a panel sunk by sink; with up, a raised field f inside it. Light from above"""
    I = [(0, 0), (0, h - ch), (ch, h), (rim, h), (rim + b, h - sink)] + ([(rim + b + f, h - sink), (rim + 2.4 * b + f, h - sink + up)] if up else [])
    half = mix(c, lo, .5)
    cols = [(lo, c, hi, c), (half, hi, hi, hi), (c,) * 4, (hi, half, lo, half)] + ([(mix(c, lo, .3),) * 4, (lo, c, hi, c)] if up else [])
    V = [fr((x, q, -y)) for d, q in I for x, y in rect(x0 + d, y0 + d, x1 - d, y1 - d)]
    F_ = [(4 * r + k, 4 * r + (k + 1) % 4, 4 * r + 4 + (k + 1) % 4, 4 * r + 4 + k) for r in range(len(I) - 1) for k in range(4)]
    n = 4 * len(I)
    t = Mesh().add(V, F_ + [(n - 4, n - 3, n - 2, n - 1)], [k for q in cols for k in q] + [mix(c, hi, .15)], False)
    a, bb = Vector(fr((0, 0, 0))), Vector(fr((0, 1, 0)))
    p, q, r_ = (Vector(V[n - 4 + k]) for k in range(3))
    return m.join(t if (q - p).cross(r_ - q).dot(bb - a) > 0 else t.flip())


def turned_knob(m, fr, u, v, n=10):
    """a steel knob on its rosette, .85 deep"""
    knob(m, fr, [(1.12, 0), (1.05, .1), (.5, .16), (.36, .42), (.86, .6), (.9, .9), (.6, 1.12), (.01, 1.18)], [S[2], S[1], S[2], S[1], S[1], S[0], S[0]], n, u, v)


def barrel(m, fr, u, v, h, q, col, hi, out):
    """a hinge: an upright pin of radius q, out in front of the wall"""
    k = 6
    ring_ = [(q * math.cos(TAU * i / k), q * math.sin(TAU * i / k)) for i in range(k)]
    t = Mesh().loft([[fr((u + a, out + b, -y)) for a, b in ring_] for y in (v, v + h)], [col], True, (col, hi))
    m.join(t if t.volume() > 0 else t.flip())


def toaster():
    m = Mesh()
    r = rng(2)
    zb = -8.12   # stops short of the tiles
    zf = 8.5
    d, cz = zf - zb, (zf + zb) / 2
    body, seg = E[1], 3   # tight corners: the paint is where the cover is
    m.rbox(0, .42, cz, 27, 1.08, d, S[2], .75, seg, .2, S[1], S[1], base=S[3], base_h=.5, bottom=True)
    for x in (-11.2, 11.2):   # rubber feet
        for z in (zb + 2.2, zf - 2.0):
            m.lathe([(1.35, 0), (1.5, .15), (1.4, .5)], None, 14, cx=x, cz=z, cols=[G[2], G[1]])
    m.rbox(0, 1.5, cz, 26.94, 13.9, d - .1, body, .75, seg, .3, E[0], E[0], foot=False, side_cols=[body, OPEN, OPEN, OPEN])
    leave_out(m)
    for sg in (-1, 1):
        toaster_side(m, sg, sg * 13.47, zb + .8, zf - .8)
    m.rbox(0, 15.1, cz, 27, 3.9, d, S[1], .8, seg, .7, S[0], S[0], base=B[1], base_h=1.0, foot=False)
    # slots on top, warm inside
    for z in (-3.2, 3.2):
        m.sheet([(rrect(-10.9, -1.75, 10.9, 1.75, .6, 2), S[2]), (rrect(-10.6, -1.45, 10.6, 1.45, .5, 2), C[1]), (rrect(-10.2, -1.1, 10.2, 1.1, .4, 2), CARROT[1])], (0, 19.045, z), (1, 0, 0), (0, 0, -1))
    # toast: four slices, the lights stand at different heights
    o = [(-3.5, -3.0), (3.5, -3.0), (3.5, 1.4), (3.95, 2.2), (3.8, 3.4), (2.9, 4.2), (-2.9, 4.2), (-3.8, 3.4), (-3.95, 2.2), (-3.5, 1.4)]
    for k, (x, z, h, tilt) in enumerate(((-5.2, 3.2, 20.9, 4), (5.0, 3.2, 19.8, -3), (-5.0, -3.2, 19.6, -4), (5.4, -3.2, 21.3, 3))):
        t = Mesh()
        br = (D[1], mix(D[1], D[2], .5), D[1], D[2])[k]
        for sd in ('S', 'N'):
            fr = face(sd, 0, 0, 0)
            pic = [([(u * .84, v * .84 + .1) for u, v in o], br), ([(u * .66, v * .66 + .12) for u, v in o], mix(br, D[0], .55))]
            for _ in range(5):
                pic.append((circle(r.uniform(-2, 2), r.uniform(-1, 2.6), r.uniform(.14, .3), 6), D[2]))
            plaque(t, fr, o, .7, D[2], D[2], .18, D[1], pic)
        m.join(t, lambda p, x=x, z=z, h=h, tilt=tilt: (lambda q: (q[0] + x, q[1] + h, q[2] + z))(rot(p, 0, 0, tilt)))
    # front: a pressed oval, dial, three pictures of toast (pale to dark), the lever
    ff = face('S', 0, 0, zf - .05)
    mouth = rrect(-10.6, 2.0, 10.6, 5.4, .9, 3)
    m.sheet([(rect(-12.72, 1.5, 12.72, 15.1), body), (rrect(-12.6, 1.6, 12.6, 7.4, 1.8, 4), mix(E[1], A[0], .45)), (rrect(-11.6, 1.6, 11.6, 6.5, 1.4, 4), mix(A[0], A[1], .25)), (rrect(-12.0, 5.7, 12.0, 14.6, 2.6, 4), E[2]), (rrect(-11.85, 5.6, 11.85, 14.35, 2.5, 4), E[0]), (rrect(-11.5, 5.95, 11.5, 14.2, 2.3, 4), mix(E[1], E[2], .2))]
            + [(circle(x + .22, 10.1 - .3, q, 18), mix(E[1], E[2], .75)) for x, q in ((-8.2, 2.62), (-3.1, 1.55), (.5, 1.55), (4.1, 1.55))] + [(rrect(8.1, 10.75, 11.25, 12.6, .4, 2), mix(E[1], E[2], .75)), (rrect(-10.95, 1.68, 10.95, 5.75, 1.2, 3), S[1]), (rrect(-10.85, 1.68, 10.85, 5.6, 1.1, 3), S[2]), (mouth, None)],
            (0, 0, zf - .05), (1, 0, 0), (0, 1, 0), [((-12.8, y), (12.8, y)) for y in (8, 12)])
    # the pocket the coils glow in, .95 deep: its back takes their light
    pit = stepped(m, lambda p, d_: (p[0], p[1], zf - .05 - d_), mouth, .95, (CARROT[1], C[0], C[1]), .12)
    m.sheet([(pit, C[1])] + [(rrect(-10.0, y - .42, 10.0, y + .42, .4, 2), CARROT[2]) for y in COILS] + [(rrect(-9.9, y - .24, 9.9, y + .24, .22, 2), A[2]) for y in COILS], (0, 0, zf - 1.0), (1, 0, 0), (0, 1, 0))
    n0 = len(m.F)   # what follows throws no baked shade: its drop shadow is painted on the oval, a cleaner shape
    knob(m, ff, [(2.55, .05), (2.55, .2), (2.4, .28), (.01, .28)], [S[2], S[0], S[1]], 22, -8.2, 10.1)
    knob(m, ff, [(1.95, .25), (1.95, .42), (1.7, .55), (.01, .55)], [B[2], B[0], B[1]], 18, -8.2, 10.1)
    plaque(m, ff, turn(rrect(-.32, -1.75, .32, 1.75, .3, 2), 35, -8.2, 10.1), .2, B[0], B[2], .07, mix(B[0], WHITE, .4), y0=.5)
    for i, (c0, c1) in enumerate(((D[1], D[0]), (D[2], D[1]), (C[0], D[2]))):
        u = -3.1 + 3.6 * i
        plaque(m, ff, circle(u, 10.1, 1.5, 18), .22, E[0], E[3], .1, E[0], [(p, (c0 if j == 0 else c1)) for j, (p, _) in enumerate(at(loaf(), u, 10.1, .85))])
    m.sheet([(rrect(9.0, 6.6, 9.9, 13.8, .4, 3), G[3])], (0, 0, zf + .03), (1, 0, 0), (0, 1, 0))
    m.rbox(9.45, 11.4, zf + .05, 3.0, 1.35, .75, T[1], .3, 2, .2, T[0], T[0], T[2], .3)
    # the grille in front of the glow
    for i in range(9):
        x = -9.0 + 2.25 * i
        m.rbox(x, 1.9, zf + .03, .5, 3.6, .3, S[1], .1, 1, .06, S[0], S[0])
    m.thin(n0)
    return m


def toaster_glow():
    """three wound heating rods across the pocket, seen from the front only"""
    m = Mesh()
    k = 26
    for y in COILS:
        rings = []
        for i in range(k + 1):
            q = .24 if i % 2 else .15
            x = -10.0 + 20.0 * i / k
            rings.append([(x, y - q, 8.02), (x, y - q * .5, 8.02 + q * .87), (x, y + q * .5, 8.02 + q * .87), (x, y + q, 8.02)])
        F_ = [(4 * i + j, 4 * i + 4 + j, 4 * i + 5 + j, 4 * i + 1 + j) for i in range(k) for j in range(3)]
        m.add([p for q in rings for p in q], F_, WHITE, False)
    return m


def tray():
    """the loading tray in front of it, a ground mark: steel lip, raspberry edge, a slice of toast. Centre of the launch square = 0, 0"""
    m = Mesh()
    hw = 4.0
    n = [(rrect(-4.6, -4.55, 4.6, 5.0, .7, 3), S[2]), (rrect(-4.4, -4.35, 4.4, 4.95, .6, 3), S[0]), (rrect(-hw, -hw, hw, hw, .5, 3), R[1]), (rrect(-hw + .1, -hw + .1, hw - .1, hw - .1, .45, 3), R[0]),
         (rrect(-3.35, -3.35, 3.35, 3.35, .4, 3), S[1])]
    n += [(rect(-3.2, -2.9 + 1.3 * i, 3.2, -2.75 + 1.3 * i), S[2]) for i in range(5)]
    o = [(-2.3, -2.7), (2.3, -2.7), (2.3, .7), (2.85, 1.3), (2.6, 2.3), (1.7, 2.75), (-1.7, 2.75), (-2.6, 2.3), (-2.85, 1.3), (-2.3, .7)]
    n += [(o, D[2]), ([(x * .84, y * .84) for x, y in o], D[1]), ([(x * .68, y * .68) for x, y in o], D[0])]
    # an arrow made of three chevrons: this throws you north to south
    n += [([(-.95, -y), (0, -y - .75), (.95, -y), (.95, -y + .45), (0, -y - .3), (-.95, -y + .45)], R[1]) for y in (-1.0, -.05, .9)]
    # the glow of the coils on the steel
    lit = lambda p, c: mix(c, A[0], .55 * max(0.0, min(1.0, (p[1] + 1.5) / 6))) if min(c) > .5 else c
    m.sheet(n, (0, .07, 0), (1, 0, 0), (0, 0, -1), [((-5, y), (5, y)) for y in (-2, 0, 2, 3.6)], shade=lit)
    return m.thicken((0, 1, 0))


# ---- fridge ------------------------------------------------------------------------------------------------------------------
def pot(m, x, y, z, prof, cols, flat=None, n=16):
    """one big round thing on a shelf, prof [(r, y)], cols one per ring (a pair = ribs, side by side). flat = depth: only the front half, pressed
    into that depth (the door is thin)"""
    side = lambda c, k: [c[i % 2] for i in range(k)] if isinstance(c, list) else [c] * k
    if flat is None:
        return m.lathe(prof, None, n, cx=x, cz=z, cols=[side(c, n) for c in cols], xf=lambda p: (p[0], p[1] + y, p[2]))
    R, k = max(r for r, _ in prof), n // 2
    V = [(x + r * math.cos(math.pi * i / k), y + h, z - flat * math.sin(math.pi * i / k) * (.35 + .65 * r / R)) for r, h in prof for i in range(k + 1)]
    f = [(j * (k + 1) + i + 1, (j + 1) * (k + 1) + i + 1, (j + 1) * (k + 1) + i, j * (k + 1) + i) for j in range(len(prof) - 1) for i in range(k)]
    return m.add(V, f, [c for j in range(len(prof) - 1) for c in side(cols[j], k)], True)


def label(m, x, y, z, q, w, h, col, pic, k, flat=None):
    """a paper label with a picture on a pot of radius q, which looks north; w and h = half its size"""
    dip = lambda u: (flat or q) * math.sqrt(max(0.0, 1 - (u / q) ** 2))
    f = lambda u, v: (x - u, y + v, z - dip(u) - .13)
    m.wrap([(rrect(-w, -h, w, h, .3, 2), col), (rrect(-w + .14, -h + .14, w - .14, h - .14, .25, 2), P[0])] + at(pic, 0, 0, k), f, [((u, -9), (u, 9)) for u in (-w * .4, w * .4)])


def big_food(m, kind, x, y, z, c=None, flat=None, s=1.5):
    """food larger than what stands on the counter: 4.5 to 7.5 across, up to 11 high, s times the drawing below. z = middle, or the liner when flat"""
    if s != 1:
        t = Mesh()
        big_food(t, kind, 0, 0, 0, c, flat, 1)
        return m.join(t, lambda p: (x + p[0] * s, y + p[1] * s, z + p[2] * (1.12 if flat is None else 1)))
    if kind == 'jar':   # a round jam jar, a ribbed lid, a picture on the label
        pot(m, x, y, z, [(1.8, 0), (2.1, .3), (2.1, 3.7), (1.75, 4.2), (1.75, 4.5)], [c[2], c[1], c[0], c[0]], flat)
        pot(m, x, y + 4.4, z, [(1.85, 0), (2.0, .12), (2.0, 1.0), (1.8, 1.2), (.01, 1.25)], [B[2], [B[1], mix(B[1], B[2], .55)], B[0], B[0]], flat, 20)
        label(m, x, y + 1.95, z, 2.1, 1.35, 1.25, c[2], carrot() if c[0] == CARROT[0] else fruit() if c is A else leaf_pair(), .82, flat)
    elif kind == 'milk':
        pot(m, x, y, z, [(1.7, 0), (1.85, .3), (1.85, 4.4), (.95, 5.8), (.92, 6.4), (1.05, 6.45), (1.05, 6.65)], [P[1], P[0], P[0], P[0], P[0], P[1]], flat)
        pot(m, x, y + 6.6, z, [(1.15, 0), (1.2, .1), (1.2, .7), (1.05, .85), (.01, .9)], [T[2], [T[1], T[2]], T[0], T[0]], flat, 20)
        label(m, x, y + 2.2, z, 1.85, 1.3, 1.45, B[1], milk_drop(B[1], F[0]), 1.0, flat)
    elif kind == 'juice':
        pot(m, x, y, z, [(1.45, 0), (1.6, .3), (1.6, 4.2), (.75, 5.5), (.7, 6.3), (.85, 6.35), (.85, 6.55)], [c[2], c[1], c[1], c[0], c[0], c[1]], flat)
        pot(m, x, y + 6.5, z, [(.92, 0), (.98, .1), (.98, .7), (.8, .85), (.01, .9)], [E[3], [E[0], E[2]], E[0], E[0]], flat, 20)
        label(m, x, y + 2.2, z, 1.6, 1.15, 1.4, A[1], fruit(), .85, flat)
    elif kind == 'egg':   # in a cup of the holder
        prof = [(1.0, .75), (1.32, 1.25), (1.46, 1.85), (1.4, 2.45), (1.18, 3.0), (.86, 3.42), (.46, 3.7), (.2, 3.78), (.01, 3.8)]
        t = Mesh().lathe(prof, None, 18, cx=0, cz=0, cols=[P[2]] + [P[1]] * 7, xf=lambda p: (x + p[0], y + p[1], z + p[2] * (1 if flat is None else flat / 1.46)))
        m.join(t if flat is None else t.drop_facing((0, 0, 1), .5))
        pot(m, x, y, z, [(1.75, 0), (1.95, .15), (1.95, .55), (1.45, .95), (1.55, 1.15), (1.35, 1.2)], [F[2], F[1], F[0], F[1], F[0]], flat and flat + .06)
    elif kind == 'cheese':
        d = 3.4 if flat is None else flat
        w = [(-2.5, 0), (2.5, 0), (2.5, 3.6), (-2.5, 1.5)]
        zc = z if flat is None else z - d / 2
        if flat is None:
            m.add([(x + u, y + v, zc + d / 2) for u, v in w], [(0, 1, 2, 3)], P[2])
        fr = [(-u, v) for u, v in w][::-1]
        holes = ((-1.1, .9, .4), (.4, 1.5, .55), (1.5, 2.3, .5), (1.3, .75, .32), (-.4, .55, .2))
        rind = [([(-2.5, 0), (-2.16, 0), (-2.16, 3.46), (-2.5, 3.6)], A[2]), ([(-2.5, 0), (2.5, 0), (2.5, .22), (-2.5, .22)], A[1])]
        m.sheet([(fr, P[2])] + rind + [(circle(-u, v, q, 10), D[2]) for u, v, q in holes] + [(circle(-u + q * .14, v - q * .16, q * .8, 10), D[1]) for u, v, q in holes], (x, y, zc - d / 2), (-1, 0, 0), (0, 1, 0))
        for (u0, v0), (u1, v1), k in ((w[1], w[2], A[1]), (w[2], w[3], P[1]), (w[3], w[0], D[0])):
            m.add([(x + u0, y + v0, zc - d / 2), (x + u1, y + v1, zc - d / 2), (x + u1, y + v1, zc + d / 2), (x + u0, y + v0, zc + d / 2)], [(0, 1, 2, 3)], k)
    elif kind == 'melon':   # half a melon, cut face to the front, striped rind
        k = 16
        st = [T[1], T[2]] * (k // 2)
        m.lathe([(.01, -2.5), (1.3, -2.15), (2.15, -1.3), (2.5, 0)], None, k, cols=[T[2], st, st], xf=lambda p: (x + p[0], y + 2.45 + p[2], z + 1.0 - p[1] - 1.2))
        m.sheet([(circle(0, 0, 2.5, k), T[2]), (circle(0, 0, 2.36, k), T[0]), (circle(0, 0, 2.2, k), P[0]), (circle(0, 0, 1.95, k), A[0]), (circle(0, 0, 1.72, k), A[1])] + [(leaf((1.18 - .3 * (i % 2)) * math.cos(a) - .25 * math.cos(a), (1.18 - .3 * (i % 2)) * math.sin(a) - .25 * math.sin(a), .5, .22, math.degrees(a)), C[2]) for i, a in enumerate(TAU * i / 10 + .3 for i in range(10))], (x, y + 2.45, z - .2), (-1, 0, 0), (0, 1, 0))


DOTS = [(-8.0, 7.6, fruit, 1.0), (-4.6, 6.4, star_, 1.0), (-1.4, 7.4, fish, .9), (5.2, 6.2, lambda: hoop(A[1]), .85), (-7.8, 24.5, lambda: flake(B[1]), 1.2), (-3.0, 25.3, leaf_pair, 1.1)]


def fridge_door():
    """22 x 32 x 3, centre 0, hinge at the west end. South = the outside, north = the shelves."""
    m = Mesh()
    hx_, hz_ = 11, 1.5
    # the leaf: rounded at the free end
    m.rbox(0, 0, .55, 22, 32, 1.9, E[1], .7, 2, .4, E[0], E[0], base=E[3], base_h=1.0, side_cols=[E[2], E[1], E[1], E[1]], loops=(6, 12, 18, 25))
    # outside (z = 1.5): one pressed panel, a long handle, drawings
    fs = face('S', 0, 0, hz_)
    m.sheet([(rrect(-10.1, 1.8, 10.1, 30.9, 1.5, 4), E[2]), (rrect(-9.95, 1.75, 9.95, 30.65, 1.45, 4), E[0]), (rrect(-9.7, 2.1, 9.7, 30.5, 1.3, 4), mix(E[1], E[2], .12))] + [(rrect(8.22, y0 - 1.0, 9.42, y1 + .4, .4, 2), darker(.1)) for y0, y1 in ((7.5, 18.2), (21.4, 28))] + [(rect(-10.1, 19.7, 10.1, 20.0), E[2]), (rect(-10.1, 19.45, 10.1, 19.7), E[0])] + drops([(-5.2, 13.9, 7.6, 6.4, 4), (3.4, 12.6, 5.4, 7.0, -3)], [(u, v, k) for u, v, _, k in DOTS]),
            (0, 0, hz_ + .04), (1, 0, 0), (0, 1, 0), [((x, 0), (x, 32)) for x in (-5, 0, 5)] + [((-11, y), (11, y)) for y in (5, 9, 13, 17, 23, 27)])
    n0 = len(m.F)
    for y0, y1 in ((7.5, 18.2), (21.4, 28)):
        for y in (y0, y1):
            m.rbox(8.6, y - .7, hz_ + .06, 1.35, 1.4, .3, S[2], .3, 2, .1, S[1])
            knob(m, fs, [(.17, .2), (.17, .28), (.01, .3)], [S[3], S[0]], 6, 8.6, y + (.45 if y == y1 else -.45))
        m.rbox(8.6, y0 - .1, hz_ + .15, .85, y1 - y0 + .2, .38, S[1], .15, 2, .15, S[0], S[0], bottom=True)
        for y in (y0 + 1.6, y1 - 1.8):
            m.rbox(8.6, y, hz_ + .16, .95, .2, .42, S[3], .15, 1, .04, S[2], S[2], bottom=True)
    for y in (3.2, 16.8, 27.2):   # hinge knuckles at the larder's end
        for k in range(2):
            barrel(m, fs, -10.62, y + 1.02 * k, .94, .3, S[(1, 2)[k]], S[0], .08)
        plaque(m, fs, rect(-10.2, y + .1, -9.2, y + 1.9), .1, S[1], S[3], .05, S[0], [(circle(-9.6, y + v, .17, 6), S[3]) for v in (.6, 1.4)])
    m.thin(n0)
    paper(m, fs, -5.2, 13.9, 7.6, 6.4, [(rect(-3.5, -2.9, 3.5, 2.8), T[0]), (rect(-3.5, -2.9, 3.5, -1.3), T[1])] + at(house(), -1.7, -.5, 1.4) + at(sun(), 2.1, 1.4, .85) + at(toy(B[1]), 1.6, -1.0, 1.15), 4, mag=A[1])
    paper(m, fs, 3.4, 12.6, 5.4, 7.0, [(rect(-2.4, -3.1, 2.4, 3.1), P[0])] + [(q, B[1]) for i in range(4) for q in stroke([(-.2, 1.9 - 1.35 * i), (1.9, 1.9 - 1.35 * i)], .2)]
          + at(milk_drop(B[1], F[0]), -1.3, 1.9, .5) + at(carrot(), -1.3, .6, .5) + at(fish(T[1]), -1.25, -.85, .42) + at(loaf(), -1.3, -2.15, .5), -3, mag=T[1])
    for u, v, pic, k in DOTS:
        sticker(m, fs, u, v, pic(), k)
    # inside (north): a sunk liner with two shelves, three very big things each
    lz = -.4
    things = ((-6.3, 3.3, 9.6), (-.1, 3.7, 8.0), (6.4, 2.7, 5.4)), ((-5.1, 4.3, 4.4), (1.6, 2.9, 9.8), (6.4, 3.4, 8.0))
    shadow = [(rrect(-x - w + d, y, -x + w - d, y + h - d, 1.6 - d, 2), mix(F[1], F[3], t)) for d, t in ((0, .13), (.4, .26)) for y, row in zip((2.2, 16.4), things) for x, w, h in row]   # two pale steps: one dark one reads as a thing of its own
    m.sheet([(rrect(-10.62, 1.15, 10.62, 31.05, 1.3, 3), G[1]), (rrect(-10.45, 1.32, 10.45, 30.88, 1.2, 3), G[0]), (rrect(-10.25, 1.55, 10.25, 30.65, 1.2, 3), F[0]), (rrect(-9.6, 2.2, 9.6, 30.0, .9, 3), F[1]), (rrect(-9.3, 26.8, 9.3, 27.1, .15, 1), F[2]), (rrect(-9.3, 26.55, 9.3, 26.8, .15, 1), F[0])] + shadow, (0, 0, lz - .045), (-1, 0, 0), (0, 1, 0), [((x, 0), (x, 32)) for x in (-5, 0, 5)] + [((-11, y), (11, y)) for y in (6, 11, 16, 21, 26)])
    for x in (-10.0, 10.0):
        m.rbox(x, 1.2, -.98, 1.2, 29.6, 1.02, F[0], .25, 1, .2, (1., 1., 1.), F[0], bottom=True)
    gold = (CARROT[0], CARROT[0], CARROT[1])
    rows = (('milk', -6.3, None), ('jar', -.1, A), ('egg', 6.4, None)), (('cheese', -5.1, None), ('juice', 1.6, gold), ('jar', 6.4, T))
    n0 = len(m.F)
    for i, y in enumerate((1.6, 15.8)):
        m.rbox(0, y, -.92, 19, .6, 1.0, F[2], .15, 1, .12, F[0], F[0], bottom=True)
        for kind, x, c in rows[i]:
            big_food(m, kind, x, y + .62, lz - .05, c, .82)
        # the rail that keeps things in: two steel wires on posts, a clip at each end
        for h in (.95, 1.7):
            m.tube([(-9.3, y + .6 + h, -1.4), (9.3, y + .6 + h, -1.4)], .09, S[0], 5, caps=False)
        for x in (-9.2, -3.2, 3.2, 9.2):
            w = .13 if abs(x) < 5 else .35
            plaque(m, face('N', x, y, -1.3), rect(-w, .5, w, 2.5), .25, S[1], S[2], .05, S[0])
    m.thin(n0)
    m.V = [(x if x > 0 else x * 10.64 / 11, y, z) for x, y, z in m.V]   # the hinge side stops at the larder front, the larder fills the rest of the box
    return m


def fridge_room():
    """The room behind the opening, x -74 to -65, z 0 to 18, y 0 to 24, and the case round it. World axes."""
    m = Mesh()
    x0, x1, z0, z1, h = -74.0, -65.0, 0.0, 18.0, 24.0
    g = lambda a, b, k, c, d, j: [((a + (b - a) * i / k, c), (a + (b - a) * i / k, d)) for i in range(1, k)] + [((a, c + (d - c) * i / j), (b, c + (d - c) * i / j)) for i in range(1, j)]
    ribs = [(rrect(z0 + .9 + 2.75 * i, 6.9, z0 + 2.7 + 2.75 * i, 22.6, .5, 2), F[0]) for i in range(6)]
    # crisper drawers, flat on the back wall
    dr = []
    for i in range(2):
        a = z0 + .6 + 8.6 * i
        dr += [(rrect(a - .05, .3, a + 8.25, 6.4, .6, 3), F[3])]
    neg = lambda P_: [([(-u, v) for u, v in p], c) for p, c in P_]
    m.sheet(neg([(rect(z0, 0, z1, h), F[1])] + ribs + dr), (x0 + .04, 0, 0), (0, 0, -1), (0, 1, 0), [((-a[0], a[1]), (-b[0], b[1])) for a, b in g(z0, z1, 6, 0, h, 7)])
    # the drawers: a front of clear plastic with what lies in them, a rim, a pull that stands out (.35 in all: this is play space)
    fd = face('E', x0 + .04, 0, 0)
    n0 = len(m.F)
    for i in range(2):
        a, b_ = -(z0 + .6 + 8.6 * i) - 8.2, -(z0 + .6 + 8.6 * i)
        win = [(rrect(a + .45, .9, b_ - .45, 4.9, .5, 3), mix(F[1], T[0], .5))] + at(carrot(), a + 2.1, 2.9, 1.35) + at(leaf_pair(), a + 4.2, 2.7, 1.6) + at(fruit(), a + 6.3, 2.4, 1.1) + [(rrect(a + .9, 1.3, a + 1.35, 4.5, .2, 2), lighter(.5)), (rrect(a + 2.3, 5.05, b_ - 2.3, 5.75, .3, 2), F[3])]
        plaque(m, fd, rrect(a, .5, b_, 6.15, .6, 3), .2, F[0], F[2], .08, WHITE, win)
        plaque(m, fd, rrect(a + 2.1, 5.2, b_ - 2.1, 5.85, .3, 2), .13, S[0], S[2], .06, WHITE, y0=.2)
    m.thin(n0)
    side = [(rect(x0, 0, x1, h), F[1])] + [(rrect(x0 + .8, y, x1 - .8, y + .6, .3, 2), F[0]) for y in (8.3, 15.9)] + [(rrect(x0 + 2.0, 18.4, x1 - 2, 21.8, .5, 2), F[2])] + \
        [(rect(x0 + 2.4 + .9 * i, 18.8, x0 + 2.8 + .9 * i, 21.4), F[3]) for i in range(5)]
    m.sheet([([(-u, v) for u, v in p], c) for p, c in side], (0, 0, z1 - .04), (-1, 0, 0), (0, 1, 0), [((-a[0], a[1]), (-b[0], b[1])) for a, b in g(x0, x1, 3, 0, h, 6)])
    m.sheet(side, (0, 0, z0 + .04), (1, 0, 0), (0, 1, 0), g(x0, x1, 3, 0, h, 6))
    m.sheet([(rect(x0, z0, x1, z1), F[1]), (rrect(x0 + 1.2, 3.0, x1 - 2.6, 15.0, .8, 3), F[2])] + [(rect(x0 + 1.6, 3.8 + 1.5 * i, x1 - 3, 4.4 + 1.5 * i), F[3]) for i in range(7)], (0, h - .04, 0), (1, 0, 0), (0, 0, 1), g(x0, x1, 3, z0, z1, 5))
    # floor: frost, thicker in the corners, drawn into one sheet
    r = rng(8)
    fl = [(rect(x0, -z1, x1, -z0), F[1])]
    for i in range(3):
        fl.append((rect(x0, -z0 - 6 * (i + 1) - .08, x1, -z0 - 6 * (i + 1) + .08), F[2])) if i < 2 else None
    for x, z, q in ((-72.5, 2, 2.6), (-73, 16.2, 2.8), (-70.6, 8.4, 1.3), (-67.6, 14.6, 1.5), (-67.2, 3.2, 1.2)):
        fl.append((wobble(x, -z, q, r, 12, .22), F[0]))
    m.sheet(fl, (0, .04, 0), (1, 0, 0), (0, 0, -1), [((x0 + 3, -z1), (x0 + 3, z0)), ((x0 + 6, -z1), (x0 + 6, z0)), ((x0, -4.5), (x1, -4.5)), ((x0, -9), (x1, -9)), ((x0, -13.5), (x1, -13.5))])
    # one glass shelf over head height with three big things on it
    a = len(m.F)
    gold = (CARROT[0], CARROT[0], CARROT[1])
    for y, row in ((9.4, (('melon', -5.1, None), ('milk', 1.0, None), ('jar', 6.0, gold))),):
        m.rbox(x0 + 2.35, y, 9, 4.6, .45, 17.8, mix(F[1], F[2], .5), .1, 1, .12, F[0], F[0], bottom=True)
        m.tube([(x0 + 4.55, y + .95, 9 - 8.7), (x0 + 4.55, y + .95, 9 + 8.7)], .1, S[0], 5, caps=False)   # a low wire along the front, on clips
        for z in (z0 + .5, 6.2, 11.8, z1 - .5):
            m.rbox(x0 + 4.55, y - .05, z, .24, 1.12, .3, S[1], .05, 1, .05, S[0], S[0], bottom=True)
        for z in (z0 + .22, z1 - .22):   # the ledges it lies on
            m.rbox(x0 + 2.5, y - .5, z, 4.6, .5, .36, F[2], .05, 1, .1, F[0], bottom=True)
        t = Mesh()
        for kind, x, c in row:
            big_food(t, kind, x, 0, 0, c, s=1.25 if kind == 'jar' else 1.45)
        m.join(t, lambda p, y=y: (x0 + 2.3 - p[2] * .8, y + .47 + p[1], 9 + p[0]))
    b = len(m.F)
    # icicles from the ceiling edge
    for i in range(13):
        z = z0 + .8 + 1.37 * i
        l = r.uniform(.7, 2.3)
        m.lathe([(.01, h - l), (.13, h - l * .6), (.3, h - .05)], None, 6, cx=x1 - .75 - .5 * (i % 2), cz=z, cols=[F[0], F[1]])
    # the lamp on the back wall lights the room from the top down; the light stops at the sill
    def lit(c, p):
        d = math.sqrt((p[0] + 73.4) ** 2 + ((p[1] - 21.5) * .8) ** 2 + ((p[2] - 9) * .75) ** 2)
        k = max(0.0, min(1.0, 1 - (d - 3) / 15))
        return mix(mix(c, F[3], .5 * (1 - k)), WHITE, .55 * k * k)
    m.C = [[mix(c, lit(c, m.V[v]), .25 if a <= i < b else 1) for c, v in zip(cs, f)] for i, (cs, f) in enumerate(zip(m.C, m.F))]   # food keeps its colours
    # the case: two jambs and a header, rounded, with a rubber seal
    m.rbox(-64.85, 0, z0 - 1.55, .38, 32, 2.9, E[1], .12, 1, .2, E[0], E[0], base=E[3], base_h=1.0, loops=(6, 12, 18, 24))
    m.rbox(-64.85, 0, z1 + 1.0, .38, 32, 1.85, E[1], .12, 1, .2, E[0], E[0], base=E[3], base_h=1.0, loops=(6, 12, 18, 24))
    m.rbox(-64.85, h, 9, .9, 8, 18.2, E[1], .25, 1, .2, E[0], E[0], bottom=True)
    m.sheet([(rrect(-14.5, h + 2.0, -3.5, h + 6.0, .8, 3), S[2]), (rrect(-14.3, h + 2.15, -3.7, h + 5.8, .7, 3), S[0])] + at(flake(B[1]), -9, h + 4, 1.45) + [(circle(x, h + 4, .3, 8), B[0]) for x in (-13, -11.8, -6.2, -5)],
            (-64.36, 0, 0), (0, 0, -1), (0, 1, 0))
    for z in (z0 + .14, z1 - .14):
        m.rbox(-64.86, 0, z, .42, h, .28, G[1], .1, 1, .08, G[0], G[0])
    m.rbox(-64.72, h - .3, 9, .7, .3, 17.5, G[1], .1, 1, .08, G[0], G[0], bottom=True)
    return m


def fridge_light():
    return Mesh().rbox(-73.72, 21.0, 9, .45, 1.6, 14, WHITE, .2, 1, .15, bottom=True)


# ---- walls -------------------------------------------------------------------------------------------------------------------
def tile_column(kind=0, w=10.0):
    """one column of wall tiles, 10 wide and 60 high, 0.3 thick. The wall Part behind is the grout."""
    m = Mesh()
    r = rng(50 + kind)
    base = (T[1], mix(T[1], T[0], .22), mix(T[1], T[2], .16), mix(T[1], T[0], .1))
    g, th, ch = .16, .3, .28
    for j in range(6):
        c = base[(j * 3 + kind * 2 + j // 2) % 4]
        x0, x1, y0, y1 = -w / 2 + g, w / 2 - g, 10 * j + (g if j else 0), 10 * j + 10 - g if j < 5 else 58.4
        o, i = rect(x0, y0, x1, y1), rect(x0 + ch, y0 + ch, x1 - ch, y1 - ch)
        hi, lo = mix(c, T[0], .7), mix(c, T[2], .55)
        for k, cc in enumerate((lo, mix(c, T[2], .2), hi, hi)):
            a, b = k, (k + 1) % 4
            m.add([(*o[a], 0), (*o[b], 0), (*i[b], th), (*i[a], th)], [(0, 1, 2, 3)], cc)
        pic = [(i, c)]
        cx, cy = 0, 10 * j + 5
        if j == 1:   # the painted row, right over the cover
            bg = E[1]
            pic = [(i, bg)]
            k0, k1 = (T[2], T[0]) if kind % 2 else (B[1], B[0])
            for a in range(4):
                pic.append(([turn([p], 90 * a, cx, cy)[0] for p in ((4.55, 4.55), (4.55, 1.9), (3.2, 3.2), (1.9, 4.55))], k0))
                pic.append((leaf(*turn([(1.9, 1.9)], 90 * a, cx, cy)[0], 3.0, 1.15, 45 + 90 * a, 4), k1))
            pic += [(circle(cx, cy, 1.15, 12), A[1]), (circle(cx, cy, .55, 8), E[0])] if kind % 2 else [(turn([(0, 1.5), (1.5, 0), (0, -1.5), (-1.5, 0)], 0, cx, cy), A[1]), (circle(cx, cy, .6, 8), E[0])]
        elif (j + kind) % 3 == 0:   # a soft reflection
            pic += [([(x0 + 1.2, y1 - 1.3), (x0 + 4.2, y1 - 1.3), (x0 + 1.2, y1 - 4.3)], mix(c, T[0], .45))]
        if kind == 2 and j == 0:   # a chip
            pic += [(wobble(x1 - 1.5, y0 + 1.6, .7, r, 8, .3), T[2]), (wobble(x1 - 1.4, y0 + 1.45, .5, r, 8, .3), E[2])]
        m.sheet(pic, (0, 0, th), (1, 0, 0), (0, 1, 0), [((x0, y0 + 3.2), (x1, y0 + 3.2))] if j == 0 else ())
    return m


def tile_cap():
    """a rail on top of the tiles, 26 long"""
    m = Mesh()
    m.rbox(0, 58.45, .35, 25.96, 1.5, .7, E[1], .1, 1, .25, E[0], E[0], bottom=True)
    return m


def cornice(m, w, z, y, d, c, hi, lo):
    """a moulding over a cupboard front: w wide, d deep, 2.4 high, foot at y"""
    p = [(0, y), (d * .35, y + .25), (d * .35, y + .85), (d, y + 1.65), (d, y + 2.4)]
    V = [(x, h, z + q) for x in (-w / 2, w / 2) for q, h in p]
    n = len(p)
    m.add(V, [(i, n + i, n + i + 1, i + 1) for i in range(n - 1)], [lo, c, lo, hi], False)


def larder(kind=0):
    """one tall cupboard front, 15.42 wide and 60 high: that wall is always in shade, so it is the lighter teal. Only 0.35 thick, so no
    player at the wall can stand inside it; knobs sit over head height."""
    m = Mesh()
    c, hi, lo = mix(T[0], T[1], .18), mix(T[0], E[0], .45), T[1]
    m.sheet([(rect(-7.71, 0, 7.71, 60), T[2])], (0, 0, .03), (1, 0, 0), (0, 1, 0), [((-8, y), (8, y)) for y in (3, 24, 45)])
    cbox(m, 0, 0, .15, 15.36, 1.9, .3, S[1], .1, S[0], skip='BN')
    fr = face('S', 0, 0, .03)
    s = -1 if kind else 1
    for y0, y1 in ((2.3, 23.6), (24.2, 57.3)):
        panelled(m, fr, -7.5, y0, 7.5, y1, .29, 1.75, .19, c, hi, lo, .08, .22, 1.35, .13)
        for y in (y0 + 2.6, y1 - 4.4):   # hinges, two parts each
            for k in range(2):
                barrel(m, fr, -s * 7.53, y + .92 * k, .84, .15, S[1 + k], S[0], .17)
    cornice(m, 15.42, .03, 57.55, .6, c, hi, lo)
    for y in (13.6, 27.4):
        turned_knob(m, face('S', 0, 0, .31), s * 6.5, y)
    return m


def larder_top():
    """the cupboard over the fridge, 22.9 wide, y 32 to 60"""
    m = Mesh()
    c, hi, lo = mix(T[0], T[1], .18), mix(T[0], E[0], .45), T[1]
    m.sheet([(rect(-11.45, 32.03, 11.45, 60), T[2])], (0, 0, .03), (1, 0, 0), (0, 1, 0))
    fr = face('S', 0, 0, .03)
    for s_ in (-1, 1):
        panelled(m, fr, s_ * 5.65 - 5.5, 32.4, s_ * 5.65 + 5.5, 57.3, .4, 1.75, .26, c, hi, lo, .1, .25, 1.2, .16)
        for y in (35.0, 52.9):
            for k in range(2):
                barrel(m, fr, s_ * 11.2, y + .92 * k, .84, .18, S[1 + k], S[0], .26)
        turned_knob(m, face('S', 0, 0, .43), s_ * 1.3, 35.6)
    cornice(m, 22.9, .03, 57.55, .6, c, hi, lo)
    return m


def drawing():
    """a picture taped to the larder: a popcorn party"""
    m = Mesh()
    fr = face('S', 0, 0, 0)
    f = lambda p: turn(p, 4)
    plaque(m, fr, f(rect(-5.2, -4.2, 5.2, 4.2)), .1, P[0], P[3], polys=[(f(p), c) for p, c in [(rect(-4.8, -3.8, 4.8, 3.8), B[0]), (rect(-4.8, -3.8, 4.8, -2.0), T[0])] + at(boom(), 0, .6, 1.7) + at(toy(T[1]), 3.4, -2.0, 1.2) + at(toy(A[2]), -3.4, -2.0, 1.2)])
    for x in (-4.6, 4.6):
        plaque(m, fr, turn(rect(-1.1, -.4, 1.1, .4), 45 if x > 0 else -45, *turn([(x, 3.8)], 4)[0]), .16, A[0], A[1])
    return m


def cabinet():
    """a wall cupboard over the tiles, 26 wide, 40 high, 14 deep: two panelled doors, hinges, a cornice, under it a frame round the lamp"""
    m = Mesh()
    c, hi, lo = T[1], T[0], T[2]
    cbox(m, 0, 60, 7, 26, 40, 14, T[2], .2, T[1], skip='N')
    fr = face('S', 0, 0, 13.98)
    for s in (-1, 1):
        panelled(m, fr, s * 6.4 - 6.2, 61.2, s * 6.4 + 6.2, 96.9, .7, 1.9, .42, c, hi, lo, .18, .4, 1.6, .3)
        for y in (64.6, 91.0):
            for k in range(2):
                barrel(m, fr, s * 12.68, y + 1.3 * k, 1.2, .27, S[1 + k], S[0], .3)
        turned_knob(m, face('S', 0, 0, 14.68), s * 1.35, 66)
    cornice(m, 26, 14.0, 97.5, 1.5, c, hi, lo)
    # the light strip's housing: a frame that hangs .75 below, open to the lamp
    n0 = len(m.F)
    ring_frame(m, lambda p: (p[0], 60 - p[1], 9.5 + p[2]), -12.3, -2.7, 12.3, 2.7, 1.0, .75, mix(c, lo, .4), c, lo)
    return m.thin(n0)


def cabinet_light():
    return Mesh().rbox(0, 59.25, 9.5, 22, .6, 2.6, WHITE, .3, 1, .15, bottom=True)


# ---- things on the walls (never deeper than 0.9, so nobody can stand behind them) ---------------------------------------------
def wall_rail(m, y, w, xs, q=.32):
    """a steel rail 1.3 off the wall: brackets on rosettes, knobs on its ends"""
    m.tube([(-w / 2, y, 1.3), (w / 2, y, 1.3)], q, S[1], 8, caps=False)
    for x in (-1, 1):
        m.lathe([(q, 0), (q * 1.7, .12), (q * 1.8, .5), (q * 1.1, .85), (.01, .95)], None, 8, xf=lambda p, x=x: (x * (w / 2 + p[1]), y + p[2] * x, 1.3 + p[0]), cols=[S[3], S[1], S[0], S[0]])
    for x in xs:
        m.lathe([(1.0, .02), (1.0, .2), (.42, .34), (.38, 1.1)], None, 10, xf=lambda p, x=x: (x + p[0], y - p[2], p[1]), cols=[S[3], S[0], S[2]])


def s_hook(m, x, y):
    m.tube([(x, y - .1, .92), (x, y + .42, 1.1), (x, y + .5, 1.4), (x, y + .1, 1.75), (x, y - .8, 1.6), (x, y - 1.45, 1.3), (x, y - 1.6, 1.0), (x, y - 1.35, .72)], .13, S[2], 5)


def utensils():
    """a rail 34 long with five tools, foot of the wall = y 0"""
    m = Mesh()
    y = 41
    wall_rail(m, y, 34, (-16, 0, 16))
    z = 1.0
    f = lambda x: face('S', x, 0, z - .15)
    eye = lambda k: [(circle(0, 39.35, .3, 8), k[2]), (circle(0, 39.35, .2, 8), T[3])]   # the hole it hangs by
    for x in (-13, -7, -.5, 6, 12.6):
        s_hook(m, x, y)
    # ladle: a rolled rim, a lip to pour from
    plaque(m, f(-13), rrect(-.45, 27, .45, 39.9, .4, 2), .3, S[1], S[3], .1, S[0], eye(S))
    lip = lambda p, y0: (-13 + p[0] * (1 + (.16 if p[0] < -1.5 and p[1] > 1.6 else 0)), y0 + p[1] + (.22 if p[0] < -2.2 and p[1] > 1.6 else 0), 1.2 + p[2] * .36)
    m.lathe([(.01, 0), (1.6, .3), (2.5, 1.3), (2.72, 2.35), (3.0, 2.5), (3.0, 2.75), (2.72, 2.85)], None, 16, cols=[S[2], S[1], S[0], S[2], S[0], S[0]], xf=lambda p: lip(p, 24.6))
    m.lathe([(2.72, 2.85), (2.4, 2.5), (.01, 1.4)], None, 16, cols=[S[2], S[3]], xf=lambda p: lip(p, 24.6))
    # turner: grip with a cap and a collar
    plaque(m, f(-7), rrect(-.5, 31.6, .5, 39.9, .45, 2), .5, B[1], B[3], .1, B[0], eye(B) + [(rect(-.5, 32.6 + 1.0 * i, .5, 32.8 + 1.0 * i), B[2]) for i in range(5)])
    plaque(m, f(-7), rect(-.3, 28.4, .3, 32), .3, S[1], S[3], .08, S[0])
    plaque(m, f(-7), rect(-.56, 31.2, .56, 31.8), .56, S[1], S[3], .1, S[0])
    plaque(m, f(-7), [(-1.9, 22), (1.9, 22), (2.2, 28.6), (1.2, 29.6), (-1.2, 29.6), (-2.2, 28.6)], .26, S[1], S[3], .08, S[0], [(rrect(x - .28, 23.2, x + .28, 27.8, .25, 2), T[2]) for x in (-1.1, 0, 1.1)] + [(rrect(x + .28, 23.2, x + .4, 27.7, .05, 1), WHITE) for x in (-1.1, 0, 1.1)])
    # whisk
    plaque(m, f(-.5), rrect(-.5, 32, .5, 39.9, .45, 2), .5, D[1], D[2], .15, D[0], eye(D) + [(rect(-.5, 33.6, .5, 33.8), D[2])])
    plaque(m, f(-.5), rect(-.56, 31.7, .56, 32.5), .56, S[1], S[3], .1, S[0])
    for a in (-2.1, -1.1, 0, 1.1, 2.1):
        m.tube(smooth([(-.5 + a * .2, 32.2, z + .1), (-.5 + a * .9, 29.0, z + .1), (-.5 + a, 25.6, z + .1 + .1 * a), (-.5 + a * .45, 23.0, z + .1 + .16 * a), (-.5, 22.6 + .06 * a, z + .1 + .16 * a)], 2), .13, S[0], 4)
    # wooden spoon
    plaque(m, f(6), rrect(-.45, 28.4, .45, 39.9, .4, 2), .4, D[1], D[3], .12, D[0], eye(D) + [(leaf(.05, 30, 5.6, .28, 90, 3), mix(D[1], D[2], .5))])
    plaque(m, f(6), circle(0, 26.2, 2.1, 16, 3.0), .5, D[1], D[2], .18, D[0], [(circle(0, 26.1, 1.4, 14, 2.2), D[2]), (circle(.15, 26.0, 1.25, 14, 2.05), mix(D[1], D[2], .5))])
    # oven mitt: quilted, a bound cuff, a loop that really hangs on its hook
    mt = [(-2.6, 23.4), (2.4, 23.4), (2.5, 28.4), (3.5, 30.0), (4.4, 30.6), (4.7, 31.5), (4.3, 32.4), (3.2, 32.6), (2.2, 31.7), (2.1, 35.2), (1.6, 36.8), (.4, 37.7), (-.9, 37.7), (-2.1, 36.8), (-2.6, 35.2)]
    quilt = [(rect(-9, -.09, 9, .09), g, 2.05 * i) for g in (45, -45) for i in range(-3, 4)]
    q_ = [(turn([(x, y_ + d) for x, y_ in p], g, 0, 0), A[2]) for p, g, d in quilt]
    q_ = [([(x - .2, y_ + 31.2) for x, y_ in p], c) for p, c in q_]
    seam = [(p, A[2]) for p in stroke([(2.05, 28.2), (2.0, 31.6), (1.9, 34.6)], .2)]
    plaque(m, f(12.6), mt, .7, A[1], A[3], .26, A[0], q_ + seam + [(rect(-2.6, 23.3, 2.4, 25.9), E[0]), (rect(-2.6, 25.7, 2.45, 26.0), A[2]), (rect(-2.6, 24.4, 2.4, 24.8), B[1])])
    m.tube([(12.1, 37.4, 1.2), (12.0, 38.7, 1.25), (12.35, 39.75, 1.2), (12.85, 39.75, 1.2), (13.1, 38.7, 1.25), (12.7, 37.4, 1.2)], .15, B[1], 5)
    return m


def pans():
    """three pans on a rail, 40 long, their bottoms to the room"""
    m = Mesh()
    y = 44
    wall_rail(m, y, 40, (-19, 0, 19), .34)
    for x, q, c in ((-12.5, 6.6, B), (2.2, 5.6, T), (14.6, 4.8, A)):
        fr = face('S', x, 0, .32)
        top = y - 1.1
        cy = top - 10.7 - q
        # handle: waisted, a hole in a steel eye
        half = [(.55, top - .5), (.8, top - 1.3), (.72, top - 3.4), (.5, top - 6.0), (.62, top - 8.6), (.72, top - 9.6)]
        plaque(m, fr, half + [(-u, v) for u, v in half[::-1]] + [(-.3, top), (.3, top)], .6, C[1], C[2], .16, C[0], [(circle(0, top - .95, .42, 10), S[1]), (circle(0, top - .95, .26, 8), T[3]), (rrect(-.2, top - 8.4, .2, top - 3.4, .2, 2), mix(C[1], C[0], .6))], y0=.15)
        # bracket with two rivets
        plaque(m, fr, [(-.8, top - 9.0), (.8, top - 9.0), (1.3, top - 11.0), (-1.3, top - 11.0)], .42, S[1], S[3], .1, S[0], y0=.42)
        for u in (-.5, .5):
            knob(m, fr, [(.24, .82), (.2, .96), (.01, 1.0)], [S[3], S[0]], 6, u, top - 10.0)
        # the pan: a rolled rim at the wall, a wall 1.1 deep, the base with two steel rings
        knob(m, fr, [(q - .1, .02), (q + .14, .12), (q + .14, .3), (q - .05, .4), (q - .75, 1.1), (q - 1.0, 1.22)], [c[2], c[0], c[1], c[1], c[0]], 20, 0, cy)
        b = q - 1.0
        m.sheet([(circle(0, cy, b, 20), c[1]), (circle(0, cy, b * .86, 20), S[2]), (circle(0, cy, b * .8, 20), S[0]), (circle(0, cy, b * .7, 20), c[1]), (circle(0, cy, b * .4, 12), S[2]), (circle(0, cy, b * .34, 12), S[0]), (circle(0, cy, b * .24, 12), c[1])]
                + [(p, c[0]) for p in ring(0, cy, b * .62, b * .53, 20)[3:7]], (x, 0, .32 + 1.22), (1, 0, 0), (0, 1, 0))
        s_hook(m, x, y)
    return m


def cloth_on_hook():
    """a striped tea towel folded over a short bar, 11 wide, y 12 to 37: hems, a row of stitches, a fringe, its back half a little askew"""
    m = Mesh()
    m.tube([(-7, 36.4, 1.1), (7, 36.4, 1.1)], .3, S[1], 8, caps=False)
    for s in (-1, 1):
        m.lathe([(.3, 0), (.55, .1), (.58, .5), (.01, .8)], None, 8, xf=lambda p, s=s: (s * (7 + p[1]), 36.4 + s * p[2], 1.1 + p[0]), cols=[S[3], S[1], S[0]])
        m.lathe([(.85, .02), (.85, .18), (.36, .3), (.34, .95)], None, 8, xf=lambda p, s=s: (s * 6.4 + p[0], 36.4 - p[2], p[1]), cols=[S[3], S[0], S[2]])
    n = 11
    rows = [(36.4, .72), (36.85, 1.1), (36.4, 1.5), (34, 1.36), (28, 1.3), (22.6, 1.3), (21.4, 1.3), (20.2, 1.3), (17.6, 1.3), (16.6, 1.3), (15.0, 1.3), (14, 1.34)]
    fold = lambda i, y: .2 * math.sin(i * 1.45) * min(1, max(0, (36 - y) / 6))
    X = [(i / n - .5) * 11 for i in range(n + 1)]
    V, Fc, Cc = [], [], []
    for j, (y, z) in enumerate(rows):
        V += [(X[i], y - (.3 * math.sin(i * .9) if j >= len(rows) - 2 else 0), z + fold(i, y)) for i in range(n + 1)]
    for j in range(len(rows) - 1):
        for i in range(n):
            a = j * (n + 1) + i
            Fc.append((a, a + n + 1, a + n + 2, a + 1))
            Cc.append(T[1] if j in (5, 7) or i in (1, n - 2) else T[2] if j == 6 else A[1] if j == 8 else E[0] if j == 10 or i in (0, n - 1) else E[1])
    m.add(V, Fc, Cc, True)
    for i in range(n):   # stitches over the hem
        x, y = (X[i] + X[i + 1]) / 2, 15.0 - .15 * (math.sin(i * .9) + math.sin((i + 1) * .9))
        z = 1.3 + (fold(i, 14) + fold(i + 1, 14)) / 2 + .05
        m.add([(x - .26, y - .1, z), (x + .26, y - .1, z), (x + .26, y + .1, z), (x - .26, y + .1, z)], [(0, 1, 2, 3)], T[1], False)
    for i in range(2 * n):   # fringe
        t = (i + .5) / 2
        x, y, z = (t / n - .5) * 11, 14.02 - .3 * math.sin(t * .9), 1.32 + .2 * math.sin(t * 1.45)
        c = (E[0], T[1])[i % 2]
        m.add([(x - .13, y, z), (x + .13, y, z), (x + .24, y - 1.5, z), (x - .24, y - 1.5, z), (x, y, z + .14), (x, y - 1.7, z + .16)], [(0, 3, 5, 4), (4, 5, 2, 1)], [c, mix(c, E[3], .35)], False)
    # the half behind it, askew, seen past the edges
    k = 5
    B_ = [((i / k - .5) * 10.6 + .75 - (.35 if y < 30 else 0), y - (.25 * (i % 2) if y < 20 else 0), .5 + .1 * (i % 2)) for y in (36.4, 24, 18.4, 17.2) for i in range(k + 1)]
    m.add(B_, [(j * (k + 1) + i, (j + 1) * (k + 1) + i, (j + 1) * (k + 1) + i + 1, j * (k + 1) + i + 1) for j in range(3) for i in range(k)], [(E[2], E[2], T[2])[j] for j in range(3) for _ in range(k)], True)
    return m


def blown_panel():
    """The back of the microwave: it flew into the north wall and stuck there over head height, y 7.5 to 27, in a ring of broken tiles.
    Nobody can stand behind it."""
    from kit_microwave import jag
    m = Mesh()
    r = rng(77)
    k_ = .86   # clear of the corner and of the socket
    f = lambda p: turn(p, 7, 0, 0)
    o = jag([(-11, 0), (11, 0), (11.4, 12.6), (6.4, 18.0), (3.6, 18.6), (-8.4, 18), (-11.6, 15), (-11, 0)], r, -.8, .55, 2.4)
    # broken tile behind it: a dark star of cracks, paler splinters
    cr = []
    for i in range(26):
        a = TAU * i / 26
        k = (1.24 if i % 2 else 1.04) + r.uniform(-.04, .1)
        cr.append((13.2 * k * math.cos(a), 9.2 + 10.6 * k * math.sin(a)))
    cr = [(min(x, 13.6), min(y, 16.6) if x < -7 else y) for x, y in cr]   # clear of the corner and of the socket
    fw = face('S', 0, 7.7, .02)
    fr = lambda p: fw((p[0] * k_, p[1], p[2] * k_))
    plaque(m, fr, cr, .05, T[3], T[3], polys=[([(x * .93, (y - 9.2) * .93 + 9.2) for x, y in cr[i:i + 2]] + [(x * .74, (y - 9.2) * .74 + 9.2) for x, y in (cr[i + 1], cr[i])], (T[2], mix(T[2], T[1], .5), E[2])[i % 3]) for i in range(0, 25, 2)])
    pic = [([(x * .95, y * .95 + .45) for x, y in o], E[1])]
    for i in range(5):
        pic += [(rrect(-8.0, 4.6 + 1.9 * i, .5, 5.5 + 1.9 * i, .4, 2), G[3]), (rrect(-7.9, 4.4 + 1.9 * i, .4, 4.7 + 1.9 * i, .12, 1), E[0])]
    for a, b in (((3, 3.6), (7.5, 12)), ((4, 13.6), (9.6, 8)), ((-9, 2.8), (-2, 1.9))):   # dents, light and shade
        pic += [(q, E[2]) for q in stroke([a, ((a[0] + b[0]) / 2 + .8, (a[1] + b[1]) / 2), b], .5)] + [(q, E[0]) for q in stroke([(a[0] - .4, a[1] - .4), ((a[0] + b[0]) / 2 + .4, (a[1] + b[1]) / 2 - .4), (b[0] - .4, b[1] - .4)], .25)]
    screws = [(9.6, 1.6), (-9.7, 1.6), (9.7, 11.2), (-9.6, 14)]
    pic += [(circle(x + .12, y - .16, .68, 10), mix(E[1], E[2], .9)) for x, y in screws]
    pic += [(wobble(6.2, 14.6, 2.0, r, 11, .3, 1.4), lambda c: mix(c, C[1], .5)), (wobble(-5.6, 15.7, 1.5, r, 11, .3, .9), lambda c: mix(c, C[1], .4))]
    skin = lambda p: fr((p[0], p[1] + .09, p[2]))
    plaque(m, skin, f(o), .3, S[1], S[3], .1, S[0], [(f(p), c) for p, c in pic])
    n0 = len(m.F)
    for k, (x, y) in enumerate(screws):   # one of them half pulled out
        (u, v), q = f([(x, y)])[0], .22 if k == 2 else 0
        if q:
            knob(m, skin, [(.24, .28), (.24, .32 + q)], [S[3]], 6, u, v)
        knob(m, skin, [(.52, .3 + q), (.52, .42 + q), (.36, .52 + q), (.01, .52 + q)], [S[3], S[0], S[1]], 10, u, v)
        plaque(m, skin, turn(rect(-.07, -.36, .07, .36), 20 + 55 * k, u, v), .05, S[3], None, 0, y0=.52 + q)
    m.thin(n0)
    # the corner that hit first: folded back towards the room, bare steel on its inside
    a, b = (skin((x, .34, -y)) for x, y in f([(11.0, 12.4), (6.3, 17.6)]))
    up = (Vector(b) - Vector(a)).cross(Vector((0, 0, -1))).normalized()
    up = up if up.y > 0 else -up
    flap(m, a, b, (0, 0, 1), tuple(up), 4.2, 125, .3, 1, 4, .14)
    return m


def socket():
    m = Mesh()
    fr = face('S', 0, 0, 0)
    for x in (-3.2, 3.2):
        plaque(m, fr, rrect(x - 2.8, 25.0, x + 2.8, 30.6, .7, 3), .45, E[1], E[3], .15, E[0], [(circle(x, 27.8, 1.9, 16), E[2]), (circle(x, 27.7, 1.75, 16), E[0])] + [(circle(x + d, 27.8, .25, 7), G[3]) for d in (-.7, .7)])
    # the toaster's plug and cord
    knob(m, fr, [(1.6, .4), (1.6, 1.3), (1.1, 1.7), (.01, 1.7)], [G[2], G[1], G[1]], 14, -3.2, 27.8)
    m.tube(smooth([(-3.2, 27.0, 1.6), (-3.4, 24.5, .9), (-3.0, 20.5, .2), (-3.9, 16.2, .2), (-5.2, 13.2, .2), (-6.3, 12.2, .3), (-7.4, 12.0, .5)], 3), .17, G[1], 6)
    return m


# ---- the guard ---------------------------------------------------------------------------------------------------------------
def rail():
    """32.25 long, over and under the glass: sleeves where two lengths meet, a dark rubber channel that holds the pane"""
    m = Mesh()
    for y0, h in ((14.2, .95), (.05, .8)):
        m.rbox(0, y0, .45, 32.25, h, .95, S[1], .12, 1, .2, S[0], S[0], bottom=y0 > 1)
        for s in (-1, 1):
            cbox(m, s * 13.5, y0 - .06, .5, 1.5, h + .12, 1.12, S[2], .13, S[0], skip='S' if y0 > 1 else 'SB')
            for x in (-.42, .42) if y0 > 1 else ():
                knob(m, face('N', s * 13.5 + x, 0, -.06), [(.15, 0), (.13, .06), (.01, .07)], [S[3], S[0]], 6, 0, y0 + h / 2)
    m.sheet([(rect(-12.7, -.17, 12.7, .17), G[1])], (0, .9, .45), (1, 0, 0), (0, 0, -1))
    m.sheet([(rect(-12.7, -.17, 12.7, .17), G[1])], (0, 14.15, .45), (1, 0, 0), (0, 0, 1))
    return m


def post():
    """a guard post, 15.7 high: a bolted foot, collars with set screws, a sunk flute and a sleeve on the shaft, two clamps a side on rubber. Nothing
    sticks out at eye height, where it would hide the room"""
    m = Mesh()
    m.rbox(0, .5, .5, 1.5, 15.2, 1.2, S[1], .3, 2, .25, S[0], S[0], foot=False, loops=(2.2, 9.1))
    keep(m, lambda x, y, z: not (z < -.09 and 2.7 < y < 9.6))   # only the flat north side, its cut corners stay
    f = skin('N', 0, 0, -.1)
    flute = rrect(-.27, 3.0, .27, 9.3, .27, 4)
    m.sheet([(rect(-.45, 2.7, .45, 9.6), S[1]), (flute, None)], f(0, 0), (-1, 0, 0), (0, 1, 0), smooth=True)
    steps(m, f, flute, [(0, 0), (.09, -.08)], [S[0]], mix(S[2], S[3], .3))   # its floor stays .02 in front of the glass
    m.rbox(0, 7.6, .5, 1.66, .5, 1.36, S[2], .32, 2, .1, S[0], S[0], bottom=True)
    m.rbox(0, 0, .35, 2.5, .5, 1.7, S[2], .25, 1, .15, S[0], S[1])
    m.rbox(0, .5, .5, 1.74, .75, 1.38, S[2], .3, 2, .2, S[0], S[1], foot=False)
    for x in (-1.02, 1.02):
        for z in (-.27, .97):
            m.lathe([(.19, .5), (.19, .66), (.12, .72), (.01, .72)], None, 6, cx=x, cz=z, cols=[S[3], S[0], S[1]])
    m.rbox(0, 13.6, .35, 2.3, 1.2, 1.7, S[2], .25, 1, .2, S[0], S[1], bottom=True)
    fn = face('N', 0, 0, -.5)
    for u in (-.68, .68):
        knob(m, fn, [(.2, 0), (.18, .07), (.01, .09)], [S[3], S[0]], 8, u, 14.2)
    plaque(m, fn, rrect(-.34, 13.95, .34, 14.45, .15, 2), .05, S[1], S[3], .03, S[0])
    for s in (-1, 1):
        for y in (1.4, 9.8):
            plaque(m, face('N', s * .96, y, .88), rrect(-.24, 0, .24, 1.3, .1, 1), .86, S[2], S[1], .07, S[0])
            plaque(m, face('N', s * 1.24, y, .7), rect(-.07, .12, .07, 1.18), .5, G[1], G[0])
            # a round bolt head with a socket sunk into it
            knob(m, face('N', s * .96, 0, .02), [(.15, 0), (.15, .05), (.12, .08), (.07, .08), (.06, .03), (.01, .03)], [S[2], S[0], S[1], S[3], G[1]], 9, 0, y + .65)
    return m


# ---- the kitchen behind the glass: same cut edges, paler ------------------------------------------------------------------------
HAZE = mix(E[1], F[1], .35)
hz = lambda c, t=.15: mix(c, HAZE, t)


def far(m):
    """the last touch on every mesh of the room: deeper shades, a little darker and cooler, so it stands behind the counter and does not wash out"""
    k = lambda v, d: max(0.0, min(1.0, (v - .72) * 1.22 + .72 - d))
    return m.tint(lambda p, c: (k(c[0], .085), k(c[1], .065), k(c[2], .03)))


def mould(m, prof, a, b, col, out):
    """a moulding: prof = [(how far it stands out of the wall, height)] from the foot up, run from a to b (x, z); out = the wall's normal (x, z)"""
    V = [(p[0] + out[0] * d, y, p[1] + out[1] * d) for p in (a, b) for d, y in prof]
    n = len(prof)
    t = Mesh().add(V, [(i, i + 1, n + i + 1, n + i) for i in range(n - 1)], col, False)
    f = t.F[0]
    nn = (Vector(t.V[f[1]]) - Vector(t.V[f[0]])).cross(Vector(t.V[f[2]]) - Vector(t.V[f[0]]))
    side = Vector((out[0], .4 if prof[1][0] < prof[0][0] else -.4, out[1])) if prof[1][0] != prof[0][0] else Vector((out[0], 0, out[1]))
    return m.join(t if nn.dot(side) > 0 else t.flip())


def ring_frame(m, fr, x0, y0, x1, y1, w, h, hi, col, lo):
    """a raised frame on a wall, w wide and h proud, light from above. fr((u, out, -v))"""
    o, a, b, i = (rect(x0 + d, y0 + d, x1 - d, y1 - d) for d in (0, w * .3, w * .7, w))
    V = [fr((x, q, -y)) for p, q in ((o, 0), (a, h), (b, h), (i, 0)) for x, y in p]
    F_ = [(4 * r + k, 4 * r + (k + 1) % 4, 4 * r + 4 + (k + 1) % 4, 4 * r + 4 + k) for r in range(3) for k in range(4)]
    return m.add(V, F_, [lo, col, hi, col, col, col, col, col, hi, col, lo, col], False)


def corbel(m, x, z, y1, w, h, d, out, col, hi, lo):
    """a bracket under a beam's end: a curved cheek with a cut edge and a peg"""
    side = (-out[1], out[0])
    k = 5
    prof = [(d, y1)] + [(d * (1 - .78 * math.sin(math.radians(90 * i / k))), y1 - h * .22 - h * .62 * (1 - math.cos(math.radians(90 * i / k)))) for i in range(k + 1)] + [(d * .22, y1 - h), (0, y1 - h)]
    at_ = lambda s_, p: (x + side[0] * s_ * w / 2 + out[0] * p[0], p[1], z + side[1] * s_ * w / 2 + out[1] * p[0])
    n = len(prof)
    t = Mesh().add([at_(s_, p) for s_ in (-1, 1) for p in prof], [(i, i + 1, n + i + 1, n + i) for i in range(n - 1)], [hi] + [col] * (n - 3) + [lo], False)
    f = t.F[0]
    if (Vector(t.V[f[1]]) - Vector(t.V[f[0]])).cross(Vector(t.V[f[2]]) - Vector(t.V[f[0]])).dot(Vector((out[0], 0, out[1]))) < 0:
        t.flip()
    m.join(t)
    for s_ in (-1, 1):
        q = Mesh().add([at_(s_, p) for p in prof] + [at_(s_, (0, y1))], [tuple(range(n + 1))], mix(col, lo, .35), False)
        f = q.F[0]
        nn = sum(((Vector(q.V[f[i]]) - Vector(q.V[0])).cross(Vector(q.V[f[i + 1]]) - Vector(q.V[0])) for i in range(1, n)), Vector())
        m.join(q if nn.dot(Vector((side[0] * s_, 0, side[1] * s_))) > 0 else q.flip())
    c = at_(0, (d, y1 - h * .11))
    m.lathe([(1.5, -.1), (1.5, .5), (.01, .8)], None, 8, cols=[lo, mix(lo, col, .5)], xf=lambda p: (c[0] + side[0] * p[0] + out[0] * p[1], c[1] + p[2], c[2] + side[1] * p[0] + out[1] * p[1]))


def room_box():
    """floor, three walls, ceiling, and the walls over the tiles. World axes."""
    m = Mesh()
    X, Z0, Z1, Y0, Y1 = 310.0, 52.0, 330.0, -90.0, 180.0
    wall = mix(P[2], A[0], .38)
    trim, trim_hi, trim_lo = E[0], WHITE, E[2]
    tone = (mix(E[2], D[0], .35), mix(T[0], E[2], .3))
    fl = [(rect(-X, -Z1, X, -Z0), tone[0])] + [(rect(-X + 62 * i, -Z1 + 55.6 * j, -X + 62 * (i + 1), -Z1 + 55.6 * (j + 1)), tone[1]) for i in range(10) for j in range(5) if (i + j) % 2]
    grout = mix(E[3], T[0], .3)
    fl += [(rect(-X + 62 * i - .7, -Z1, -X + 62 * i + .7, -Z0), grout) for i in range(1, 10)] + [(rect(-X, -Z1 + 55.6 * j - 1.5, X, -Z1 + 55.6 * j + 1.5), grout) for j in range(1, 5)]
    m.sheet(fl, (0, Y0, 0), (1, 0, 0), (0, 0, -1))
    # south wall, coordinates (-x, y): paint, a tile band over the worktop with a painted tile here and there
    tile = hz(T[1], .35)
    s = [(rect(-X, Y0, X, Y1), wall), (rect(-X, Y0, X, 46), tile)]
    for i in range(1, 32, 3):   # a corner of shine
        x, y = -X + 20 * i + 2.4, (11.5, 23, 34.5)[i % 3] - 2.2
        s.append(([(x, y), (x + 6, y), (x, y - 6)], hz(T[0], .3)))
    for i in range(32):
        s.append((rect(-X + 20 * i - .6, 0, -X + 20 * i + .6, 46), hz(T[2], .35)))
    s += [(rect(-X, y - .6, X, y + .6), hz(T[2], .35)) for y in (11.5, 23, 34.5)]
    for i in range(1, 31, 2):
        cx, cy = -X + 20 * i + 10, 28.75
        s += [([(cx, cy + 4.6), (cx + 6.4, cy), (cx, cy - 4.6), (cx - 6.4, cy)], hz(E[0], .1)), ([(cx, cy + 2.2), (cx + 3.0, cy), (cx, cy - 2.2), (cx - 3.0, cy)], hz((A[1], B[1])[i // 2 % 2], .3))]
    m.sheet(s, (0, 0, Z1), (-1, 0, 0), (0, 1, 0))
    teal, teal_hi, teal_lo = hz(T[1], .35), hz(T[0], .35), hz(T[2], .35)
    side = [(rect(Z0, Y0, Z1, Y1), mix(wall, A[0], .12)), (rect(Z0, Y0, Z1, -10), teal)]
    m.sheet([([(-z, y) for z, y in p], c) for p, c in side], (-X, 0, 0), (0, 0, -1), (0, 1, 0))
    m.sheet(side, (X, 0, 0), (0, 0, 1), (0, 1, 0))
    # mouldings: skirting, chair rail, picture rail, and a crown where wall and ceiling meet
    skirt = [(2.4, Y0), (2.4, Y0 + 9), (1.0, Y0 + 11.5), (0, Y0 + 11.5)]
    chair_ = [(0, -13), (1.6, -11.5), (1.6, -9.5), (3.2, -8), (3.2, -6), (0, -5)]
    rail_ = [(0, 158), (1.8, 159.4), (1.8, 161.6), (0, 162.6)]
    crown = [(0, 166.2), (1.6, 166.2), (2.6, 169.6), (6.8, 174.6), (8.6, 175.6), (8.6, 178), (10, 180)]
    walls = (((-X, Z0), (-X, Z1), (1, 0)), ((X, Z0), (X, Z1), (-1, 0)), ((-X, Z1), (X, Z1), (0, -1)))
    for k, (a, b, out) in enumerate(walls):
        if k < 2:
            runs = ((Z0, Z1),) if k == 0 else ((Z0, 133), (207, Z1))   # the door stands in the gap
            for u, v in runs:
                mould(m, skirt, (a[0], u), (a[0], v), [trim, trim_hi, trim_hi], out), mould(m, chair_, (a[0], u), (a[0], v), [trim_lo, trim, trim_lo, trim, trim_hi], out)
            fr = face('E' if k == 0 else 'W', a[0], 0, 0)
            for u, v in [(62 + 46 * i, 98 + 46 * i) for i in range(6)] if k == 0 else ((59, 90), (97, 128), (212, 243), (250, 281), (288, 319)):   # wainscot
                ring_frame(m, fr, *((-v, -72, -u, -20) if k == 0 else (u, -72, v, -20)), 3.4, 1.2, teal_hi, teal, teal_lo)
        else:
            mould(m, [(0, 45), (2.2, 45.6), (2.2, 48), (0, 49.4)], a, b, [trim_lo, trim, trim_hi], out)
        mould(m, rail_, a, b, [trim_lo, trim, trim_hi], out), mould(m, crown, a, b, [trim_lo, trim_lo, trim, trim_lo, trim, trim], out)
    m.sheet([(rect(-X, -52, X, Z1), mix(P[1], P[2], .45))], (0, Y1, 0), (1, 0, 0), (0, 0, 1))
    beam, beam_hi, beam_lo = hz(W[0], .12), hz(D[0], .1), hz(W[2], .15)
    for z in (72, 160, 248):   # beams, their ends on brackets
        m.rbox(0, Y1 - 13, z, 2 * X, 13, 13, beam, .5, 1, 1.6, beam_hi, bottom=True, open_top=True)
        for sg in (-1, 1):
            corbel(m, sg * X, z, Y1 - 13, 9, 22, 17, (-sg, 0), beam, beam_hi, beam_lo)
    for x in (-215, -75, 65, 205):
        m.rbox(x, Y1 - 8, 140, 9, 8, 384, hz(W[0], .22), .5, 1, 1.2, beam_hi, bottom=True, open_top=True)
        corbel(m, x, Z1, Y1 - 8, 7, 18, 14, (0, -1), beam, beam_hi, beam_lo)
    # over the tiles
    for (o, u) in (((0, 0, -49.9), (1, 0, 0)), ((64.9, 0, 0), (0, 0, 1)), ((-64.985, 0, 0), (0, 0, -1))):   # west: just behind the larder fronts, so no slit shows over them
        w = 67 if u[0] else 52
        behind = [] if o[0] > 0 else [(rect(-65 if u[0] else -43.9, 60, 65 if u[0] else 50, 99.5), T[2])]   # seen only through the slits around the cupboards
        m.sheet([(rect(-w, 60, w, Y1), wall)] + behind + [(rect(-w, 160, w, 163), E[2])], o, u, (0, 1, 0), [((-w, 100), (w, 100))])
    # the front of our own worktop
    m.sheet([(rect(-67, -9, 67, -.05), W[2]), (rect(-67, -9, 67, -8), W[3])], (0, 0, 52.0), (1, 0, 0), (0, 1, 0))
    m.sheet([(rect(-67, -52, 67, -50.95), W[1])], (0, -.05, 0), (1, 0, 0), (0, 0, -1))
    return m


def window_frame():
    """104 wide, y 12 to 132, faces north (-z): two sashes in a frame, a latch, a sill on brackets, curtains on rings. The garden is its own mesh."""
    m = Mesh()
    w0, w1, y0, y1 = -48, 48, 16, 130
    fc, fe = E[0], WHITE
    fn = face('N', 0, 0, 0)
    bar = lambda a, b, c_, d, h=2.6: plaque(m, fn, rect(a, b, c_, d), h, fc, E[2], .5, fe)
    bar(w0 - 4, y0 - 4, w0, y1 + 4), bar(w1, y0 - 4, w1 + 4, y1 + 4), bar(w0, y1, w1, y1 + 4), bar(w0, y0 - 4, w1, y0)
    # the sashes: a second, lower step round each pane; the lower one stands in front
    for a, b, h in ((y0, 93.6, 1.9), (93.6, y1, 1.3)):
        bar(w0, a, w0 + 2.6, b, h), bar(w1 - 2.6, a, w1, b, h), bar(w0 + 2.6, b - 2.8, w1 - 2.6, b, h), bar(w0 + 2.6, a, w1 - 2.6, a + 2.8, h)
        bar(-1.4, a + 2.8, 1.4, b - 2.8, h)
    m.rbox(0, 93.2, -2.4, 7, 1.6, 2.6, hz(S[1]), .5, 1, .4, hz(S[0]), hz(S[0]), bottom=True)   # latch
    m.rbox(-1.6, 94.8, -2.6, 6.4, 1.3, 1.6, hz(S[2]), .5, 1, .3, hz(S[1]), hz(S[0]))
    m.rbox(0, y0 - 6, -4, 112, 3, 9, E[0], .5, 1, .8, fe, E[0], bottom=True)
    m.rbox(0, y0 - 11, -1.2, 104, 5, 2.4, E[1], .3, 1, .5, E[0], bottom=True)
    for x in (-40, 40):   # sill brackets
        m.add([(x - 2.4, 10, 0), (x + 2.4, 10, 0), (x + 2.4, 10, -7.4), (x - 2.4, 10, -7.4), (x + 2.4, 8.4, -7.4), (x - 2.4, 8.4, -7.4), (x + 2.4, 1, -1), (x - 2.4, 1, -1), (x + 2.4, 1, 0), (x - 2.4, 1, 0)],
              [(3, 2, 4, 5), (5, 4, 6, 7), (2, 1, 8, 6, 4), (0, 3, 5, 7, 9)], [E[0], E[2], E[1], E[1]])
    # curtains on a rod with knobs and rings; a coloured hem, a band that holds them
    rod = hz(D[2])
    m.tube([(-63, 140, -5), (63, 140, -5)], 1.4, rod, 8)
    for s in (-1, 1):
        m.lathe([(1.4, 0), (2.4, .6), (1.6, 1.6), (3.2, 3.4), (3.0, 5.0), (.01, 6.4)], None, 8, xf=lambda p, s=s: (s * (62.6 + p[1]), 140 + p[2], -5 + p[0] * s), cols=[hz(D[3]), hz(D[2]), hz(D[2]), hz(D[1]), hz(D[1])])
        m.rbox(s * 55, 137.6, -2.6, 2.2, 5, 5, rod, .3, 1, .4, hz(D[1]), bottom=True)
        n = 12
        V, Fc, Cc = [], [], []
        rows = ((137.6, 1.0), (134, 1.0), (110, .92), (84, .62), (71, .42), (65.6, .40), (40, .62), (12.5, .73), (10, .74), (5, .76))
        for j, (y, w) in enumerate(rows):
            for i in range(n + 1):
                t = i / n
                V.append((s * (60 - 34 * w * t), y + (1.1 * math.sin(i * math.pi * .5 + .4) if j == 0 else -.6 * math.sin(i * math.pi * .5 + .4) if j == len(rows) - 1 else 0), -4.5 - (2.0 if j else 1.0) * math.sin(i * math.pi * .5 + .4)))
        for j in range(len(rows) - 1):
            for i in range(n):
                a = j * (n + 1) + i
                f = (a, a + 1, a + n + 2, a + n + 1)
                Fc.append(f if s < 0 else f[::-1])
                Cc.append(hz(B[1], .3) if j in (4, 8) else hz(A[1], .3) if j == 7 else hz(A[1], .45) if i % 4 < 2 else hz(A[0], .5))
        m.add(V, Fc, Cc, True)
        m.rbox(s * 45.4, 65.2, -7.0, 3.6, 6.2, 1.8, hz(B[0], .3), .8, 1, .5, hz(B[0], .3), bottom=True)   # the band's knot
        for i in range(0, n + 1, 3):   # rings
            x = s * (60 - 34 * i / n)
            m.lathe([(2.5, -.55), (2.9, 0), (2.5, .55)], hz(D[0]), 8, xf=lambda p, x=x: (x + p[1], 139.6 + p[2], -5 + p[0]))
    return m


GARDEN = (-235, -95, 45)   # the three windows, kit.py puts the frames there


def window_garden():
    """what lies behind the three windows, one view that runs on from pane to pane: hills, trees of five kinds, a hedge behind a picket fence.
    One flat picture per window, just in front of the bright sky. World axes, drawn in (-x, y)."""
    m = Mesh()
    haze = lambda c, t: mix(c, F[0], t)
    hill = lambda f: lambda a, b: [(a + (b - a) * i / 12, f(a + (b - a) * i / 12)) for i in range(13)]
    far_, mid, near = hill(lambda u: 79 + 7 * math.sin(u * .023 + .9) + 2.5 * math.sin(u * .071)), hill(lambda u: 66 + 6 * math.sin(u * .033 + 2.6)), hill(lambda u: 54 + 3.5 * math.sin(u * .046 + .4))
    trees = []

    def crown(u, y, lobes, c, hi, trunk, foot=50, tw=2.6):
        out = [([(u - tw / 2 * 1.35, foot), (u + tw / 2 * 1.35, foot), (u + tw / 2 * .8, y), (u - tw / 2 * .8, y)], trunk), ([(u - .6, y - 8), (u + 1.0, y - 8), (u + 8, y + 1), (u + 6.4, y + 1.6)], trunk)]
        out += [(circle(u + a + .6, y + b - .9, q, 12, q * .96), c) for a, b, q in lobes]
        return out + [(circle(u + a - q * .2, y + b + q * .2, q * .72, 10, q * .68), hi) for a, b, q in lobes]
    bark = haze(D[3], .42)
    green = [(haze(mix(T[1], T[2], k), t), haze(mix(T[0], T[1], .55 - .3 * k), t)) for k, t in ((.35, .22), (.1, .34), (.6, .2), (.0, .4), (.45, .28))]
    apple_ = crown(70, 78, ((-8, 0, 10), (7, -1, 9.5), (0, 9, 10)), *green[0], bark)
    apple_ += [(circle(70 + a, 78 + b, 1.5, 7), hz(A[1], .15)) for a, b in ((-9, -2), (-2, 3), (6, -4), (9, 3), (-5, 11), (3, 13))]
    # a poplar, a fir, a birch with a thin pale stem, a broad tree
    pop = [(rect(119, 48, 122, 62), bark), (circle(120.5, 82, 8.4, 16, 25), green[1][0]), (circle(118.8, 85, 5.6, 14, 19), green[1][1])]
    fir = [(rect(208.6, 46, 211.8, 58), bark)]
    for i, (y, w, h) in enumerate(((56, 15, 20), (67, 12, 18), (78, 8.6, 17))):
        fir += [([(210 - w, y), (210 - w * .45, y - 1.6), (210, y - .4), (210 + w * .45, y - 1.6), (210 + w, y), (210, y + h)], green[2][0]), ([(210 - w * .82, y + 1), (210 - w * .3, y - .2), (210 - 1.5, y + h * .82)], green[2][1])]
    birch = crown(258, 84, ((-6, -5, 7), (5.5, -3, 7.4), (0, 6, 8), (1, 15, 5)), *green[3], haze(E[1], .1), 48, 2.2) + [(rect(256.8, y, 258.6, y + 1.0), haze(C[0], .3)) for y in (55, 61, 68)]
    broad = crown(-60, 74, ((-12, 0, 10), (0, 7, 12), (12, 1, 10.5)), *green[4], bark, 48, 4)
    small = crown(-22, 70, ((-4, 0, 6), (4, -1, 5.6), (0, 5, 5.6)), haze(A[2], .3), haze(A[0], .15), bark, 48, 1.8)
    trees = apple_ + pop + fir + birch + broad + small

    def cloud(u, y, k):
        L = ((-11, 0, 5.4), (-3, 3.4, 7.4), (6, 1.6, 6.4), (13, -.6, 4.4))
        base = [(p, haze(F[2], .35)) for p in [circle(u + a * k, y + b * k - 1.4, q * k, 14) for a, b, q in L]]
        return base + [(circle(u + a * k, y + b * k, q * k, 14), WHITE) for a, b, q in L]
    clouds = cloud(86, 113, 1.0) + cloud(222, 108, .85) + cloud(-38, 116, .75)
    for x in GARDEN:
        a, b = -x - 48, -x + 48
        pic = [(rect(a, 16, b, 130), None)] + clouds
        for f, c in ((far_, haze(mix(T[0], B[0], .3), .5)), (mid, haze(mix(T[0], T[1], .2), .36)), (near, haze(mix(T[0], T[1], .55), .24))):
            pic.append((f(a, b) + [(b, 16), (a, 16)], c))
        pic += trees
        # hedge with a clipped wavy top, then the fence
        k = 16
        hedge = [(a + (b - a) * i / k, 47.5 + 1.8 * abs(math.sin((a + (b - a) * i / k) * .19))) for i in range(k + 1)]
        pic += [([(u, v + 1.4) for u, v in hedge] + [(b, 16), (a, 16)], haze(T[0], .2)), (hedge + [(b, 16), (a, 16)], haze(T[1], .22))]
        pic += [(leaf(a + 5 + 12 * i, 44 + 1.5 * (i % 3), 4.6, 2.0, 35 if i % 2 else -35, 3), haze(T[0], .12)) for i in range(8)]
        white, shade_ = haze(E[0], .3), haze(E[2], .4)
        for y in (25, 36):
            pic += [(rect(a, y - .7, b, y), shade_), (rect(a, y, b, y + 2.6), white)]
        u = a + 1.5
        while u < b - 3:
            pic += [([(u + 3.9, 16), (u + 4.6, 16), (u + 4.6, 40.4), (u + 3.9, 41)], haze(T[2], .3)), ([(u, 16), (u + 3.9, 16), (u + 3.9, 40.6), (u + 1.95, 43.6), (u, 40.6)], white)]
            u += 7.8
        keep = [pic[0]]
        for p, c in pic[1:]:   # nothing outside this pane goes to the cutter
            if max(q[0] for q in p) > a and min(q[0] for q in p) < b:
                keep.append((p, c))
        m.sheet(keep, (0, 0, 328 + 1.1), (-1, 0, 0), (0, 1, 0))
    return m.thicken((0, 0, -1))


def window_sky():
    return Mesh().sheet([(rect(-48, 16, 48, 130), WHITE)], (0, 0, 1.6), (-1, 0, 0), (0, 1, 0)).thicken((0, 0, -1))


def plant():
    """a pot with big leaves, about 40 high"""
    m = Mesh()
    r = rng(4)
    m.lathe([(6, 0), (7.4, 11), (8.2, 11), (8.2, 14), (7.2, 14), (6.8, 12.5), (.01, 12.5)], None, 14, cols=[hz(A[2]), hz(A[3]), hz(A[1]), hz(A[0]), C[1], C[1]])
    for i in range(8):
        a, l, up = 45 * i + r.uniform(-6, 6), r.uniform(16, 23), 36 + 24 * (i % 2) + 7 * (i % 3)
        c = hz((T[1], T[2], mix(T[1], T[0], .4))[i % 3], .2)
        q = []
        for t, w in ((0, .5), (.35, 3.0), (.7, 3.4), (1, .1)):
            e = math.radians(up - 55 * t)
            q.append((2.4 + l * t * math.cos(math.radians(up) * .8), 12 + .45 * (i % 4) + l * t * math.sin(math.radians(up)) - 6 * t * t, w))
        V, Fc = [], []
        for d in (0, .06):   # the undersides lie a hair lower: two sides through the same points speckle
            for x, y, w in q:
                V += [(x, y - d, -w), (x, y - .8 - d, 0), (x, y - d, w)]
        for j in range(3):
            for k in range(2):
                b = 3 * j + k
                Fc += [(b, b + 1, b + 4, b + 3), (b + 15, b + 16, b + 13, b + 12)]
        m.add(V, Fc, [mix(c, (1, 1, 1), .12) if n_ % 2 == 0 else mix(c, (0, 0, 0), .08) for n_ in range(len(Fc))], False, lambda p, a=a: rot(p, 0, a, 0))
    return m


def round_label(m, x, y, z, q, w, polys, lines=()):
    """a picture bent round a jar of radius q that looks north: (0, 0) of the picture sits at height y, w = its half width along the curve"""
    f = lambda u, v: (x - q * math.sin(u / q), y + v, z - q * math.cos(u / q))
    return m.wrap(polys, f, [((-w + 2 * w * i / 6, -30), (-w + 2 * w * i / 6, 30)) for i in range(1, 6)] + list(lines))


def cup_pull(m, x, y, z, w=9.0):
    """a drawer's cup pull that looks north: half a shell, open below"""
    c, hi, lo = hz(S[1]), hz(S[0]), hz(S[3])
    n = 6
    rim = [(x + w / 2 * math.cos(math.pi * i / n), y - 1.4 + 3.4 * math.sin(math.pi * i / n) ** .8, z) for i in range(n + 1)]
    mid = [(x + w / 2 * .8 * math.cos(math.pi * i / n), y - 1.4 + 2.5 * math.sin(math.pi * i / n) ** .8, z - 2.0) for i in range(n + 1)]
    m.add(rim + mid, [(n + 1 + i, n + 2 + i, i + 1, i) for i in range(n)], [c, hi, hi, hi, hi, c], True)
    m.add(mid + [(x, y - 1.4, z - 2.3)], [(n + 1, i + 1, i) for i in range(n)], c, True)
    m.add([(x - w / 2, y - 1.4, z), (x + w / 2, y - 1.4, z), (x + w / 2 * .8, y - 1.4, z - 2.0), (x - w / 2 * .8, y - 1.4, z - 2.0)], [(0, 1, 2, 3), (3, 2, 1, 0)], lo)


def units():
    """the base units along the south wall: worktop at y 0, fronts at z 279. World axes. Under it, west to east: doors with a drawer over them,
    two stacks of drawers, a deep sink under the tap, one open shelf with baskets."""
    m = Mesh()
    wood, c, hi, lo = hz(W[1]), hz(T[1]), hz(T[0]), hz(T[2])
    zf = 281.0
    fz = face('N', 0, 0, zf)
    # worktop: a rounded nosing, a drip groove, two joints
    prof = [(-6, 277.4), (-5.2, 276.2), (-2.6, 275.3), (-.9, 275.9), (0, 277.6)]
    xs = (-310, -129, 65, 230)
    for a, b, tone in zip(xs, xs[1:], (.0, .16, .06)):
        cc = [mix(k, hz(W[2]), tone) for k in (hz(W[2]), hz(W[1]), hz(W[0], .3), hz(W[0], .4))]
        V = [(x, y, z) for x in (a + .35, b - .35) for y, z in prof]
        m.add(V, [(i, i + 1, 6 + i, 5 + i) for i in range(4)], cc, False)
        m.sheet([(rect(a + .35, -327, b - .35, -277.6), mix(hz(W[0]), wood, .3))], (0, 0, 0), (1, 0, 0), (0, 0, -1))
    m.add([(-310, -5.9, 278.2), (230, -5.9, 278.2), (230, -.4, 278.2), (-310, -.4, 278.2)], [(3, 2, 1, 0)], hz(W[3]))
    # carcass: one dark back for every gap, toe-kick set back under it, an end panel
    m.add([(-310, -82, zf), (230, -82, zf), (230, -6, zf), (-310, -6, zf)], [(3, 2, 1, 0)], mix(lo, hz(T[3]), .6))
    m.add([(-310, -90, zf + 5), (230, -90, zf + 5), (230, -82, zf + 5), (-310, -82, zf + 5)], [(3, 2, 1, 0)], hz(C[1], .1))
    m.add([(-310, -82, zf), (230, -82, zf), (230, -82, zf + 5), (-310, -82, zf + 5)], [(0, 1, 2, 3)], hz(C[2], .1))
    cbox(m, 229.2, -90, 303.5, 1.6, 84, 47, c, .3, hi, skip='BST')
    knob_ = lambda x, y: m.lathe([(1.1, 0), (1.0, 1.2), (2.1, 2.1), (2.0, 3.2), (.01, 4.0)], None, 8, xf=lambda p: (x + p[0], y + p[2], zf - 1.5 - p[1]), cols=[hz(S[2]), hz(S[2]), hz(S[1]), hz(S[0])])

    def door(a, b, y0, y1, hinge):
        panelled(m, fz, .9 - b, y0, -a - .9, y1, 1.6, 5.0, 1.0, c, hi, lo, .8, 1.1)
        x = a + 1.4 if hinge < 0 else b - 1.4
        for y in (y0 + 9, y1 - 9):
            barrel(m, fz, -x, y - 2.6, 5.2, .85, hz(S[1]), hz(S[0]), 1.9)
        knob_(b - 4.0 if hinge < 0 else a + 4.0, y1 - 8.5)

    def drawer(a, b, y0, y1):
        panelled(m, fz, .9 - b, y0, -a - .9, y1, 1.6, 2.6, .8, c, hi, lo, .8, .9)
        cup_pull(m, (a + b) / 2, (y0 + y1) / 2 + .2, zf - 1.0)
    row = [(-310, -265, 'door'), (-265, -220, 'door'), (-220, -175, 'drawers'), (-175, -121, 'pair'), (-121, -69, 'sink'), (-69, -24, 'door'), (-24, 21, 'drawers'), (21, 66, 'door'), (66, 111, 'door'), (111, 156, 'shelf'), (156, 230, 'pair')]
    for k, (a, b, kind) in enumerate(row):
        if kind == 'door':
            drawer(a, b, -20, -8), door(a, b, -80.5, -21.6, (-1, 1)[k % 2])
        elif kind == 'pair':
            mid = (a + b) / 2
            drawer(a, b, -20, -8), door(a, mid, -80.5, -21.6, -1), door(mid, b, -80.5, -21.6, 1)
        elif kind == 'drawers':
            for y0, y1 in ((-80.5, -58), (-56.8, -39), (-37.8, -21.6), (-20, -8)):
                drawer(a, b, y0, y1)
        elif kind == 'sink':   # white, apron front, two short doors under it
            en, ed = hz(E[1]), hz(E[0])
            m.rbox(-95, -34, 284, 49, 35.5, 14, en, 3, 3, 1.2, ed, ed, bottom=True)
            fs_ = face('N', -95, -34, 277)
            m.sheet([(rrect(-20.6, 5.2, 20.6, 29, 2.4, 3), hz(E[3])), (rrect(-20.6, 5.2, 20.2, 28.4, 2.4, 3), hz(E[0])), (rrect(-20, 6, 20, 28.4, 2.2, 3), mix(en, hz(E[2]), .4))], fs_((0, .32, 0)), (-1, 0, 0), (0, 1, 0))
            door(a, -95, -80.5, -36, -1), door(-95, b, -80.5, -36, 1)
        else:   # an open shelf with two baskets
            m.add([(a + 1.2, -80, zf - .5), (b - 1.2, -80, zf - .5), (b - 1.2, -8, zf - .5), (a + 1.2, -8, zf - .5)], [(3, 2, 1, 0)], mix(lo, hz(T[3]), .85))
            for y0, h in ((-80.5, 2.4), (-45, 2.4), (-9.6, 2.0)):
                m.rbox((a + b) / 2, y0, zf - 1, 43, h, 3.4, c, .2, 1, .4, hi, hi, bottom=True)
            for x in (a + 1.6, b - 1.6):
                m.rbox(x, -80, zf - 1, 2.6, 72, 2.4, c, .2, 1, .4, hi, bottom=True)
            for y0, h in ((-78, 21), (-42.6, 22)):   # wicker, a rolled rim, a dark hand hole
                x = (a + b) / 2
                fw = face('N', x, y0, zf - 1.0)
                weave = []   # strands in pairs, over and under: two lying, two standing. Staggered single strands read as bricks
                for i in range(6):
                    for j in range(5):
                        u, v, lies = -17.4 + 5.8 * i, .4 + 3.75 * j, (i + j) % 2
                        pair = [rect(u + .1, v + q, u + 5.7, v + q + 1.6) for q in (.15, 2.0)] if lies else [rect(u + q, v + .1, u + q + 2.3, v + 3.65) for q in (.45, 3.05)]
                        weave += [(p, hz(mix(D[0], D[1], .3 if lies else .75), .1)) for p in pair]
                m.sheet([([(-17.4, 0), (17.4, 0), (18.8, h - 2), (-18.8, h - 2)], hz(D[2]))] + weave + [(rrect(-5.4, h - 7.4, 5.4, h - 4.4, 1.4, 2), hz(C[1]))], fw((0, .5, 0)), (-1, 0, 0), (0, 1, 0))
                m.rbox(x, y0 + h - 2.6, zf - 1.6, 38.6, 2.6, 2.4, hz(D[1]), .6, 1, .6, hz(D[0]), hz(D[0]), bottom=True)
    # tap: a foot, a bow, a mouth, two cross handles
    m.lathe([(4.2, 0), (4.2, 1.4), (2.9, 2.4)], None, 12, cx=-95, cz=312, cols=[hz(S[2]), hz(S[0])])
    m.tube(smooth([(-95, 0, 312), (-95, 26, 312), (-95, 37, 306), (-95, 37, 294), (-95, 30, 290)], 4), 2.1, hz(S[1]), 10)
    m.lathe([(2.2, 0), (2.9, .4), (2.9, 3.4), (2.2, 3.8)], None, 10, cx=-95, cz=290, cols=[hz(S[2]), hz(S[0]), hz(S[0])], xf=lambda p: (p[0], p[1] + 26.6, p[2]))
    for x in (-106, -84):
        m.lathe([(3.2, 0), (3.2, 1), (1.9, 1.8), (1.9, 7), (2.6, 8), (2.6, 9.2), (.01, 9.8)], None, 10, cx=x, cz=312, cols=[hz(S[2]), hz(S[0]), hz(S[1]), hz(S[1]), hz(S[0]), hz(B[0])])
        m.tube([(x - 4.4, 8.4, 312), (x + 4.4, 8.4, 312)], 1.0, hz(S[1]), 6)
    # kettle: a swept handle on two riveted mounts, base ring, seam, lid with a collar, a spout with a lip
    kx, kz = 2, 300
    m.lathe([(13.2, 0), (14.6, .8), (14.6, 2.2), (13.9, 2.9), (14.7, 5), (14.5, 9), (12.6, 17), (10.2, 21.6), (9.0, 22.6), (9.0, 23.8), (7.6, 25.4), (3.4, 27.2), (1.5, 27.8), (1.5, 29.2), (3.0, 30.4), (2.7, 32.4), (.01, 33.2)], None, 18, cx=kx, cz=kz,
            cols=[hz(S[3]), hz(S[1]), hz(S[2]), hz(B[2]), hz(B[1]), hz(B[1]), hz(B[0]), hz(B[0]), hz(S[2]), hz(S[0]), hz(B[0]), hz(B[0]), hz(S[1]), hz(C[1]), hz(C[1]), hz(C[0])])
    m.tube([(kx - 11, 9.5, kz), (kx - 17, 15, kz), (kx - 20.5, 22.4, kz), (kx - 22.4, 24, kz)], [3.4, 2.5, 1.8, 2.2], hz(B[0]), 10)
    for s_ in (-1, 1):
        m.rbox(kx + s_ * 9.4, 19.4, kz - 3.4, 3.4, 6.4, 3.6, hz(S[1]), .8, 1, .6, hz(S[0]), hz(S[0]), bottom=True)
        for y in (20.8, 23.6):
            m.lathe([(.7, 0), (.5, .5), (.01, .6)], hz(S[3]), 6, xf=lambda p, s_=s_, y=y: (kx + s_ * 9.4 + p[0], y + p[2], kz - 5.2 - p[1]))
    arch = [(kx + 13.4 * math.cos(math.radians(g)), 25 + 16.5 * math.sin(math.radians(g)) ** .8, kz - 2.6 + 2.6 * math.sin(math.radians(g))) for g in range(0, 181, 15)]
    arch[0], arch[-1] = (kx + 11, 22.5, kz - 3), (kx - 11, 22.5, kz - 3)
    m.tube(arch, [1.2, 1.2, 1.3] + [2.1] * 7 + [1.3, 1.2, 1.2], hz(C[1]), 8, cols=[hz(S[1])] * 2 + [hz(C[1])] * 8 + [hz(S[1])] * 2)
    # storage jars: a foot, a clamp lid over a rubber ring, a wire clip, a picture on the label
    for i, (x, h, q) in enumerate(((48, 30, 10), (72, 24, 9.4), (94, 18, 8.8))):
        k, pic = (T, A, B)[i], (popcorn(9), loaf(), cup(B[1], E[0]))[i]
        m.lathe([(q - .4, 0), (q + .7, 1.0), (q + .7, 2.4), (q + .8, h - 7.4), (q - .2, h - 5.4), (q - .2, h - 4.8), (q + 1.1, h - 4.8), (q + 1.1, h - 3.6), (q + .8, h - 3.4), (q + .8, h - .8), (q, h), (2.2, h + .9), (1.7, h + 1.6), (2.9, h + 2.6), (2.3, h + 4.4), (.01, h + 4.8)], None, 14, cx=x, cz=300,
                cols=[hz(k[2]), hz(k[1]), hz(E[1]), hz(E[0]), hz(E[2]), hz(k[2]), hz(k[1]), hz(k[0]), hz(D[2]), hz(D[1]), hz(D[0]), hz(D[2]), hz(D[2]), hz(D[1]), hz(D[0])])
        w = q * .74
        lh = (h - 10) / 2
        round_label(m, x, 2.9 + lh, 300, q + 1.15, w, [(rrect(-w, -lh, w, lh, 1.4, 2), hz(k[2])), (rrect(-w + .6, -lh + .6, w - .6, lh - .6, 1.1, 2), hz(P[0]))] + [(p, hz(cc)) for p, cc in at(pic, 0, -.1, min(w, lh) * .62)])
        for s_ in (-1, 1):   # the clip
            m.tube([(x + s_ * 2.6, h - 1.4, 300 - q - 1.0), (x + s_ * 2.6, h - 5.4, 300 - q - 1.8), (x + s_ * 1.4, h - 8.4, 300 - q - 1.9)], .5, hz(S[1]), 5)
        m.rbox(x, h - 9.4, 300 - q - 2.0, 3.6, 1.8, 1.0, hz(S[1]), .3, 1, .25, hz(S[0]), hz(S[0]), bottom=True)
    # bread bin with a roll top: two curved cheeks, eight slats, a rail with a knob, a drawer strip with the loaf
    bx, bz0, bz1 = 142, 288, 312
    arcp = [(9.5 + 15.5 * math.sin(math.radians(g)), bz0 + 13.5 - 13.5 * math.cos(math.radians(g))) for g in range(0, 91, 10)]
    cheek = [(0, bz1), (0, bz0)] + arcp + [(25, bz1)]
    for s_ in (-1, 1):
        xo, xi = bx + s_ * 22.4, bx + s_ * 19.6
        big = [(y + (.8 if y > 9.5 else 0), z - (.8 if z < bz1 else 0)) for y, z in cheek]
        n = len(big)
        t = Mesh().loft([[(xi, y, z) for y, z in big], [(xo, y, z) for y, z in big]], hz(D[0]), False, (hz(D[1]), hz(D[1])))
        m.join(t if t.volume() > 0 else t.flip())
    for i, ((ya, za), (yb, zb_)) in enumerate(zip(arcp, arcp[1:])):
        ny, nz = zb_ - za, -(yb - ya)
        l = math.hypot(ny, nz)
        ny, nz = ny / l * .9, nz / l * .9
        ym, zm = ya * .22 + yb * .78, za * .22 + zb_ * .78   # each slat: a proud face, a dark groove
        a_, b_ = bx - 19.6, bx + 19.6
        m.add([(x, y, z) for x in (a_, b_) for y, z in ((ya, za), (ya + ny, za + nz), (ym + ny, zm + nz), (yb, zb_))], [(0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6)], [hz(D[2]), mix(hz(D[0]), hz(D[1]), .3 + .4 * (i % 2)), hz(D[0], .3)])
    m.sheet([(rect(-19.6, .1, 19.6, 9.5), hz(D[1])), (rrect(-18, 1.2, 18, 8.4, 1, 2), hz(D[2])), (rrect(-17.6, 1.2, 18, 8.0, 1, 2), hz(D[0]))] + [(p, hz(cc)) for p, cc in at(loaf(), 0, 4.7, 2.9)], (bx, 0, bz0), (-1, 0, 0), (0, 1, 0))
    m.rbox(bx, 9.95, bz0 - .9, 38, 2.0, 1.8, hz(D[1]), .3, 1, .4, hz(D[0]), hz(D[0]), bottom=True)
    m.lathe([(.9, 0), (.8, 1.2), (1.9, 2.0), (1.7, 3.2), (.01, 3.5)], None, 10, xf=lambda p: (bx + p[0], 10.6 + p[2], bz0 - 1.7 - p[1]), cols=[hz(S[2]), hz(S[2]), hz(S[1]), hz(S[0])])
    # plates, a rim and a foot each
    for i in range(5):
        y = 1.7 * i
        m.lathe([(6.5, y), (8.6, y + .6), (11.6, y + 1.7), (11.6, y + 2.3)], None, 14, cx=-160, cz=296, cols=[hz(E[2]), hz((E[0], B[0])[i % 2]), hz((B[1], E[0])[i % 2])])
    m.lathe([(11.6, 9.1), (8, 8.0), (.01, 7.8)], hz(E[1]), 14, cx=-160, cz=296)
    # bottles: a glass foot, a label with a picture, a neck ring, a cork
    for x, h, k, pic in ((-186, 34, T, leaf_pair()), (-199, 28, A, fruit()), (-27, 26, A, fish(T[1]))):
        m.lathe([(4.6, 0), (5.3, .8), (5.3, h * .56), (4.4, h * .66), (2.1, h * .78), (2.0, h * .88), (2.8, h * .9), (2.8, h * .95), (2.0, h * .96)], None, 12, cx=x, cz=306, cols=[hz(k[2]), hz(k[1]), hz(k[0]), hz(k[1]), hz(k[1]), hz(k[0]), hz(k[0]), hz(k[0])])
        m.lathe([(1.7, h * .94), (1.9, h * 1.05), (.01, h * 1.06)], hz(D[1]), 8, cx=x, cz=306)
        lh = h * .19
        round_label(m, x, h * .3, 306, 5.7, 4.4, [(rrect(-4.4, -lh, 4.4, lh, .7, 2), hz(E[0])), (rect(-4.4, -lh + .7, 4.4, -lh + 1.5), hz(k[2]))] + [(p, hz(cc)) for p, cc in at(pic, 0, .7, 2.3)])
    return m


def above(m, y0):
    """cut away what lies under y0: a sunk corner needs no triangles down there and then cuts into nothing"""
    m.triangulate()
    F_, C_, S_ = [], [], []
    for f, c, s in zip(m.F, m.C, m.S):
        q = []
        for i in range(3):
            a, b, ca, cb = m.V[f[i]], m.V[f[(i + 1) % 3]], c[i], c[(i + 1) % 3]
            if a[1] >= y0:
                q.append((f[i], ca))
            if (a[1] >= y0) != (b[1] >= y0):
                t = (y0 - a[1]) / (b[1] - a[1])
                m.V.append(tuple(u + (v - u) * t for u, v in zip(a, b)))
                q.append((len(m.V) - 1, mix(ca, cb, t)))
        for i in range(1, len(q) - 1):
            F_.append((q[0][0], q[i][0], q[i + 1][0])), C_.append([q[0][1], q[i][1], q[i + 1][1]]), S_.append(s)
    m.F, m.C, m.S = F_, C_, S_
    return m.clean()


def post4(m, x, z, rows, col, edge, y=0.0, top=None):
    """an upright square post with cut corners: rows = [(height, width)] from the foot up, one flat facet per side"""
    plan = lambda w: [(w / 2, -w * .32), (w * .32, -w / 2), (-w * .32, -w / 2), (-w / 2, -w * .32), (-w / 2, w * .32), (-w * .32, w / 2), (w * .32, w / 2), (w / 2, w * .32)]
    return m.loft([[(x + a, y + h, z + b) for a, b in plan(w)] for h, w in rows], [[edge, col] * 4] * (len(rows) - 1), False, (None, top))


# ---- the microwave's own door, on the table since the blast ------------------------------------------------------------------------
SEAM = 163.0   # the table's plank joint the door split open
STUCK = (-74.0, -16.0, SEAM)   # where its lower corner sits, 4 under the table top
BUTTER = (.945, .865, .69)   # as yellow as HUD yellow allows
HINGES = (3.6, 18.6)   # heights over the door's lower edge: the torn halves on the microwave's west jamb stand at the same two


def lost_door():
    """34 x 29 x 3, drawn as you see it when it is shut: x to the right, y up, z toward you, hinges left, handle right. The case is the one of
    the microwave's front: same enamel, foot band, blue frame, soft top left corner. World axes in the end."""
    from kit_cover import bloom, kernel
    m = Mesh()
    r = rng(301)
    ch, dp = .55, 3.0
    fs = face('S', 0, 0, 0)
    arc = lambda cx, cy, q, a, n: [(cx + q * math.cos(math.radians(a + 90 * i / n)), cy + q * math.sin(math.radians(a + 90 * i / n))) for i in range(n + 1)]
    # the crumpled corner, top right: past the first line it folds away from you, past the second one back
    fold = (26.8, 29.0, .78, .6258)
    off = lambda x, y: (x - fold[0]) * fold[2] + (y - fold[1]) * fold[3]
    on = lambda d, t: (fold[0] + d * fold[2] - t * fold[3], fold[1] + d * fold[3] + t * fold[2])
    K = 3.0
    right = lambda d: (34.0, fold[1] - ((34.0 - fold[0]) * fold[2] - d) / fold[3])
    o = [(33.2, 0), (34, .8), right(0), right(K)] + arc(33.2, 28.2, .8, 0, 2) + [(fold[0] + K / fold[2], 29), (fold[0], 29)] + arc(3, 26, 3, 90, 4) + [(0, .8), (.8, 0)]
    o2 = inset(o, ch)
    m.loft([[(x, y, -dp) for x, y in o2], [(x, y, ch - dp) for x, y in o], [(x, y, -ch) for x, y in o], [(x, y, 0) for x, y in o2]], [E[0], E[1], E[0]], True, (E[2], None))
    # the face: foot band, pressed line, blue frame, all as on the case
    wx0, wy0, wx1, wy1 = 5.2, 6.0, 26.0, 23.6
    win = rrect(wx0, wy0, wx1, wy1, 1.5, 3)
    grow = lambda d, dy=0.0: rrect(wx0 - d, wy0 - d + dy, wx1 + d, wy1 + d + dy, 1.5 + d, 4)
    pic = [(o2, E[1]), (rect(0, 0, 34, .9), E[3]), (rect(0, .9, 34, 1.15), E[2])]
    pic += [(grow(2.5), E[2]), (grow(2.4, .16), E[0]), (grow(2.1), mix(E[1], E[2], .2)), (grow(1.5), B[2]), (grow(1.4, .1), B[1]), (grow(.6), B[0]), (grow(.3), S[2])]
    pic += [(rrect(28.9, 4.0, 31.9, 22.7, .9, 3), mix(E[1], E[2], .85))]   # the handle's shade
    for y in HINGES:   # grey where the enamel tore off with the hinge, as on the jamb
        pic += [(wobble(1.7, y, 2.7, r, 13, .16, 3.1), S[2]), (wobble(1.6, y, 2.2, r, 11, .16, 2.6), S[3])]
    for x, y, q in ((13.5, 27.3, .95), (32.4, 9.6, .8), (20.5, 2.6, 1.0)):   # enamel chips: a light lip, bare steel
        pic += [(wobble(x, y, q * 1.25, r, 9, .2, q), E[0]), (wobble(x + .1, y - .1, q, r, 9, .24, q * .8), S[2]), (wobble(x + .15, y - .2, q * .55, r, 7, .2, q * .4), S[3])]
    pic += [([on(0, -9), on(K, -9), on(K, 9), on(0, 9)], E[2]), ([on(K, -9), on(9, -9), on(9, 9), on(K, 9)], E[0]), ([on(-.22, -9), on(.26, -9), on(.26, 9), on(-.22, 9)], S[2]), ([on(K - .2, -9), on(K + .2, -9), on(K + .2, 9), on(K - .2, 9)], S[2])]
    pic.append((win, None))

    def soot(p, c):
        """brown from the hinge side, no edge"""
        x, y = p
        k = max(0.0, min(1.0, 1.08 - x / (8.2 + 2.6 * math.sin(.42 * y + .4) + 1.2 * math.sin(1.1 * y))))
        return mix(c, mix(C[1], C[0], .4), .9 * k * k * (3 - 2 * k))
    cuts = [((x, 0), (x, 29)) for x in (.9, 2.2, 3.6, 5.2, 7.2, 9.6)] + [((0, y), (12, y)) for y in (2.4, 5.4, 8.6, 11.8, 15, 18, 21, 24.2, 27)] + [(on(d, -9), on(d, 9)) for d in (0, K)]
    m.sheet(pic, (0, 0, 0), (1, 0, 0), (0, 1, 0), cuts, shade=soot)
    # the window: a sunk pane with the shield's grid of dots, starred and holed
    wall_strip(m, win, lambda p: (*p, 0), lambda p: (*p, -.8), S[3])
    hx_, hy_ = 11.4, 15.6
    pane = [(win, G[3]), (rrect(wx0 + .6, wy0 + .3, wx1 - .3, wy1 - .9, 1.2, 3), G[2])]
    dot = mix(G[0], S[1], .62)
    for j in range(7):
        for i in range(10):
            x, y = wx0 + 1.7 + 1.93 * i, wy0 + 1.7 + 2.36 * j
            if math.hypot(x - hx_, y - hy_) > 3.5 and math.hypot(x - 21.6, (y - 9.0) * 1.1) > 3.3:
                pane.append((circle(x, y, .52, 6, a0=.3), dot))
    glare = lambda c: mix(c, S[0], .2)
    pane += [([(16.4, wy1), (20.0, wy1), (10.6, wy0), (7.0, wy0)], glare), ([(21.2, wy1), (22.4, wy1), (13.0, wy0), (11.8, wy0)], glare)]
    for a, l in ((8, 13), (52, 9), (103, 8), (150, 7), (196, 7), (247, 9.5), (300, 11), (335, 9)):   # the star: long thin rays with one kink
        a = math.radians(a)
        t, n = (math.cos(a), math.sin(a)), (-math.sin(a), math.cos(a))
        at_ = lambda d, w: (hx_ + t[0] * d + n[0] * w, hy_ + t[1] * d + n[1] * w)
        pane.append(([at_(1.5, -.34), at_(l * .55, .3), at_(l, -.3), at_(l * .55, .62), at_(1.5, .34)], F[0]))
    pane += [(star(hx_, hy_, 3.3, 9, .74, 12), F[0]), (star(hx_, hy_, 2.75, 9, .76, 12), G[3])]
    m.sheet(pane, (0, 0, -.8), (1, 0, 0), (0, 1, 0))
    # butter, thrown against it from inside the oven's mess: it runs over the frame
    fat = [(18.9, 9.6), (19.5, 11.4), (21.2, 12.2), (23.2, 11.7), (24.6, 10.3), (24.7, 8.4), (24.0, 7.0), (23.9, 4.6), (23.2, 3.7), (22.5, 4.7), (22.3, 6.6), (21.5, 6.9), (21.2, 6.0), (20.6, 5.7), (20.1, 6.6), (19.9, 7.8)]
    plaque(m, face('S', 0, 0, -.8), fat, 1.15, BUTTER, mix(BUTTER, D[1], .5), .35, mix(BUTTER, WHITE, .45), [(leaf(21.0, 10.6, 2.8, .8, 24), WHITE)])
    # a kernel sits in the hole
    calm = lambda t: setattr(t, 'C', [[mix(q, P[1], .6) for q in c] for c in t.C]) or t   # popcorn this far off: less brown, its puffs run into each other
    m.join(calm(bloom(4, 1.75, 1)), lambda p: (lambda q: (hx_ + q[0], hy_ + q[1], .5 + q[2]))(rot(p, 78, 0, 24)))
    # handle: a steel bar on two posts
    for y in (6.2, 20.0):
        m.rbox(30.1, y - 1.3, .75, 2.4, 2.6, 1.6, S[2], .5, 1, .3, S[1], bottom=True)
    m.rbox(30.1, 3.2, 2.1, 1.9, 19.8, 1.3, S[1], .55, 2, .45, S[0], S[0], bottom=True)
    # latch hooks on the free edge
    for y in (8.2, 19.6):
        m.rbox(34.7, y, -1.5, 1.8, .9, 1.1, S[1], .15, 1, .2, S[0], S[0], bottom=True)
        m.rbox(35.3, y + .7, -1.5, .7, 1.1, .4, S[1], .12, 1, .15, S[0], S[0])
    # hinges, torn from the case: a leaf 3 x 4 on three screws, two of the three knuckles, the pin bent out of them, a ripped tongue
    for k, y in enumerate(HINGES):
        plaque(m, fs, rrect(.1, y - 2, 3.1, y + 2, .4, 1), .4, S[1], S[3], .12, S[0])
        for u, v in ((1.2, 1.25), (2.3, 0), (1.2, -1.25)):
            knob(m, fs, [(.44, .35), (.44, .6), (.3, .72), (.01, .72)], [S[3], S[2], S[3]], 8, u, y + v)
        for a, b in ((-2.0, -.75), (.75, 2.0)):
            m.tube([(-.35, y + a, .35), (-.35, y + b, .35)], .62, S[1], 8)
        lean = (-1.0, -1.5)[k]
        m.tube([(-.35, y - 2.5, .35), (-.35, y + 2.1, .35), (-.35 + .4 * lean, y + 3.1, .6), (-.35 + 1.5 * lean, y + 3.9, 1.1)], .25, S[2], 6)
        flap(m, (-.7, y - .65, .35), (-.7, y + .65, .35), (-1, 0, .25), (0, 0, 1), (2.6, 3.1)[k], (70, 50)[k], .45, k, 3, .42)

    def crumple(p):
        x, y, z = p
        d = off(x, y)
        if d <= 0:
            return p
        a, b = min(d, K), max(0.0, d - K)
        e = a * .6 + b * .74   # the length it keeps in the door's plane
        return (x + (e - d) * fold[2], y + (e - d) * fold[3], z - a * .8 + b * .67)
    m.V = [crumple(p) for p in m.V]
    turned = lambda p: rot(rot((p[0] - 34, p[1], p[2] + dp / 2), -9, 0, -15), 0, 158.7, 0)
    m.V = [tuple(a + b for a, b in zip(turned(p), STUCK)) for p in m.V]
    above(m, -11.93)
    # what fell out of it
    for g, s, x, z in ((130, 2.15, -48.5, 160.0), (0, 1.75, -89.0, 170.5)):
        m.join(calm(kernel(5, s, 1)), lambda p, x=x, z=z, g=g: (lambda q: (x + q[0], -11.93 + q[1], z + q[2]))(rot(p, 0, g, 0)))
    return m


def leg4(m, x, z, y0, y1, w0, w1, col, edge, block=0.0):
    """a table or chair leg: a small pad, a taper that widens upward, a square block at the top"""
    h = y1 - y0
    b = block or .01
    rows = [(0, w0 * 1.12), (h * .035, w0 * 1.25), (h * .045, w0), (h - b - .8, w1 * .92), (h - b, w1 * 1.12), (h, w1 * 1.12)] if block else [(0, w0 * 1.12), (h * .035, w0 * 1.2), (h * .05, w0), (h, w1)]
    return post4(m, x, z, rows, col, edge, y0)


def apple(m, x, y, z, q, c, tilt=0.0):
    t = Mesh()
    t.lathe([(.01, -.8), (.42, -.92), (.84, -.55), (1.0, .02), (.92, .5), (.6, .8), (.25, .72), (.01, .5)], None, 14, cols=[c[2], c[2], c[1], c[1], c[0], c[0], c[2]])
    t.tube([(0, .5, 0), (.05, .85, 0), (.2, 1.18, 0)], [.07, .07, .1], C[1], 5)
    t.add([(.08, .92, 0), (.4, 1.22, .24), (.92, 1.2, 0), (.4, 1.16, -.24), (.45, 1.08, 0)], [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4)], [T[1], T[1], T[2], T[2]])
    return m.join(t, lambda p: (lambda w: (x + w[0] * q, y + w[1] * q, z + w[2] * q))(rot(p, 0, 0, tilt)))


def pear(m, x, y, z, q, c, tilt=0.0):
    t = Mesh()
    t.lathe([(.01, -.9), (.55, -.9), (.95, -.45), (.96, 0), (.66, .55), (.44, .95), (.3, 1.18), (.01, 1.22)], None, 14, cols=[c[2], c[2], c[1], c[1], c[0], c[0], c[0]])
    t.tube([(0, 1.15, 0), (-.05, 1.35, 0), (-.18, 1.55, 0)], [.06, .06, .09], C[1], 5)
    return m.join(t, lambda p: (lambda w: (x + w[0] * q, y + w[1] * q, z + w[2] * q))(rot(p, 0, 0, tilt)))


def table():
    """the table our microwave door flew onto. World axes. Its top is 12 under our floor: planks between two breadboard ends, an apron,
    tapered legs, a runner that hangs over the front edge, and the joint that split open under the door's corner."""
    m = Mesh()
    r = rng(63)
    x0, x1, z0, z1, y1 = -155.0, 35.0, 145.0, 235.0, -12.0
    tones = [mix(hz(W[0], .2), hz(W[1], .2), k) for k in (.0, .26, .08, .34, .14)]
    dark, edge = hz(W[2]), hz(W[0], .3)
    # the plank field, 172 x 90; its front edge shows the grain
    front = [(rrect(-84 + 34 * i + 3 * (i % 2), .9 + 1.5 * (i % 3), -84 + 34 * i + 24 + 5 * (i % 3), 1.5 + 1.5 * (i % 3), .3, 1), hz(W[2], .3)) for i in range(5)]
    cbox(m, -60, -18, 190, 172, 6, 90, hz(W[1], .2), 1.0, edge, {'N': front}, skip='TBSEW')
    top = [(rect(-146, -234, 26, -146), dark)]
    for i in range(5):
        a, b = 145 + 18 * i, 163 + 18 * i
        top += [(rect(-146, -min(b, 234), 26, -max(a, 146)), tones[i])]
        # one long, wide grain line each: at this flat angle anything thinner is gone
        top.append((leaf(r.uniform(-110, -10), -r.uniform(a + 6, b - 6), r.uniform(50, 80), 2.4, r.uniform(-1, 1), 4), mix(tones[i], hz(W[1], .2), .3)))
        if i:
            top.append((rect(-146, -a - .7, 26, -a + .7), dark))
    # the split: one dark tear along the joint, side cracks, fresh wood round it
    sx = STUCK[0]
    tear = [(sx - 19, 0), (sx - 11, 1.5), (sx - 8, 1.2), (sx - 5, 4.2), (sx - 1, 3.2), (sx + 3, 4.8), (sx + 6, 2.0), (sx + 10, 2.2), (sx + 14, 1.0), (sx + 21, 0), (sx + 13, -1.0), (sx + 9, -2.4), (sx + 5, -2.0), (sx + 1, -4.6), (sx - 3, -3.0), (sx - 7, -3.8), (sx - 10, -1.2)]
    top.append(([(sx + (x - sx) * 1.12, -SEAM + v * 1.45) for x, v in tear], hz(D[0], .1)))
    for a, l in ((38, 13), (152, 14), (-34, 11), (-146, 12)):
        a = math.radians(a)
        c_, s_ = math.cos(a), math.sin(a)
        top.append(([(sx + 3 * c_ - .9 * s_, -SEAM + 2 * s_ + .9 * c_), (sx + 3 * c_ + .9 * s_, -SEAM + 2 * s_ - .9 * c_), (sx + l * c_, -SEAM + l * s_)], hz(W[3], .05)))
    top.append(([(x, -SEAM + v) for x, v in tear], C[2]))
    m.sheet(top, (0, y1, 0), (1, 0, 0), (0, 0, -1))
    # splinters round the corner, up to 3.5 high, and what broke off
    for k in range(9):
        a = TAU * k / 9 + r.uniform(-.2, .2)
        ca, sa = math.cos(a), math.sin(a)
        h, w, d = r.uniform(1.9, 3.6), r.uniform(1.0, 1.6), r.uniform(5.2, 6.6)
        if abs(sa) < .25:
            continue
        bx, bz = sx + d * ca, SEAM + .62 * d * sa
        V = [(bx - w * sa, y1 - .1, bz + w * ca), (bx + w * sa, y1 - .1, bz - w * ca), (bx + 1.0 * ca, y1 - .1, bz + 1.0 * sa), (bx + 1.5 * ca + r.uniform(-.8, .8), y1 + h, bz + 1.5 * sa)]
        t = Mesh().add(V, [(0, 1, 3), (1, 2, 3), (2, 0, 3)], [P[2], D[0], mix(D[0], D[1], .5)])
        m.join(t if t.volume() > 0 else t.flip())
    for x, z, g, l in ((-94, 157, 30, 5), (-56, 153.5, -20, 4.2), (-45, 164, 70, 4.6), (-84, 152, 100, 3.6)):
        c_, s_ = math.cos(math.radians(g)), math.sin(math.radians(g))
        V = [(x - l / 2 * c_ + .8 * s_, y1 + .02, z - l / 2 * s_ - .8 * c_), (x - l / 2 * c_ - .8 * s_, y1 + .02, z - l / 2 * s_ + .8 * c_), (x + l / 2 * c_, y1 + .02, z + l / 2 * s_), (x - l / 3 * c_, y1 + 1.2, z - l / 3 * s_)]
        t = Mesh().add(V, [(0, 1, 3), (1, 2, 3), (2, 0, 3)], [D[0], P[2], D[0]])
        m.join(t if t.volume() > 0 else t.flip())
    # breadboard ends: a hand thicker than the planks, two pegs each
    for x in (x0 + 4.4, x1 - 4.4):
        m.rbox(x, -18, 190, 8.8, 6.32, 90.5, mix(hz(W[0], .2), hz(W[1], .2), .55), 2.4, 2, 1.0, edge, mix(hz(W[0], .2), hz(W[1], .2), .2), bottom=True)
        for z in (164, 216):
            m.lathe([(1.5, 0), (1.5, .35), (.01, .5)], None, 8, cx=x, cz=z, cols=[dark, hz(W[2], .3)], xf=lambda p: (p[0], p[1] - 11.7, p[2]))
    # apron with a bead, corner blocks, tapered legs
    cbox(m, -60, -21.3, 156.5, 172, 3.4, 3, hz(W[1], .2), .4, mix(hz(W[1]), hz(W[0]), .5), {'N': [(rect(-86, .9, 86, 1.6), hz(W[2], .2))]}, skip='TSEW')   # low, or it hides the chairs' seats
    for x, z in ((-148, 152.6), (28, 152.6), (-148, 227), (28, 227)):
        leg4(m, x, z, -90, -18, 6.0, 9.0, hz(W[1]), hz(W[0]), 11)
    # runner: along the table and down over its front edge, with a hem and a fringe
    rx, hw = 2.0, 20.0
    path = [(0, 235.6, -11.6), (89.0, 146.6, -11.6), (91.0, 144.7, -12.3), (93.5, 144.2, -14.6), (107.0, 144.5, -28.0)]

    def lay(u, v):
        for (a, za, ya), (b, zb, yb) in zip(path, path[1:]):
            if v <= b or b == path[-1][0]:
                t = (v - a) / (b - a)
                break
        w = max(0.0, (v - 93.5) / 13.5)
        return (rx + u, ya + (yb - ya) * t, za + (zb - za) * t - .55 * w * math.cos(u * .47))
    cloth, blue = hz(E[0]), hz(B[1])
    pics = [(rect(-hw, 0, hw, 107), cloth), (rect(-hw + 1.8, 0, -hw + 4.6, 107), blue), (rect(hw - 4.6, 0, hw - 1.8, 107), blue), (rect(-hw + 5.6, 0, -hw + 6.5, 107), hz(A[1])), (rect(hw - 6.5, 0, hw - 5.6, 107), hz(A[1])),
            (rect(-hw, 97.2, hw, 98.2), hz(A[1])), (rect(-hw, 99.4, hw, 102.6), blue), (rect(-hw, 105.4, hw, 107), hz(E[2]))]
    pics += [(turn(rect(-1.05, -1.05, 1.05, 1.05), 45, -hw + 10 + 5 * i, 101.0), cloth) for i in range(5)]
    m.wrap(pics, lay, [((-hw, v), (hw, v)) for v in (89, 91, 93.5, 99)] + [((u, 93.5), (u, 107)) for u in range(-16, 17, 4)], smooth=True)
    for i in range(16):
        u = -hw + 1.25 + 2.5 * i
        x, y, z = lay(u, 107.0)
        c = (blue, hz(E[0]))[i % 2]
        m.add([(x - .5, y, z), (x + .5, y, z), (x + 1.1, y - 3.4, z), (x - 1.1, y - 3.4, z), (x, y, z - .5), (x, y - 3.9, z - .7)], [(4, 5, 3, 0), (1, 2, 5, 4)], [c, mix(c, hz(E[3]), .3)])
    # fruit bowl: foot ring, a painted band, a rolled rim
    by = -11.55
    m.lathe([(7.6, 0), (7.9, 1.5), (7.0, 1.7), (12.2, 4.2), (16.4, 8.0), (17.6, 9.6), (18.6, 10.2), (18.8, 11.2), (18.0, 11.6), (16.8, 10.6), (11, 6.4), (.01, 5.4)], None, 24, cx=rx, cz=188,
            cols=[hz(E[2]), hz(E[1]), hz(T[1]), hz(T[1]), hz(E[0]), hz(T[2]), hz(T[0]), hz(T[0]), hz(T[0]), hz(T[2]), hz(T[2])], xf=lambda p: (p[0], p[1] + by, p[2]))
    soft_ = lambda c: tuple(hz(k, .1) for k in c)
    t = Mesh()
    apple(t, rx - 8.6, 3.0, 182, 6.4, soft_(A[:3]), 14)
    apple(t, rx + 9.6, 2.4, 192, 6.2, soft_(A[:3]), -22)
    pear(t, rx + 6.8, 4.0, 181, 6.0, soft_((mix(T[0], P[1], .55), mix(T[0], D[0], .35), mix(T[1], D[1], .35))), -16)
    orange = soft_((CARROT[0], CARROT[0], CARROT[1]))
    t.lathe([(.01, -6), (3.4, -5.2), (5.6, -2.6), (6.3, .2), (5.6, 3.0), (3.4, 5.2), (1.3, 6.0), (.9, 5.6), (.01, 5.4)], None, 16, cx=rx - 1.6, cz=190, cols=[orange[2], orange[2], orange[1], orange[1], orange[0], orange[0], orange[2], hz(T[2])], xf=lambda p: (p[0], p[1] + 6.6, p[2]))
    peel = tuple(hz(k, .06) for k in (BUTTER, mix(BUTTER, D[0], .5), mix(D[0], D[1], .5)))
    for k in range(3):   # a hand of three bananas over the front rim: they part from one crown, tips up
        q, pts = 9.6 + .5 * k, []
        for i, g in enumerate((203, 213, 228, 248, 270, 292, 311, 326, 329.5)):
            u = min(1, i / 4)
            pts.append((rx - 3.4 + q * math.cos(math.radians(g)) + .9 * (k - 1) * u, 11.2 + q * .86 * math.sin(math.radians(g)) + 1.9 * k * u, 169.4 + 3.3 * (k - .4) * u))
        ribs = [peel[0], peel[1], peel[2], peel[1], peel[0], peel[1], peel[0], mix(peel[0], WHITE, .25)]
        t.tube(pts, [.75, .85, 1.6, 2.1, 2.2, 2.1, 1.65, .7, .35], None, 8, cols=[[peel[2]] * 8] + [ribs] * 6 + [[C[1]] * 8], caps=False)
    x_, y_ = rx - 3.4 + 9.6 * math.cos(math.radians(203)), 11.2 + 9.6 * .86 * math.sin(math.radians(203))
    end = [(x_ - .42 * d, y_ + .9 * d, 169.4) for d in (-1.3, -.3, .7, 1.4, 1.42)]   # the crown they were cut off by: thick where they part, a brown cut at its end
    t.tube(end, [1.0, 1.35, 1.0, .82, .01], None, 7, cols=[peel[1], peel[2], mix(peel[2], C[1], .25), mix(peel[2], C[1], .6)], caps=False, smooth=False)
    m.join(t)
    return m


def chair():
    """a spindle-back kitchen chair, back to the south, about 94 high; foot at y 0"""
    m = Mesh()
    c, hi, lo = hz(B[1], .2), hz(B[0], .2), hz(B[2], .2)
    # seat: a slab with a cushion on it, piped and tied to the back
    m.rbox(0, 42.5, 0, 42, 3.4, 40, c, 5, 2, .9, hi, hi)
    m.rbox(0, 45.9, -1, 37, 4.2, 34, hz(A[1], .4), 6, 2, 1.5, hz(A[0], .4), hz(A[0], .4), base=hz(E[0], .2), base_h=1.3, foot=False)
    for x in (-17, 17):
        for z in (-15.5, 15.5):
            leg4(m, x, z, 0, 42.6, 3.2, 5.0, c, hi)
        post4(m, x, 17.6, [(0, 4.6), (24, 4.2), (40, 3.6)], c, hi, 45.6)
        m.tube([(x, 15, -14), (x, 15, 14)], 1.25, c, 6, caps=False)
        for s_ in (-1, 1):   # bow
            m.add([(x, 49.5, 14.6), (x + s_ * 4.6, 52.6, 14.2), (x + s_ * 4.2, 47.6, 14.2)], [(0, 2, 1) if s_ > 0 else (0, 1, 2)], hz(A[1], .3))
    m.tube([(-17, 15, 0), (17, 15, 0)], 1.25, c, 6, caps=False)
    # five spindles under a curved top rail
    bend = lambda x: 17.6 + 2.6 * (1 - (x / 20) ** 2)
    for i in range(5):
        x = -12 + 6 * i
        m.tube([(x, 45.8, 17.2), (x, 66, bend(x) - .3), (x, 84, bend(x))], [1.0, 1.35, .95], (hi, c)[i % 2], 6, caps=False)
    n = 8
    X = [-22 + 44 * i / n for i in range(n + 1)]
    crest = lambda x: 94.5 - 4.2 * (x / 22) ** 2
    rings = [[(x, 82.6, bend(x) - 1.9), (x, crest(x) - 1.2, bend(x) - 1.9), (x, crest(x), bend(x) - .9), (x, crest(x), bend(x) + 1.6), (x, 82.6, bend(x) + 1.6)] for x in X]
    t = Mesh().loft(rings, [[c, hi, hi, c, lo]] * n, True, (c, c))
    m.join(t if t.volume() > 0 else t.flip())
    return m


def pictures():
    """three framed pictures for the kitchen wall, 90 wide, face north"""
    m = Mesh()
    for x, y, w, h, bg, pic, k, c in ((-32, 4, 30, 38, T[0], fruit(), 9, D[2]), (4, 10, 26, 26, A[0], fish(B[1], B[0]), 7, B[1]), (34, 0, 24, 32, B[0], leaf_pair(), 7, D[2])):
        fr = face('N', x, y, 0)
        plaque(m, fr, rect(-w / 2, -h / 2, w / 2, h / 2), 2.2, hz(c), hz(c), .8, hz(c, .4), [(rect(-w / 2 + 2.6, -h / 2 + 2.6, w / 2 - 2.6, h / 2 - 2.6), hz(E[0])), (rect(-w / 2 + 5, -h / 2 + 5, w / 2 - 5, h / 2 - 5), hz(bg))] + [(p, hz(q)) for p, q in at(pic, 0, 0, k)])
    return m


def pot_rack():
    """a rack with pans over the table, hangs from the ceiling (y 0) on rods that end in three links of chain"""
    m = Mesh()
    k = 6
    for x in (-34, 34):
        for z in (-9, 9):
            m.lathe([(.6, -4), (1.2, -3.4), (3.4, -1), (3.4, 0)], None, 8, cx=x, cz=z, cols=[hz(S[3]), hz(S[1]), hz(S[2])])
            m.tube([(x, -2, z), (x, -44, z)], .55, hz(S[2]), 6, caps=False)
            for i in range(3):   # links, turned by quarters
                yc = -46.6 - 5.4 * i
                P_ = [(1.7 * math.cos(TAU * j / k + TAU / 12), 3.5 * math.sin(TAU * j / k + TAU / 12)) for j in range(k)]
                V = []
                for a, b in P_:
                    for da, dn in ((.55, 0), (-.28, .5), (-.28, -.5)):
                        u, v, w = a * (1 + da / 1.8), b * (1 + da / 3.6), dn
                        V.append((x + u, yc + v, z + w) if i % 2 else (x + w, yc + v, z + u))
                t = Mesh().add(V, [(3 * j + q, 3 * ((j + 1) % k) + q, 3 * ((j + 1) % k) + (q + 1) % 3, 3 * j + (q + 1) % 3) for j in range(k) for q in range(3)], [c for _ in range(k) for c in (hz(S[0]), hz(S[3]), hz(S[1]))], False)
                m.join(t if t.volume() > 0 else t.flip())
    for z in (-9, 9):
        m.tube([(-44, -62, z), (44, -62, z)], 1.1, hz(S[1]), 8, caps=False)
        for s in (-1, 1):
            m.lathe([(1.1, 0), (1.9, .5), (2.0, 1.9), (.01, 3.2)], None, 8, xf=lambda p, s=s, z=z: (s * (44 + p[1]), -62 + s * p[2], z + p[0]), cols=[hz(S[3]), hz(S[1]), hz(S[0])])
    for x in (-40, -20, 0, 20, 40):
        m.tube([(x, -62, -9), (x, -62, 9)], .8, hz(S[1]), 6, caps=False)
    for i, (x, q, c) in enumerate(((-34, 11, B), (-10, 9, T), (12, 10, A), (34, 8, B))):
        m.tube([(x, -60.6, 0), (x, -60.2, 1.6), (x, -63, 2.0), (x, -65.4, 0)], .45, hz(S[2]), 5)
        half = [(.9, -64.0), (1.5, -65.6), (1.0, -75), (1.4, -83), (1.4, -85)]
        for sd in 'NS':
            fr = face(sd, x, 0, 0)
            plaque(m, fr, half[::-1] + [(-u, v) for u, v in half], .8, hz(C[0]), hz(C[1]), .3, hz(D[3]), [(circle(0, -66, .7, 6), hz(S[0]))])
            plaque(m, fr, rect(-1.9, -85.6, 1.9, -81.6), 1.4, hz(S[1]), hz(S[3]), .3, hz(S[0]))
        # one body: rim to the north, base to the south
        knob(m, face('S', x, 0, 0), [(q - .4, -2.1), (q + .5, -2.1), (q + .5, -1.1), (q, -.6), (q - 1.4, 2.2), (.01, 2.2)], [hz(S[0]), hz(c[0]), hz(c[1]), hz(c[1]), hz(c[2])], 18, 0, -84 - q + 1)
        m.sheet([(circle(0, 0, q - .4, 18), hz(c[2])), (circle(.3, -.5, q - 1.5, 16), hz(c[0])), (circle(.4, .1, q - 2.2, 16), hz(c[1]))], (x, -83 - q, -2.1), (-1, 0, 0), (0, 1, 0))
    return m


def pendant():
    """hangs from the ceiling (y 0) 62 down: a lacquered shade in two steps with a rolled rim and a white lining, a steel collar, a ceiling rose"""
    m = Mesh()
    m.lathe([(.8, -5), (2.2, -4.4), (5.2, -1.6), (5.6, 0)], None, 12, cols=[hz(S[2]), hz(T[1], .1), hz(T[2], .1)])
    m.tube([(0, -4, 0), (0, -41, 0)], .8, hz(C[1]), 6, caps=False)
    hi, c, lo = hz(T[0], .1), hz(T[1], .1), hz(T[2], .1)
    m.lathe([(16.8, -61.9), (17.7, -62.2), (18.3, -61.4), (17.7, -60.5), (16.7, -60.3), (15.4, -55.6), (12.6, -51.6), (12.4, -50.6), (11.4, -50.0), (8.4, -47.4), (6.0, -46.0), (5.8, -44.8), (4.2, -44.4), (4.2, -41.8), (2.4, -40.8), (.01, -40.4)], None, 20,
            cols=[lo, c, hi, hi, c, c, lo, hi, c, c, lo, hz(S[3]), hz(S[1]), hz(S[0]), hz(S[0])])
    m.lathe([(16.8, -61.9), (15.2, -57.0), (12.0, -52.4), (5.6, -48), (.01, -47.2)][::-1], None, 20, cols=[hz(P[0], .05), hz(P[1], .05), hz(P[1], .05), hz(E[0], .1)])
    return m


def pendant_bulb():
    return Mesh().ball((0, -56, 0), 5.2, WHITE, 2)


def big_fridge():
    """the big fridge: two doors with a dark gap and rubber round them, hinges, a kick grille, feet"""
    m = Mesh()
    en, ed = hz(E[1], .15), hz(E[0], .1)
    m.rbox(0, 3, 4, 78, 187, 52, en, 5, 2, 2, ed, ed, side_cols=[hz(G[1], .3), en, en, en])
    for x in (-32, 32):
        for z in (-16, 24):
            m.lathe([(2.6, 0), (2.6, 1.2), (1.4, 1.6), (1.4, 3.4)], hz(G[1], .3), 8, cx=x, cz=z, cols=[hz(G[1], .3)] * 3)
    # two doors, 7 deep, cut edges; the handles stand off on two feet
    for y0, y1 in ((17, 118), (120.6, 188)):
        m.rbox(0, y0, -26.5, 77, y1 - y0, 7, en, 4, 2, 2, ed, ed, bottom=True)
        ring_frame(m, face('N', 0, 0, -29.95), -34, y0 + 4.5, 34, y1 - 4.5, 1.8, .9, ed, en, hz(E[3], .1))
        a, b = (y0 + 44, y1 - 8) if y0 < 50 else (y0 + 7, y1 - 14)
        for y in (a + 2, b - 6):
            m.rbox(28, y, -31.6, 3.4, 4, 4, hz(S[2]), .6, 1, .6, hz(S[1]), bottom=True)
        m.rbox(28, a, -34.4, 4.2, b - a, 3, hz(S[1]), 1.2, 2, .9, hz(S[0]), hz(S[0]), bottom=True)
        for y in (y0 + 1, y1 - 7):   # hinges, on the side away from the handles
            m.rbox(-39, y, -28.6, 2.6, 6, 5, hz(S[2]), .5, 1, .5, hz(S[1]), hz(S[0]), bottom=True)
    fg = face('N', 0, 0, -23)
    m.sheet([(rect(-37, 5, 37, 15.6), hz(G[1], .3))] + [(rrect(-34, 6.4 + 2.2 * i, 34, 7.6 + 2.2 * i, .5, 2), hz(S[2], .3)) for i in range(4)], fg((0, .3, 0)), (-1, 0, 0), (0, 1, 0))
    fr = face('N', 0, 0, -30.1)
    n0 = len(m.F)
    paper(m, fr, 6, 96, 24, 18, [(p, c) for p, c in at(house(), -4, 0, 6) + at(sun(), 7, 4, 3)], 5, mag=A[1])
    plaque(m, fr, circle(-14, 148, 6, 14), .5, hz(E[0]), hz(E[2]), .2, None, at(star_(), -14, 148, 4.6))
    plaque(m, fr, circle(8, 140, 5, 14), .5, hz(E[0]), hz(E[2]), .2, None, at(fish(), 8, 140, 3.4))
    m.thin(n0)
    return m


def shelf_bracket(m, x, y, z, d, h, w, col, hi, side='N', screws=False):
    """an L of flat steel under a shelf with a curved brace, screwed to the wall at z; y = the shelf's underside, d deep, h high"""
    s = -1 if side == 'N' else 1
    cbox(m, x, y - h, z + s * .45, w, h, .9, col, .2, hi, skip='TS' if side == 'N' else 'TN')
    cbox(m, x, y - .9, z + s * d / 2, w * .72, .9, d, col, .2, hi, skip='TS' if side == 'N' else 'TN')
    a, b = h * .82, d * .86
    m.tube([(x, y - .5 - a * math.cos(math.radians(g)), z + s * (.5 + b * math.sin(math.radians(g)) - b * .22 * math.sin(math.radians(2 * g)))) for g in range(0, 91, 18)], w * .3, col, 5, caps=False)
    fr = face(side, x, 0, z + s * .9)
    for v in (y - h * .3, y - h * .88) if screws else ():
        knob(m, fr, [(w * .3, 0), (w * .24, w * .12), (.01, w * .14)], [hz(S[3]), hi], 6, 0, v)


def wall_shelf():
    """100 long, with plates and mugs; back to the wall, faces north"""
    m = Mesh()
    for j, y in enumerate((0, 38)):
        m.rbox(0, y, -9, 100, 3, 18, hz(W[1]), .4, 1, .7, hz(W[0]), hz(W[0]), bottom=True)
        for x in (-36, 36):
            shelf_bracket(m, x, y, 0, 15, 12, 2.6, hz(S[2]), hz(S[0]))
        x = -44
        i = 0
        while x < 42:
            k = ('plate', 'mug', 'jar', 'mug', 'plate', 'box', 'mug')[(i + 3 * j) % 7]
            c = (B, T, A, E)[(i + j) % 4]
            up = lambda p, y=y: (p[0], p[1] + y + 3, p[2])
            if k == 'plate':   # leans on a wooden peg: rim, coloured band, well, a foot ring's shadow
                fr = face('N', x + 7, y + 3, -5)
                knob(m, fr, [(9, 0), (9.2, 1), (8.4, 1.5), (7.2, 1.3), (6.2, 1.1), (5.2, .5), (.01, .5)], [hz(E[2]), hz(E[0]), hz(c[1] if c is not E else A[1]), hz(E[0]), hz(E[2]), hz(E[1])], 14, 0, 9.4)
                plaque(m, fr, rect(-6, 0, 6, 1.4), 3.4, hz(W[2]), hz(W[2]), .3, hz(W[1]), y0=.4)
                x += 20
            elif k == 'mug':   # a foot, a band round the belly, a rolled rim
                m.lathe([(4.6, 0), (5.3, .9), (5.4, 3.4), (5.4, 6.4), (5.3, 10.4), (5.6, 11), (4.8, 11.3), (4.5, 9)], None, 10, cx=x + 5, cz=-9, cols=[hz(c[2]), hz(c[1]), hz(E[0] if c is not E else B[1]), hz(c[1]), hz(c[0]), hz(c[0]), hz(C[1])], xf=up)
                m.tube([(x + 10, y + 5.4, -9), (x + 13, y + 5.8, -9), (x + 14.4, y + 8.7, -9), (x + 13, y + 11.6, -9), (x + 10, y + 12, -9)], 1.0, hz(c[1]), 6, caps=False)
                x += 18
            elif k == 'jar':   # a cork in a collar, a label with a picture
                m.lathe([(5.4, 0), (6, 1), (6, 13), (4.6, 15.6), (4.6, 16.4), (5.5, 16.6), (5.5, 17.6), (4.9, 18), (4.9, 20.4), (.01, 21)], None, 10, cx=x + 6, cz=-9, cols=[hz(D[2]), hz(D[1]), hz(D[0]), hz(D[2]), hz(S[2]), hz(S[0]), hz(D[2]), hz(D[2]), hz(D[1])], xf=up)
                round_label(m, x + 6, y + 9.6, -9, 6.35, 4.6, [(rrect(-4.6, -4, 4.6, 4, .8, 2), hz(E[0]))] + [(p, hz(q)) for p, q in at(popcorn(9), 0, 0, 3.2)])
                x += 16
            else:
                cbox(m, x + 6, y + 3, -9, 11, 24, 9, hz(c[1]), .8, hz(c[0]), {'N': [(rect(-6, 0, 6, 4), hz(c[2])), (rect(-6, 20.6, 6, 21.4), hz(c[2])), (circle(0, 12.6, 4.2, 14), hz(E[0]))] + [(p, hz(q)) for p, q in at(leaf_pair(), 0, 12.6, 2.6)]})
                x += 15
            i += 1
    return m


def clock():
    """a wall clock with ticks and no digits, 40 across, faces north"""
    m = Mesh()
    fr = face('N', 0, 0, 0)
    knob(m, fr, [(20, 0), (20, 2.4), (18.6, 3.4), (17.4, 2.8), (.01, 2.8)], [hz(B[2]), hz(B[0]), hz(B[1]), hz(E[0])], 28)
    hand = lambda l, w, a: plaque(m, fr, turn(rrect(-w, -2.5, w, l, w * .9, 2), a), .75, hz(G[2]), None, 0, y0=3.0 + (.5 if l > 11 else 0))
    for k in range(12):
        t = math.radians(30 * k)
        plaque(m, fr, turn(rect(-.6, 13.2, .6, 15.8 if k % 3 == 0 else 14.8), 30 * k), .45, hz(G[1]), None, 0, y0=2.85)
    hand(9, 1.1, -62), hand(13, .8, 0)
    knob(m, fr, [(1.7, 3.7), (1.7, 4.7), (.01, 4.7)], [hz(A[2]), hz(A[1])], 10)
    return m


def room_door():
    """58 wide, 200 high, on the east wall: faces west when turned. A cased frame with a head, four panels, three hinges, a threshold"""
    m = Mesh()
    c, hi, lo = hz(T[1], .35), hz(T[0], .4), hz(T[2], .3)
    w, wl = hz(E[0], .1), hz(E[2], .15)
    fr = face('S', 0, 0, 0)
    for s in (-1, 1):
        cbox(m, s * 32.5, 0, 1.6, 8, 203, 3.2, w, 1.0, WHITE, {'S': [(rect(-1.2, 12, 1.2, 201), wl)]}, skip='BN')
        cbox(m, s * 32.5, 0, 2.2, 9.4, 11, 4.4, w, .8, WHITE, skip='BN')
    cbox(m, 0, 203, 1.9, 76, 8, 3.8, w, 1.0, WHITE, skip='N'), cbox(m, 0, 211, 3.0, 82, 3, 6, w, .8, WHITE, skip='N')
    m.sheet([(rect(-28.5, 0, 28.5, 203), hz(T[3], .3))], (0, 0, .6), (1, 0, 0), (0, 1, 0))
    cbox(m, 0, 0, 3.4, 57, 2, 6.8, hz(W[1], .3), .6, hz(W[0], .3), skip='BN')
    X, Y = ((-23, -3), (3, 23)), ((14, 92), (104, 190))
    m.sheet([(rect(-27.4, 3, 27.4, 201.6), c), (rect(-27.4, 3, -26.6, 201.6), hi), (rect(-27.4, 200.6, 27.4, 201.6), hi)] + [(rect(x0, y0, x1, y1), mix(c, lo, .5)) for x0, x1 in X for y0, y1 in Y], (0, 0, 2.6), (1, 0, 0), (0, 1, 0))
    for x0, x1 in X:
        for y0, y1 in Y:
            ring_frame(m, face('S', 0, 0, 2.6), x0, y0, x1, y1, 3.0, 1.5, hi, c, lo)
            cbox(m, (x0 + x1) / 2, y0 + 7, 3.0, x1 - x0 - 12, y1 - y0 - 14, 1.0, mix(c, hi, .25), .5, hi, skip='BN')
    for y in (22, 98, 178):
        for k in range(2):
            barrel(m, fr, -28, y + 4.4 * k, 4.1, 1.2, hz(S[1 + k]), hz(S[0]), 3.4)
    plaque(m, fr, rrect(18.6, 88, 25.4, 110, 1.6, 2), .7, hz(D[1]), hz(D[3]), .3, hz(D[0]), [(circle(22, 93.4, 1.1, 8), hz(C[1])), (rect(21.5, 90.4, 22.5, 93.4), hz(C[1]))], y0=2.6)
    knob(m, fr, [(1.6, 3.2), (1.4, 5), (3.2, 6), (3.4, 8), (2.2, 9.4), (.01, 9.6)], [hz(D[3]), hz(D[2]), hz(D[1]), hz(D[0]), hz(D[0])], 10, 22, 101)
    return m


def pot_shelf():
    """a shelf over the east tiles, 78 long, y 60: pots, a trailing plant, a cake tin"""
    m = Mesh()
    y = 66
    m.rbox(0, y, 4.6, 78, 1.8, 9, W[1], .3, 1, .5, W[0], W[0], bottom=True)
    m.sheet([(rect(-37.5, -.12, 37.5, .12), W[2])], (0, y + .75, 9.14), (1, 0, 0), (0, 1, 0))
    for x in (-32, 0, 32):
        shelf_bracket(m, x, y, 0, 7.6, 5.7, 1.5, S[2], S[0], 'S', True)
    up = lambda p: (p[0], p[1] + y + 1.8, p[2])
    for x, q, h, k in ((-30, 5.2, 9, B), (-3, 4.6, 12, T), (24, 5.6, 7.5, A)):
        m.lathe([(q * .9, 0), (q, .8), (q, h * .3), (q, h - .8), (q + .45, h - .5), (q + .45, h - .1), (q + .1, h), (q + .3, h + .15), (q * .8, h + .9), (1.4, h + 1.35), (1.4, h + 1.6)], None, 16, cx=x, cz=4.8, cols=[k[2], k[2], k[1], k[0], S[0], S[2], S[0], S[1], S[0], S[2]], xf=up)
        m.lathe([(.7, h + 1.5), (1.25, h + 2.2), (1.2, h + 3.0), (.01, h + 3.3)], None, 10, cx=x, cz=4.8, cols=[C[2], C[1], C[0]], xf=up)
        for s in (-1, 1):
            m.tube([(x + s * (q - .1), y + h - .2, 4.8), (x + s * (q + 1.9), y + h, 4.8), (x + s * (q + 2.1), y + h - 1.4, 4.8), (x + s * (q + 1.9), y + h - 2.8, 4.8), (x + s * (q - .1), y + h - 2.6, 4.8)], .4, S[2], 6, caps=False)
            for v in (-.2, -2.6):
                m.lathe([(.7, 0), (.6, .3), (.01, .35)], None, 5, xf=lambda p, s=s, v=v, x=x, q=q, h=h: (x + s * (q + p[1]), y + h + v + s * p[0], 4.8 + p[2]), cols=[S[3], S[0]])
    # a plant that hangs over the shelf: seven strands out of the pot, notched leaves left and right in turn, each folded along its middle
    r = rng(6)
    m.lathe([(2.8, 0), (3.6, 5), (4.1, 5), (4.1, 6.4), (3.4, 6.4), (.01, 5.8)], None, 12, cx=11, cz=5.6, cols=[A[2], A[1], A[1], A[0], C[1]], xf=up)
    for i, (a, l) in enumerate(((-78, 6), (-50, 15), (-24, 10), (4, 15), (27, 6), (52, 10), (80, 6))):
        sa, ca = math.sin(math.radians(a)), math.cos(math.radians(a))
        x, z, top = 11 + 4.5 * sa, 5.6 + 4.5 * ca, y + 1.8
        zf = max(z, 10.0 + .35 * (i % 3)) if l > 6 else z + .5   # the long ones clear the shelf's edge
        P_ = [(11 + 2.2 * sa, top + 6.2, 5.6 + 2.2 * ca), (x, top + 6.9, z)] + [(x + (.9 * sa + .35 * math.sin(2.1 * t + i)) * t ** .5, top + 6.4 - l * t, zf + (z - zf) * max(0, 1 - 4 * t)) for t in (.08, .35, .68, 1)]
        m.tube(P_, .16, T[2], 5, caps=False)
        n = {6: 5, 10: 6, 15: 7}[l]
        for k in range(n):
            t = (k + .25) / n * 4.72 + .28   # where on the strand, the last leaf at its tip
            q = min(4, int(t))
            o = [u + (v - u) * (t - q) for u, v in zip(P_[q], P_[q + 1])]
            c, sg = (T[1], mix(T[1], T[0], .5), mix(T[1], T[2], .5))[(i + k) % 3], 1 if k % 2 else -1
            g = math.radians(-90 + sg * (r.uniform(44, 66) if k < n - 1 else 8))
            s_, dx, dy = r.uniform(.86, 1.1), math.cos(g), math.sin(g)
            e = lambda u, v, h: (o[0] + s_ * (u * dx - v * dy), o[1] + s_ * (u * dy + v * dx), o[2] + .12 + s_ * h - .16 * s_ * u)
            for h_, tone in ((1, mix(c, T[0], .35)), (-1, mix(c, T[2], .4))):
                V_ = [e(0, 0, .12), e(2.4, 0, 0), e(1.55, .5 * h_, -.2), e(.5, .8 * h_, -.3), e(-.32, .5 * h_, -.2)]
                m.add(V_, [(0, 1, 2), (0, 2, 3), (0, 3, 4)] if h_ > 0 else [(0, 2, 1), (0, 3, 2), (0, 4, 3)], tone, False)
    # cake tin: a lid with a bead and a pull, dots round the side
    m.lathe([(5, 0), (5.2, .4), (5.2, 5.6), (5.5, 5.6), (5.6, 5.9), (5.6, 7.3), (5.0, 7.9), (1.2, 8.1)], None, 18, cx=-16.5, cz=5.2, cols=[E[2], E[1], B[2], B[0], B[1], B[0], B[1]], xf=up)
    m.lathe([(.6, 8.0), (1.3, 8.6), (1.1, 9.3), (.01, 9.5)], None, 10, cx=-16.5, cz=5.2, cols=[S[2], S[1], S[0]], xf=up)
    n0 = len(m.F)
    for a in range(5):
        g = math.radians(-60 + 30 * a)
        m.sheet([(circle(0, 0, .75, 8), A[1])], (-16.5 + 5.24 * math.sin(g), y + 4.7, 5.2 + 5.24 * math.cos(g)), (math.cos(g), 0, -math.sin(g)), (0, 1, 0))
    return m.thin(n0)


PARTS = dict(Toaster=toaster, ToasterGlow=toaster_glow, ToasterTray=tray, FridgeDoor=fridge_door, FridgeRoom=fridge_room, FridgeLight=fridge_light, TileA=lambda: tile_column(0), TileB=lambda: tile_column(1),
             TileC=lambda: tile_column(2), TileCap=tile_cap, LarderA=lambda: larder(0), LarderB=lambda: larder(1), LarderTop=larder_top, Drawing=drawing, Cabinet=cabinet, CabinetLight=cabinet_light, Utensils=utensils, Pans=pans, HangingCloth=cloth_on_hook,
             BlownPanel=blown_panel, Socket=socket, GuardRail=rail, GuardPost=post, RoomBox=room_box, WindowFrame=window_frame, WindowGarden=window_garden, WindowSky=window_sky, Plant=plant, RoomUnits=units, RoomTable=table, LostDoor=lost_door, RoomChair=chair,
             Pendant=pendant, PendantBulb=pendant_bulb, RoomFridge=big_fridge, RoomShelf=wall_shelf, RoomClock=clock, RoomDoor=room_door, PotShelf=pot_shelf, Pictures=pictures, PotRack=pot_rack)
