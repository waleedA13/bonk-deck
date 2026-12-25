"""The worktop floor with everything that lies flat on it, the plate, the cloth, the cold line and the loose bits.
Floor marks are painted into the planks (one plane at y 0.035), so nothing can flicker. World axes for the floor pieces."""
import math, os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'plan'))
from layout import CAV, COVER, FR, PLATE, X0, X1, Z0, Z1  # noqa: E402
from kit_lib import Mesh, area2, circle, heart, hx, inset, leaf, mix, rect, ring, rng, rot, rrect, star, stroke, turn, wobble  # noqa: E402
from kit_pics import A, B, C, CARROT, D, E, F, G, P, R, S, T, W, at, fruit, leaf_pair, popcorn  # noqa: E402
from kit_cover import foam, heap, kernel, pit, slice_, sprig, steps  # noqa: E402
from kit_microwave import clip, smooth  # noqa: E402

TAU = 2 * math.pi
FY = 0.035    # floor paint
MY = 0.07     # cloth, tray, cold line: the highest a mark may be
neg = lambda p: [(x, -z) for x, z in p]      # floor pictures are drawn in (x, z)


FLOUR = hx('#B58A66')   # the note's thin dusting
flour = lambda t: (lambda c: mix(c, FLOUR, t))
damp = lambda c: mix(c, W[2], .55)
LAMP, COIL = hx('#BF8238'), hx('#C48A48')   # what the lamp and the toaster's coils do to walnut; a redder glow comes too near Danger in the sun and the colour guard would break it up
LIT = .25   # the brightest a lit plank may be before kit_bake.under puts its ceiling on it: Danger still reads at 1.5


def lum(c):
    return sum(k * (v / 12.92 if v <= .04045 else ((v + .055) / 1.055) ** 2.4) for k, v in zip((.2126, .7152, .0722), c))


def light(t, to, cap, low=.72):
    """Light on a floor: the colour turns toward `to` and its brightness climbs toward cap, never over it. The grain stays;
    low = how dark, against the plain wood, a mark may stay."""
    base = lum(W[1])

    def f(c):
        q, l = mix(c, to, t), lum(c)
        w = l + (cap * max(low, min(1.0, l / base)) - l) * t if l < cap else l
        a, b = 0.0, 4.0
        for _ in range(20):
            k = (a + b) / 2
            a, b = (k, b) if lum(tuple(min(1, v * k) for v in q)) < w else (a, k)
        return tuple(min(1, v * a) for v in q)
    return f


# The toaster's glow, the lamp's light at the two mouths and the soot at the blown one have no edge: they are set per corner and fade between
# cut lines. The sun's shade is not painted at all: the engine's own is dark enough, and any paint under it turns the wood nearly black.
GLOW, GLOW_T = (19, -33, 18.0, 14.0), .8   # x, z, half width, reach; how far the wood turns toward the coils' colour
POOLS, POOL_T = ((9, CAV[2] + 1, 21.0, 15.5), (9, CAV[3] - 1, 21.0, 15.5)), .85   # the same for the lamp outside the tunnel mouths
SOOT, SOOT_T = (9, CAV[2] + 1, 18.5, 10.0), .4   # and for the soot blown out of the back, in five soft plumes
CUTS = [circle(GLOW[0], GLOW[1], GLOW[2] * k, 28, GLOW[3] * k) for k in (1, .75, .5, .25)] + [circle(x, z, w * k, 28, d * k) for x, z, w, d in POOLS for k in (1, .8, .6, .4, .2)] + [circle(SOOT[0], SOOT[1], SOOT[2] * k, 40, SOOT[3] * k) for k in (1.15, .9, .7, .5, .25)]


def soft(p, c):
    """the shade function of the floor sheets: p = (x, -z)"""
    x, z = p[0], -p[1]
    if c in OWN:
        return c
    t = GLOW_T * max(0.0, min(1.0, 1.35 * (1 - math.hypot((x - GLOW[0]) / GLOW[2], (z - GLOW[1]) / GLOW[3]))))
    c = light(t, COIL, LIT)(c) if t > 0 else c
    for a, b, w, d in POOLS:
        q = min(1.0, 1.3 * max(0.0, 1 - math.hypot((x - a) / w, (z - b) / d)))
        c = light(POOL_T * q * q * (3 - 2 * q), LAMP, LIT, .4)(c) if q > 0 else c
    if z < SOOT[1]:
        u, v = (x - SOOT[0]) / SOOT[2], (z - SOOT[1]) / SOOT[3]
        q = max(0.0, min(1.0, 1.15 + .13 * math.cos(10 * math.atan2(v, u)) - math.hypot(u, v)))
        c = mix(c, C[2], SOOT_T * q * q * (3 - 2 * q))
    return c


def spline(pts, step=.5):
    P_ = smooth([(x, z) for x, z in pts], 12)
    out, left = [], 0.0
    for a, b in zip(P_, P_[1:]):
        l = math.dist(a, b)
        while left < l:
            out.append((a[0] + (b[0] - a[0]) * left / l, a[1] + (b[1] - a[1]) * left / l, math.atan2(b[1] - a[1], b[0] - a[0])))
            left += step
        left -= l
    return out


# From every pad one pale trail of popcorn flakes runs to the nearer tunnel mouth: a few at the pad, a wide thick band at the mouth.
# None of it lies on the cold zone's floor.
FLAKES = (hx('#FFFBC8'), hx('#FFFBC8'), hx('#FFFBD6'), hx('#FFFCE8'))   # brighter than 0.935, so Curse green reads on them
TRAILS = (((-58.2, -23.6), (-55.2, -17.4), (-49.6, -12.6), (-43.0, -12.2), (-32.5, -18.2), (-22, -19.3), (-13, -16.2), (-1, -13.8), (4.5, -10.9)), ((-3.6, -39.5), (-1.2, -31), (2.2, -24), (2.8, -17), (6.0, -10.9)),
          ((59.6, -31), (61.4, -24.6), (58.4, -18.2), (50.6, -14.8), (43, -10.6), (35.6, -13.4), (24, -14.8), (14.5, -10.9)), ((50.5, 42.0), (42.5, 43.4), (33.6, 42.0), (27.6, 36.4), (22.4, 29.6), (15.5, 23.9)),
          ((-2.4, 42.6), (8.4, 41.5), (9.4, 34), (9.2, 28), (9.4, 23.9)), ((-54.5, 43.2), (-43.6, 39.8), (-34.0, 37.8), (-23.6, 32.6), (-11, 28.2), (3.2, 23.9)))
gloss = lambda c: mix(c, F[2], .34)


def trail(i):
    """[(points in (x, z), colour)] of one trail"""
    r, a, had, out = rng(200 + i), spline(TRAILS[i], .62), [], []
    for k, (x, z, h) in enumerate(a):
        f = k / len(a)
        x, z = x + .5 * math.sin(k * .45 + i), z + .5 * math.cos(k * .37 + i)
        w = .45 + 1.6 * f ** 1.2
        for _ in range(int(1.8 + 5.2 * f + r.random())):
            d, q = r.uniform(-w, w), r.uniform(.15, .29) + r.random() ** 2 * (.08 + .24 * f)
            fx, fz, husk = x - math.sin(h) * d, z + math.cos(h) * d, r.random() < .1
            if all(math.hypot(fx - u, fz - v) > .95 * (q + o) + .05 for u, v, o in had[-60:]):   # crumbs lie apart: run together they turn into torn paper
                had.append((fx, fz, q))
                out.append((wobble(fx, fz, q * (.7 if husk else 1), r, 5 if q < .34 else 7, .2), C[1] if husk else r.choice(FLAKES)))
    return out


def marks():
    """[(points in (x, z), colour)] for the whole worktop, bottom to top"""
    r = rng(100)
    M = []
    M += [(p, lambda c: c) for p in CUTS]   # no colour here, only corners for soft() to work on
    # ---- flour round the rolling pin and pad 1, with the shapes that were cut out of it
    for x, z, q, t, ry in ((-51, -23.5, 9.5, .5, 8.5), (-50.5, -24.5, 7.6, .9, 6.6), (-41.5, -30, 6.0, .45, 5.0), (-42, -30, 4.4, .85, 3.6), (-56.5, -16, 5.2, .6, 4.0), (-46, -12.5, 3.4, .35, 2.6), (-58, -39, 4.0, .35, 3.0), (-25.5, -45, 3.6, .35, 2.4)):
        M.append((wobble(x, z, q, r, 22, .13, ry), flour(t)))
    cut = lambda p: M.append((p, W[1]))
    cut(star(-55.6, -19.4, 1.9, 5, .55, 70)), cut(heart(-52.7, -16.9, 1.6)), cut(circle(-55.4, -23.4, 1.6, 16)), cut(heart(-41.4, -31.0, 1.5))
    for x, z, a in ((-52.6, -20.6, 20), (-51.7, -19.7, 24)):   # finger lines
        M.append((leaf(x, z, 3.4, .5, 60 + a), W[1]))
    for _ in range(26):
        a, d = r.uniform(0, TAU), r.uniform(7, 15)
        x, z = -50 + d * math.cos(a), -23 + d * math.sin(a) * .95
        M.append((circle(x, z, r.uniform(.1, .3), 6), flour(1.0)))
    # ---- pad 2: spilt sugar and cocoa by the sugar cubes
    M += [(wobble(-6.4, -33.2, 2.6, r, 16, .2, 1.7), flour(.9))]
    for _ in range(26):
        a, d = r.uniform(0, TAU), r.uniform(1.5, 5.0)
        x, z = -7.5 + 1.2 * d * math.cos(a), -33.2 + .8 * d * math.sin(a)
        q = r.uniform(.12, .24)
        M.append((turn(rect(-q, -q, q, q), r.uniform(0, 90), x, z), P[0]))
    # ---- pad 3: peel and juice round the chopping board
    M += [(wobble(57.0, -23.0, 2.4, r, 14, .2, 1.5), lambda c: mix(c, CARROT[1], .4)), (wobble(43.5, -36.2, 1.8, r, 12, .2, 1.1), lambda c: mix(c, CARROT[1], .35))]
    # ---- pad 4: a tea ring, a drip line, jam
    for x, z, q in ((44.6, 44.6, 3.1), (39.4, 42.2, 2.9)):
        M += [(p, lambda c: mix(c, C[1], .42)) for p in ring(x, z, q, q - .42, 20)]
    M += [(circle(x, z, q, 9, q * .8), lambda c: mix(c, C[1], .42)) for x, z, q in ((48.6, 42.8, .5), (49.6, 42.1, .3), (47.6, 43.4, .24), (41.2, 46.8, .34))]
    M += [(wobble(50.0, 37.4, 1.7, r, 12, .22, 1.2), A[2]), (wobble(49.8, 37.3, 1.2, r, 12, .22, .8), A[1]), (circle(47.7, 38.3, .4, 8), A[2]), (circle(47.0, 37.2, .25, 7), A[2])]
    # ---- pad 5: suds and water off the sponge, running north
    M += [(wobble(3.6, 34.0, 5.4, r, 22, .17, 4.0), damp), (wobble(3.7, 33.8, 4.7, r, 22, .16, 3.3), gloss), (wobble(6.4, 28.6, 1.9, r, 14, .2, 1.4), damp), (wobble(6.4, 28.5, 1.5, r, 14, .2, 1.05), gloss), (wobble(-5.6, 38.6, 2.4, r, 14, .2, 1.5), damp), (wobble(-5.6, 38.5, 1.9, r, 14, .2, 1.1), gloss)]
    M += [(p, F[0]) for p in ring(5.8, 32.2, .9, .7, 12) + ring(7.0, 33.4, .55, .4, 10) + ring(2.6, 31.2, .6, .44, 10) + ring(-6.4, 38.4, .5, .36, 10)]
    M += [(leaf(4.6, 35.6, 3.0, .35, 12), F[0]), (leaf(2.0, 33.0, 1.7, .25, 10), F[0])]
    # ---- pad 6: brownie crumbs
    for _ in range(26):
        a, d = r.uniform(0, TAU), abs(r.gauss(0, 1)) * 2.6 + 3.6
        M.append((wobble(-40.5 + d * 1.25 * math.cos(a), 46.6 + d * .7 * math.sin(a), r.uniform(.12, .36), r, 6, .3), C[1] if r.random() < .6 else C[0]))
    # ---- the open middle: milk from the carton with a splash of drops, a coupon, crumbs from the loaf
    M += [(wobble(-24.0, -19.8, 3.6, r, 20, .16, 2.3), P[3]), (wobble(-24.0, -19.9, 3.25, r, 20, .14, 1.95), P[0]), (leaf(-25.2, -20.6, 2.6, .5, 8), F[0])]
    M += [(circle(x, z, q, 10, q * .8), P[0]) for x, z, q in ((-19.3, -18.6, .7), (-18.0, -20.0, .38), (-28.6, -18.4, .55), (-29.7, -20.4, .3), (-26.5, -16.6, .34))]
    tan = hx('#B49072')   # D[2] on the floor sits on the colour guard's limit and may turn pink
    for cx, cz, k, sp, cs in ((-30, 13.0, 14, 3.4, (D[1], tan)), (-28, 33.5, 12, 3.2, (D[1], tan)), (-49, 11.4, 9, 2.6, (D[1], tan, C[1]))):
        for _ in range(k):
            x, z = cx + r.gauss(0, sp * .5), cz + r.gauss(0, sp * .4)
            M.append((wobble(x, z, r.uniform(.13, .42), r, 6, .28), r.choice(cs)))
    # ---- the trails to the tunnel
    for i in range(len(TRAILS)):
        M += trail(i)
    # a coupon (picture of a fruit, scissors line) and a shopping stamp
    f = lambda p: turn(p, 24, 47.6, 24.6)
    M += [(f(rect(-3.1, -1.9, 3.1, 1.9)), P[1]), (f(rect(-2.8, -1.6, 2.8, 1.6)), B[0]), (f(circle(-1.2, 0, 1.2, 14)), E[0])] + [(f([(x - 1.2, -y) for x, y in p]), c) for p, c in at(fruit(), 0, 0, .8)] + [(f(rect(.6 + .0, -1.0 + .75 * i, 2.4 - .4 * (i % 2), -.65 + .75 * i)), B[2]) for i in range(3)]
    # a corner of the popcorn bag, blown over to pad 2: stripes, the round picture, a torn edge
    f = lambda p: turn(p, -28, -.5, -38.2)
    torn = [(-3.4, -2.2), (2.6, -2.2), (3.1, -1.5), (2.5, -.9), (3.3, -.2), (2.7, .5), (3.4, 1.2), (2.6, 2.1), (1.5, 1.6), (.6, 2.3), (-.5, 1.7), (-1.5, 2.4), (-2.5, 1.8), (-3.4, 2.2)]
    M += [(f([(x * 1.05, y * 1.07) for x, y in torn]), W[2]), (f(torn), E[1])] + [(f(rect(a, -2.15, a + .95, 1.65)), A[1]) for a in (-3.3, -1.3, .7)]
    M += [(f(circle(-.4, -.3, 1.45, 18)), B[2]), (f(circle(-.4, -.3, 1.22, 18)), B[1])] + [(f([(x - .4, -y - .3) for x, y in p]), c) for p, c in at(popcorn(), 0, 0, .68)]
    for _ in range(9):
        M.append((wobble(r.gauss(.5, 2.4), r.gauss(-36.6, 1.7), r.uniform(.12, .36), r, 6, .28), r.choice((P[1], P[2], D[1]))))
    # ---- the open strip in the east: a mug stood here, a knot, knife scratches
    for x, z, a, b, n, k in ((44.7, 5.2, 118, 262, 7, .24), (43.4, 6.2, -58, 72, 7, .42), (43.4, 6.2, 90, 182, 5, .42), (43.4, 6.2, 198, 262, 4, .42)):
        # set down twice, worn into pieces with thin ends: one open ring is a letter
        rim = lambda q, t: (x + q * math.cos(math.radians(a + (b - a) * t / n)), z + q * math.sin(math.radians(a + (b - a) * t / n)))
        M.append(([rim(3.4, t) for t in range(n + 1)] + [rim(3.4 - .36 * math.sin(math.pi * t / n) ** .6, t) for t in range(n - 1, 0, -1)], lambda c, k=k: mix(c, C[1], k)))
    M += [(circle(47.5, 9.9, .32, 8, .26), lambda c: mix(c, C[1], .42)), (circle(39.2, 4.4, .2, 7), lambda c: mix(c, C[1], .42))]
    M += [(circle(58.6, 5.6, 1.9, 12, 1.05), lambda c: mix(c, W[2], .5)), (circle(58.6, 5.6, 1.25, 10, .62), lambda c: mix(c, W[0], .12)), (circle(58.7, 5.6, .6, 8, .3), W[2])]
    M += [(leaf(x, z, l, .15, a, 2), lambda c: mix(c, W[0], .42)) for x, z, l, a in ((41.6, 14.2, 4.6, 24), (42.6, 13.0, 2.6, 30), (47.6, 2.4, 3.4, -38), (57.2, 11.6, 5.0, 12), (60.2, 13.0, 2.2, 70))]
    return M


def under(x, z):
    """is this spot under a piece of cover?"""
    for c in COVER:
        a, u, v = math.radians(c['yaw']), x - c['cx'], z - c['cz']
        if c['y0'] < 1 and abs(u * math.cos(a) - v * math.sin(a)) < c['sx'] / 2 and abs(u * math.sin(a) + v * math.cos(a)) < c['sz'] / 2:
            return True
    return False


def planks(x0, z0, x1, z1):
    """staves 10 wide running east to west, each its own tone, with grain, and two dowels in each end"""
    r, r2 = rng(7), rng(8)
    out = []
    for j in range(10):
        za, zb = -50 + 10 * j, -40 + 10 * j
        x = -65 - r.uniform(0, 30)
        while x < 65:
            l = r.uniform(30, 48)
            t = r.choice((-.1, .0, .1, .2, .3))   # around the walnut base: Curse green and Danger stay readable
            c = mix(W[1], W[2], t) if t > 0 else mix(W[1], W[0], -t)
            g = [(rect(x, za, x + l, zb), c)]
            for _ in range(int(l / 5)):
                gx, gz, gl, d = x + r.uniform(4, l - 4), za + r.uniform(1.2, 8.8), r.uniform(5, 13), r.choice((mix(c, W[3], .22), mix(c, W[0], .3), mix(c, W[2], .4)))
                g.append((leaf(gx, gz, min(gl, 2 * min(gx - x, x + l - gx)), r.uniform(.16, .42), r.uniform(-1.5, 1.5), 4), d))
            if r.random() < .4:   # a knot
                kx, kz = x + l * r.uniform(.3, .7), za + r.uniform(3, 7)
                g += [(circle(kx, kz, 1.7, 12, .95), mix(c, W[2], .5)), (circle(kx, kz, 1.1, 10, .55), c), (circle(kx, kz, .6, 8, .3), W[2])]
            for v in r2.sample((.9, 2.6, 4.2, 6.1, 7.5, 9.1), r2.choice((1, 1, 2))):   # long veins
                g.append((leaf(x + l * r2.uniform(.3, .7), za + v + r2.uniform(-.25, .25), l * r2.uniform(.4, .55), r2.uniform(.24, .36), r2.uniform(-.6, .6), 4), mix(c, W[3], .32)))
            for u in (x + 1.15, x + l - 1.15):
                for v in (za + 2.3, zb - 2.3):
                    if not under(u, v):
                        g.append((circle(u, v, .42, 10), mix(c, W[0], .3)))   # a paler plug: dark ones read as stains
            g += [(rect(x - .09, za, x + .09, zb), W[3])]
            out += [(clip(p, x0, z0, x1, z1), k) for p, k in g]
            x += l
        out.append((clip(rect(-65, za - .09, 65, za + .09), x0, z0, x1, z1), W[3]))
    return [(p, c) for p, c in out if len(p) > 2 and abs(area2(p)) > .002]


OWN = {c for _, c in marks() if not callable(c)} - set(W)   # crumbs, milk, paper: marks with a colour of their own take no shade and no glow


def floor_piece(x0, z0, x1, z1):
    def build():
        P_ = [(rect(x0, z0, x1, z1), W[1])] + planks(x0, z0, x1, z1) + [(q, c) for q, c in ((clip(p, x0, z0, x1, z1), c) for p, c in marks()) if len(q) > 2 and abs(area2(q)) > .002]
        L = [((x, -z0), (x, -z1)) for x in frange(x0, x1, 6.5)] + [((x0, -z), (x1, -z)) for z in frange(z0, z1, 5.0)]
        return Mesh().sheet([(neg(p), c) for p, c in P_], (0, FY, 0), (1, 0, 0), (0, 0, -1), L, shade=soft).thicken((0, 1, 0))
    return build


def frange(a, b, s):
    n = max(1, round((b - a) / s))
    return [a + (b - a) * i / n for i in range(1, n)]


LAMP_ON = ((1.12, 0, .02), (.94, .5, .06), (.8, .8, .11), (.69, .92, .165), (.58, .97, .22))   # share of the way out from the plate's middle, how far the enamel turns to lamp light, how bright


def cavity_floor():
    """the microwave's own floor: dark enamel, spills, scorch at the blown end"""
    x0, x1, z0, z1 = CAV
    r = rng(23)
    c = G[2]
    P_ = [(rect(x0, z0, x1, z1), c), (rrect(x0 + .8, z0 + .8, x1 - .8, z1 - .8, 2, 4), G[1]), (rrect(x0 + 1.05, z0 + 1.05, x1 - 1.05, z1 - 1.05, 1.9, 4), c)]
    P_ += [(circle(PLATE['cx'], PLATE['cz'], 14.0, 36), G[1]), (circle(PLATE['cx'], PLATE['cz'], 13.6, 36), c)]
    own = len(P_)
    P_ += [(clip(circle(PLATE['cx'], PLATE['cz'], 25 * k, 40, 21 * k), x0, z0, x1, z1), lambda c: c) for k, _, _ in LAMP_ON]   # corners for the lamp's light
    for x, z, a, l in ((-3.6, -5.2, 40, 4.6), (21.4, -5.4, -42, 4.6), (-3.4, 18.6, -42, 4.8), (21.6, 18.4, 44, 4.8)):   # and shines on it
        P_ += [(leaf(x, z, l, .5, -a), mix(D[1], C[0], .4)), (leaf(x + (.8 if x < 9 else -.8), z + (.7 if z < 6 else -.7), l * .6, .3, -a), mix(D[1], C[0], .4))]
    for _ in range(12):
        x, z = r.uniform(x0 + 1, x1 - 1), r.choice((r.uniform(z0 + 1, z0 + 4), r.uniform(z1 - 4, z1 - 1)))
        P_.append((wobble(x, z, r.uniform(.2, .8), r, 9, .3), r.choice((A[2], D[2], CARROT[2]))))
    P_.append(([(x0, z0)] + [(x0 + (x1 - x0) * i / 12, z0 + (2.4 if i % 2 else .9)) for i in range(1, 12)] + [(x1, z0)], C[2]))
    enamel = {k for _, k in P_[:own]}

    def lamp(p, k):
        """a warm brown light round the plate that dies away toward the walls; spills keep their own colour"""
        q = math.hypot((p[0] - PLATE['cx']) / 25, (-p[1] - PLATE['cz']) / 21)
        if k not in enamel and k != C[2] or q >= LAMP_ON[0][0]:
            return k
        for (a, t0, c0), (b, t1, c1) in zip(LAMP_ON, LAMP_ON[1:]):
            if q >= b:
                f = (a - q) / (a - b)
                return light(t0 + (t1 - t0) * f, LAMP, c0 + (c1 - c0) * f, .4)(k)
        return light(t1, LAMP, c1, .4)(k)
    L = [((x, -z0), (x, -z1)) for x in frange(x0, x1, 5)] + [((x0, -z), (x1, -z)) for z in frange(z0, z1, 5)]
    return Mesh().sheet([(neg(p), k) for p, k in P_], (0, FY, 0), (1, 0, 0), (0, 0, -1), L, shade=lamp).thicken((0, 1, 0))


def plate():
    """One mesh, middle on the axis, so #244 turns this one part. Twelve petals, an off-centre smear and crumbs show that it turns."""
    q = PLATE['r']
    n = 60
    r = rng(9)
    m = Mesh()
    y = PLATE['y']
    m.lathe([(q, .04), (q, y + .02), (q - .06, y + .035)], R[2], n)
    b1 = mix(B[1], B[2], .45)
    P_ = [(circle(0, 0, q - .06, n), R[1]), (circle(0, 0, q - .16, n), R[0]), (circle(0, 0, q - .85, n), B[3]), (circle(0, 0, q - 1.1, n), B[2])]
    for k in range(12):
        P_.append((leaf(*turn([(8.0, 0)], 30 * k)[0], 6.0, 2.9, 30 * k, 6), b1 if k % 2 else B[3]))
    P_ += [(p, B[3]) for p in ring(0, 0, 4.7, 4.3, 28)] + [(circle(0, 0, 4.3, 28), b1), (circle(0, 0, 3.4, 24), B[3])]
    for k in range(5):   # a pinwheel: five curved blades
        P_.append((leaf(*turn([(1.75, 0)], 72 * k)[0], 2.6, 1.25, 72 * k + 34, 5), B[1] if k == 0 else b1))
    P_ += [(circle(0, 0, .6, 12), B[1])]
    for k in range(4):   # arrows on the rim: which way it turns (clockwise from above)
        a = 90 * k + 20
        for d in (0, 5.5):
            t = [turn([(q - .55 + o, 0)], a + d + e)[0] for o, e in ((-.3, 0), (0, 2.0), (.3, 0), (.3, 1.6), (0, 3.6), (-.3, 1.6))]
            P_.append((t, R[1]))
    P_ += [(wobble(5.6, -6.6, 1.9, r, 14, .2, 1.2), A[2]), (wobble(5.5, -6.6, 1.4, r, 12, .2, .85), A[1]), (leaf(3.1, -8.4, 3.2, .7, 38), A[2])]
    for _ in range(16):
        a, d = r.gauss(2.4, .45), r.uniform(4, 10)
        P_.append((wobble(d * math.cos(a), d * math.sin(a), r.uniform(.15, .42), r, 6, .3), r.choice((D[1], D[2], D[0]))))
    L = [(turn([(4.0, 0)], 30 * k + 15)[0], turn([(q, 0)], 30 * k + 15)[0]) for k in range(12)]
    m.sheet([(neg(p), c) for p, c in P_], (0, y + .035, 0), (1, 0, 0), (0, 0, -1), L)
    return m


CLOTH = (-49.97, 33.5, 3)   # middle and turn of the cloth


def cloth():
    """gingham, 26 x 27, a ground mark by pad 6. Local axes, middle at 0, 0."""
    w, l = 13.0, 13.5
    r = rng(15)
    edge = [(-w + 26 * i / 13, -l + .16 * math.sin(i * 2.1)) for i in range(14)] + [(w + .16 * math.sin(i * 1.7), -l + 27 * i / 13) for i in range(1, 14)]
    edge += [(w - 26 * i / 13, l + .16 * math.sin(i * 1.9 + 1)) for i in range(1, 14)] + [(-w + .16 * math.sin(i * 2.3), l - 27 * i / 13) for i in range(1, 13)]
    pale, mid, dark = mix(B[2], B[1], .2), mix(B[2], B[3], .5), B[3]
    P_ = [(edge, pale)]
    k = 2.17
    for i in range(6):
        P_.append((rect(-w + k * (2 * i) + k * .5, -l - 1, -w + k * (2 * i + 1) + k * .5, l + 1), mid))
    for j in range(6):
        P_.append((rect(-w - 1, -l + 2.25 * (2 * j) + 1.1, w + 1, -l + 2.25 * (2 * j + 1) + 1.1), lambda c, a=pale, m_=mid, d=dark: m_ if c == a else d))
    for i in range(12):   # fine woven lines
        P_.append((rect(-w + k * i + k * .5 - .07, -l - 1, -w + k * i + k * .5 + .07, l + 1), mix(B[2], B[1], .7)))
    for j in range(12):
        P_.append((rect(-w - 1, -l + 2.25 * j + 1.03, w + 1, -l + 2.25 * j + 1.17), mix(B[2], B[1], .7)))
    for a, b, wd in (((-9, -13), (-7.4, 13), 1.1), ((3.2, -13), (4.6, 13), .9), ((-13, 3.4), (13, 1.6), 1.0), ((9.6, -13), (12, 2), .7)):   # iron folds
        P_.append((stroke([a, b], wd)[0], darker_(.1)))
        P_.append((stroke([(a[0] - wd * .7, a[1]), (b[0] - wd * .7, b[1])], wd * .4)[0], lambda c: mix(c, B[1], .5)))
    for _ in range(9):   # crumbs from the loaf
        P_.append((wobble(r.gauss(-1.5, 4.2), r.gauss(8.0, 2.0), r.uniform(.12, .34), r, 6, .28), r.choice((D[1], D[0], D[2]))))
    f = lambda p: turn([(x - CLOTH[0], z - CLOTH[1]) for x, z in p], -CLOTH[2])   # pad 6's trail starts on the cloth
    P_ += [(q, c) for q, c in ((f(p), c) for p, c in trail(5)) if all(abs(x) < w - .1 and abs(z) < l - .1 for x, z in q)]
    m = Mesh()
    L = [((x, -14), (x, 14)) for x in frange(-13, 13, 6.5)] + [((-14, z), (14, z)) for z in frange(-13.5, 13.5, 6.75)]
    m.sheet([(neg(p), c) for p, c in P_], (0, MY, 0), (1, 0, 0), (0, 0, -1), L)
    e = [(x, .0, z) for x, z in edge]
    n = len(e)
    m.add([(x, .03, z) for x, _, z in e] + [(x, MY, z) for x, _, z in e], [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)], B[1])
    return m


def darker_(t):
    return lambda c: tuple(x * (1 - t) for x in c)


def cold_line():
    """the raspberry edge of the fridge's cold zone: three bars with chevrons pointing out of the fridge. World axes."""
    a, b, z0, z1 = X0, FR['blast'][1], FR['blast'][2], FR['blast'][3]
    w = .35
    P_ = [([(a, z0 - w), (b + w, z0 - w), (b + w, z1 + w), (a, z1 + w), (a, z1 - w), (b - w, z1 - w), (b - w, z0 + w), (a, z0 + w)], R[1])]
    P_ += [(rect(a, z0 - .27, b + .27, z0 + .27), R[0]), (rect(a, z1 - .27, b + .27, z1 + .27), R[0]), (rect(b - .27, z0, b + .27, z1), R[0])]
    m = Mesh().sheet([(neg(p), c) for p, c in P_], (0, MY, 0), (1, 0, 0), (0, 0, -1), [((x, 1), (x, -19)) for x in (-60, -55, -50)])
    for x in (-63.4, -59.7):   # clear of the cookies
        q = [([(x + d - .8, 9 - 2.2), (x + d, 9 - 2.2), (x + d + 1.5, 9), (x + d, 9 + 2.2), (x + d - .8, 9 + 2.2), (x + d + .7, 9)], R[0] if d == 0 else R[0]) for d in (0, 1.85)]
        for p, c in q:
            m.sheet([(neg(p), c)], (0, MY, 0), (1, 0, 0), (0, 0, -1))
    return m.thicken((0, 1, 0))


# ---- loose bits (local, foot at y 0, at most 2.2 high) ----------------------------------------------------------------------
def popped(seed, s):
    return lambda: kernel(seed, s)


def clump():
    return heap([(-1.5, .9, .3, 1.0, (-.6, .8, .5)), (1.25, .85, 1.0, .98, (.5, .6, .8)), (.5, .8, -1.55, .92, (.3, .9, -.7))], 2, 2)


def seeds():
    """unpopped kernels: a drop each, golden, with the pale tip where it sat on the cob"""
    m = Mesh()
    k = 7
    st = ((-.56, .05), (-.36, .16), (-.2, .26), (.12, .38), (.34, .33), (.46, .16))   # from the pointed tip, a third of the length, to the round crown
    # set by hand: at all four places they keep clear of the bots' paths, the plate and the toaster
    for i, (x0, z0, g, s) in enumerate(((.27, -1.08, 4.82, 1.22), (-1.5, -1.23, 4.02, 1.1), (1.3, -.49, 1.41, 1.16), (.14, .58, 5.34, 1.08), (-1.45, .29, 2.1, 1.2), (-2.62, -.55, .09, 1.12))):
        c, q = math.cos(g), math.sin(g)
        tone = mix(D[1], D[2], (0, .4, .2, .1, .35, .25)[i])
        put = lambda x, y, z: (x0 + s * (c * x - q * z), .3 + s * y, z0 + s * (q * x + c * z))
        t = Mesh().loft([[put(x, .74 * w * math.sin(TAU * j / k), w * math.cos(TAU * j / k)) for j in range(k)] for x, w in st],
                        [P[1], P[1], mix(tone, D[0], .35), tone, mix(tone, D[2], .4)], 2, (P[1], mix(tone, D[2], .4)))
        m.join(t.flip() if t.volume() < 0 else t)
        if i in (1, 4):   # the hull split: the white inside swells out of a long crack
            for q_, c_, up in (((.37, .075, .15), D[3], .215), ((.31, .11, .1), P[0], .225)):
                m.ball((0, 0, 0), 1, c_, 1, scale=q_, smooth=2, xf=lambda p: put(p[0] + .13, p[1] + up - .3 * p[0] ** 2, p[2] + .03 + .25 * p[0] ** 2))
    m.V = [(x, max(0.0, y), z) for x, y, z in m.V]
    return m


def cap():
    """a bottle cap with a star"""
    m = Mesh()
    n = 24
    rings = [[((q + (.09 if i % 2 else -.05) * w) * math.cos(TAU * i / n), y, -(q + (.09 if i % 2 else -.05) * w) * math.sin(TAU * i / n)) for i in range(n)] for q, y, w in ((1.45, 0, 1), (1.4, .45, 1), (1.2, .72, 0))]
    m.loft(rings, [B[2], B[0]], True)
    m.sheet([(circle(0, 0, 1.2, n), B[1]), (circle(0, 0, .95, 16), E[0]), (star(0, 0, .7, 5, .5), B[1])], (0, .72, 0), (1, 0, 0), (0, 0, -1))
    return m


def button_():
    m = Mesh()
    m.lathe([(1.25, 0), (1.35, .15), (1.35, .35), (1.15, .5), (.95, .38)], None, 18, cols=[A[2], A[1], A[0], A[2]])
    m.sheet([(circle(0, 0, .95, 18), A[1])] + [(circle(x, z, .19, 7), A[3]) for x in (-.35, .35) for z in (-.35, .35)], (0, .38, 0), (1, 0, 0), (0, 0, -1))
    return m


SEAM = dict(star=(.3, 1), heart=(.2, 1))   # which way the lapped side looks


def soften(o, k=.3):
    """every corner of an outline turned into a small curve"""
    out = []
    for i, b in enumerate(o):
        a, c = o[i - 1], o[(i + 1) % len(o)]
        p, q = (tuple(b[j] + (e[j] - b[j]) * k for j in (0, 1)) for e in (a, c))
        out += [p, tuple((p[j] + q[j] + 2 * b[j]) / 4 for j in (0, 1)), q]
    return out


def cutter(kind):
    """a steel cookie cutter: a thin band 1.5 high round a star or a heart, its upper edge rolled over, its two ends lapped and spot welded"""
    def f():
        m = Mesh()
        o = soften(star(0, 0, 2.62, 5, .56), .2) if kind == 'star' else heart(0, -.2, 2.3, 26)
        o = o if area2(o) > 0 else o[::-1]
        w = lambda d, y: [(x, y, -z) for x, z in (inset(o, d) if d else o)]
        m.loft([w(.02, 0), w(0, .12), w(0, 1.1), w(-.15, 1.2), w(-.15, 1.4), w(-.02, 1.5), w(.11, 1.42), w(.12, 0)], [S[0], S[1], S[3], S[1], S[0], S[0], S[2]], True)
        n = len(o)
        i = max(range(n), key=lambda i: math.dist(o[i], o[(i + 1) % n]) + (.6 if (o[i][0] + o[(i + 1) % n][0]) * SEAM[kind][0] + (o[i][1] + o[(i + 1) % n][1]) * SEAM[kind][1] > 1.4 else 0))
        a, b = o[i], o[(i + 1) % n]
        l = math.dist(a, b)
        t, nn = ((b[0] - a[0]) / l, (b[1] - a[1]) / l), ((b[1] - a[1]) / l, -(b[0] - a[0]) / l)
        q = lambda u, v, h=0.0: (a[0] + t[0] * (l / 2 + u) + nn[0] * h, v, -(a[1] + t[1] * (l / 2 + u) + nn[1] * h))
        e = min(.42, l * .36)
        steps(m, q, [(-e, .06), (e, .06), (e, 1.08), (-e, 1.08)], [(0, 0), (0, .05), (.04, .09)], [S[3], S[0]], mix(S[0], S[1], .4), [(circle(x, y, .15, 10), S[3]) for x, y in ((0, .33), (0, .8))])
        return m
    return f


def teaspoon():
    """15 long, along x: an egg-shaped bowl, a neck, a handle that widens to a rounded end with a pressed leaf on it"""
    m = Mesh()
    mid = lambda x: .2 + .44 * math.sin(min(1, max(0, (x + 7.6) / 10.8)) * math.pi)
    st = [(-7.62, .12, .07), (-7.5, .42, .12), (-7.1, .62, .15), (-6.4, .68, .16), (-5.4, .56, .17), (-4.0, .38, .18), (-2.0, .28, .19), (.4, .26, .2), (2.0, .3, .2), (2.95, .52, .16)]
    rings = [[(x, mid(x) - h, w * .6), (x, mid(x), w), (x, mid(x) + h, w * .72), (x, mid(x) + h * 1.1, 0), (x, mid(x) + h, -w * .72), (x, mid(x), -w), (x, mid(x) - h, -w * .6)] for x, w, h in st]
    t = Mesh().loft(rings, [[S[2], S[1], S[0], S[0], S[1], S[2], S[3]]] * (len(st) - 1), True, (S[1], S[1]))
    m.join(t.flip() if t.volume() < 0 else t)
    f = lambda u, v, h=0.0: (u, mid(u) + .165 + h, -v)
    steps(m, f, leaf(-6.2, 0, 1.9, .6, 0, 5), [(0, -.03), (.04, .075)], [S[3]], S[1], [(leaf(-6.2, 0, 1.5, .12, 0, 3), S[3])])
    n = 24
    egg = lambda k, y: [(5.2 + 2.4 * k * math.cos(a), y, -1.6 * k * math.sin(a) * (1 - .16 * math.cos(a))) for a in (TAU * i / n for i in range(n))]
    m.loft([egg(.3, 0), egg(.62, .1), egg(.88, .38), egg(1.0, .7), egg(1.0, .76), egg(.94, .76), egg(.82, .5), egg(.55, .22), egg(.2, .12)], [S[3], S[2], S[1], S[0], S[0], S[2], S[1], mix(S[1], S[0], .5)], True)
    m.sheet([([(x, -z) for x, _, z in egg(.2, 0)], S[0])], (0, .12, 0), (1, 0, 0), (0, 0, -1))
    m.sheet([([(x, z) for x, _, z in egg(.3, 0)], S[3])], (0, 0, 0), (1, 0, 0), (0, 0, 1))
    return m


def fork():
    """17 long, along x: a handle with a pressed leaf that bows up to the neck, a dished head, four tines whose tips curve up"""
    m = Mesh()

    def mid(x):
        if x < 1.2:
            return .27 + .45 * (.5 - .5 * math.cos(math.pi * min(1, max(0, (x + 7.8) / 9))))
        return .27 + .45 * (.5 + .5 * math.cos(math.pi * min(1, (x - 1.2) / 4))) + .34 * max(0, (x - 5.6) / 3.1) ** 1.7
    bar = lambda x, z, w, h: [(x, mid(x) + k * h, z + sg * max(w * .5, w - c)) for k, sg, c in ((-1, 1, .07), (.4, 1, 0), (1, 1, .11), (1, -1, .11), (.4, -1, 0), (-1, -1, .07))]
    cols = [S[3], S[0], S[1], S[0], S[3], S[3]]

    def part(st, z=0.0):
        t = Mesh().loft([bar(x, z, w, h) for x, w, h in st], [cols] * (len(st) - 1), True, (S[1], S[1]))
        m.join(t.flip() if t.volume() < 0 else t)
    part(((-8.5, .28, .1), (-8.2, .6, .15), (-7.4, .76, .17), (-5.6, .62, .17), (-3.2, .42, .18), (-.6, .36, .2), (1.2, .4, .2), (2.0, .72, .18), (2.8, 1.32, .17), (3.6, 1.6, .17), (4.5, 1.6, .17)))
    for z in (-1.32, -.44, .44, 1.32):
        part(((4.4, .27, .16), (5.8, .27, .16), (7.0, .25, .15), (8.0, .2, .12), (8.75, .06, .05)), z)
    f = lambda u, v, h=0.0: (u, mid(u) + .172 + h, -v)
    steps(m, f, leaf(-6.7, 0, 2.2, .74, 0, 5), [(0, -.03), (.05, .07)], [S[3]], S[1], [(leaf(-6.7, 0, 1.7, .13, 0, 3), S[3])])
    return m


def dough():
    """a rolled scrap of dough with one hole for each cutter, a star and a smaller, turned heart, and a cut star left lying on it. The rim stays
    whole and the holes stay small in it: with a bite, finger marks or wide holes it turns into a letter or a paw"""
    m = Mesh()
    r = rng(18)
    ccw = lambda q: q if area2(q) > 0 else q[::-1]
    f = lambda u, v, h=0.0: (u, h, -v)
    o = soften(ccw(wobble(0, 0, 2.6, r, 14, .13, 1.9)), .3)
    holes = [(ccw(soften(star(1.15, .25, q, 5, .5, 40), .12)), ccw(turn(heart(0, 0, w, 18), 25, -1.3, -.45))) for q, w in ((.94, .66), (1.04, .75))]   # below, and at the rounded upper edge
    steps(m, f, o, [(.1, 0), (0, .12), (.04, .32), (.22, .42)], [D[2], D[1], D[0]], D[0], [(q, None) for q in holes[1]] + [(wobble(1.5, -1.05, .62, r, 10, .2, .28), mix(D[0], P[1], .6)), (wobble(-.55, 1.0, .9, r, 9, .2, .6), mix(D[0], P[1], .5))])
    for a, b in zip(*holes):
        m.loft([[f(*p, h) for p in q] for q, h in ((b, .42), (a, .35), (a, 0))], [D[0], mix(D[1], D[2], .35)], True)
    steps(m, lambda u, v, h=0.0: (u, .42 + h + .05 * (v - .9), -v), ccw(soften(star(-.6, .98, .8, 5, .5, 8), .12)), [(.05, -.02), (0, .1), (.02, .2), (.12, .27)], [D[3], D[2], D[0]], mix(D[0], P[1], .25))
    return m


def bubbles():
    m = Mesh()
    for x, z, q in ((0, 0, .85), (1.05, .45, .62), (-.85, .6, .58), (.2, -.95, .52), (1.35, -.45, .42), (-.95, -.45, .4), (.25, 1.0, .46), (1.95, .3, .3), (-1.6, .15, .28), (1.0, 1.25, .26)):
        foam(m, [(x, q * .55, z, q)], .0)
    m.V = [(x, max(0, y), z) for x, y, z in m.V]
    return m


def cookie_bits():
    """a cookie broken in two: a baked rim, chips that stand out of the top, a ragged pale break"""
    m = Mesh()
    r = rng(29)
    f = lambda u, v, h=0.0: (u, h, -v)
    for (x, z, a), arc in (((-.5, 0, 10), (100, 262)), ((1.0, .35, -14), (-78, 80))):
        o = [(2.1 * math.cos(math.radians(t)), 2.1 * math.sin(math.radians(t))) for t in [arc[0] + (arc[1] - arc[0]) * i / 15 for i in range(16)]]
        p, q = o[-1], o[0]
        n = 5
        brk = [(p[0] + (q[0] - p[0]) * i / n + (.16 if i % 2 else -.1) + r.uniform(-.06, .06) + (.12 if arc[0] == 100 else .2) * math.sin(math.pi * i / n), p[1] + (q[1] - p[1]) * i / n) for i in range(1, n)]
        o = turn([(u, -v) for u, v in o + brk], -a, x, -z)
        rag = [k < 15 for k in range(len(o))]   # True: the baked rim, False: the break
        if area2(o) < 0:
            o, rag = o[::-1], [rag[(len(o) - 2 - k) % len(o)] for k in range(len(o))]
        pick = lambda c, b: [c if k else b for k in rag]
        crack = [turn([(u, -v) for u, v in leaf(*c, 3)], -a, x, -z) for c in (((-1.1, .1, 1.1, .1, 70),) if arc[0] == 100 else ((1.15, -.1, 1.2, .1, 110),))]
        cx, cy = (sum(p[k] for p in o) / len(o) for k in (0, 1))
        in_ = lambda d: [(cx + (u - cx) * d, cy + (v - cy) * d) for u, v in o]   # toward the middle: moving the ragged side in would cross it
        m.loft([[f(u, v, h) for u, v in in_(d)] for d, h in ((.92, 0), (1, .14), (.97, .5), (.85, .68))], [pick(D[3], D[1]), pick(D[2], D[0]), pick(mix(D[1], D[2], .4), D[0])], True)
        m.wrap([(in_(.85), D[1])] + [(c, D[2]) for c in crack], lambda u, v: f(u, v, .68))
        for dx, dz, s_ in (((-1.35, .7, 1), (-1.0, -.75, .85), (-.55, .15, .7)) if arc[0] == 100 else ((1.05, .85, 1), (1.35, -.4, .8), (.6, .05, .75))):
            u, v = turn([(dx, -dz)], -a, x, -z)[0]
            q_ = .33 * s_   # a drop of chocolate, sunk into the top and tipped
            m.lathe([(q_, -.15), (q_ * .8, .14), (q_ * .25, .31), (.01, .33)], None, 8, cols=[mix(C[2], C[1], .3), C[1], mix(C[0], C[1], .45)], a0=dx, xf=lambda p, t=(16 * s_, 40 * dz, -14 if dx > 0 else 12): (lambda q: (q[0] + u, q[1] + .68, q[2] - v))(rot(p, *t)))
    return m


def carrot_bits():
    m = Mesh()
    for x, z, a in ((0, 0, 0), (2.4, 1.1, 0)):
        slice_(m, x, 0, z, 1.15, .4)
    sprig(m, -2.4, .02, 1.0, 40, .85)
    return m


def tea_bag():
    m = Mesh()
    m.slab([(-1.5, -1.2), (1.5, -1.2), (1.5, .9), (.9, 1.5), (-.9, 1.5), (-1.5, .9)], 0, .5, D[2], D[3], .2, D[1], polys=[(rect(-1.1, -.9, 1.1, .7), mix(D[2], C[0], .4))])
    m.tube(smooth([(0, .4, 1.4), (1.2, .1, 2.6), (3.0, .1, 2.2), (4.2, .1, 3.2)], 3), .08, E[0], 4)
    m.slab(turn(rect(-.8, -.7, .8, .7), 20, 4.8, 3.6), 0, .1, T[1], T[2], polys=[(turn(p, 20, 4.8, 3.6, .5), c) for p, c in [([(x, -y) for x, y in q], c) for q, c in leaf_pair(E[0], E[0])]])
    return m


CX0, CX1, CZ0, CZ1 = CAV
PARTS = dict(FloorNW=floor_piece(X0, Z0, CX0, 0), FloorSW=floor_piece(X0, 0, CX0, Z1), FloorE=floor_piece(CX1, Z0, X1, Z1), FloorN=floor_piece(CX0, Z0, CX1, CZ0), FloorS=floor_piece(CX0, CZ1, CX1, Z1), CavityFloor=cavity_floor, Plate=plate, Cloth=cloth, ColdLine=cold_line,
             PopcornA=popped(0, .93), PopcornB=popped(1, 1.02), PopcornC=popped(2, .95), PopcornClump=clump, Kernels=seeds, BottleCap=cap, Button=button_, CutterStar=cutter('star'), CutterHeart=cutter('heart'),
             Teaspoon=teaspoon, Fork=fork, Dough=dough, Bubbles=bubbles, CookieBits=cookie_bits, CarrotBits=carrot_bits, TeaBag=tea_bag)
