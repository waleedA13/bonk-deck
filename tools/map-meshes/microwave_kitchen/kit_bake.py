"""Painted shade, export and look-dev renders for the Microwave Kitchen kit (I-100, task 4). Headless Blender only.

An Item is one unique mesh with one or more places on the map. bake() darkens the vertex colours where surfaces meet
(ambient occlusion, computed on the whole assembled map), so props stay grounded on phones that draw no shadows.
render() draws the assembly with the map's Look: the numbers in LOOK_FIT were fitted to about 13,000 points of six Studio captures that
show file 03 on the graybox (place version 340), where every colour, normal, shadow and piece of open sky is known. RMS error on the
meshes 3.6 of 255 in the sun and 4.3 in shade. The warmer air, the stronger bloom, glow.luau and the room's tint (place version 355 on) came
after that fit and are not in the renders: judge glow and the far room in Studio. Nothing here bounces light: a surface glows for the camera only, as in the engine."""
import json, math, os, struct, zlib
import bpy
import numpy as np
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree
from kit_lib import Mesh, key, mix

# amb: light in shade under open sky, room: under a roof, roof: how fast the one turns into the other, sun; then the tone curve; haze and
# fade: what distance adds. neon, neon_pow and neon_sat: a Neon part shows neon x (its linear colour ^ neon_pow), with neon_sat applied to the
# light itself (fitted to seven colours measured on the finished map in Studio, place version 343, about 5 of 255 off per channel).
LOOK_FIT = dict(amb=(1.979, 2.099, 2.766), room=(1.052, .959, 1.2), roof=2.33, sun=(4.102, 3.636, 3.256), knee=.804, contrast=.696, pivot=1.031, sat=.07, toe=.22,
                haze=(1.55, 2.57, 2.52), fade=.00042, neon=80.6, neon_pow=2.16, neon_sat=-.02)
SHADE = (0.28, 0.31, 0.31)   # what full painted shade multiplies a colour by
REACH, MOST = 5.4, .75   # contact shade ends this far from the next surface (studs); it never gets darker than this share of SHADE, so a gap
# behind a jar stays a colour. Nothing broad: the engine's own shade is already dark, so paint only grounds what touches
SHADE_POP = (0.86, 0.74, 0.62)   # the same on popcorn: shade is toasted bread, never grey


class Place:
    """x, y, z of the mesh origin, yaw clockwise from above, then tilt about the mesh's own x and z, uniform scale."""

    def __init__(self, x=0.0, z=0.0, yaw=0.0, y=0.0, rx=0.0, rz=0.0, s=1.0):
        self.s = s
        self.m = (Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(-yaw), 4, 'Y') @ Matrix.Rotation(math.radians(rx), 4, 'X')
                  @ Matrix.Rotation(math.radians(rz), 4, 'Z') @ Matrix.Scale(s, 4))

    def __call__(self, p):
        return tuple(self.m @ Vector(p))


class Item:
    def __init__(self, name, mesh, places=None, group='Dressing', cast=True, neon=None, cover=None, ao=1.0, refine=(0.07, 1.6, 2), solo=False,
                 link_ok=False, sets='03', fit=True, lit=0):
        self.name, self.mesh, self.places = name, mesh, places or [Place()]
        self.group, self.cast, self.neon, self.cover = group, cast, neon, cover
        self.ao, self.refine, self.solo, self.link_ok, self.sets, self.fit = ao, refine, solo, link_ok, sets, fit
        self.lit = lit   # floors: painted light never gets brighter than this luminance, so Danger marks keep a contrast of 1.5 on it
        self.sky = None


def hemisphere(n):
    out = []
    g = math.pi * (3 - 5 ** 0.5)
    for i in range(n):
        r = math.sqrt((i + 0.5) / n)
        out.append(Vector((r * math.cos(i * g), r * math.sin(i * g), math.sqrt(1 - r * r))))
    return out


DIRS = hemisphere(28)
UP = [Vector((math.sqrt(1 - y * y) * math.cos(a), y, math.sqrt(1 - y * y) * math.sin(a))) for y, a in ((((i + .5) / 16) ** .2, i * math.pi * (3 - 5 ** .5)) for i in range(16))]   # open sky, straight up counts most


def tree(items, only_cast=False):
    V, F = [], []
    for it in items:
        if it.neon or (only_cast and not it.cast):
            continue
        for pl in it.places:
            i0 = len(V)
            V += [pl(p) for p in it.mesh.V]
            F += [tuple(i + i0 for i in f) for f, sm in zip(it.mesh.F, it.mesh.S) if sm < 10]
    return BVHTree.FromPolygons(V, F, all_triangles=True) if F else None


def bake(items, log=print):
    whole, cast = tree(items), tree(items, True)
    for it in items:
        if it.neon:
            it.sky = [[0.0] * 3 for _ in it.mesh.F]
            continue
        pl = it.places[0]
        rot3 = pl.m.to_3x3().normalized()
        if it.solo:
            g = Mesh().add([(-300, 0, -300), (300, 0, -300), (300, 0, 300), (-300, 0, 300)], [(0, 2, 1), (0, 3, 2)], (1.0, 1.0, 1.0)) if it.solo == 'ground' else Mesh()
            world = tree([Item('solo', it.mesh, [Place()]), Item('g', g, [Place()])])
            to = lambda p: Vector(p)
            rot3 = Matrix.Identity(3)
        else:
            world, to = whole, (lambda p, pl=pl: Vector(pl(p)))
        memo = {}

        def occ(p, n, mid):
            k = (key(p), round(n.x, 1), round(n.y, 1), round(n.z, 1))
            if k in memo:
                return memo[k]
            wp, wn = to(p), rot3 @ n
            wp = wp + wn * 0.04 + (to(mid) - wp) * min(0.05, 0.06 / max((to(mid) - wp).length, 1e-6))
            a = wn.orthogonal().normalized()
            b = wn.cross(a)
            t = 0.0
            for d in DIRS:
                h = world.ray_cast(wp, a * d.x + b * d.y + wn * d.z, REACH)
                if h[0] is not None:
                    t += 1.0 - h[3] / REACH
            memo[k] = MOST * (1 - math.exp(-1.05 * t / len(DIRS) / MOST))
            return memo[k]
        m = it.mesh
        thr, lmin, iters = it.refine
        for step in range(iters + 1):
            fn, mids, vals = [], [], []
            for f in m.F:
                a, b, c = (Vector(m.V[i]) for i in f)
                n = (b - a).cross(c - a).normalized()
                q = (a + b + c) / 3
                fn.append(n), mids.append(q)
                vals.append([occ(m.V[i], n, q) for i in f])
            soft = {}
            for k, f in enumerate(m.F):   # popcorn and foam: one shade per point, no facets
                if m.S[k] in (2, 3):
                    for i, v in zip(f, vals[k]):
                        soft.setdefault(key(m.V[i]), []).append(v)
            if soft:
                for k, f in enumerate(m.F):
                    if m.S[k] in (2, 3):
                        vals[k] = [sum(soft[key(m.V[i])]) / len(soft[key(m.V[i])]) for i in f]
            if step == iters or it.ao == 0:
                break
            split = set()
            for k, f in enumerate(m.F):
                for i in range(3):
                    a, b = Vector(m.V[f[i]]), Vector(m.V[f[(i + 1) % 3]])
                    if (a - b).length < lmin:
                        continue
                    if abs(occ(tuple((a + b) / 2), fn[k], mids[k]) - (vals[k][i] + vals[k][(i + 1) % 3]) / 2) > thr:
                        split.add(frozenset((key(a), key(b))))
            if not split:
                break
            divide(m, split)
        it.sky = []
        for k, f in enumerate(m.F):
            sh = SHADE_POP if m.S[k] == 3 else SHADE
            ao = 0 if it.lit and lum(m.C[k][0]) > .935 else it.ao   # white crumbs on a floor stay white: darker ones would hide Curse green
            m.C[k] = [tuple(c * (1 - ao * o * (1 - s)) for c, s in zip(col, sh)) for col, o in zip(m.C[k], vals[k])]
            row = []
            for i in f:
                kk = ('s', key(m.V[i]), round(fn[k].x, 1), round(fn[k].y, 1), round(fn[k].z, 1))
                if kk not in memo:
                    p = pl(m.V[i])
                    wn = pl.m.to_3x3().normalized() @ fn[k]
                    wp = Vector(p) + (Vector(pl(mids[k])) - Vector(p)) * 0.05
                    h = cast.ray_cast(wp + wn * .05, wn, 3.4) if cast else (None,)
                    wp = wp + wn * (3.0 if h[0] is None else max(.2, h[3] / 2))   # the engine's sky light is coarse: it is felt 3 studs off the face
                    memo[kk] = (sum(1 for d in UP if cast and cast.ray_cast(wp, d, 60.0)[0] is not None) / len(UP)) ** LOOK_FIT['roof'] if not it.solo else 0.0
                row.append(memo[kk])
            it.sky.append(row)
        if it.lit:
            m.C = [[under(c, it.lit) for c in row] for row in m.C]
    return items


def lum(c):
    return float(lin(np.array(c, float)) @ np.array([.2126, .7152, .0722]))


def under(c, cap):
    l, foot = lum(c), cap - .03
    if not foot < l < .32 or min(c) > .56 * max(c):   # pale crumbs and flour are not light
        return c
    cap = foot + .03 * (1 - math.exp((foot - l) / .03))   # a soft ceiling, so the grain stays
    f = lambda v: 12.92 * v if v <= .0031308 else 1.055 * v ** (1 / 2.4) - .055
    return tuple(f(float(lin(np.array(v, float))) * cap / l) for v in c)


def divide(m, split):
    F, C, S, mid = [], [], [], {}

    def cut(i, j):
        k = (min(i, j), max(i, j))
        if k not in mid:
            mid[k] = len(m.V)
            m.V.append(tuple((a + b) / 2 for a, b in zip(m.V[i], m.V[j])))
        return mid[k]
    half = lambda a, b: tuple((x + y) / 2 for x, y in zip(a, b))
    for f, c, s in zip(m.F, m.C, m.S):
        e = [frozenset((key(m.V[f[i]]), key(m.V[f[(i + 1) % 3]]))) in split for i in range(3)]
        n = sum(e)
        if n == 0:
            out = [(f, c)]
        else:
            r = 0 if n == 3 else e.index(True) if n == 1 else (e.index(False) + 1) % 3
            a, b, d = f[r], f[(r + 1) % 3], f[(r + 2) % 3]
            ca, cb, cd = c[r], c[(r + 1) % 3], c[(r + 2) % 3]
            ab = cut(a, b)
            if n == 1:
                out = [((a, ab, d), [ca, half(ca, cb), cd]), ((ab, b, d), [half(ca, cb), cb, cd])]
            else:
                bd = cut(b, d)
                x, y = half(ca, cb), half(cb, cd)
                if n == 2:
                    out = [((ab, b, bd), [x, cb, y]), ((a, ab, bd), [ca, x, y]), ((a, bd, d), [ca, y, cd])]
                else:
                    da = cut(d, a)
                    z = half(cd, ca)
                    out = [((a, ab, da), [ca, x, z]), ((ab, b, bd), [x, cb, y]), ((da, bd, d), [z, y, cd]), ((ab, bd, da), [x, y, z])]
        for g, k in out:
            F.append(tuple(g)), C.append(list(k)), S.append(s)
    m.F, m.C, m.S = F, C, S


# ---- export ----------------------------------------------------------------------------------------------------------------
def seen_all(c):
    """the colours as stored, then as the fitted look shows them on a roof and a wall in the sun, facing it, in shade and indoors"""
    f = LOOK_FIT
    amb, sun = np.array(f['amb']), np.array(f['sun'])
    return [np.asarray(c, float)] + [grade(lin(c) * l) for l in (amb + .775 * sun, amb + .446 * sun, amb + sun, amb, np.array(f['room']))]


def clearance(c, res):
    """smallest RGB distance (of 255) from the reserved colours, in every light"""
    r = np.asarray(res, float)
    return np.min([np.linalg.norm(s[:, None] - r[None], axis=2).min(1) for s in seen_all(c)], axis=0) * 255


def keep_clear(items, res, own, want=71.3):
    """Painted shade and mixed tones can slide a corner nearer than 70 to a reserved colour. Every such corner takes the nearest colour
    that stays clear. own = {mesh name}: these may carry raspberry itself."""
    from kit_pics import R as RASP
    rnd = np.random.default_rng(5)
    moved, table = [], {}
    for it in items:
        if it.neon:
            continue
        keys = sorted({tuple(round(v * 255) for v in c) for row in it.mesh.C for c in row} - set(table))
        if keys:
            K = np.array(keys, float) / 255
            for k, d in zip(keys, clearance(K, res)):
                table[k] = None if d >= want else k
        ras = set()
        if it.name in own:
            for r in RASP:
                a, b = np.array(r), np.array(r) * np.array(SHADE)
                for k in {tuple(round(v * 255) for v in c) for row in it.mesh.C for c in row}:
                    q = np.array(k) / 255
                    t = np.clip((q - a) @ (b - a) / ((b - a) @ (b - a)), 0, 1)
                    if np.linalg.norm(a + t * (b - a) - q) < .012:
                        ras.add(k)

        def fix(c):
            k = tuple(round(v * 255) for v in c)
            v = table[k]
            if v is None or k in ras:
                return c
            if v == k:   # first time: look for the nearest clear colour
                q = np.array(k) / 255
                for sg in (.02, .05, .1):
                    C = np.clip(q + rnd.normal(0, sg, (3000, 3)), 0, 1)
                    ok = C[clearance(C, res) >= want]
                    if len(ok):
                        break
                n = ok[np.linalg.norm(ok - q, axis=1).argmin()]
                moved.append(np.linalg.norm(n - q) * 255)
                table[k] = v = tuple(float(x) for x in n)
            return v
        it.mesh.C = [[fix(c) for c in row] for row in it.mesh.C]
    if moved:
        print(f'CLEAR {len(moved)} shades of {len(table)} moved off a reserved colour, {np.mean(moved):.1f} of 255 on average, {max(moved):.1f} at most', flush=True)


def arrays(m):
    """The mesh dict glb.py wants."""
    N, C, ni, ci = [], [], {}, {}
    V, vi = [], {}
    PI, NI, CI = [], [], []
    for f, c, n in zip(m.F, m.C, m.normals()):
        P_ = [tuple(round(x, 4) for x in m.V[i]) for i in f]
        a, b, d = (Vector(p) for p in P_)
        if (b - a).cross(d - a).length < 2e-6:   # no area left after rounding: importers drop such a sliver and the counts no longer agree
            continue
        for p, k, q in zip(P_, c, n):
            q = tuple(round(x, 3) for x in q)
            k = tuple(round(x * 255) / 255 for x in k)
            PI.append(vi.setdefault(p, len(vi)))
            NI.append(ni.setdefault(q, len(ni)))
            CI.append(ci.setdefault(k, len(ci)))
    return dict(V=list(vi), N=list(ni), C=list(ci), PI=PI, NI=NI, CI=CI)


def placed(it):
    """(centre, 3 x 3 rotation rows, size) of every MeshPart, as Studio needs them."""
    lo, hi = it.mesh.bounds()
    mid = tuple((a + b) / 2 for a, b in zip(lo, hi))
    out = []
    for pl in it.places:
        r = pl.m.to_3x3().normalized()
        out.append(dict(pos=[round(v, 4) for v in pl(mid)], rot=[[round(v, 6) for v in row] for row in r],
                        size=[round((b - a) * pl.s, 4) for a, b in zip(lo, hi)]))
    return out


# ---- renders ---------------------------------------------------------------------------------------------------------------
def lin(c):
    c = np.asarray(c, float)
    return np.where(c <= 0.04045, c / 12.92, ((c + 0.055) / 1.055) ** 2.4)


def grade(L):
    """light x albedo (linear) -> what Studio shows, 0 to 1"""
    f = LOOK_FIT
    L = L / (1 + f['knee'] * L)
    x = np.where(L <= 0.0031308, 12.92 * L, 1.055 * np.clip(L, 1e-9, None) ** (1 / 2.4) - 0.055)
    x = (x - f['pivot']) * (1 + f['contrast']) + f['pivot']
    return np.clip(f['toe'] * np.logaddexp(0, stronger(x, f['sat']) / f['toe']), 0, 1)   # a soft foot: the engine has no hard black


def stronger(x, s):
    g = (x @ np.array([0.299, 0.587, 0.114]))[..., None]
    return g + (x - g) * (1 + s)


def neon_light(rgb):
    """what a Neon part of this colour sends to the camera"""
    return np.maximum(stronger(LOOK_FIT['neon'] * lin(rgb) ** LOOK_FIT['neon_pow'], LOOK_FIT['neon_sat']), 0)


def as_seen(rgb, sun=1.0, up=1.0, indoor=0.0, neon=False):
    """sRGB 0 to 1 of a flat colour under the map's Look; up = how squarely the sun hits it (0 to 1)"""
    f = LOOK_FIT
    a = lin(rgb)
    if neon:
        return grade(neon_light(rgb))
    k = np.array(f['amb']) * (1 - indoor) + np.array(f['room']) * indoor + sun * up * np.array(f['sun'])
    return grade(a * k)


def b3(p):
    return (p[0], -p[2], p[1])


class Studio:
    def __init__(self, items, sun, res=(1280, 720), samples=20):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        self.sc = sc = bpy.context.scene
        self.mat = {}
        self.obs = []
        for it in items:
            me = self.mesh(it)
            for pl in it.places:
                ob = bpy.data.objects.new(it.name, me)
                c = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
                ob.matrix_world = c @ pl.m @ c.inverted()
                ob.visible_shadow = it.cast and not it.neon
                ob['item'] = it.name
                sc.collection.objects.link(ob)
                self.obs.append(ob)
        L = bpy.data.lights.new('sun', 'SUN')
        L.energy = math.pi
        L.color = LOOK_FIT['sun']
        L.angle = math.radians(1.6)
        so = bpy.data.objects.new('sun', L)
        so.rotation_euler = Vector(b3(sun)).to_track_quat('Z', 'Y').to_euler()
        sc.collection.objects.link(so)
        self.light = L
        w = bpy.data.worlds.new('w')
        sc.world = w
        w.use_nodes = True
        bg = w.node_tree.nodes.get('Background')
        bg.inputs[0].default_value = (0.62, 0.90, 1.35, 1)
        lp = w.node_tree.nodes.new('ShaderNodeLightPath')   # seen by the camera past the walls, lights nothing
        w.node_tree.links.new(lp.outputs['Is Camera Ray'], bg.inputs[1])
        sc.render.engine = 'CYCLES'
        sc.cycles.samples = samples
        sc.cycles.use_denoising = False
        sc.cycles.use_adaptive_sampling = False
        sc.cycles.max_bounces = 0
        sc.cycles.transparent_max_bounces = 16
        sc.cycles.filter_width = 1.3
        try:
            pr = bpy.context.preferences.addons['cycles'].preferences
            pr.compute_device_type = 'METAL'
            pr.get_devices()
            for d in pr.devices:
                d.use = True
            sc.cycles.device = 'GPU'
        except Exception as ex:
            print('CPU render', ex)
        sc.view_settings.view_transform = 'Raw'
        sc.render.resolution_x, sc.render.resolution_y = res
        sc.render.image_settings.file_format = 'OPEN_EXR'
        sc.render.image_settings.color_depth = '32'
        sc.render.use_persistent_data = True
        cam = bpy.data.cameras.new('c')
        cam.clip_start, cam.clip_end, cam.sensor_fit = 0.1, 4000, 'VERTICAL'
        self.cam, self.co = cam, bpy.data.objects.new('c', cam)
        sc.collection.objects.link(self.co)
        sc.camera = self.co

    def material(self, neon=None, glass=False):
        k = (neon, glass)
        if k in self.mat:
            return self.mat[k]
        m = bpy.data.materials.new('m')
        m.use_nodes = True
        nt = m.node_tree
        nt.nodes.clear()
        nd, ln = nt.nodes.new, nt.links.new
        out = nd('ShaderNodeOutputMaterial')
        em = nd('ShaderNodeEmission')

        def mixed(kind, fac, x, y):   # colour maths: a node, a number triple or a socket on each side
            m_ = nd('ShaderNodeMix')
            m_.data_type, m_.blend_type = 'RGBA', kind
            ln(fac, m_.inputs[0]) if hasattr(fac, 'node') else setattr(m_.inputs[0], 'default_value', fac)
            for so, v in zip([q for q in m_.inputs if q.type == 'RGBA'], (x, y)):
                ln(v, so) if hasattr(v, 'node') else setattr(so, 'default_value', (*v, 1))
            return [q for q in m_.outputs if q.type == 'RGBA'][0]
        cd, pw, lp = nd('ShaderNodeCameraData'), nd('ShaderNodeMath'), nd('ShaderNodeLightPath')
        pw.operation = 'POWER'
        pw.inputs[0].default_value = math.exp(-LOOK_FIT['fade'])
        ln(cd.outputs['View Distance'], pw.inputs[1])
        clear = pw.outputs[0]   # the share of a colour that distance leaves
        ln(lp.outputs['Is Camera Ray'], em.inputs[1])   # without this every wall lights its neighbours: that made the first renders too bright in shade
        if neon:
            ln(mixed('MIX', clear, LOOK_FIT['haze'], neon_light(neon)), em.inputs[0])
            sh = em
        else:
            at, sk = nd('ShaderNodeAttribute'), nd('ShaderNodeAttribute')
            at.attribute_name, sk.attribute_name = 'Alb', 'Ind'
            df, ad = nd('ShaderNodeBsdfDiffuse'), nd('ShaderNodeAddShader')
            ln(mixed('MIX', clear, (0, 0, 0), at.outputs[0]), df.inputs[0])
            ln(mixed('MIX', clear, LOOK_FIT['haze'], mixed('MULTIPLY', 1.0, at.outputs[0], mixed('MIX', sk.outputs[2], LOOK_FIT['amb'], LOOK_FIT['room']))), em.inputs[0])
            ln(df.outputs[0], ad.inputs[0])
            ln(em.outputs[0], ad.inputs[1])
            sh = ad
        ge, tr, ms = nd('ShaderNodeNewGeometry'), nd('ShaderNodeBsdfTransparent'), nd('ShaderNodeMixShader')
        ln(ge.outputs['Backfacing'], ms.inputs[0])
        ln(sh.outputs[0], ms.inputs[1])
        ln(tr.outputs[0], ms.inputs[2])
        last = ms
        if glass:
            m2 = nd('ShaderNodeMixShader')
            m2.inputs[0].default_value = glass
            ln(tr.outputs[0], m2.inputs[1])
            ln(ms.outputs[0], m2.inputs[2])
            last = m2
        ln(last.outputs[0], out.inputs[0])
        self.mat[k] = m
        return m

    def mesh(self, it):
        m = it.mesh
        me = bpy.data.meshes.new(it.name)
        me.from_pydata([b3(p) for p in m.V], [], m.F)
        me.polygons.foreach_set('use_smooth', [True] * len(m.F))
        nn = [b3(q) for row in m.normals() for q in row]
        me.normals_split_custom_set(nn)
        a = me.color_attributes.new('Alb', 'FLOAT_COLOR', 'CORNER')
        cc = np.ones((len(m.F) * 3, 4), np.float32)
        cc[:, :3] = lin(np.array([c for row in m.C for c in row]))
        a.data.foreach_set('color', cc.ravel())
        s = me.attributes.new('Ind', 'FLOAT', 'CORNER')
        s.data.foreach_set('value', np.array(it.sky if it.sky else [[0.0] * 3] * len(m.F), np.float32).ravel())
        me.materials.append(self.material(it.neon, getattr(it, 'glass', False)))
        return me

    def shot(self, path, eye, face=None, at=None, pitch=0.0, fov=70.0, shadows=True, ortho=None):
        self.light.use_shadow = shadows
        self.co.location = b3(eye)
        if ortho:
            self.cam.type, self.cam.ortho_scale = 'ORTHO', ortho
            self.co.rotation_euler = (0, 0, 0)
        else:
            self.cam.type = 'PERSP'
            self.cam.angle_y = math.radians(fov)
            if at is not None:
                self.co.rotation_euler = (Vector(b3(at)) - Vector(b3(eye))).to_track_quat('-Z', 'Y').to_euler()
            else:
                self.co.rotation_euler = (math.radians(90 + pitch), 0, -math.radians(face))
        exr = path + '.exr'
        self.sc.render.filepath = exr
        bpy.ops.render.render(write_still=True)
        im = bpy.data.images.load(exr)
        w, h = im.size
        px = np.empty(w * h * 4, np.float32)
        im.pixels.foreach_get(px)
        bpy.data.images.remove(im)
        os.remove(exr)
        L = px.reshape(h, w, 4)[::-1, :, :3].astype(float)
        png(path + '.png', grade(bloom(L)))


def blur(a, s):
    n = int(s * 3) | 1
    k = np.exp(-0.5 * ((np.arange(n) - n // 2) / s) ** 2)
    k /= k.sum()
    p = n // 2
    a = np.pad(a, ((p, p), (0, 0), (0, 0)), 'edge')
    a = np.apply_along_axis(lambda r: np.convolve(r, k, 'valid'), 0, a)
    a = np.pad(a, ((0, 0), (p, p), (0, 0)), 'edge')
    return np.apply_along_axis(lambda r: np.convolve(r, k, 'valid'), 1, a)


def bloom(L):
    """KitchenBloom (intensity 0.5, size 22, threshold 1.3), set by the halos round the graybox's lamp, vent and windows: light over 4.9 spreads,
    clipped at 10, in its own hue. White in the sun lies just at 4.9 and hardly glows."""
    top = L.max(2, keepdims=True)
    hot = np.minimum(L, 10) * np.clip(np.minimum(top, 10) - 4.9, 0, None) / np.maximum(top, 1e-6)
    if hot.max() <= 0:
        return L
    s = L.shape[0] / 720
    small = hot[::4, ::4]
    b = 0.6 * blur(small, 1.0 * s) + 0.4 * blur(small, 2.75 * s)
    b = np.repeat(np.repeat(b, 4, 0), 4, 1)[:L.shape[0], :L.shape[1]]
    return L + 1.3 * b


def png(path, x):
    a = (np.clip(x, 0, 1) * 255 + 0.5).astype(np.uint8)
    h, w = a.shape[:2]
    raw = b''.join(b'\0' + a[y].tobytes() for y in range(h))
    ch = lambda t, d: struct.pack('>I', len(d)) + t + d + struct.pack('>I', zlib.crc32(t + d))
    open(path, 'wb').write(b'\x89PNG\r\n\x1a\n' + ch(b'IHDR', struct.pack('>IIBBBBB', w, h, 8, 2, 0, 0, 0)) + ch(b'IDAT', zlib.compress(raw, 4)) + ch(b'IEND', b''))
