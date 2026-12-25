"""Original little pictures for packets, tins, buttons and drawings: lists of (points, colour) for the flat painter.
No words, digits or logos anywhere. Colours are the ramps of plan/palette.py."""
import math, os, sys
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), 'plan'))
from palette import RAMPS  # noqa: E402
from kit_lib import circle, drop, hx, leaf, mix, rect, ring, rrect, star, stroke, turn  # noqa: E402

_R = {k.split(' (')[0]: [hx(h) for h in v] for k, v in RAMPS.items()}
# Eight ramp steps come closer than 70 to HUD yellow or Raspberry once the sun, the grade or painted shade is on them (check_kit.py
# computes it). The kit uses the nearest colour that stays clear in every light: 1 to 11 of 255 away from the plan.
_SAFE = {'Walnut': (0, '#BC8E71'), 'Apricot': (0, '#FFD5A8', '#EBA886', '#CE8B71'), 'Bread': (1, '#D1A680', '#AE7F62'), 'Enamel': (2, '#D8CAB3')}
for _k, (_i, *_v) in _SAFE.items():
    _R[_k][_i:_i + len(_v)] = [hx(h) for h in _v]
CARROT = [hx(h) for h in ('#C47E28', '#B86B1F', '#8F4F1A')]   # the most orange tones that stay 70 from HUD yellow and Danger in every light
W, T, E, R, S, B, A, D, P, C, F, G = (_R[k] for k in ('Walnut', 'Teal tile', 'Enamel', 'Raspberry', 'Steel', 'Blueberry', 'Apricot', 'Bread',
                                                    'Popcorn', 'Cocoa', 'Frost', 'Dark glass'))


def lite(c, t=.35):
    """One step lighter, for chips and shine. Apricot and carrot go to the ramp's own light tone: mixed with white they turn into raspberry's pink."""
    for r in (A, CARROT):
        if c in r:
            return A[0] if r is A or c == CARROT[0] else CARROT[0]
    return mix(c, (1, 1, 1), t)


def lighter(t):
    return lambda c: None if c is None else mix(c, (1, 1, 1), t)


def darker(t):
    return lambda c: None if c is None else tuple(x * (1 - t) for x in c)


def at(polys, x=0.0, y=0.0, s=1.0, deg=0.0):
    return [(turn(p, deg, x, y, s), c) for p, c in polys]


LOBES = ((-.46, .16, .56), (.44, .34, .5), (.16, -.42, .5), (-.6, -.46, .3), (.74, -.2, .28), (-.02, .8, .32))   # no two alike, or it turns into a flower


def puff_line(grow=0.0, n=4):
    """the outline round all lobes as one shape, n steps to a lobe, the creases between them exact"""
    def far(a, k=None):
        ca, sa, best = math.cos(a), math.sin(a), (0, None)
        for i, (x, y, r) in enumerate(LOBES):
            b = x * ca + y * sa
            d = b * b - x * x - y * y + (r + grow) ** 2
            if d > 0 and k in (None, i):
                best = max(best, (b + math.sqrt(d), i))
        return best
    N = 360
    who = [far(2 * math.pi * i / N) for i in range(N)]
    cuts = [i for i in range(N) if who[i][1] != who[i - 1][1]]
    out = []
    for a, b in zip(cuts, cuts[1:] + [cuts[0] + N]):
        m = max(1, min(n, round((b - a) * n / 50)))
        for j in range(m):
            t = 2 * math.pi * (a + (b - a) * j / m) / N
            q = far(t)[0]
            out.append((q * math.cos(t), q * math.sin(t)))
    return out


def popcorn(n=10):
    """about 2 across, n corners to a lobe: every lobe has its own shade, the husk sticks out of two creases. No spots in pairs over a
    middle mark: that is a face"""
    k = 9 if n > 16 else 5 if n > 10 else 4 if n > 8 else 3 if n > 7 else 2
    out = [(puff_line(.1, k), D[1]), ([(x + .02, y + .05) for x, y in puff_line(0, k)], P[1])]
    if n > 7:
        for i in (5, 4, 3, 2, 1, 0) if n > 10 else (2, 1, 0):   # small pictures: the three big lobes
            x, y, r = LOBES[i]
            out += [(circle(x, y, r * .97, n), mix(D[0], P[1], .25)), (circle(x - .1 * r, y + .13 * r, r * .84, n), P[1] if i % 2 else P[0])]
    return out + [(leaf(.16, .0, .66, .27, -58), D[2]), (leaf(-.3, -.36, .42, .17, 14), D[2])]


def milk_drop(c=None, hi=None):
    c, hi = c or E[0], hi or F[1]
    return [(drop(0, -.1, .8), c), (circle(-.3, -.25, .2, 8, .3), hi)]


def leaf_pair(c0=None, c1=None):
    c0, c1 = c0 or T[2], c1 or T[1]
    out = []
    for deg, k, x in ((58, c0, .45), (122, c1, -.45)):
        out.append((leaf(x, .15, 1.9, .95, deg), k))
        out += [(q, mix(k, (1, 1, 1), .35)) for q in stroke([(x - .75 * math.cos(math.radians(deg)), .15 - .75 * math.sin(math.radians(deg))),
                                                            (x + .7 * math.cos(math.radians(deg)), .15 + .7 * math.sin(math.radians(deg)))], .09)]
    return out + [(q, c0) for q in stroke([(0, -1.0), (0, -.45)], .14)]


def fruit(c=None, light=None, dark=None):
    """an apricot with a leaf"""
    c, light, dark = c or A[1], light or A[0], dark or A[2]
    return [(circle(0, -.1, .95, 14), dark), (circle(-.05, -.03, .86, 14), c), (circle(-.32, .24, .3, 9), light)] + \
        [(q, dark) for q in stroke([(.1, .75), (.22, .2), (.12, -.35)], .1)] + [(leaf(.42, .98, .95, .5, 25), T[2])] + [(q, C[1]) for q in stroke([(0, .7), (.05, 1.12)], .14)]


def fish(c=None, belly=None, eye=None):
    c, belly = c or B[1], belly or B[0]
    body = [(-1.0 + 2.0 * i / 8, .52 * math.sin(math.pi * i / 8) ** .8) for i in range(9)]
    low = [(x, -y) for x, y in reversed(body[1:-1])]
    return [([(-.8, 0), (-1.5, .55), (-1.32, 0), (-1.5, -.55)], c), (body + low, c), ([(x, y * .1 - .05) for x, y in body] + [(x, y * .8) for x, y in low], belly),
            (circle(.55, .14, .13, 8), E[0]), (circle(.58, .14, .07, 6), G[3])]


def bowl(c=None, band=None):
    c, band = c or E[0], band or B[1]
    arc = lambda k, r: [(-r + 2 * r * i / 10, -k * math.sin(math.pi * i / 10) ** .7) for i in range(11)]
    b = arc(.95, 1.0)
    return [(b, c), ([(x, max(y, -.42)) for x, y in b if y < -.1][::1] + [(.93, -.18), (-.93, -.18)], band), (rect(-.42, -1.1, .42, -.88), E[2])]


def hoop(c, r=1.0):
    return [(p, c) for p in ring(0, 0, r, r * .42, 14)] + [(p, lite(c, .4)) for p in ring(-.03 * r, .05 * r, r * .86, r * .66, 14)[:1]]


def cup(c=None, band=None):
    c, band = c or B[1], band or E[0]
    return [(p, c) for p in ring(.75, .05, .42, .22, 12)] + [([(-.8, .75), (.8, .75), (.62, -.8), (-.62, -.8)], c), (rect(-.72, .1, .72, .35), band)] + \
        [(q, E[1]) for x in (-.3, .25) for q in stroke([(x, .95), (x + .14, 1.2), (x - .08, 1.42)], .13)]


def flake(c=None):
    c = c or F[0]
    out = []
    for k in range(3):
        t = math.radians(60 * k + 30)
        x, y = math.cos(t), math.sin(t)
        out += [(q, c) for q in stroke([(-x, -y), (x, y)], .2)]
        for s in (-1, 1):
            for d in (-38, 38):
                e = t + math.radians(d)
                out += [(q, c) for q in stroke([(s * x * .5, s * y * .5), (s * (x * .5 + .38 * math.cos(e)), s * (y * .5 + .38 * math.sin(e)))], .16)]
    return out


def loaf(c=None):
    pts = [(-.8, -.8), (.8, -.8), (.8, .1), (1.0, .35), (.85, .75), (.4, .95), (-.4, .95), (-.85, .75), (-1.0, .35), (-.8, .1)]
    return [(pts, c or D[2]), ([(x * .8, y * .8 - .02) for x, y in pts], D[0])]


def carrot():
    return [([(-.42, .55), (0, .7), (.42, .55), (.06, -1.1), (-.06, -1.1)], CARROT[1]), ([(-.34, .5), (.0, .6), (.1, .5), (-.02, -.95)], CARROT[0]),
            (leaf(-.3, 1.0, .9, .35, 115), T[2]), (leaf(.05, 1.1, .95, .35, 88), T[1]), (leaf(.36, 1.0, .9, .35, 60), T[2])]


def soup():
    return at(bowl(), 0, .1, .95) + [(q, E[0]) for x in (-.4, 0, .4) for q in stroke([(x, .35), (x + .14, .6), (x - .06, .85)], .12)]


def sun(c=None):
    c = c or A[1]
    return [(star(0, 0, 1.0, 9, .72), A[0]), (circle(0, 0, .62, 14), c)]


def house():
    return [(rect(-.75, -.9, .75, .1), A[0]), ([(-1, .05), (1, .05), (0, .95)], B[1]), (rect(-.2, -.9, .2, -.25), T[2]), (rect(.35, -.45, .62, -.15), F[2]), (rect(-.62, -.45, -.35, -.15), F[2])]


def toy(c=None):
    """a round-headed toy waving, for the children's drawings"""
    c = c or B[1]
    out = [(q, c) for q in stroke([(-.75, .45), (0, .15), (.75, .5)], .2)] + [(q, c) for q in stroke([(-.35, -1.0), (0, -.35), (.35, -1.0)], .22)]
    return out + [(rrect(-.28, -.45, .28, .35, .15), c), (circle(0, .72, .4, 12), D[0]), (circle(-.13, .76, .06, 6), G[3]), (circle(.13, .76, .06, 6), G[3])]


def boom():
    """the popcorn burst"""
    out = [(star(0, 0, 1.25, 11, .62), A[0]), (star(0, 0, .95, 11, .6, 100), E[0])]
    for x, y, s in ((-.05, .05, .5), (.95, .8, .28), (-.95, .7, .26), (.9, -.75, .24), (-.85, -.85, .28)):
        out += at(popcorn(11 if s > .4 else 7), x, y, s)
    return out


def toaster():
    out = []
    for x in (-.35, .4):
        out += at(loaf(), x, .55, .42)
    return out + [(rrect(-1, -.8, 1, .45, .3), S[1]), (rect(-1, -.62, 1, -.45), B[1]), (circle(.62, -.05, .16, 8), B[1])]


def spoon(c=None, l=2.0):
    c = c or S[1]
    return [(q, c) for q in stroke([(0, -l / 2), (0, l * .2)], .2)] + [(circle(0, l * .36, .36, 12, .5), c), (circle(-.05, l * .38, .22, 10, .34), S[0])]


def gem_dots(w, h, step, r, c, off=True):
    """staggered dots over w x h, centred"""
    out = []
    j = 0
    y = -h / 2 + step / 2
    while y < h / 2:
        x = -w / 2 + (step if (off and j % 2) else step / 2)
        while x < w / 2:
            out.append((circle(x, y, r, 7), c))
            x += step
        y += step * .87
        j += 1
    return out
