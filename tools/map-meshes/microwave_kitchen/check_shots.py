"""What a player sees against what stops a bullet (I-100). Five rules, called by check_kit.py:
  strips   the free air between a piece's outline and its cover box, from 36 directions, at the height of a body
  shots    random pairs of players round every cover piece: how often 30% or more of the body you see cannot be hit,
           once with the target on the floor and once with bodies anywhere in a jump
  bodies   art without collision that hides a player who stands behind or inside it
  overlap  two faces in exactly the same plane (the flicker the ray test in check_kit.py cannot see)
  leaks    painted sheets where one colour ran out over more than its own shape (kit_lib.paint fills the list), and meshes with no depth
The solid parts are read from graybox.luau, the file that builds them in Studio."""
import math, os, re
from collections import Counter, defaultdict
import numpy as np
from mathutils import Vector
from mathutils.bvhtree import BVHTree
from kit_ground import clip
from layout import EYE, X0, X1, Z0, Z1

HERE = os.path.dirname(os.path.abspath(__file__))
STRIP, SHARE = 0.8, 2.0          # a Full piece: studs of air on the worst side, bad shots in 100
HIDE, EYES, PLANE = 3, 12, .25   # looks of 48 at one spot that art may spoil; looks out through the back of art, of 24 per spot; square studs in one plane
SOLID_ART = ('Room', 'Guard')    # behind the glass, or glass
JUMP = 7.2                       # studs, CharacterMovement.BaseJumpHeight
BODY = [(.9, .9), (2.2, 1.2), (3.4, 1.2), (4.6, .55)]   # height, half width: hitbox 1.25 and a head of 0.6, five points across each


def parts():
    """the solid parts of the graybox: name, box or cylinder, centre, size, yaw, cover type"""
    out = []
    for m in re.finditer(r'\{ "([^"]+)", "([^"]+)", "(box|cyl)", ([^"]+), "[0-9A-Fa-f]{6}", "([^"]*)", "([^"]*)" \}', open(os.path.join(HERE, 'graybox.luau')).read()):
        v = [float(x) for x in m[4].split(',')]
        if 's' in m[5]:
            out.append(dict(name=m[2], shape=m[3], c=v[:3], s=v[3:6], yaw=v[6], cover=m[6]))
    if not any(p['name'] == 'Toaster' for p in out):
        from layout import TO
        out.append(dict(name='Toaster', shape='box', c=[TO['cx'], 9.5, TO['cz']], s=[27, 19, 17], yaw=0.0, cover='Full'))
    return out


def foot(p, n=96):
    """the outline on the floor"""
    c, s = math.cos(math.radians(p['yaw'])), math.sin(math.radians(p['yaw']))
    a, b = p['s'][0] / 2, p['s'][2] / 2
    o = [(-a, -b), (a, -b), (a, b), (-a, b)] if p['shape'] == 'box' else [(a * math.cos(2 * math.pi * i / n), b * math.sin(2 * math.pi * i / n)) for i in range(n)]
    return [(p['c'][0] + x * c - z * s, p['c'][2] + x * s + z * c) for x, z in o]


def solid(p):
    o = foot(p)
    n, y0, y1 = len(o), p['c'][1] - p['s'][1] / 2, p['c'][1] + p['s'][1] / 2
    V = [(x, y0, z) for x, z in o] + [(x, y1, z) for x, z in o]
    F = [(i, (i + 1) % n, n + (i + 1) % n) for i in range(n)] + [(i, n + (i + 1) % n, n + i) for i in range(n)]
    return V, F + [(0, i, i + 1) for i in range(1, n - 1)] + [(n, n + i, n + i + 1) for i in range(1, n - 1)]


def tree(L):
    V, F, own = [], [], []
    for name, v, f in L:
        i0 = len(V)
        V += v
        F += [tuple(i + i0 for i in q) for q in f]
        own += [name] * len(f)
    return BVHTree.FromPolygons(V, F, all_triangles=True), own


def off(p, x, z):
    """studs from a spot to the outline of a part, 0 inside"""
    c, s = math.cos(math.radians(p['yaw'])), math.sin(math.radians(p['yaw']))
    dx, dz = x - p['c'][0], z - p['c'][2]
    u, v = dx * c + dz * s, -dx * s + dz * c
    if p['shape'] == 'cyl':
        return max(math.hypot(u, v) - p['s'][0] / 2, 0)
    return math.hypot(max(abs(u) - p['s'][0] / 2, 0), max(abs(v) - p['s'][2] / 2, 0))


def front(t, own, o, d, left):
    """the first face that looks at the viewer: Roblox draws no backs"""
    q = Vector(o)
    while left > 0:
        h = t.ray_cast(q, d, left)
        if h[0] is None:
            return None
        if h[1].dot(d) < 0:
            return own[h[2]]
        q = h[0] + d * 1e-3
        left -= h[3] + 1e-3
    return None


def slices(V, F, h, ax):
    """where the mesh is, along an axis, at one height"""
    y, s = V[F][:, :, 1], (V @ ax)[F]
    k = (y.min(1) <= h) & (y.max(1) >= h) & (y.max(1) > y.min(1))
    y, s = y[k], s[k]
    lo, hi = np.inf, -np.inf
    for i, j in ((0, 1), (1, 2), (2, 0)):
        a, b = y[:, i], y[:, j]
        c = ((a - h) * (b - h) <= 0) & (a != b)
        if c.any():
            p = s[c, i] + (h - a[c]) / (b[c] - a[c]) * (s[c, j] - s[c, i])
            lo, hi = min(lo, p.min()), max(hi, p.max())
    return lo, hi


def strips(its, world, P):
    """(typical gap on the worst side, widest gap at one height, direction) per piece. The part of a box that is inside the wall art does not count."""
    out = {}
    for it in its:
        p = P.get(it.cover)
        if not p:
            continue
        V, F = np.array(world(it)), np.array(it.mesh.F)
        o = np.array(clip(foot(p), X0 + .32, Z0 + .3, X1 - .3, Z1))
        tall = p['s'][1]
        hs = np.arange(1, 5.01, .25) if tall > 5 else np.arange(.5, tall - .39, .25)
        best = (0, 0, 0)
        for d in range(0, 180, 5):
            ax = np.array([math.cos(math.radians(d)), 0, math.sin(math.radians(d))])
            b = o @ ax[[0, 2]]
            G = np.array([slices(V, F, h, ax) for h in hs])
            for g, side in ((G[:, 0] - b.min(), 180), (b.max() - G[:, 1], 0)):
                g = np.where(np.isfinite(g), g, 99)
                best = max(best, (round(float(g.mean()), 2), round(float(g.max()), 2), d + side))
        out[it.cover] = best
    return out


def shots(its, world, P, full=6000, low=1500, jump=False):
    """per cover piece: share of player pairs where at least 6 of the 20 body points are seen but stopped (all causes; by this piece alone).
    jump: the target is anywhere from the floor to the top of a jump, the viewer too in half of the pairs"""
    art, own = tree([(it.name, world(it, k), it.mesh.F) for it in its if it.group not in SOLID_ART for k in range(len(it.places))])
    L = [p for p in P.values() if p['name'] not in ('Barrier_S', 'Guard_S')]
    col, cown = tree([(p['name'], *solid(p)) for p in L])
    cov = [p for p in L if p['cover']]
    free = lambda x, z: abs(x) < 63.8 and abs(z) < 48.8 and all(off(p, x, z) >= 1.2 for p in cov)
    r = np.random.default_rng(1)
    out = {}
    for p in cov:
        n, bad, alone, hid, k = full if p['cover'] == 'Full' else low, 0, 0, 0, 0
        R = max(p['s'][0], p['s'][2]) / 2 + 13
        while k < n:
            a, q = r.uniform(0, 2 * math.pi), r.uniform(0, R)
            x, z = p['c'][0] + q * math.cos(a), p['c'][2] + q * math.sin(a)
            if off(p, x, z) > 5 or not free(x, z):
                continue
            b, l = r.uniform(0, 2 * math.pi), r.uniform(6, 60)
            ex, ez = x + l * math.cos(b), z + l * math.sin(b)
            if not free(ex, ez):
                continue
            k += 1
            up, ey = (r.uniform(0, JUMP), r.uniform(0, JUMP) * (r.uniform() < .5)) if jump else (0.0, 0.0)
            e = Vector((ex, EYE + ey, ez))
            sx, sz = -(z - ez) / l, (x - ex) / l
            seen = hit = mine = 0
            for h, w in BODY:
                for t in (-1, -.5, 0, .5, 1):
                    d = Vector((x + sx * w * t, h + up, z + sz * w * t)) - e
                    D = d.length
                    d /= D
                    A, c = front(art, own, e, d, D), col.ray_cast(e, d, D)
                    seen += A is None
                    hit += c[0] is None
                    mine += A is None and c[0] is not None and cown[c[2]] == p['name']
            bad += seen - hit >= 6
            alone += mine >= 6
            hid += hit - seen >= 6
        out[p['name']] = (round(100 * bad / n, 1), round(100 * alone / n, 1), round(100 * hid / n, 1), p['cover'])
    return out


def bodies(its, world, P, step=1.0):
    """Every spot a player can stand on, close to the walls included, seen from 24 sides and 2 distances: from how many of these 48 looks art without
    collision hides 5 or more of the 15 body points over the knee (a rim that only cuts one flat look along a wall counts 1 or 2), and spots where the player's own eye is behind or inside art and looks out through its back."""
    skip = ('Room', 'Guard', 'Cover', 'Ground', 'Plate')
    L = [p for p in P.values() if p['name'] not in ('Barrier_S',)]
    art, own = tree([(it.name, world(it, k), it.mesh.F) for it in its if it.group not in skip and not it.cover for k in range(len(it.places))])
    col, _ = tree([(p['name'], *solid(p)) for p in L])
    whole, wown = tree([(it.name, world(it, k), it.mesh.F) for it in its if it.group != 'Room' and it.name != 'GuardRail' for k in range(len(it.places))])
    cov = [p for p in L if p['cover']]
    spots = [(x, 0.0, z) for x in np.arange(X0 + .5, X1 - .49, step) for z in np.arange(Z0 + .5, Z1 - .49, step) if all(off(p, x, z) >= .5 for p in cov)]
    spots += [(x, 0.0, z) for x in np.arange(-73.5, -64.9, step) for z in np.arange(.5, 17.6, step)]
    hide, eyes = {}, defaultdict(lambda: [0, None])
    for x, y, z in spots:
        here = Counter()
        for a in range(0, 360, 15):
            sx, sz = math.cos(math.radians(a)), math.sin(math.radians(a))
            for l in (9.0, 22.0):
                e = Vector((x + l * sz, EYE, z - l * sx))
                if not (X0 + .5 <= e.x <= X1 - .5 and Z0 + .5 <= e.z <= Z1 - .5) or any(off(p, e.x, e.z) < .5 for p in cov):
                    continue
                n = Counter()
                for h, w in BODY[1:]:
                    for t in (-1, -.5, 0, .5, 1):
                        # a body point never lies inside a wall
                        d = Vector((min(X1 - .45, max(X0 + .45, x + sx * w * t * .8) if x > X0 else x + sx * w * t * .8), h, min(Z1 - .45, max(Z0 + .45, z + sz * w * t * .8)))) - e
                        D = d.length
                        d /= D
                        if col.ray_cast(e, d, D)[0] is None:
                            n[front(art, own, e, d, D)] += 1
                n.pop(None, 0)
                if n:
                    w, k = n.most_common(1)[0]
                    here[w] += k >= 5
            o = Vector((x, EYE, z))
            h = whole.ray_cast(o, Vector((sx, 0, sz)), 6)
            if h[0] is not None and h[1].dot(Vector((sx, 0, sz))) > .05:
                q = eyes[wown[h[2]]]
                q[0] += 1
                q[1] = q[1] or (round(float(x), 1), round(float(z), 1))
        for w, k in here.items():
            if k > hide.get(w, (0,))[0]:
                hide[w] = (k, (round(float(x), 1), round(float(z), 1)))
    return len(spots), hide, dict(eyes)


def overlap(its, world, tol=.004):
    """pairs of faces with different colours that share a plane and an area"""
    T, C, who = [], [], []
    for it in its:
        if it.neon:
            continue
        for k in range(1 if it.solo else len(it.places)):
            W = np.array(world(it, k))
            T.append(W[np.array(it.mesh.F)])
            C += [c[0] for c in it.mesh.C]
            who += [it.name] * len(it.mesh.F)
    T, C = np.concatenate(T), np.array(C)
    n = np.cross(T[:, 1] - T[:, 0], T[:, 2] - T[:, 0])
    a = np.linalg.norm(n, axis=1) / 2
    n = n / np.maximum(2 * a, 1e-12)[:, None]
    B = BVHTree.FromPolygons(T.reshape(-1, 3).tolist(), np.arange(len(T) * 3).reshape(-1, 3).tolist(), all_triangles=True)
    bad = defaultdict(lambda: [0.0, None])
    for k in np.nonzero(a > .05)[0]:
        A, b, c = T[k]
        for u, v in ((1 / 3, 1 / 3), (.6, .2), (.2, .6), (.2, .2)):
            p = A + (b - A) * u + (c - A) * v
            for loc, no, j, d in B.find_nearest_range(Vector(p), tol):
                if j == k or n[j] @ n[k] < .995 or np.abs(C[j] - C[k]).max() < .03:
                    continue
                # the nearest point must be straight under the sample, not a neighbour's edge
                if np.linalg.norm(np.array(loc) - p - n[k] * ((np.array(loc) - p) @ n[k])) > 1e-4:
                    continue
                if min(np.linalg.norm(np.cross(T[j][(i + 1) % 3] - T[j][i], p - T[j][i])) / max(np.linalg.norm(T[j][(i + 1) % 3] - T[j][i]), 1e-9) for i in range(3)) < 1e-3:
                    continue
                q = bad[tuple(sorted((who[k], who[j])))]
                q[0] += a[k] / 4
                q[1] = q[1] or tuple(round(float(x), 1) for x in p)
    return {k: (round(v[0], 2), v[1]) for k, v in bad.items()}


def run(its, world, say):
    P = {p['name']: p for p in parts()}
    a = strips(its, world, P)
    full = sorted(((v[0], k, v[1]) for k, v in a.items() if P[k]['cover'] == 'Full'), reverse=True)
    say(full[0][0] <= STRIP, 'air beside cover, seen from 36 sides', f'Full pieces at most {STRIP} studs at the height of a body (typical, widest at one height): {[(k, v, w) for v, k, w in full]}')
    print('      Low pieces, for the record:', sorted(((v[0], k) for k, v in a.items() if P[k]['cover'] != 'Full'), reverse=True))
    b = shots(its, world, P)
    full = sorted(((v[0], k) for k, v in b.items() if v[3] == 'Full'), reverse=True)
    say(full[0][0] < SHARE, 'shots stopped by air', f'under {SHARE} in 100 player pairs at a Full piece where 30% of the seen body cannot be hit: {[(k, v) for v, k in full]}')
    print('      Low pieces, for the record:', sorted(((v[0], k) for k, v in b.items() if v[3] != 'Full'), reverse=True), '; hidden though it can be hit, at most', max((v[2], k) for k, v in b.items()))
    b = shots(its, world, P, jump=True)
    full = sorted(((v[0], k) for k, v in b.items() if v[3] == 'Full'), reverse=True)
    say(full[0][0] < SHARE, 'shots stopped by air, bodies in a jump', f'under {SHARE} in 100, feet anywhere from 0 to {JUMP} studs up: {[(k, v) for v, k in full]}')
    n, hide, eyes = bodies(its, world, P)
    w = sorted(((v[0], k, v[1]) for k, v in hide.items()), reverse=True)
    say(not w or w[0][0] <= HIDE, 'nobody hides behind art without collision', f'{n} spots, 48 looks at each; most looks spoilt at one spot (allowed {HIDE}): {w[:5] or "none"}')
    w = sorted(((v[0], k, v[1]) for k, v in eyes.items()), reverse=True)
    say(not w or w[0][0] <= EYES, 'nobody stands inside art', f'looks that leave through the back of a mesh, all spots: {w[:5] or "none"}')
    o = {k: v for k, v in overlap(its, world).items()}
    say(not any(v[0] > PLANE for v in o.values()), 'no two faces in one plane', str(o or 'none'))
    from kit_lib import LEAKS
    say(not LEAKS, 'no colour runs out of its shape', str(LEAKS[:6] or 'none'))
    d = sorted((round(min(b - a for a, b in zip(*i.mesh.bounds())), 3), i.name) for i in its)
    say(d[0][0] >= .035, 'every mesh has depth', f'thinnest: {d[:5]}')
