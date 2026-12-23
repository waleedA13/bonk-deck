"""Toaster, fridge, walls, guard and the kitchen behind the glass. Repeated pieces are built round their own foot, facing south (+z)."""
import math
from kit_lib import Mesh, cbox, circle, inset, leaf, mix, rect, ring, rng, rot, rrect, star, stroke, turn, wobble
from kit_pics import (A, B, C, CARROT, D, E, F, G, P, R, S, T, W, at, boom, bowl, carrot, cup, fish, flake, fruit, gem_dots, hoop, house, leaf_pair, lighter, loaf,
                      milk_drop, popcorn, soup, sun, toy)
from kit_microwave import drops, face, knob, paper, plaque, slots, smooth, star_, sticker, wall_strip

TAU = 2 * math.pi
WHITE = (1.0, 1.0, 1.0)


# ---- toaster (local: centre x 0, z 0, 27 x 19 x 17, front to the south) ------------------------------------------------------
def toaster():
    m = Mesh()
    r = rng(2)
    zb = -8.12   # stops short of the tiles
    zf = 8.5
    d, cz = zf - zb, (zf + zb) / 2
    body, seg = E[1], 3   # tight corners: the paint is where the cover is
    m.rbox(0, 0, cz, 27, 1.5, d, S[2], .75, seg, .2, S[1], S[1], base=S[3], base_h=.6)
    m.rbox(0, 1.5, cz, 26.94, 13.9, d - .1, body, .75, seg, .3, E[0], E[0], foot=False, loops=(4, 8, 12))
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
    m.sheet([(rrect(-12.6, 1.6, 12.6, 7.4, 1.8, 4), mix(E[1], A[0], .45)), (rrect(-11.6, 1.6, 11.6, 6.5, 1.4, 4), mix(A[0], A[1], .25)), (rrect(-12.0, 5.7, 12.0, 14.6, 2.6, 4), E[2]), (rrect(-11.85, 5.6, 11.85, 14.35, 2.5, 4), E[0]), (rrect(-11.5, 5.95, 11.5, 14.2, 2.3, 4), mix(E[1], E[2], .2))]
            + [(circle(x + .22, 10.1 - .3, q, 18), mix(E[1], E[2], .75)) for x, q in ((-8.2, 2.62), (-3.1, 1.55), (.5, 1.55), (4.1, 1.55))] + [(rrect(8.1, 10.75, 11.25, 12.6, .4, 2), mix(E[1], E[2], .75)), (rrect(-10.6, 2.0, 10.6, 5.4, .9, 3), None)],
            (0, 0, zf - .01), (1, 0, 0), (0, 1, 0))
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
    m.sheet([(rrect(-10.6, 2.0, 10.6, 5.4, .9, 3), S[3]), (rrect(-10.3, 2.3, 10.3, 5.1, .7, 3), C[1])], (0, 0, zf - .01), (1, 0, 0), (0, 1, 0))
    for i in range(9):
        x = -9.0 + 2.25 * i
        m.rbox(x, 2.35, zf + .03, .5, 2.7, .3, S[1], .1, 1, .06, S[0], S[0])
    m.thin(n0)
    return m


def toaster_glow():
    return Mesh().sheet([(rrect(-10.0, 2.7, 10.0, 4.7, .5, 3), WHITE)], (0, 0, 8.5 + .04), (1, 0, 0), (0, 1, 0)).thicken((0, 0, 1))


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
def shelf_things(m, fr_at, seed, x0, x1, kinds):
    """a row of food on a shelf: jars, cartons, eggs. fr_at(x) -> (x, y, z) of a spot"""
    r = rng(seed)
    x = x0
    while x < x1 - 1:
        k = r.choice(kinds)
        w = dict(jar=2.2, milk=2.2, cheese=3.2, bottle=1.6, egg=1.5, box=3.0)[k]
        if x + w > x1:
            break
        X, Y, Z = fr_at(x + w / 2)
        c = r.choice(((A[1], A[2]), (T[1], T[2]), (B[1], B[2]), (CARROT[1], CARROT[2]), (D[1], D[2])))
        if k == 'jar':
            h = r.uniform(2.6, 3.4)
            m.lathe([(.9, 0), (1.0, .15), (1.0, h - .7), (.8, h - .45)], None, 12, cx=X, cz=Z, cols=[c[1], c[0], F[1]], xf=lambda p, Y=Y: (p[0], p[1] + Y, p[2]))
            m.lathe([(.92, h - .5), (.92, h - .05), (.8, h), (.01, h)], None, 12, cx=X, cz=Z, cols=[E[1], E[0], E[0]], xf=lambda p, Y=Y: (p[0], p[1] + Y, p[2]))
        elif k == 'bottle':
            h = 4.0
            m.lathe([(.7, 0), (.72, 2.3), (.32, 3.1), (.32, h - .4), (.4, h - .4), (.4, h), (.01, h)], None, 10, cx=X, cz=Z, cols=[c[0], c[0], c[0], E[1], E[0], E[0]], xf=lambda p, Y=Y: (p[0], p[1] + Y, p[2]))
        elif k == 'milk':
            cbox(m, X, Y, Z, 1.7, 3.0, 1.7, E[1], .12, E[0], {'N': [(rect(-1, .6, 1, 1.5), B[1])], 'E': [(rect(-1, .6, 1, 1.5), B[1])]})
            cbox(m, X, Y + 2.95, Z, 1.7, .7, .5, B[1], .1, B[0])
        elif k == 'cheese':
            cbox(m, X, Y, Z, 2.8, 1.6, 1.9, P[2], .15, P[1], {s: [(circle(a, b, q, 7), D[1]) for a, b, q in ((-.7, .9, .22), (.3, .6, .3), (.6, 1.15, .18))] for s in 'NE'})
        elif k == 'egg':
            m.ball((X, Y + .75, Z), .62, E[1], 1, scale=(1, 1.25, 1), cols=(E[0], E[1], E[2]))
        elif k == 'box':
            cbox(m, X, Y, Z, 2.6, 1.7, 1.9, c[0], .15, mix(c[0], WHITE, .35), {'N': [(rect(-2, 1.2, 2, 2), E[0])], 'E': [(rect(-2, 1.2, 2, 2), E[0])]})
        x += w + r.uniform(.1, .5)


def pot(m, x, y, z, prof, cols, flat=None, n=16):
    """one big round thing on a shelf, prof [(r, y)], cols one per ring. flat = depth: only the front half, pressed into that depth (the door is thin)"""
    if flat is None:
        return m.lathe(prof, None, n, cx=x, cz=z, cols=cols, xf=lambda p: (p[0], p[1] + y, p[2]))
    R, k = max(r for r, _ in prof), n // 2
    V = [(x + r * math.cos(math.pi * i / k), y + h, z - flat * math.sin(math.pi * i / k) * (.35 + .65 * r / R)) for r, h in prof for i in range(k + 1)]
    f = [(j * (k + 1) + i + 1, (j + 1) * (k + 1) + i + 1, (j + 1) * (k + 1) + i, j * (k + 1) + i) for j in range(len(prof) - 1) for i in range(k)]
    return m.add(V, f, [cols[j] for j in range(len(prof) - 1) for _ in range(k)], True)


def big_food(m, kind, x, y, z, c=None, flat=None, s=1.5):
    """food larger than what stands on the counter: 4.5 to 7.5 across, up to 11 high, s times the drawing below. z = middle, or the liner when flat"""
    if s != 1:
        t = Mesh()
        big_food(t, kind, 0, 0, 0, c, flat, 1)
        return m.join(t, lambda p: (x + p[0] * s, y + p[1] * s, z + p[2] * (1.12 if flat is None else 1)))
    front = z - (flat or 0)
    if kind == 'jar':   # a round jam jar with a cloth-coloured lid and a blank label
        pot(m, x, y, z, [(1.9, 0), (2.1, .3), (2.1, 1.0), (2.1, 3.0), (2.1, 3.9), (1.6, 4.6)], [c[2], c[1], E[0], c[1], c[0]], flat)
        pot(m, x, y + 4.4, z, [(1.95, 0), (1.95, 1.1), (1.75, 1.3), (.01, 1.3)], [B[1], B[0], B[0]], flat)
    elif kind == 'milk':
        pot(m, x, y, z, [(1.7, 0), (1.85, .3), (1.85, 2.0), (1.85, 3.4), (1.85, 4.4), (.95, 6.0), (.95, 6.6)], [P[1], P[0], B[1], P[0], P[0], P[0]], flat)
        pot(m, x, y + 6.4, z, [(1.15, 0), (1.15, .8), (.01, .9)], [T[1], T[0]], flat)
    elif kind == 'juice':
        pot(m, x, y, z, [(1.45, 0), (1.6, .3), (1.6, 1.3), (1.6, 3.3), (1.6, 4.2), (.7, 5.6), (.7, 6.7)], [c[2], c[1], E[0], c[1], c[0], c[0]], flat)
        pot(m, x, y + 6.5, z, [(.95, 0), (.95, .8), (.01, .9)], [E[1], E[0]], flat)
    elif kind == 'egg':
        m.ball((x, y + 1.75, z), 1.45, E[0], 2, scale=(1, 1.2, 1 if flat is None else flat / 1.45), cols=(P[0], P[1], P[2]), smooth=2)
    elif kind == 'cheese':
        d = 3.4 if flat is None else flat
        w = [(-2.5, 0), (2.5, 0), (2.5, 3.6), (-2.5, 1.5)]
        zc = z if flat is None else z - d / 2
        a = [m.add([(x + s_ * u, y + v, zc + s_ * d / 2) for u, v in w], [(0, 1, 2, 3)], P[2]) for s_ in (1,)] if flat is None else None
        fr = [(-u, v) for u, v in w][::-1]
        m.sheet([(fr, P[2])] + [(circle(-u, v, q, 9), D[1]) for u, v, q in ((-1.1, .9, .4), (.4, 1.5, .55), (1.7, 2.4, .5), (1.5, .8, .3))], (x, y, zc - d / 2), (-1, 0, 0), (0, 1, 0))
        for (u0, v0), (u1, v1), k in ((w[1], w[2], D[0]), (w[2], w[3], P[1]), (w[3], w[0], D[0])):
            m.add([(x + u0, y + v0, zc - d / 2), (x + u1, y + v1, zc - d / 2), (x + u1, y + v1, zc + d / 2), (x + u0, y + v0, zc + d / 2)], [(0, 1, 2, 3)], k)
    elif kind == 'melon':   # half a melon, cut face to the front
        k = 14
        m.lathe([(.01, -2.5), (1.3, -2.15), (2.15, -1.3), (2.5, 0)], None, k, cols=[T[2], T[1], T[1]], xf=lambda p: (x + p[0], y + 2.45 + p[2], z + 1.0 - p[1] - 1.2))
        m.sheet([(circle(0, 0, 2.5, k), T[1]), (circle(0, 0, 2.28, k), P[0]), (circle(0, 0, 1.95, k), A[1])] + [(leaf(1.2 * math.cos(a) - .25 * math.cos(a), 1.2 * math.sin(a) - .25 * math.sin(a), .5, .22, math.degrees(a)), C[2]) for a in (TAU * i / 7 + .3 for i in range(7))], (x, y + 2.45, z - .2), (-1, 0, 0), (0, 1, 0))


DOTS = [(-8.0, 7.6, fruit, 1.0), (-4.6, 6.4, star_, 1.0), (-1.4, 7.4, fish, .9), (5.2, 6.2, lambda: hoop(A[1]), .85), (-7.8, 24.5, lambda: flake(B[1]), 1.2), (-3.0, 25.3, leaf_pair, 1.1)]


def fridge_door():
    """22 x 32 x 3, centre 0, hinge at the west end. South = the outside, north = the shelves."""
    m = Mesh()
    hx_, hz_ = 11, 1.5
    # the leaf: rounded at the free end
    m.rbox(0, 0, .55, 22, 32, 1.9, E[1], .7, 2, .4, E[0], E[0], base=E[3], base_h=1.0, side_cols=[E[2], E[1], E[1], E[1]], loops=(6, 12, 18, 25))
    # outside (z = 1.5): one pressed panel, a long handle, drawings
    fs = face('S', 0, 0, hz_)
    m.sheet([(rrect(-10.1, 1.8, 10.1, 30.9, 1.5, 4), E[2]), (rrect(-9.95, 1.75, 9.95, 30.65, 1.45, 4), E[0]), (rrect(-9.7, 2.1, 9.7, 30.5, 1.3, 4), mix(E[1], E[2], .12)), (rect(-10.1, 19.7, 10.1, 20.0), E[2]), (rect(-10.1, 19.45, 10.1, 19.7), E[0])] + drops([(-5.2, 13.9, 7.6, 6.4, 4), (3.4, 12.6, 5.4, 7.0, -3)], [(u, v, k) for u, v, _, k in DOTS]),
            (0, 0, hz_ + .04), (1, 0, 0), (0, 1, 0), [((x, 0), (x, 32)) for x in (-5, 0, 5)] + [((-11, y), (11, y)) for y in (5, 9, 13, 17, 23, 27)])
    for y0, y1 in ((7.5, 18.2), (21.4, 28)):
        for y in (y0, y1):
            m.rbox(8.6, y - .6, hz_ + .06, 1.3, 1.2, .36, S[2], .2, 1, .1, S[1])
        m.rbox(8.6, y0 - .2, hz_ + .15, .85, y1 - y0 + .4, .38, S[1], .15, 2, .15, S[0], S[0], bottom=True)
    paper(m, fs, -5.2, 13.9, 7.6, 6.4, [(rect(-3.5, -2.9, 3.5, 2.8), T[0]), (rect(-3.5, -2.9, 3.5, -1.3), T[1])] + at(house(), -1.7, -.5, 1.4) + at(sun(), 2.1, 1.4, .85) + at(toy(B[1]), 1.6, -1.0, 1.15), 4, mag=A[1])
    paper(m, fs, 3.4, 12.6, 5.4, 7.0, [(rect(-2.4, -3.1, 2.4, 3.1), P[0])] + [(q, B[1]) for i in range(4) for q in stroke([(-.2, 1.9 - 1.35 * i), (1.9, 1.9 - 1.35 * i)], .2)]
          + at(milk_drop(B[1], F[0]), -1.3, 1.9, .5) + at(carrot(), -1.3, .6, .5) + at(fish(T[1]), -1.25, -.85, .42) + at(loaf(), -1.3, -2.15, .5), -3, mag=T[1])
    for u, v, pic, k in DOTS:
        sticker(m, fs, u, v, pic(), k)
    # inside (north): a sunk liner with two shelves, three very big things each
    lz = -.4
    m.sheet([(rrect(-10.4, 1.4, 10.4, 30.8, 1.2, 3), F[0]), (rrect(-9.6, 2.2, 9.6, 30.0, .9, 3), F[1])], (0, 0, lz - .045), (-1, 0, 0), (0, 1, 0), [((x, 0), (x, 32)) for x in (-5, 0, 5)] + [((-11, y), (11, y)) for y in (6, 11, 16, 21, 26)])
    for x in (-10.0, 10.0):
        m.rbox(x, 1.2, -.98, 1.2, 29.6, 1.02, F[0], .25, 1, .2, (1., 1., 1.), F[0], bottom=True)
    gold = (CARROT[0], CARROT[0], CARROT[1])
    rows = (('milk', -6.3, None), ('jar', -.1, A), ('egg', 6.4, None)), (('cheese', -5.1, None), ('juice', 1.6, gold), ('jar', 6.4, T))
    for i, y in enumerate((1.6, 15.8)):
        m.rbox(0, y, -.94, 19, .6, 1.06, F[2], .15, 1, .12, F[0], F[0], bottom=True)
        for kind, x, c in rows[i]:
            big_food(m, kind, x, y + .62, lz - .05, c, .82)
        # the rail that keeps things in, frosted
        m.rbox(0, y + .6, -1.41, 19, 1.5, .16, mix(F[1], F[2], .35), .06, 1, .06, F[0], F[0])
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
        dr += [(rrect(a, .5, a + 8.2, 6.2, .6, 3), F[3]), (rrect(a + .1, .55, a + 8.1, 6.0, .55, 3), F[0]), (rrect(a + .4, .8, a + 7.8, 5.1, .5, 3), mix(F[1], T[0], .5)), (rrect(a + 2.6, 5.25, a + 5.6, 5.7, .2, 2), F[3])]
        dr += at(carrot(), a + 2.3, 2.9, 1.3) + at(leaf_pair(), a + 4.4, 2.7, 1.5) + at(fruit(), a + 6.4, 2.4, 1.0)
        dr += [(rrect(a + 1.0, 1.3, a + 1.5, 4.7, .2, 2), lighter(.5))]
    neg = lambda P_: [([(-u, v) for u, v in p], c) for p, c in P_]
    m.sheet(neg([(rect(z0, 0, z1, h), F[1])] + ribs + dr), (x0 + .04, 0, 0), (0, 0, -1), (0, 1, 0), [((-a[0], a[1]), (-b[0], b[1])) for a, b in g(z0, z1, 6, 0, h, 7)])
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


def larder(kind=0):
    """one tall cupboard front, 15.42 wide and 60 high: that wall is always in shade, so it is the lighter teal. Only 0.32 thick, so no
    player at the wall can stand inside it; knobs sit over head height."""
    m = Mesh()
    c, hi, lo = mix(T[0], T[1], .18), mix(T[0], E[0], .45), T[1]
    m.sheet([(rect(-7.71, 0, 7.71, 60), T[2])], (0, 0, .03), (1, 0, 0), (0, 1, 0), [((-8, y), (8, y)) for y in (3, 8, 16, 30, 45)])
    cbox(m, 0, 0, .15, 15.36, 1.9, .3, S[1], .1, S[0], skip='BN')
    for y0, y1 in ((2.3, 23.6), (24.2, 59.6)):
        cbox(m, 0, y0, .16, 15.06, y1 - y0, .32, c, .14, hi, {'S': [(rrect(-5.7, 1.9, 5.7, y1 - y0 - 1.9, .3, 1), lo), (rrect(-5.45, 1.9, 5.7, y1 - y0 - 2.2, .3, 1), hi), (rrect(-5.4, 2.2, 5.4, y1 - y0 - 2.25, .25, 1), mix(c, T[1], .16)),
                                                                           (rrect(-4.5, 3.1, 4.5, y1 - y0 - 3.1, .3, 1), hi), (rrect(-4.35, 3.1, 4.5, y1 - y0 - 3.3, .3, 1), c)]}, skip='BN',
             lines={'S': [((-8, y), (8, y)) for y in (2, 5, 9, 14, 24)]})
    s = -1 if kind else 1
    for y in (13.6, 27.4):
        m.lathe([(.45, 0), (.35, .35), (.85, .55), (.95, .85), (.7, 1.1), (.01, 1.18)], None, 12, cols=[S[2], S[1], S[1], S[0], S[0]], xf=lambda p, y=y: (s * 6.6 + p[0], y - p[2], .32 + p[1]))
    return m


def larder_top():
    """the cupboard over the fridge, 22.9 wide, y 32 to 60"""
    m = Mesh()
    c, hi, lo = mix(T[0], T[1], .18), mix(T[0], E[0], .45), T[1]
    m.sheet([(rect(-11.45, 32.03, 11.45, 60), T[2])], (0, 0, .03), (1, 0, 0), (0, 1, 0))
    for s_ in (-1, 1):
        cbox(m, s_ * 5.65, 32.4, .16, 11.0, 27.2, .32, c, .14, hi, {'S': [(rrect(-4.1, 1.9, 4.1, 25.3, .3, 1), lo), (rrect(-3.85, 1.9, 4.1, 25.0, .3, 1), hi), (rrect(-3.8, 2.2, 3.8, 24.9, .25, 1), c)]}, skip='BN')
        m.lathe([(.45, 0), (.35, .35), (.85, .55), (.95, .85), (.7, 1.1), (.01, 1.18)], None, 12, cols=[S[2], S[1], S[1], S[0], S[0]], xf=lambda p, s_=s_: (s_ * 1.4 + p[0], 35.6 - p[2], .32 + p[1]))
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
    """a wall cupboard over the tiles, 26 wide, 40 high, 14 deep"""
    m = Mesh()
    c, hi, lo = T[1], T[0], T[2]
    cbox(m, 0, 60, 7, 26, 40, 14, T[2], .2, T[1], skip='N')
    for s in (-1, 1):
        pic = [(rrect(-4.9, 2.2, 4.9, 35.4, .3, 1), lo), (rrect(-4.6, 2.2, 4.9, 35.0, .3, 1), hi), (rrect(-4.5, 2.6, 4.5, 34.9, .3, 1), mix(c, T[2], .2))]
        cbox(m, s * 6.45, 61.2, 14.3, 12.5, 37.6, .7, c, .22, hi, {'S': pic}, skip='N')
        m.ball((s * 1.4, 66, 15.1), .75, S[1], 1, cols=(S[0], S[1], S[2]))
    return m


def cabinet_light():
    return Mesh().rbox(0, 59.25, 9.5, 22, .6, 2.6, WHITE, .3, 1, .15, bottom=True)


# ---- things on the walls (never deeper than 0.9, so nobody can stand behind them) ---------------------------------------------
def utensils():
    """a rail 34 long with five tools, foot of the wall = y 0"""
    m = Mesh()
    y = 41
    m.tube([(-17, y, 1.3), (17, y, 1.3)], .32, S[1], 8)
    for x in (-16, 0, 16):
        m.tube([(x, y, 0.2), (x, y, 1.3)], .4, S[2], 8)
    hook = lambda x: m.tube([(x, y + .5, 1.3), (x, y - .2, 1.85), (x, y - 1.2, 1.7), (x, y - 1.5, 1.2)], .14, S[2], 5)
    z = 1.0
    f = lambda x: face('S', x, 0, z - .15)
    for x in (-13, -7, -.5, 6, 12.6):
        hook(x)
    # ladle
    plaque(m, f(-13), rrect(-.45, 27, .45, 39.9, .4, 2), .3, S[1], S[3], .1, S[0])
    m.lathe([(.01, 0), (1.6, .3), (2.5, 1.3), (2.8, 2.6)], None, 16, cols=[S[2], S[1], S[0]], xf=lambda p: (-13 + p[0], 24.6 + p[1], 1.2 + p[2] * .36))
    m.lathe([(2.8, 0), (2.4, -.05), (.01, -1.2)], None, 16, cols=[S[0], S[3]], xf=lambda p: (-13 + p[0], 27.2 + p[1], 1.2 + p[2] * .36))
    # turner
    plaque(m, f(-7), rrect(-.42, 28, .42, 39.9, .4, 2), .5, B[1], B[3], .1, B[0])
    plaque(m, f(-7), [(-1.9, 22), (1.9, 22), (2.2, 28.6), (1.2, 29.6), (-1.2, 29.6), (-2.2, 28.6)], .26, S[1], S[3], .08, S[0], [(rrect(x - .28, 23.2, x + .28, 27.8, .25, 2), T[2]) for x in (-1.1, 0, 1.1)])
    # whisk
    plaque(m, f(-.5), rrect(-.5, 32, .5, 39.9, .45, 2), .5, D[1], D[2], .15, D[0])
    for a in (-2.1, -1.1, 0, 1.1, 2.1):
        m.tube(smooth([(-.5 + a * .2, 32.2, z + .1), (-.5 + a * .9, 29.0, z + .1), (-.5 + a, 25.6, z + .1 + .1 * a), (-.5 + a * .45, 23.0, z + .1 + .16 * a), (-.5, 22.6 + .06 * a, z + .1 + .16 * a)], 2), .13, S[0], 4)
    # wooden spoon
    plaque(m, f(6), rrect(-.45, 28.4, .45, 39.9, .4, 2), .4, D[1], D[3], .12, D[0])
    plaque(m, f(6), circle(0, 26.2, 2.1, 16, 3.0), .5, D[1], D[2], .18, D[0], [(circle(0, 26.1, 1.4, 14, 2.2), D[2]), (circle(.15, 26.0, 1.25, 14, 2.05), mix(D[1], D[2], .5))])
    # oven mitt
    mt = [(-2.6, 24), (2.4, 24), (2.5, 29), (4.4, 31.2), (4.3, 33.0), (3.0, 33.2), (2.2, 32.2), (2.0, 36.2), (.9, 38.4), (-1.3, 38.4), (-2.6, 36.2)]
    plaque(m, f(12.6), mt, .6, A[1], A[3], .2, A[0], [(rect(-2.4, 24.2, 2.3, 26.4), E[0])] + [(circle(x, y_, .32, 8), E[0]) for x, y_ in ((-1.2, 29), (.8, 30.6), (-1.0, 32.8), (.7, 35.0), (.6, 28.0), (-.7, 36.4))])
    return m


def pans():
    """three pans on a rail, 40 long"""
    m = Mesh()
    y = 44
    m.tube([(-20, y, 1.3), (20, y, 1.3)], .34, S[1], 8)
    for x in (-19, 0, 19):
        m.tube([(x, y, 0.2), (x, y, 1.3)], .42, S[2], 8)
    for x, q, c in ((-12.5, 6.6, B), (2.2, 5.6, T), (14.6, 4.8, A)):
        fr = face('S', x, 0, .5)
        top = y - 1.6
        plaque(m, fr, rrect(-.75, top - 10.5, .75, top, .7, 3), .45, C[1], C[2], .15, C[0], [(circle(0, top - 1.1, .35, 8), S[1])])
        cy = top - 10.2 - q
        knob(m, fr, [(q, 0), (q, .5), (q - .35, .75), (.01, .75)], [c[2], c[0], c[1]], 24, 0, cy)
        m.sheet([(p, c[0]) for p in ring(0, cy, q * .78, q * .72, 20)], (x, 0, .5 + .79), (1, 0, 0), (0, 1, 0))
        m.tube([(x, y + .5, 1.3), (x, y - .4, 1.9), (x, top - 1.1, 1.0)], .16, S[2], 5)
    return m


def cloth_on_hook():
    """a striped tea towel folded over a short bar, 11 wide, y 14 to 37"""
    m = Mesh()
    m.tube([(-7, 36.4, 1.1), (7, 36.4, 1.1)], .3, S[1], 8)
    for x in (-6.6, 6.6):
        m.tube([(x, 36.4, .1), (x, 36.4, 1.1)], .38, S[2], 8)
    n = 11
    rows = [(36.4, .72), (36.85, 1.1), (36.4, 1.5), (34, 1.36), (30, 1.3), (26, 1.3), (22.6, 1.3), (21.4, 1.3), (20.2, 1.3), (17.6, 1.3), (16.6, 1.3), (14, 1.3)]
    V, Fc, Cc = [], [], []
    for j, (y, z) in enumerate(rows):
        for i in range(n + 1):
            u = (i / n - .5) * 11
            fold = .2 * math.sin(i * 1.45) * min(1, max(0, (36 - y) / 6))
            V.append((u, y - (.3 * math.sin(i * .9) if j == len(rows) - 1 else 0), z + fold))
    for j in range(len(rows) - 1):
        for i in range(n):
            a = j * (n + 1) + i
            Fc.append((a, a + n + 1, a + n + 2, a + 1))
            Cc.append(T[1] if j in (6, 8) or i in (1, n - 2) else T[2] if j == 7 else A[1] if j == 9 else E[1])
    m.add(V, Fc, Cc, True)
    return m


def blown_panel():
    """The back of the microwave: it flew into the north wall and stuck there over head height, y 7.5 to 27, in a ring of broken tiles.
    Nobody can stand behind it."""
    from kit_microwave import jag
    m = Mesh()
    r = rng(77)
    k_ = .86   # clear of the corner and of the socket
    f = lambda p: turn(p, 7, 0, 0)
    o = jag([(-11, 0), (11, 0), (11.6, 17), (3.6, 18.6), (-8.4, 18), (-11.6, 15), (-11, 0)], r, -.8, .55, 2.4)
    # broken tile behind it: a dark star of cracks, paler splinters
    cr = []
    for i in range(26):
        a = TAU * i / 26
        k = (1.24 if i % 2 else 1.04) + r.uniform(-.04, .1)
        cr.append((13.2 * k * math.cos(a), 9.2 + 10.6 * k * math.sin(a)))
    cr = [(min(x, 13.6), y) for x, y in cr]
    fw = face('S', 0, 7.7, .02)
    fr = lambda p: fw((p[0] * k_, p[1], p[2] * k_))
    plaque(m, fr, cr, .05, T[3], T[3], polys=[([(x * .93, (y - 9.2) * .93 + 9.2) for x, y in cr[i:i + 2]] + [(x * .74, (y - 9.2) * .74 + 9.2) for x, y in (cr[i + 1], cr[i])], (T[2], mix(T[2], T[1], .5), E[2])[i % 3]) for i in range(0, 25, 2)])
    pic = [([(x * .95, y * .95 + .45) for x, y in o], E[1])]
    for i in range(5):
        pic += [(rrect(-8.0, 4.6 + 1.9 * i, .5, 5.5 + 1.9 * i, .4, 2), G[3]), (rrect(-7.9, 4.4 + 1.9 * i, .4, 4.7 + 1.9 * i, .12, 1), E[0])]
    for a, b in (((3, 3.6), (7.5, 12)), ((4, 13.6), (9.6, 8)), ((-9, 2.8), (-2, 1.9))):   # dents, light and shade
        pic += [(q, E[2]) for q in stroke([a, ((a[0] + b[0]) / 2 + .8, (a[1] + b[1]) / 2), b], .5)] + [(q, E[0]) for q in stroke([(a[0] - .4, a[1] - .4), ((a[0] + b[0]) / 2 + .4, (a[1] + b[1]) / 2 - .4), (b[0] - .4, b[1] - .4)], .25)]
    pic += [(circle(x, y, .4, 8), S[2]) for x, y in ((9.7, 1.5), (-9.8, 1.5), (9.6, 15.3), (-9.6, 14))]
    pic += [(wobble(6.2, 14.6, 2.0, r, 11, .3, 1.4), lambda c: mix(c, C[1], .5)), (wobble(-5.6, 15.7, 1.5, r, 11, .3, .9), lambda c: mix(c, C[1], .4))]
    plaque(m, lambda p: fr((p[0], p[1] + .09, p[2])), f(o), .3, S[1], S[3], .1, S[0], [(f(p), c) for p, c in pic])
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
    """32.25 long, over and under the glass"""
    m = Mesh()
    for y0, h in ((14.2, .95), (.05, .8)):
        m.rbox(0, y0, .45, 32.25, h, .95, S[1], .12, 1, .2, S[0], S[0], bottom=y0 > 1)
    return m


def post():
    m = Mesh()
    m.rbox(0, 0, .5, 1.5, 15.7, 1.2, S[1], .3, 2, .25, S[0], S[0], base=S[2], base_h=1.4, loops=(8,))
    m.rbox(0, 13.6, .35, 2.3, 1.2, 1.7, S[2], .25, 1, .2, S[1], S[1], bottom=True)
    m.rbox(0, 0, .35, 2.5, 1.1, 1.7, S[2], .25, 1, .2, S[1], S[1])
    return m


# ---- the kitchen behind the glass: same cut edges, paler ------------------------------------------------------------------------
HAZE = mix(E[1], F[1], .35)
hz = lambda c, t=.15: mix(c, HAZE, t)


def hazy(m, t=.26):
    return m.tint(lambda p, c: hz(c, t))


def far(m):
    """the last touch on every mesh of the room: deeper shades, a little darker and cooler, so it stands behind the counter and does not wash out"""
    k = lambda v, d: max(0.0, min(1.0, (v - .72) * 1.22 + .72 - d))
    return m.tint(lambda p, c: (k(c[0], .085), k(c[1], .065), k(c[2], .03)))


def room_box():
    """floor, three walls, ceiling, and the walls over the tiles. World axes."""
    m = Mesh()
    X, Z0, Z1, Y0, Y1 = 310.0, 52.0, 330.0, -90.0, 180.0
    wall, wall2 = mix(P[2], A[0], .38), mix(P[2], P[1], .5)
    tone = (mix(E[2], D[0], .35), mix(T[0], E[2], .3))
    fl = [(rect(-X, -Z1, X, -Z0), tone[0])] + [(rect(-X + 62 * i, -Z1 + 55.6 * j, -X + 62 * (i + 1), -Z1 + 55.6 * (j + 1)), tone[1]) for i in range(10) for j in range(5) if (i + j) % 2]
    m.sheet(fl, (0, Y0, 0), (1, 0, 0), (0, 0, -1))
    # south wall, coordinates (-x, y): paint, a tile band over the worktop, a picture rail
    s = [(rect(-X, Y0, X, Y1), wall), (rect(-X, Y0, X, 46), hz(T[1], .35))]
    for i in range(32):
        s.append((rect(-X + 20 * i - .6, 0, -X + 20 * i + .6, 46), hz(T[2], .35)))
    s += [(rect(-X, y - .6, X, y + .6), hz(T[2], .35)) for y in (11.5, 23, 34.5)] + [(rect(-X, 45, X, 49), E[0]), (rect(-X, 160, X, 163), E[2]), (rect(-X, 163, X, Y1), wall2)]
    m.sheet(s, (0, 0, Z1), (-1, 0, 0), (0, 1, 0))
    side = [(rect(Z0, Y0, Z1, Y1), mix(wall, A[0], .12)), (rect(Z0, Y0, Z1, -10), hz(T[1], .35)), (rect(Z0, -12, Z1, -7), E[0]), (rect(Z0, 160, Z1, 163), E[2]), (rect(Z0, 163, Z1, Y1), wall2)]
    m.sheet([([(-z, y) for z, y in p], c) for p, c in side], (-X, 0, 0), (0, 0, -1), (0, 1, 0))
    m.sheet(side, (X, 0, 0), (0, 0, 1), (0, 1, 0))
    m.sheet([(rect(-X, -52, X, Z1), mix(P[1], P[2], .45))], (0, Y1, 0), (1, 0, 0), (0, 0, 1))
    for z in (72, 160, 248):   # beams
        m.rbox(0, Y1 - 13, z, 2 * X, 13, 13, hz(W[0], .12), .5, 1, 1.6, hz(D[0], .1), bottom=True, open_top=True)
    for x in (-215, -75, 65, 205):
        m.rbox(x, Y1 - 8, 140, 9, 8, 384, hz(W[0], .22), .5, 1, 1.2, hz(D[0], .1), bottom=True, open_top=True)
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
    """104 wide, y 12 to 132, faces north (-z). Curtains, a sill, garden outlines in front of the sky."""
    m = Mesh()
    fn = face('N', 0, 0, 0)
    w0, w1, y0, y1 = -48, 48, 16, 130
    # garden: three layers, paler with distance
    hill = lambda b, a, k, ph: [(-48 + 96 * i / 14, b + a * math.sin(i * k + ph)) for i in range(15)]
    for d, (b, a, k, ph, c) in enumerate(((58, 7, .5, .3, mix(T[0], F[0], .45)), (45, 5, .85, 1.6, mix(T[0], E[0], .12)))):
        h = hill(b, a, k, ph)
        m.sheet([(h + [(48, 16), (-48, 16)], c)], (0, 0, 1.15 - .36 * d), (-1, 0, 0), (0, 1, 0))
    tr = [(circle(x, y, q, 14, q * 1.1), mix(T[1], F[1], .35)) for x, y, q in ((-33, 58, 13), (-22, 50, 10), (31, 54, 12))] + [(rect(x - 1.6, 16, x + 1.6, 44), mix(D[2], F[1], .4)) for x in (-31,)] + [(rect(29.4, 16, 32.6, 44), mix(D[2], F[1], .4))]
    for k, q in enumerate(tr[::-1]):   # one step apart, or they flicker
        m.sheet([q], (0, 0, .43 - .36 * k), (-1, 0, 0), (0, 1, 0))
    fc, fe = E[0], (1., 1., 1.)
    bar = lambda a, b, c_, d, h=2.6: plaque(m, face('N', 0, 0, 0), rect(a, b, c_, d), h, fc, E[2], .5, fe)
    bar(w0 - 4, y0 - 4, w0, y1 + 4), bar(w1, y0 - 4, w1 + 4, y1 + 4), bar(w0, y1, w1, y1 + 4), bar(w0, y0 - 4, w1, y0)
    bar(-1.7, y0, 1.7, y1, 2.0), bar(w0, 92, w1, 95, 1.6)
    m.rbox(0, y0 - 6, -4, 112, 3, 9, E[0], .5, 1, .5, fe, E[0], bottom=True)
    # curtains
    m.tube([(-62, 140, -5), (62, 140, -5)], 1.4, hz(D[2]), 8)
    for s in (-1, 1):
        n = 14
        V, Fc, Cc = [], [], []
        rows = ((139, 1.0, 0), (110, .92, 0), (84, .62, 0), (70, .42, 0), (66, .40, 0), (40, .62, 0), (6, .74, 0))
        for y, w, _ in rows:
            for i in range(n + 1):
                t = i / n
                V.append((s * (60 - 34 * w * t), y, -4.5 - 2.0 * math.sin(i * math.pi * .5 + .4)))
        for j in range(len(rows) - 1):
            for i in range(n):
                a = j * (n + 1) + i
                f = (a, a + 1, a + n + 2, a + n + 1)
                Fc.append(f if s < 0 else f[::-1])
                Cc.append(hz(B[1], .3) if j == 3 else hz(A[1], .45) if i % 4 < 2 else hz(A[0], .5))
        m.add(V, Fc, Cc, True)
    return m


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
        for x, y, w in q:
            V += [(x, y, -w), (x, y - .8, 0), (x, y, w)]
        for j in range(3):
            for k in range(2):
                b = 3 * j + k
                Fc += [(b, b + 1, b + 4, b + 3), (b + 3, b + 4, b + 1, b)]
        m.add(V, Fc, [mix(c, (1, 1, 1), .12) if n_ % 2 == 0 else mix(c, (0, 0, 0), .08) for n_ in range(len(Fc))], False, lambda p, a=a: rot(p, 0, a, 0))
    return m


def units():
    """the base units along the south wall: worktop at y 0. World axes."""
    m = Mesh()
    top, c, hi = hz(W[1]), hz(T[1]), hz(T[0])
    m.rbox(-40, -6, 303, 540, 6, 56, top, .6, 1, .8, hz(W[0]), top, bottom=True)
    for i in range(12):
        x = -287 + 45 * i
        if x > 225:
            break
        cbox(m, x, -82, 303, 44, 75, 48, c, .8, hi, {'N': [(rrect(-18, 5, 18, 70, 1.5, 2), hi), (rrect(-17.4, 5, 18, 69, 1.5, 2), hz(T[2])), (rrect(-17, 5.8, 17, 69, 1.4, 2), c)]}, skip='BSEWT')
        m.ball((x + 14, -20, 278), 1.7, hz(S[1]), 1)
    m.sheet([(rect(-311, -90, 230, -82), hz(C[1]))], (0, 0, 282), (-1, 0, 0), (0, 1, 0)) if False else None
    # sink tap, kettle, jars, toaster friend, bread bin, plates
    m.tube(smooth([(-95, 0, 312), (-95, 26, 312), (-95, 37, 306), (-95, 37, 294), (-95, 29, 290)], 4), 2.2, hz(S[1]), 10)
    for x in (-104, -86):
        m.lathe([(3, 0), (2.4, 5), (3.4, 6), (3.4, 8.5), (.01, 9.5)], None, 10, cx=x, cz=312, cols=[hz(S[2]), hz(S[1]), hz(B[1]), hz(B[0])])
    kx, kz = 2, 300
    m.lathe([(13, 0), (14.5, 2), (14.5, 8), (11, 22), (8.5, 26), (3, 28.5), (3, 31.5), (.01, 32.5)], None, 20, cx=kx, cz=kz, cols=[hz(S[3]), hz(B[1]), hz(B[1]), hz(B[0]), hz(S[1]), hz(C[1]), hz(C[1])])
    m.tube(smooth([(kx + 12, 9, kz), (kx + 24, 11, kz), (kx + 25, 22, kz), (kx + 10, 25, kz)], 4), 2.0, hz(C[1]), 8)
    m.tube([(kx - 12, 12, kz), (kx - 19, 21, kz), (kx - 21, 23, kz)], [3.0, 2.0, 1.8], hz(B[0]), 8)
    for i, (x, h, q) in enumerate(((48, 30, 10), (72, 24, 9.4), (94, 18, 8.8))):
        k = (T, A, B)[i]
        m.lathe([(q, 0), (q + .8, 1.5), (q + .8, h - 6), (q, h - 4), (q + .6, h - 4), (q + .6, h), (2, h + 1), (2, h + 3.4), (.01, h + 4)], None, 16, cx=x, cz=300,
                cols=[hz(k[1]), hz(E[1]), hz(k[1]), hz(D[2]), hz(D[1]), hz(D[0]), hz(D[2]), hz(D[1])])
    cbox(m, 142, 0, 300, 44, 24, 24, hz(D[1]), 2, hz(D[0]), {'N': [(rrect(-17, 3, 17, 17, 2, 3), hz(D[2])), (rrect(-16.4, 3, 17, 16.2, 2, 3), hz(D[0]))] + at(loaf(), 0, 9.6, 5.5)}, skip='BS')
    for i in range(5):
        m.lathe([(8, 1.6 * i), (11.5, 1.6 * i + 1.6)], hz((E[0], B[0])[i % 2]), 16, cx=-160, cz=296)
    m.lathe([(11.5, 8), (8, 7.2), (.01, 7)], hz(E[1]), 16, cx=-160, cz=296)
    # bottles
    for x, h, k in ((-186, 34, T), (-198, 28, A), (-26, 26, A)):
        m.lathe([(5, 0), (5.2, h * .6), (2, h * .78), (2, h), (.01, h)], None, 12, cx=x, cz=306, cols=[hz(k[1]), hz(k[0]), hz(k[1]), hz(E[0])])
    return m


def table():
    """the table our microwave door flew onto. World axes. Its top is 12 under our floor."""
    m = Mesh()
    top = hz(W[0], .2)
    m.rbox(-60, -18, 190, 190, 6, 90, top, 5, 2, 1.2, hz(W[0], .5), top, bottom=True)
    for x, z in ((-145, 154), (25, 154), (-145, 226), (25, 226)):
        m.rbox(x, -90, z, 8, 72, 8, hz(W[1]), 1, 1, .5, hz(W[0]))
    # cloth runner and a fruit bowl
    m.sheet([(rrect(-40, -46, 6, 46, 1, 2), hz(B[1])), (rrect(-37, -46, 3, 46, 1, 2), hz(E[0]))], (-10, -11.66, 190), (1, 0, 0), (0, 0, -1))
    m.lathe([(8, 0), (9, 1.4), (15, 6), (19, 11), (18, 11), (12, 6.4), (.01, 5)], None, 20, cx=-28, cz=188, cols=[hz(E[2]), hz(T[1]), hz(T[1]), hz(E[0]), hz(T[0]), hz(T[0])], xf=lambda p: (p[0], p[1] - 12, p[2]))
    for x, z, q, c in ((-34, 184, 6.4, A[1]), (-22, 185, 6.2, CARROT[0]), (-28, 194, 6.4, A[1]), (-28, 187, 6.0, A[0])):
        m.ball((x, -1.5 if c is not A[0] else 4, z), q, hz(c), 2)
    # the lost door: stuck in the table top on one corner, its window dark
    d = Mesh()
    cbox(d, 0, 0, 0, 34, 27, 3.4, E[1], .7, E[0], {'N': [(rrect(-13.5, 4, 9, 23.5, 1.6, 3), B[1]), (rrect(-12.7, 4.8, 8.2, 22.7, 1.2, 3), G[1]), (rrect(-12, 5.5, 7.5, 22, 1, 3), G[2]), ([(-8, 22), (-4, 22), (-11, 8), (-12, 8), (-12, 14)], G[1]),
                                                             (rrect(11.4, 4.5, 14.2, 22.8, 1, 3), S[1])]}, skip='')
    hazy(d, .12)
    m.join(d, lambda p: (lambda q: (q[0] - 78, q[1] - 17, q[2] + 176))(rot(p, 10, 14, 24, (-14, 0, 0))))
    for a, l in ((20, 15), (75, 9), (140, 13), (200, 10), (255, 12), (320, 14)):   # cracks
        x, z = l * math.cos(math.radians(a)), l * math.sin(math.radians(a))
        m.sheet([([(-88 - z * .06, -176 + x * .06), (-88 + z * .06, -176 - x * .06), (-88 + x, -176 + z)], hz(W[2]))], (0, -11.66, 0), (1, 0, 0), (0, 0, -1))
    return m


def chair():
    """back to the south, about 90 high; foot at y 0"""
    m = Mesh()
    c, hi = hz(B[1], .2), hz(B[0], .2)
    m.rbox(0, 43, 0, 42, 4, 40, c, 4, 2, 1, hi, hi, bottom=True)
    for x in (-17, 17):
        for z in (-16, 16):
            m.rbox(x, 0, z, 4.4, 44, 4.4, c, .8, 1, .4, hi)
        m.rbox(x, 46, 18, 4.4, 42, 4.4, c, .8, 1, .4, hi, bottom=True)
    for y in (58, 72):
        m.rbox(0, y, 18, 32, 8, 2.6, c, .5, 1, .5, hi, hi, bottom=True)
    m.rbox(0, 85, 18, 44, 9, 5.4, c, 1.4, 2, 1, hi, hi, bottom=True)
    return m


def pictures():
    """three framed pictures for the kitchen wall, 90 wide, face north"""
    m = Mesh()
    for x, y, w, h, bg, pic, k, c in ((-32, 4, 30, 38, T[0], fruit(), 9, D[2]), (4, 10, 26, 26, A[0], fish(B[1], B[0]), 7, B[1]), (34, 0, 24, 32, B[0], leaf_pair(), 7, D[2])):
        fr = face('N', x, y, 0)
        plaque(m, fr, rect(-w / 2, -h / 2, w / 2, h / 2), 2.2, hz(c), hz(c), .8, hz(c, .4), [(rect(-w / 2 + 2.6, -h / 2 + 2.6, w / 2 - 2.6, h / 2 - 2.6), hz(E[0])), (rect(-w / 2 + 5, -h / 2 + 5, w / 2 - 5, h / 2 - 5), hz(bg))] + [(p, hz(q)) for p, q in at(pic, 0, 0, k)])
    return m


def pot_rack():
    """a rack with pans over the table, hangs from the ceiling (y 0)"""
    m = Mesh()
    for x in (-34, 34):
        for z in (-9, 9):
            m.tube([(x, 0, z), (x, -62, z)], .5, hz(S[2]), 6)
    for z in (-9, 9):
        m.tube([(-44, -62, z), (44, -62, z)], 1.1, hz(S[1]), 8)
    for x in (-40, -20, 0, 20, 40):
        m.tube([(x, -62, -9), (x, -62, 9)], .8, hz(S[1]), 6)
    for i, (x, q, c) in enumerate(((-34, 11, B), (-10, 9, T), (12, 10, A), (34, 8, B))):
        for sd in 'NS':
            fr = face(sd, x, 0, 0)
            plaque(m, fr, rrect(-1.2, -84, 1.2, -63, 1, 2), .8, hz(C[0]), hz(C[1]), .2, hz(D[3]))
            knob(m, fr, [(q, 0), (q, 1.4), (q - .8, 2), (.01, 2)], [hz(c[2]), hz(c[0]), hz(c[1])], 20, 0, -84 - q + 1)
    return m


def pendant():
    """hangs from the ceiling (y 0) 62 down: a lacquered shade with a white lining, one closed skin"""
    m = Mesh()
    m.tube([(0, 0, 0), (0, -42, 0)], .8, hz(C[1]), 6)
    out = [(17.2, -62), (17.6, -60.6), (16.6, -57), (13.2, -51), (6.4, -46), (3.0, -43), (2.6, -41), (.01, -40.6)]
    m.lathe(out, None, 24, cols=[hz(T[0], .1), hz(T[1], .1), hz(T[1], .1), hz(T[2], .1), hz(T[2], .1), hz(S[1]), hz(S[0])])
    m.lathe([(17.2, -62), (16.6, -61.9), (15.4, -57.4), (12.0, -52.4), (5.6, -48), (.01, -47.2)][::-1], None, 24, cols=[hz(P[0], .05), hz(P[1], .05), hz(P[1], .05), hz(E[0], .1), hz(T[0], .1)][::1])
    return m


def pendant_bulb():
    return Mesh().ball((0, -56, 0), 5.2, WHITE, 2)


def big_fridge():
    m = Mesh()
    m.rbox(0, 0, 0, 78, 190, 60, hz(E[1], .15), 6, 3, 3, hz(E[0], .1), hz(E[0], .1))
    fr = face('N', 0, 0, -30)
    m.sheet([(rect(-39 + 5, 118, 39 - 5, 120), hz(E[3]))], (0, 0, -30.1), (-1, 0, 0), (0, 1, 0))
    for y0, y1 in ((126, 170), (60, 112)):
        m.rbox(28, y0, -31.4, 4, y1 - y0, 3, hz(S[1]), 1, 2, .8, hz(S[0]), bottom=True)
    paper(m, fr, 6, 96, 24, 18, [(p, c) for p, c in at(house(), -4, 0, 6) + at(sun(), 7, 4, 3)], 5, mag=A[1])
    plaque(m, fr, circle(-14, 148, 6, 14), .5, hz(E[0]), hz(E[2]), .2, None, at(star_(), -14, 148, 4.6))
    plaque(m, fr, circle(8, 140, 5, 14), .5, hz(E[0]), hz(E[2]), .2, None, at(fish(), 8, 140, 3.4))
    return m


def wall_shelf():
    """100 long, with plates and mugs; back to the wall, faces north"""
    m = Mesh()
    r = rng(12)
    for j, y in enumerate((0, 38)):
        m.rbox(0, y, -9, 100, 3, 18, hz(W[1]), .4, 1, .5, hz(W[0]), hz(W[0]), bottom=True)
        for x in (-38, 38):
            m.rbox(x, y - 9, -6, 3, 9, 10, hz(S[2]), .3, 1, .3, hz(S[1]), bottom=True)
        x = -44
        i = 0
        while x < 42:
            k = ('plate', 'mug', 'jar', 'mug', 'plate', 'box', 'mug')[(i + 3 * j) % 7]
            c = (B, T, A, E)[(i + j) % 4]
            if k == 'plate':
                fr = face('N', x + 7, y + 3, -5)
                knob(m, fr, [(9, 0), (9, 1), (6, 1.6), (.01, 1.2)], [hz(c[2]), hz(c[1]), hz(E[0])], 18, 0, 9.4)
                x += 20
            elif k == 'mug':
                m.lathe([(5, 0), (5.4, 1), (5.4, 11), (4.7, 11), (4.5, 9)], None, 14, cx=x + 5, cz=-9, cols=[hz(c[2]), hz(c[1]), hz(c[0]), hz(C[1])], xf=lambda p, y=y: (p[0], p[1] + y + 3, p[2]))
                m.tube(smooth([(x + 10, y + 5.5, -9), (x + 14, y + 6.5, -9), (x + 14, y + 11, -9), (x + 10, y + 12, -9)], 3), 1.0, hz(c[1]), 6)
                x += 18
            elif k == 'jar':
                m.lathe([(5.6, 0), (6, 1), (6, 15), (5, 17), (5.4, 17), (5.4, 20), (.01, 20.5)], None, 14, cx=x + 6, cz=-9, cols=[hz(D[2]), hz(D[1]), hz(F[1]), hz(c[1]), hz(c[1]), hz(c[0])], xf=lambda p, y=y: (p[0], p[1] + y + 3, p[2]))
                x += 16
            else:
                cbox(m, x + 6, y + 3, -9, 11, 24, 9, hz(c[1]), .6, hz(c[0]), {'N': [(circle(0, 13, 4, 12), hz(E[0]))] + at(leaf_pair(), 0, 13, 2.4)})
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
    """58 wide, 200 high, on the east wall: faces west when turned"""
    m = Mesh()
    c, hi = hz(T[1], .35), hz(T[0], .4)
    cbox(m, 0, 0, 1.5, 66, 208, 3, hz(E[0], .1), .6, (1., 1., 1.), skip='BN')
    cbox(m, 0, 0, 3.6, 56, 202, 2, c, .6, hi, {'S': [(q, k) for y0, y1 in ((12, 92), (104, 190)) for x0, x1 in ((-22, -3), (3, 22)) for q, k in ((rect(x0, y0, x1, y1), hz(T[2], .3)), (rect(x0 + 1, y0, x1, y1 - 1.4), hi), (rect(x0 + 1.4, y0 + 1, x1 - 1, y1 - 1.6), c))]}, skip='BN')
    m.ball((22, 98, 7.4), 3, hz(D[1]), 2)
    return m


def pot_shelf():
    """a shelf over the east tiles, 78 long, y 60: pots, a trailing plant, a cake tin"""
    m = Mesh()
    y = 66
    m.rbox(0, y, 4.6, 78, 1.8, 9, W[1], .3, 1, .4, W[0], W[0], bottom=True)
    for x in (-32, 0, 32):
        m.rbox(x, y - 5, 3.4, 1.8, 5, 6.4, S[2], .3, 1, .3, S[1], bottom=True)
    up = lambda p: (p[0], p[1] + y + 1.8, p[2])
    for x, q, h, k in ((-30, 5.2, 9, B), (-3, 4.6, 12, T), (24, 5.6, 7.5, A)):
        m.lathe([(q * .9, 0), (q, .8), (q, h - .8), (q + .45, h - .4), (q + .45, h), (q * .8, h + .9), (.01, h + 1.4)], None, 18, cx=x, cz=4.8, cols=[k[2], k[1], k[0], k[0], S[0], S[1]], xf=up)
        m.ball((x, y + 1.8 + h + 2, 4.8), 1.0, C[1], 1)
        for s in (-1, 1):
            m.tube([(x + s * q, y + h - .6, 4.8), (x + s * (q + 1.9), y + h - .4, 4.8), (x + s * (q + 1.9), y + h - 2.2, 4.8), (x + s * q, y + h - 2.4, 4.8)], .4, S[2], 6)
    # plant with hanging strands
    r = rng(6)
    m.lathe([(2.8, 0), (3.6, 5), (4, 5), (4, 6.4), (3.4, 6.4), (.01, 5.8)], None, 12, cx=11, cz=5.6, cols=[A[2], A[1], A[1], A[0], C[1]], xf=up)
    for i in range(15):
        a = r.uniform(0, TAU)
        x, z, yy = 11 + 2.8 * math.cos(a), 5.6 + 2.4 * abs(math.sin(a)) + .05 * i, y + 8.4 + .06 * i
        for k in range(r.choice((3, 5, 6))):
            x += r.uniform(-.6, .6) + .5 * math.cos(a) * (k < 2)
            z = 6.3 + .28 * i - .05 * max(0, 2 - k)
            c = (T[1], T[2], mix(T[1], T[0], .5))[(i + k) % 3]
            l = 1.7
            z_ = z + .05 * (k % 2)
            q = [(x - l, yy, z_), (x, yy + .5, z_ + .07), (x + l, yy - .2, z_), (x, yy - 1.5, z_ + .05)]
            m.add(q, [(0, 3, 1), (1, 3, 2)], [c, mix(c, T[0], .25)], False)
            yy -= 2.3 if k else -.4
    # cake tin
    m.lathe([(5, 0), (5.2, .4), (5.2, 6), (5.5, 6), (5.5, 7.6), (5.0, 8), (.01, 8)], None, 20, cx=-16.5, cz=5.2, cols=[E[2], E[1], B[1], B[1], B[0], B[0]], xf=up)
    return m


PARTS = dict(Toaster=toaster, ToasterGlow=toaster_glow, ToasterTray=tray, FridgeDoor=fridge_door, FridgeRoom=fridge_room, FridgeLight=fridge_light, TileA=lambda: tile_column(0), TileB=lambda: tile_column(1),
             TileC=lambda: tile_column(2), TileCap=tile_cap, LarderA=lambda: larder(0), LarderB=lambda: larder(1), LarderTop=larder_top, Drawing=drawing, Cabinet=cabinet, CabinetLight=cabinet_light, Utensils=utensils, Pans=pans, HangingCloth=cloth_on_hook,
             BlownPanel=blown_panel, Socket=socket, GuardRail=rail, GuardPost=post, RoomBox=room_box, WindowFrame=window_frame, WindowSky=window_sky, Plant=plant, RoomUnits=units, RoomTable=table, RoomChair=chair,
             Pendant=pendant, PendantBulb=pendant_bulb, RoomFridge=big_fridge, RoomShelf=wall_shelf, RoomClock=clock, RoomDoor=room_door, PotShelf=pot_shelf, Pictures=pictures, PotRack=pot_rack)
