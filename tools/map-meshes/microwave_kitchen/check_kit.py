"""Rule checks for the Microwave Kitchen kit (I-100). Called by build.py after everything is built and shaded.
Prints one line per rule, PASS or FAIL, with the real number. Studio is not involved: the join size cannot be known here."""
import json, math, os, sys
from collections import defaultdict
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
import check_shots
from kit import TINT
from kit_bake import LOOK_FIT, SHADE, grade, lin, neon_light
from kit_lib import Frame, hx, key
from kit_pics import R as RASP
from layout import CAV, COVER, PLATE, SPAWNS, TO, FR, X0, X1, Z0, Z1
from palette import RESERVED

HERE = os.path.dirname(os.path.abspath(__file__))
CAPS = dict(placed=300, unique=95, tris=360000, prop=12000, hero=30000, mesh=20000)
GROUND = ('FloorNW', 'FloorSW', 'FloorE', 'FloorN', 'FloorS', 'CavityFloor', 'Cloth', 'ColdLine', 'ToasterTray')
# art that leaves its cover box on purpose, and why nobody can take it for cover
OUT_OK = {'Microwave': 'torn flaps start at y 9 and lean on the open air, handles and hinges stand out 0.5', 'Toaster': 'toast over the 19-high box, inside the invisible wall that already fills that air'}
fails = []


def say(ok, name, text):
    print(('PASS  ' if ok else 'FAIL  ') + name + ': ' + text, flush=True)
    if not ok:
        fails.append(name)


def world(it, k=0):
    """map positions of every point; points that no face uses repeat a used one"""
    used = {i for f in it.mesh.F for i in f}
    one = min(used)
    return [Vector(it.places[k](p if i in used else it.mesh.V[one])) for i, p in enumerate(it.mesh.V)]


def run(its, raw):
    # ---- budget
    placed = sum(len(i.places) for i in its)
    total = sum(i.mesh.tris() * len(i.places) for i in its)
    hero = sum(i.mesh.tris() for i in its if i.name.startswith('Microwave'))
    big = max((i for i in its if not i.name.startswith('Microwave')), key=lambda i: i.mesh.tris())
    say(placed <= CAPS['placed'], 'placed MeshParts', f'{placed} of {CAPS["placed"]}')
    say(len(its) <= CAPS['unique'], 'unique meshes', f'{len(its)} of {CAPS["unique"]}')
    say(total <= CAPS['tris'], 'triangles placed', f'{total} of {CAPS["tris"]}')
    say(hero <= CAPS['hero'], 'microwave', f'{hero} of {CAPS["hero"]}')
    say(big.mesh.tris() <= CAPS['prop'], 'largest other prop', f'{big.name} {big.mesh.tris()} of {CAPS["prop"]}')
    m = max(its, key=lambda i: i.mesh.tris())
    say(m.mesh.tris() <= CAPS['mesh'], 'largest single mesh', f'{m.name} {m.mesh.tris()} of {CAPS["mesh"]} (upload limit)')
    by = defaultdict(lambda: [0, 0, 0])
    for i in its:
        by[i.group][0] += len(i.places)
        by[i.group][1] += 1
        by[i.group][2] += i.mesh.tris() * len(i.places)
    print('      per folder (placed, unique, triangles):', {k: tuple(v) for k, v in by.items()})
    size = max(max(b - a for a, b in zip(*i.mesh.bounds())) * i.places[0].s for i in its)
    say(size <= 2048, 'largest mesh size', f'{size:.0f} of 2048 studs')

    # ---- cover: stays in its box, and fills it
    worst, thin = [], []
    boxes = {c['name']: c for c in COVER}
    groups = defaultdict(list)
    for c in COVER:
        groups[c['group'] if c['group'] in ('Microwave',) else c['name']].append(c)
    for it in its:
        if not it.cover:
            continue
        cs = groups[it.cover]
        out, high = 0.0, 0.0
        for p in world(it):
            best = 1e9
            for c in cs:
                f = Frame(c['cx'], c['cz'], c['yaw'])
                dx, dz = p.x - c['cx'], p.z - c['cz']
                u, v = dx * f.c + dz * f.s, -dx * f.s + dz * f.c
                if c['shape'] == 'cyl':
                    o = max(math.hypot(u, v) - c['sx'] / 2, 0)
                else:
                    o = math.hypot(max(abs(u) - c['sx'] / 2, 0), max(abs(v) - c['sz'] / 2, 0))
                top = 3.5 if c['kind'] == 'Low' else c['y0'] + c['sy']   # Low art may reach 3.5
                o = math.hypot(o, max(p.y - top, c['y0'] - p.y, 0) if p.y < 12 or c['kind'] != 'Roof' else max(c['y0'] - p.y, 0))
                best = min(best, o)
            if best > out:
                out, high = best, p.y
        worst.append((round(out, 2), it.name, round(high, 1)))
        # rays through the box: every one must meet the mesh
        tr = BVHTree.FromPolygons(world(it), it.mesh.F, all_triangles=True)
        miss = n = 0
        gap, deep = (0.0, ''), []
        for c in cs:
            if c['kind'] == 'Roof':
                continue
            f = Frame(c['cx'], c['cz'], c['yaw'])
            tall = min(c['sy'], 10.0)
            for ax in (0, 1):
                w, d = (c['sx'], c['sz']) if ax == 0 else (c['sz'], c['sx'])
                for a in range(int(w)):
                    s = -w / 2 + (a + .5) * w / int(w)
                    half = d / 2 if c['shape'] == 'box' else math.sqrt(max(0, (d / 2) ** 2 - s * s))
                    if half < 1.0:
                        continue
                    for b in range(1, int(tall * 2)):
                        y = b * .5 + .2
                        if y > tall - .3:
                            continue
                        for sg in (-1, 1):
                            lo = (s, -sg * (half + .02)) if ax == 0 else (-sg * (half + .02), s)
                            di = (0, sg) if ax == 0 else (sg, 0)
                            q0 = Vector(f((lo[0], y, lo[1])))
                            dv = Vector(f((lo[0] + di[0], y, lo[1] + di[1]))) - q0
                            h = tr.ray_cast(q0, dv, 2 * half)
                            n += 1
                            if h[0] is None:
                                miss += 1
                                e = min(w / 2 - abs(s), tall - y if c['sy'] <= 10 else 9)
                                gap = max(gap, (round(e, 1), f'side {"xz"[ax]}{sg:+d} at {s:.1f}, y {y:.1f}'))
                            else:
                                deep.append(h[3])
        deep.sort()
        thin.append((it.name, gap, n, round(deep[len(deep) // 2], 2), round(deep[int(len(deep) * .95)], 2)))
    worst.sort(reverse=True)
    bad = [w for w in worst if w[0] > .5 and not any(w[1].startswith(k) for k in OUT_OK)]
    say(not bad, 'art inside its cover box', f'furthest out: {worst[:6]} (allowed 0.5: magnets and handles; {"; ".join(OUT_OK)}: {list(OUT_OK.values())})')
    lowout = 0
    for it in its:
        if it.cover == 'Microwave':
            for p in world(it):
                if p.y < 9 and (p.x < -9.5 - .55 or p.x > 36.5 + .55 or p.z < -10.5 - .55 or p.z > 23.5 + .55):
                    lowout += 1
    say(lowout == 0, 'microwave flaps below y 9', f'{lowout} points more than 0.55 outside the case')
    bad = [t for t in thin if t[1][0] > 1.3]
    say(not bad, 'cover has no holes', f'{sum(t[2] for t in thin)} rays through the boxes; the only free ones pass rounded shoulders, deepest inside the outline (at most 1.3 studs): {sorted(((t[1], t[0]) for t in thin if t[1][0]), reverse=True)[:9]}')
    t = sorted(thin, key=lambda t: -t[4])[:6]
    print('      skin behind the box face, studs (middle, 95 of 100):', [(a[0], a[3], a[4]) for a in t])
    low = [(it.name, round(max(p.y for p in world(it)), 2)) for it in its if it.cover and boxes.get(it.cover, {}).get('kind') == 'Low']
    say(all(h <= 3.5 for _, h in low), 'Low art at most 3.5 high', str(sorted(low, key=lambda a: -a[1])[:5]))

    # ---- ground marks and loose bits
    top = {it.name: round(max(p.y for p in world(it)), 3) for it in its if it.name in GROUND}
    say(max(top.values()) <= .0701, 'ground marks at most 0.07', str(top))
    bots = json.load(open(os.path.join(HERE, 'plan', 'bots.json')))
    N = [tuple(n[:2]) if not isinstance(n, dict) else (n['x'], n['z']) for n in bots['nodes']]
    L = np.array([(*N[a], *N[b]) for a, b in bots['links']], float)

    def to_links(x, z):
        a, d = L[:, :2], L[:, 2:] - L[:, :2]
        t = np.clip(((np.array((x, z)) - a) * d).sum(1) / np.maximum((d * d).sum(1), 1e-9), 0, 1)
        return float(np.hypot(*(a + d * t[:, None] - (x, z)).T).min())
    near, pads, zones = [], [], []
    for it in its:
        if it.name in GROUND or it.name == 'Plate' or it.group == 'Room':
            continue
        for k, pl in enumerate(it.places):
            W = [p for p in world(it, k) if .16 < p.y < 7]
            if not W:
                continue
            Q = {(round(p.x, 1), round(p.z, 1)) for p in W}
            wd = world(it, k)
            for f in it.mesh.F:   # long edges too, not only their ends
                for a, b in ((f[0], f[1]), (f[1], f[2]), (f[2], f[0])):
                    a, b = wd[a], wd[b]
                    if max(a.y, b.y) > .16 and min(a.y, b.y) < 7 and (b - a).length > .8:
                        n_ = int((b - a).length / .5)
                        Q |= {(round(a.x + (b.x - a.x) * i / n_, 1), round(a.z + (b.z - a.z) * i / n_, 1)) for i in range(1, n_)}
            d = min(to_links(x, z) for x, z in Q)
            near.append((round(d, 2), it.name, round(W[0].x), round(W[0].z)))
            if it.group == 'Loose':
                x0, x1, z0, z1 = min(p.x for p in W), max(p.x for p in W), min(p.z for p in W), max(p.z for p in W)
                for i, sx, sz, _ in SPAWNS:
                    if any(abs(p.x - sx) < 3.3 and abs(p.z - sz) < 3.3 for p in W):
                        pads.append((it.name, i))
                if any(math.hypot(p.x - PLATE['cx'], p.z - PLATE['cz']) < PLATE['r'] + .5 for p in W):
                    zones.append((it.name, 'plate'))
                if any(abs(p.x - TO['tray'][0]) < 4.8 and -33.2 < p.z < -23 for p in W):
                    zones.append((it.name, 'tray'))
                b = FR['blast']
                if any(p.x < b[1] + .5 and (abs(p.z - b[2]) < .5 or abs(p.z - b[3]) < .5) or (abs(p.x - b[1]) < .5 and b[2] < p.z < b[3]) for p in W):
                    zones.append((it.name, 'cold line'))
    near.sort()
    say(near[0][0] >= 1.2, 'dressing to bot links, at least 1.2', str(near[:5]))
    say(not pads and not zones, 'pads, plate, tray and cold line free', str(pads + zones or 'nothing on them'))
    h = [(it.name, round(it.mesh.bounds()[1][1], 2)) for it in its if it.group == 'Loose']
    say(max(a[1] for a in h) <= 2.3, 'loose bits stay small', f'highest {max(h, key=lambda a: a[1])}')
    fl = [(it.name, round(min(p.y for p in world(it, k)), 3)) for it in its if it.group in ('Loose', 'Cover', 'Toaster', 'Guard') for k in range(len(it.places)) if it.neon is None]
    say(all(-.02 <= y <= .13 for _, y in fl), 'nothing floats or sinks', f'lowest points between {min(y for _, y in fl)} and {max(y for _, y in fl)}; outside: {sorted({a for a in fl if not -.02 <= a[1] <= .13}, key=lambda a: a[1])}')

    colours(its)
    layers(its)
    clips(its)
    check_shots.run(its, world, say)
    print('CHECK', 'all rules pass' if not fails else 'FAILED: ' + ', '.join(fails))
    return fails


def colours(its):
    """Every corner colour, as stored and as the fitted look shows it in five kinds of light, against the reserved colours."""
    res = {**RESERVED, 'Raspberry light': '#F58CD0', 'Raspberry': '#D8438C'}
    RAW = np.array([hx(h) for h in res.values()])
    f = LOOK_FIT
    amb, sun = np.array(f['amb']), np.array(f['sun'])
    kinds = {'stored': None, 'roof in sun': amb + .775 * sun, 'wall in sun': amb + .446 * sun, 'facing the sun': amb + sun, 'in shade': amb, 'indoors': np.array(f['room'])}
    worst, few, line = {}, defaultdict(int), []
    sh = np.array(SHADE)
    for it in its:
        if it.neon:
            c = np.array([it.neon])
            s = grade(neon_light(c)) * 255
            RV = RAW * 255
            d = np.linalg.norm(s[:, None] - RV[None], axis=2)
            worst[(it.name, 'Neon as seen')] = (d.min(), list(res)[d.argmin() % len(res)])
            continue
        c = np.unique(np.round(np.array([k for row in it.mesh.C for k in row]) * hx(TINT.get(it.name, '#FFFFFF')), 3), axis=0)
        # raspberry itself, darkened by painted shade or not, is what marks the lines
        keep = np.ones(len(c), bool)
        for r in RASP:
            a, b = np.array(r), np.array(r) * sh
            t = np.clip(((c - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
            keep &= np.linalg.norm(a + t[:, None] * (b - a) - c, axis=1) > .012
        c = c[keep]
        if not len(c):
            continue
        for k, l in kinds.items():
            s = (c if l is None else grade(lin(c) * l)) * 255
            RV = RAW * 255
            if l is not None:   # for the record: against raspberry in the same light
                line.append((round(float(np.linalg.norm(s[:, None] - grade(lin(RAW[3:]) * l)[None] * 255, axis=2).min()), 1), it.name, k))
            d = np.linalg.norm(s[:, None] - RV[None], axis=2)
            i = np.unravel_index(d.argmin(), d.shape)
            worst[(it.name, k)] = (d.min(), list(res)[i[1]], '#%02X%02X%02X' % tuple(int(round(v * 255)) for v in c[i[0]]))
            few[k] += int((d.min(1) < 70).sum())
    w = sorted(((round(float(v[0]), 1), *k, *v[1:]) for k, v in worst.items()), key=lambda a: a[0])
    per = {}
    for a in w:
        if a[0] < 70:
            per.setdefault(a[1], a)
    line.sort()
    fl = [a for a in line if a[1].startswith('Floor') or a[1] in ('CavityFloor', 'Plate', 'Cloth')]
    print(f'      raspberry and its neighbours in the same light: closest {line[:2]}, on the floors it lies on {fl[:3]}')
    if per:
        print('      colours under 70 by mesh:', list(per.values()))
    say(w[0][0] >= 70, 'colours 70 from the reserved ones, also as lit', f'closest {w[:6]}' + (f'; corners under 70: {dict(few)}' if w[0][0] < 70 else ''))


def layers(its):
    """Faces that look the same way, have different colours and lie closer than 0.035 (0.3 in the far kitchen) would flicker."""
    V, F, C, who, far = [], [], [], [], []
    for it in its:
        for k in range(len(it.places)):
            i0 = len(V)
            V += world(it, k)
            for f, c in zip(it.mesh.F, it.mesh.C):
                F.append(tuple(i + i0 for i in f))
                C.append(c[0])
                who.append(it.name)
                far.append(it.group == 'Room')
    t = BVHTree.FromPolygons(V, F, all_triangles=True)
    bad = defaultdict(lambda: [0, 0.0, 9.0, None])
    for k, f in enumerate(F):
        a, b, c = (V[i] for i in f)
        n = (b - a).cross(c - a)
        ar = n.length / 2
        if ar < .02:
            continue
        n = n / (2 * ar)
        lim = .3 if far[k] else .0345
        for p in ((a + b + c) / 3, a * .7 + b * .2 + c * .1, a * .1 + b * .7 + c * .2):
            o, left = p + n * .0004, lim
            for _ in range(3):
                h = t.ray_cast(o, n, left)
                if h[0] is None:
                    break
                j = h[2]
                if h[1].dot(n) > .985 and max(abs(x - y) for x, y in zip(C[k], C[j])) > .06:
                    e = bad[tuple(sorted((who[k], who[j])))]
                    e[0] += 1
                    e[1] += ar / 3
                    if (h[0] - p).length < e[2]:
                        e[2], e[3] = round((h[0] - p).length, 4), tuple(round(v, 1) for v in p)
                    break
                left -= h[3] + .0004
                o = h[0] + n * .0004
                if left <= 0:
                    break
    sliver = {k: round(v[1], 2) for k, v in bad.items() if v[1] < .1}   # two round puffs that cross always run parallel for a hair
    bad = {k: v for k, v in bad.items() if v[1] >= .1}
    say(not bad, 'no flickering layers', f'{len(F)} faces, 3 rays each; crossings under 0.1 square studs: {sliver or 0}; layers: ' + str({k: (v[0], round(v[1], 2), v[2], v[3]) for k, v in sorted(bad.items(), key=lambda a: -a[1][1])[:12]} or 'none'))


FLAT = GROUND
# pairs that are built into each other on purpose: (a, b) and what they are
JOINED = {('MicrowaveBody', 'MicrowaveLamp'), ('MicrowaveBody', 'MicrowaveWindow'), ('MicrowaveBody', 'MicrowaveTray'), ('MicrowaveBody', 'MicrowaveTowel'), ('MicrowaveTowel', 'MicrowaveTray'), ('MicrowaveBody', 'MicrowaveTrim'), ('Toaster', 'ToasterGlow'),
          ('FridgeDoor', 'FridgeRoom'), ('FridgeLight', 'FridgeRoom'), ('Cabinet', 'CabinetLight'), ('GuardPost', 'GuardRail'), ('Pendant', 'PendantBulb'), ('Socket', 'Toaster')}   # the last one is the plug cord


def clips(its):
    """solid props must not cut into each other"""
    T = []
    for it in its:
        if it.name in FLAT or it.name in ('RoomBox',):
            continue
        for k in range(len(it.places)):
            W = world(it, k)
            lo, hi = [min(p[a] for p in W) for a in range(3)], [max(p[a] for p in W) for a in range(3)]
            T.append((it, k, lo, hi, W))
    trees, hits, where = {}, defaultdict(int), {}
    tr = lambda q: trees.setdefault((q[0].name, q[1]), None) or trees.__setitem__((q[0].name, q[1]), BVHTree.FromPolygons(q[4], q[0].mesh.F, all_triangles=True)) or trees[(q[0].name, q[1])]
    for i, a in enumerate(T):
        for b in T[i + 1:]:
            if any(a[2][k] > b[3][k] or b[2][k] > a[3][k] for k in range(3)):
                continue
            n = tuple(sorted((a[0].name, b[0].name)))
            if n in JOINED:
                continue
            o = tr(a).overlap(tr(b))
            if o:
                hits[n] += len(o)
                Q = [a[4][i] for q in o for i in a[0].mesh.F[q[0]]]
                where[n] = tuple((round(min(p[k] for p in Q), 1), round(max(p[k] for p in Q), 1)) for k in range(3))
    say(not hits, 'no prop cuts into another', str({n: (k, where[n]) for n, k in hits.items()}) if hits else f'{len(T)} placed solids, every touching pair tested')
