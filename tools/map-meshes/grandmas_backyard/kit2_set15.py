# Grandma's Backyard kit 2, set 15 (#99 round 9 style fix): the hero blossom canopy as faceted low-poly lobes. Headless:
#   blender -b --factory-startup --python tools/map-meshes/grandmas_backyard/kit2_set15.py -- <out dir> [--render] [--variant A|B]
#       builds and checks both variants (or one) and, with --render, writes qa15/<view>_<variant>.jpg
#   ... kit2_set15.py -- <upload dir> --export15 A [--render]
#       writes grandmas_backyard_map_meshes_15a.glb (CanopyFacetA, CanopyBlossomsA) and manifest_15a.json; B the same
# Set 15: each of the nine kit 1 canopy puffs (kit.CANOPY_PUFFS) becomes one faceted lobe (an icosphere of level 2, level 3
# on the big centre lobe, turned, every vertex jittered 2 to 5 percent of the radius, fitted to the puff's centre and
# radii), the lobes are joined into one closed shell (exact boolean union, so no faces hide inside another lobe), the shell
# is cut flat at kit.CANOPY_CUT (the underside, one darker tone) and every face takes its tone from its facet normal. The
# ten lantern twigs are rebuilt as faceted Cocoa limbs with today's tip points, and the set 12 blossom clusters are
# rebuilt on the new facets (CanopyBlossoms). Two colour variants: A Berry (today's ramp) and B Cherry (softer pastel).
# kit.py, kit2.py, kit2_set13.py and kit2_set14.py are not changed: set 14 is loaded as a module (its main only runs as a
# script), kit2 comes with it, set 13 is loaded without its last line for the render context only. Roblox axes in every
# call (x east, y up, z south, studs), flat sRGB vertex colours, flat shading, no random module (Rng from kit2).
import bpy, bmesh, sys, os, json, math, types, importlib.util
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE); sys.dont_write_bytecode = True
_spec = importlib.util.spec_from_file_location('kit2_set14', os.path.join(HERE, 'kit2_set14.py'))
S14 = importlib.util.module_from_spec(_spec); _spec.loader.exec_module(S14)
K2 = S14.K2; K = S14.K
B, ci, Build, Rng, Piece, Mesh12 = K2.B, K2.ci, K2.Build, K2.Rng, K2.Piece, K2.Mesh12
R3, bmesh_of, close_pairs = S14.R3, S14.bmesh_of, S14.close_pairs

ARGV = K.argv; OUT = K.OUT; RENDER = '--render' in ARGV
def _after(flag):
    return ARGV[ARGV.index(flag) + 1].upper() if flag in ARGV and ARGV.index(flag) + 1 < len(ARGV) else None
EXPORT15 = _after('--export15')
VARIANTS = [EXPORT15] if EXPORT15 else ([_after('--variant')] if _after('--variant') else ['A', 'B'])
QA = os.path.join(OUT, 'qa15')

# =============================================================== colours
for _n, _h in (('S15AXL', 'FFC9E0'),                                                    # A: one step over BerryL
               ('S15BXL', 'FDDDE6'), ('S15BL', 'FAC6D5'), ('S15BM', 'F3A5BE'), ('S15BS', 'E087A9'), ('S15BD', 'BC6A8E'),
               ('S15BWhiteS', 'F7E2EA'), ('S15BRose', 'E0709E'), ('S15BRoseD', 'C95B8A'), ('S15BRoseL', 'EA8BB2')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))
# lobe ramp per variant: extra light, light (faces up), mid (sides), shade (faces down), underside cap
RAMP = {'A': ('S15AXL', 'BerryL', 'Berry', 'BerryS', 'BerryD'),
        'B': ('S15BXL', 'S15BL', 'S15BM', 'S15BS', 'S15BD')}
# blossom petal pairs (tips, inner) per pick, the cream centres, the leaf pairs as set 12
PETALS = {'A': (('C12PinkL', 'C12Pink'), ('C12Pink', 'C12PinkD'), ('C12PinkD', 'BerryD')),
          'B': (('Daisy', 'S15BWhiteS'), ('Daisy', 'S15BWhiteS'), ('S15BRoseL', 'S15BRose'), ('Daisy', 'S15BWhiteS'), ('S15BRose', 'S15BRoseD'))}
CENTRES = ('Daisy', 'DaisyS')
LEAVES = (('SageS', 'SageD'), ('LeafM', 'SageS'), ('SageS', 'SageD'))

# =============================================================== today's numbers
CUT = K.CANOPY_CUT
TODAY_SIZE = (41.965, 27.454, 39.53); TODAY_CENTRE = (-0.017, 30.527, 2.735)     # the kit 1 Canopy MeshPart as placed
# 04_Dressing.Meshes.Kit2.Detail9.Lanterns LanternBody_1..10 as placed (read from Studio, 2026-12-19): position, R00, R02
LANTERN_PARTS = (((2.995, 22.861, -16.988), 0.173648, 0.984808), ((16.609, 21.861, -14.955), 0.743145, 0.669131),
                 ((20.935, 23.061, -2.2), 0.994522, 0.104528), ((14.544, 21.661, 9.088), 0.848048, -0.529919),
                 ((7.901, 22.661, 21.707), 0.34202, -0.939693), ((-5.623, 22.061, 19.61), -0.275637, -0.961262),
                 ((-19.109, 23.161, 14.93), -0.788011, -0.615661), ((-19.538, 21.761, 0.682), -0.999391, -0.034899),
                 ((-19.538, 22.761, -14.195), -0.809017, 0.587785), ((-5.315, 21.961, -16.358), -0.309017, 0.951056))
TRUNK_PART = (-0.524, 10.035, -0.214)          # Kit2.Detail.BlossomTrunk position (Studio); its build is in map axes

LOBE_SUB = (3, 2, 2, 2, 2, 2, 2, 2, 2)          # icosphere level per CANOPY_PUFFS entry (the first is the big centre lobe)
LOBE_GROW = 1.03                                # vertex extents over the puff radii (facets sag about 2 to 7 percent inside)
LOBE_JIT = (0.02, 0.05)                         # jitter length, share of the radius
LOBE_TILT = 0.5                                 # random tilt of each icosphere (radians), plus a free turn about y
FLIP = 0.07                                     # share of faces painted one step lighter or darker
CAP = {'CanopyFacet': 18000, 'CanopyBlossoms': 12000}
PETAL_SLOPE = 0.231                             # the petal faces that touch the sunk base rise at least 13 degrees off the facet
OVERHANG = 0.5                                  # a part may stand at most this much further off the surface than off its own facet
LAN_CANOPY = 0.3; LAN_BLOSSOM = 0.6; TIP_NEED = 0.4; TWIG_TOL = 0.05

def today_canopy():
    """kit2's cb_canopy (the kit 1 canopy moved onto the placed MeshPart, about 0.0004 off) and its twigs."""
    if not hasattr(today_canopy, 'v'): today_canopy.v = K2.cb_canopy()
    return today_canopy.v

# =============================================================== lanterns (set 14 meshes, placed as in Studio)
def lantern_meshes():
    """LanternBody split into body and hook, and LanternGlowCore, in their local axes (pivot = hook point), plus the
    centre_from_origin of LanternBody (the MeshPart position is the hook CFrame times it)."""
    if not hasattr(lantern_meshes, 'v'):
        lb = S14.lantern_body(); lb.finish(); core = S14.lantern_core(); core.finish()
        body = Build('Body'); hook = Build('Hook')
        for nm, p in lb.pieces.items(): (hook if nm == 'Hook' else body).pieces[nm] = p
        cfo = Vector((0.0, (lb.lo.z + lb.hi.z) / 2, 0.0))
        lantern_meshes.v = (lb, body, hook, core, cfo)
    return lantern_meshes.v

def lantern_mats():
    """Per lantern: (Blender matrix from the local axes to the map, hook point in the map)."""
    lb, body, hook, core, cfo = lantern_meshes(); out = []
    for pos, r00, r02 in LANTERN_PARTS:
        hp = (pos[0], pos[1] - cfo.y, pos[2])                          # the turn is about y only
        out.append((Matrix.Translation(B(hp)) @ S14.yaw_mat(r00, r02), hp))
    return out

def lantern_trees():
    """BVH of all ten placed bodies (with and without the hook) and the per lantern body bmeshes."""
    if not hasattr(lantern_trees, 'v'):
        lb, body, hook, core, cfo = lantern_meshes(); bodies = []; whole = bmesh.new()
        for M, hp in lantern_mats():
            bb = bmesh_of(body, M); bodies.append(bb)
            me = bpy.data.meshes.new('t'); bmesh_of(lb, M).to_mesh(me); whole.from_mesh(me); bpy.data.meshes.remove(me)
        whole.normal_update(); lantern_trees.v = (BVHTree.FromBMesh(whole), bodies, whole)
    return lantern_trees.v

# =============================================================== faceted lobes
DENT_NEED = 0.36; DENT_REACH = 2.5; DENT_STEP = 0.06
def dent(t, c):
    """Pull the vertices of one lobe (bmesh t, Blender axes, centre c) toward its centre, a little at a time and most
    where they are nearest, until every placed lantern body is DENT_NEED clear of the lobe with no crossing. Returns the
    largest pull (studs)."""
    lt, bodies, whole = lantern_trees(); btrees = [BVHTree.FromBMesh(bb) for bb in bodies]
    start = {v.index: v.co.copy() for v in t.verts}
    for _ in range(200):
        tt = t.copy(); bmesh.ops.triangulate(tt, faces=tt.faces[:]); tree = BVHTree.FromBMesh(tt); bad = []
        for bb, btr in zip(bodies, btrees):
            g, x = gap_both(tt, tree, bb, btr)
            if g < DENT_NEED or x: bad.append(btr)
        tt.free()
        if not bad: break
        for v in t.verts:
            d = min(btr.find_nearest(v.co)[3] for btr in bad)
            if d < DENT_REACH:
                r = v.co - c; v.co = c + r * (1 - DENT_STEP * (1 - d / DENT_REACH) / r.length)
    else:
        raise AssertionError('dent did not clear the lanterns')
    return max((v.co - start[v.index]).length for v in t.verts)

def lobe_shell(seed=1501):
    """The nine lobes as one closed shell (Blender axes, map coordinates), cut at CUT, with face layers col (a ramp
    role 0..4 for now), sm (0) and lob (the lobe index, -1 on the cap). Returns (bm, per lobe fit report)."""
    off = today_canopy()[1]; rng = Rng(seed); obs = []; fit = []
    for k, (x, y, z, rx, ry, rz) in enumerate(K.CANOPY_PUFFS):
        t = bmesh.new(); bmesh.ops.create_icosphere(t, subdivisions=LOBE_SUB[k], radius=1.0)
        rot = Matrix.Rotation(rng.r(0, 2 * math.pi), 3, 'Z') @ Matrix.Rotation(rng.r(-LOBE_TILT, LOBE_TILT), 3, 'X')
        qs = []
        for v in t.verts:
            while True:
                d = Vector((rng.r(-1, 1), rng.r(-1, 1), rng.r(-1, 1)))
                if 0.15 < d.length <= 1.0: break
            qs.append(rot @ v.co + d.normalized() * rng.r(*LOBE_JIT))
        lo = [min(q[i] for q in qs) for i in range(3)]; hi = [max(q[i] for q in qs) for i in range(3)]
        c = Vector(B((x + off[0], y + off[1], z + off[2]))); rad = (rx, rz, ry)          # Blender axes x, y (= -z), z (= y)
        for v, q in zip(t.verts, qs):
            v.co = c + Vector(tuple((q[i] - (lo[i] + hi[i]) / 2) / ((hi[i] - lo[i]) / 2) * rad[i] * LOBE_GROW for i in range(3)))
        pull = dent(t, c)
        cl = t.faces.layers.int.new('col'); sm = t.faces.layers.int.new('sm'); lb = t.faces.layers.int.new('lob')
        t.normal_update()
        for f in t.faces:
            ny = f.normal.z; role = 1 if ny > 0.45 else (3 if ny < -0.25 else 2)
            if rng.f() < FLIP:
                up = rng.f() < 0.5; role = role - 1 if up else role + 1
            f[cl] = role; f[sm] = 0; f[lb] = k
        vs = [R3(v.co) for v in t.verts]
        vlo = [min(q[i] for q in vs) for i in range(3)]; vhi = [max(q[i] for q in vs) for i in range(3)]
        cen = [(vlo[i] + vhi[i]) / 2 - off[i] for i in range(3)]; rr = [(vhi[i] - vlo[i]) / 2 for i in range(3)]
        fit.append({'lobe': k, 'faces': len(t.faces), 'dent_max_pull': round(pull, 3), 'centre': [round(v, 3) for v in cen], 'puff_centre': [x, y, z],
                    'radii': [round(v, 3) for v in rr], 'puff_radii': [rx, ry, rz],
                    'centre_err_pct_of_radius': round(max(abs(cen[0] - x) / rx, abs(cen[1] - y) / ry, abs(cen[2] - z) / rz) * 100, 2),
                    'radii_err_pct': [round((rr[0] / rx - 1) * 100, 2), round((rr[1] / ry - 1) * 100, 2), round((rr[2] / rz - 1) * 100, 2)]})
        me = bpy.data.meshes.new(f's15lobe{k}'); t.to_mesh(me); t.free()
        ob = bpy.data.objects.new(f's15lobe{k}', me); bpy.context.scene.collection.objects.link(ob); obs.append(ob)
    coll = bpy.data.collections.new('s15ops'); bpy.context.scene.collection.children.link(coll)
    for ob in obs[1:]: coll.objects.link(ob)
    mod = obs[0].modifiers.new('union', 'BOOLEAN'); mod.operation = 'UNION'; mod.operand_type = 'COLLECTION'; mod.collection = coll
    mod.solver = 'EXACT'
    dg = bpy.context.evaluated_depsgraph_get(); me2 = bpy.data.meshes.new_from_object(obs[0].evaluated_get(dg))
    bm = bmesh.new(); bm.from_mesh(me2); bpy.data.meshes.remove(me2)
    for ob in obs:
        me = ob.data; bpy.data.objects.remove(ob); bpy.data.meshes.remove(me)
    bpy.data.collections.remove(coll)
    assert 'col' in bm.faces.layers.int and 'lob' in bm.faces.layers.int, 'the boolean dropped the face layers'
    cl = bm.faces.layers.int['col']; sm = bm.faces.layers.int['sm']; lb = bm.faces.layers.int['lob']
    zc = B((0, CUT + off[1], 0)).z
    r = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], plane_co=(0, 0, zc), plane_no=(0, 0, 1), clear_inner=True)
    edges = [e for e in r['geom_cut'] if isinstance(e, bmesh.types.BMEdge)]
    capf = bmesh.ops.triangle_fill(bm, edges=edges, use_beauty=True)
    for g in capf['geom']:
        if isinstance(g, bmesh.types.BMFace): g[cl] = 4; g[sm] = 0; g[lb] = -1
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:]); bm.normal_update()
    for g in capf['geom']:
        if isinstance(g, bmesh.types.BMFace) and g.normal.z > 0: g.normal_flip()
    bmesh.ops.dissolve_degenerate(bm, dist=1e-5, edges=bm.edges[:])
    bm.normal_update()
    nonman = sum(1 for e in bm.edges if not e.is_manifold)
    return bm, fit, {'cap_faces': sum(1 for g in capf['geom'] if isinstance(g, bmesh.types.BMFace)), 'non_manifold_edges': nonman}

def shell_cache():
    if not hasattr(shell_cache, 'v'): shell_cache.v = lobe_shell()
    return shell_cache.v

def twig_piece(p):
    """The ten lantern twigs as kit 1 builds them (from 1.5 inside to 1.3 outside today's surface, rising 0.3, radius 0.32
    to 0.22, six sides), now flat shaded. Returns [(today's tip, built tip)]."""
    twigs = today_canopy()[3]; out = []
    for p0, p1 in twigs:
        n0 = len(p.bm.verts); p.limb(p0, p1, 0.32, 0.22, 'Cocoa', sides=6, smooth=False)
        p.bm.verts.ensure_lookup_table(); ring = [R3(v.co) for v in p.bm.verts[n0 + 6:n0 + 12]]
        out.append((p1, tuple(sum(q[i] for q in ring) / 6 for i in range(3))))
    return out

def canopy_facet(variant):
    bm, fit, info = shell_cache(); ramp = RAMP[variant]
    b = Build('CanopyFacet' + variant); p = b.piece('Lobes')
    p.bm.free(); p.bm = bm.copy(); p.col = p.bm.faces.layers.int['col']; p.sm = p.bm.faces.layers.int['sm']
    roles = [0] * 5
    for f in p.bm.faces:
        roles[f[p.col]] += 1; f[p.col] = ci(ramp[f[p.col]])
    tw = b.piece('Twigs'); tips = twig_piece(tw)
    b.notes.update({'lobes': fit, 'shell': info, 'tones': dict(zip(('extra_light', 'light', 'mid', 'shade', 'underside'), [K.PAL[c] for c in ramp])),
                    'faces_per_role': dict(zip(('extra_light', 'light', 'mid', 'shade', 'underside'), roles)),
                    'twig_tips': [{'today': [round(v, 3) for v in a], 'built': [round(v, 3) for v in c], 'error': round(math.dist(a, c), 4)} for a, c in tips]})
    b.kind = 'canopy'
    return b

# =============================================================== blossom clusters on the facets
def cluster_faces(seed=1502):
    """The set 12 cluster rules (kit2.canopy_blossoms) on the faceted shell: a ring along the lower rim band of every lobe,
    a few on the flat underside and the rest on upper faces, 40 in all. Each blossom snaps to the facet under it and
    faces along that facet's normal; parts are sunk 0.05, at most 1.12 over the surface, never into a neighbouring lobe,
    0.63 clear of every lantern (body and hook) and twig, and every cluster centre 3.0 from them. Every sixth cluster is
    built 15 percent bigger. On the facets: no part stands more than OVERHANG further off the surface than off its own
    facet, the faces at the sunk base rise PETAL_SLOPE, and no part face lies within 0.02 of a same-facing facet. Returns faces [(points, out, role)] with role = ('petal', pick, i), ('centre', i) or
    ('leaf', pick, i), and the notes."""
    bm, fit, info = shell_cache(); off = today_canopy()[1]; twigs = today_canopy()[3]
    tree = BVHTree.FromBMesh(bm); lob = bm.faces.layers.int['lob']; bm.faces.ensure_lookup_table()
    ltree = lantern_trees()[0]; rng = Rng(seed)
    puffs = [(x + off[0], y + off[1], z + off[2], rx * LOBE_GROW, ry * LOBE_GROW, rz * LOBE_GROW) for (x, y, z, rx, ry, rz) in K.CANOPY_PUFFS]
    ycut = CUT + off[1]
    def implicit(q, skip=None):
        return min(((q[0] - cx) / rx) ** 2 + ((q[1] - cy) / ry) ** 2 + ((q[2] - cz) / rz) ** 2 for k, (cx, cy, cz, rx, ry, rz) in enumerate(puffs) if k != skip)
    def lclear(q):
        best = ltree.find_nearest(B(tuple(q)))[3]
        for p0, p1 in twigs:
            a = Vector(p0); d = Vector(p1) - a; t = max(0.0, min(1.0, (Vector(q) - a).dot(d) / d.length_squared))
            best = min(best, (Vector(q) - (a + d * t)).length - 0.32)
        return best
    def snap(q, n, reach=1.5, tol=0.35, dot=0.8):
        o = B(tuple(Vector(q) + Vector(n) * reach)); loc, nrm, idx, dist = tree.ray_cast(o, -B(tuple(n)), 2 * reach + 1.0)
        if loc is None or abs(dist - reach) > tol: return None
        nr = Vector((nrm.x, nrm.z, -nrm.y))
        if nr.dot(Vector(n)) < dot: return None
        return Vector((loc.x, loc.z, -loc.y)), nr, bm.faces[idx][lob]
    def height(q):
        loc, nrm, idx, dist = tree.find_nearest(B(tuple(q)))
        nr = Vector((nrm.x, nrm.z, -nrm.y)); lp = Vector((loc.x, loc.z, -loc.y))
        return dist if (Vector(q) - lp).dot(nr) >= 0 else -dist
    CL = 3.0
    cands = []
    for k, (cx, cy, cz, rx, ry, rz) in enumerate(puffs):                  # upper faces
        N = 900
        for i in range(N):
            yy = 1 - 2 * (i + 0.5) / N; rr = math.sqrt(1 - yy * yy); th = math.pi * (3 - math.sqrt(5)) * i
            d = (rr * math.cos(th), yy, rr * math.sin(th)); q = (cx + rx * d[0], cy + ry * d[1], cz + rz * d[2])
            n = Vector((d[0] / rx, d[1] / ry, d[2] / rz)).normalized()
            if q[1] < ycut + 1.6 or implicit(q, k) < 1.5 or n.y < 0.5: continue
            s_ = snap(q, n)
            if s_ is None or s_[2] != k or lclear(tuple(s_[0])) < CL: continue
            cands.append(('top', s_[0], s_[1], k))
    for k, (cx, cy, cz, rx, ry, rz) in enumerate(puffs):                  # the lower rim band, rings walked round each lobe
        for lvl, ny in enumerate((-0.15, -0.38, -0.6, -0.8)):
            for i in range(180):
                az = 2 * math.pi * i / 180 + lvl * 0.03; ch = math.sqrt(1 - ny * ny); n = Vector((ch * math.cos(az), ny, ch * math.sin(az)))
                den = math.sqrt((rx * n.x) ** 2 + (ry * n.y) ** 2 + (rz * n.z) ** 2)
                q = (cx + rx * rx * n.x / den, cy + ry * ry * n.y / den, cz + rz * rz * n.z / den)
                if q[1] < ycut + 1.0 or implicit(q, k) < 1.2: continue
                s_ = snap(q, n)
                if s_ is None or s_[2] != k or lclear(tuple(s_[0])) < CL: continue
                cands.append(('rim', s_[0], s_[1], k))
    for k, (cx, cy, cz, rx, ry, rz) in enumerate(puffs):                  # the flat underside, near its edge
        if cy - ry >= ycut: continue
        rc = math.sqrt(max(0.0, 1 - ((ycut - cy) / ry) ** 2))
        for i in range(48):
            a = 2 * math.pi * i / 48; f = 0.62 + 0.08 * (i % 2)
            q = (cx + rx * rc * f * math.cos(a), ycut, cz + rz * rc * f * math.sin(a))
            if implicit(q, k) < 1.15: continue
            s_ = snap(q, Vector((0, -1, 0)))
            if s_ is None or lclear(tuple(s_[0])) < CL: continue
            cands.append(('under', s_[0], s_[1], k))
    notes = {'candidates': {kk: sum(1 for c in cands if c[0] == kk) for kk in ('rim', 'top', 'under')}}
    order = list(range(len(cands))); n_rim = sum(1 for c in cands if c[0] == 'rim')
    rim_idx = [i for i in order if cands[i][0] == 'rim']; rest = [i for i in order if cands[i][0] != 'rim']
    for i in range(len(rest) - 1, 0, -1):
        j = int(rng.f() * (i + 1)); rest[i], rest[j] = rest[j], rest[i]
    order = rim_idx + rest
    faces = []; kept = []; placed = []; centres = []
    quota = {'rim': 27, 'under': 6, 'top': 10}; gap = {'rim': 5.8, 'under': 7.5, 'top': 8.5}; TOTAL = 40
    def frame(n):
        n = Vector(n).normalized(); a = Vector((0, 1, 0)) if abs(n.y) < 0.9 else Vector((1, 0, 0))
        u = a.cross(n).normalized(); w = n.cross(u); return u, w, n
    def blossom_pts(at, n, R, ph, hs, lift=0.0):
        u, w, n = frame(n)
        P = lambda r, a, h: at + u * (r * math.cos(a)) + w * (r * math.sin(a)) + n * (h * hs + lift * (r / R) ** 0.5)
        Pb = lambda r, a, h: at + u * (r * math.cos(a)) + w * (r * math.sin(a)) + n * (max(h * hs, PETAL_SLOPE * r - 0.05) + lift * (r / R) ** 0.5)
        base = at - n * 0.05; F = []
        for i in range(5):
            a0 = ph + 2 * math.pi * i / 5; hw = 2 * math.pi / 5 * 0.5
            L1 = Pb(0.4 * R, a0 - hw * 1.0, 0.03); L2 = P(0.9 * R, a0 - hw * 0.85, 0.15); R2 = P(0.9 * R, a0 + hw * 0.85, 0.15); R1 = Pb(0.4 * R, a0 + hw * 1.0, 0.03)
            T = P(1.0 * R, a0, 0.2); C = Pb(0.58 * R, a0, 0.06); rim = [base, L1, L2, T, R2, R1]
            for j in range(6): F.append(([C, rim[j], rim[(j + 1) % 6]], 0 if j in (1, 2, 3) else 1))
        hx = [P(0.26 * R, ph + math.pi / 6 + 2 * math.pi * i / 6, 0.12) for i in range(6)]; top = P(0, 0, 0.24)
        for i in range(6): F.append(([top, hx[i], hx[(i + 1) % 6]], 2 + i % 2))
        return F, n
    def tuft_pts(at, n, dirv, L, W, hs):
        u, w, n = frame(n); d = (dirv - n * dirv.dot(n)).normalized(); s_ = n.cross(d)
        Q = lambda a, b_, h: at + d * a + s_ * b_ + n * (h * hs)
        Qb = lambda a, b_, h: Q(a, b_, max(h, PETAL_SLOPE * math.hypot(a, b_) - 0.04))     # the faces at the sunk base rise 13 degrees
        rim = [Q(0, 0, -0.04), Qb(0.32 * L, -0.5 * W, 0.04), Q(0.68 * L, -0.4 * W, 0.1), Q(L, 0, 0.14), Q(0.68 * L, 0.4 * W, 0.1), Qb(0.32 * L, 0.5 * W, 0.04)]
        c = Qb(0.45 * L, 0, 0.12)
        return [([c, rim[j], rim[(j + 1) % 6]], 0 if j < 3 else 1) for j in range(6)], n
    why = {'seam': 0, 'lantern': 0, 'low': 0, 'height': 0, 'overhang': 0, 'coplanar': 0, 'overlap': 0}
    def flat_on_facet(pts):
        """A part face that lies within 0.02 of a facet and faces the same way (the close pair check, both ways)."""
        P = [Vector(B(tuple(q))) for q in pts]; n_ = (P[1] - P[0]).cross(P[2] - P[0])
        if n_.length < 1e-12: return False
        n_.normalize(); cen = sum(P, Vector()) / 3
        for p0 in [cen] + [cen.lerp(v, t_) for v in P for t_ in (0.4, 0.8, 0.97)] + [cen.lerp((P[i] + P[i - 1]) / 2, 0.97) for i in range(3)]:
            for sg in (-1, 1):
                loc, nrm, idx, dist = tree.ray_cast(p0 - n_ * sg * 1e-3, n_ * sg, 0.024)
                if loc is not None and abs(nrm.dot(n_)) > 0.98: return True
        return False
    def part_ok(F, k, centre, rad, under, at, nn):
        pts = [q for f in F for q in f[0]]
        if not under and any(implicit(q, k) < 1.04 for q in pts): why['seam'] += 1; return False
        if min(lclear(tuple(q)) for q in pts) < LAN_BLOSSOM + 0.03: why['lantern'] += 1; return False
        if min(q.y for q in pts) < K2.CB_YMIN + 0.03: why['low'] += 1; return False
        hts = [height(q) for q in pts]
        if max(hts) > 1.12 or min(hts) < -0.12: why['height'] += 1; return False
        if max(h - (q - at).dot(nn) for h, q in zip(hts, pts)) > OVERHANG: why['overhang'] += 1; return False
        if any(flat_on_facet(f[0]) for f in F): why['coplanar'] += 1; return False
        if any((centre - c2).length < rad + r2 + 0.12 for c2, r2 in placed): why['overlap'] += 1; return False
        return True
    n_parts = {'blossoms': 0, 'leaves': 0}; rej = {'snap': 0, 'part': 0, 'few': 0}; big = 0
    for band in ('rim', 'under', 'top'):
        if band == 'top': quota['top'] = max(6, min(12, TOTAL - len(kept)))
        for i in order + order:
            bnd, q, n, k = cands[i]
            if bnd != band or quota[band] <= 0: continue
            if any((q - c2).length < min(gap[band], gap[b2]) for c2, b2 in centres): continue
            u, w, _ = frame(n); under = band == 'under'
            sc = 1.15 if len(kept) % 6 == 5 else 1.0
            nb = 4 + int(rng.f() * 3)
            Rc = rng.r(1.5, 1.8) * sc; spots = [(0.0, 0.0, Rc, 0.34)]; nr_ = nb - 1; a0 = rng.r(0, 2 * math.pi)
            Rs = [rng.r(1.2, 1.5) * sc for _ in range(nr_)]
            for j in range(nr_):
                a = a0 + 2 * math.pi * j / nr_ + rng.r(-0.1, 0.1); r = (1.0 if under else 0.78) * (Rc + Rs[j]) + (0.3 if nr_ >= 5 else 0.0)
                spots.append((r * math.cos(a), r * math.sin(a), Rs[j], 0.0 if j % 2 == 0 or (j == nr_ - 1 and nr_ % 2) else 0.16))
            parts = []
            for (x, y_, R_, lift) in spots:
                g = snap(tuple(q + u * x + w * y_), n, 3.0, 2.2, 0.7)
                if g is None: continue
                hs = 1.0 if under else R_ / 0.8
                F, nn = blossom_pts(g[0], g[1], R_, rng.r(0, 2 * math.pi), hs, 0.0 if under else lift)
                parts.append((F, nn, int(rng.f() * 30), 'b', g[0], R_ * 0.98, g[0]))
            if len(parts) < 4: rej['snap'] += 1; continue
            gaps_ = sorted(math.atan2(y_, x) for (x, y_, R_, lift) in spots[1:]); picks = []
            for j in range(len(gaps_)):
                a1, a2 = gaps_[j], gaps_[(j + 1) % len(gaps_)] + (2 * math.pi if j == len(gaps_) - 1 else 0)
                picks.append(((a1 + a2) / 2, a2 - a1))
            picks.sort(key=lambda t_: -t_[1])
            for a, _w in picks[:3]:
                L = rng.r(1.6, 2.1) * sc; W = L * rng.r(0.48, 0.58); dv = (math.cos(a), math.sin(a)); r0 = 0.62 * (Rc + 1.3 * sc)
                for st in [r0 + 0.12 * m for m in range(14)]:
                    sx_, sy_ = st * dv[0], st * dv[1]
                    if any(math.hypot(sx_ + dv[0] * L * t_ - x, sy_ + dv[1] * L * t_ - y_) < R_ + 0.08 for (x, y_, R_, lift) in spots for t_ in (0.45, 0.7, 1.0)): continue
                    g = snap(tuple(q + u * sx_ + w * sy_), n, 3.0, 2.2, 0.7)
                    if g is None: break
                    F, nn = tuft_pts(g[0], g[1], u * dv[0] + w * dv[1], L, W, 1.0)
                    c = g[0] + (u * dv[0] + w * dv[1]) * 0.6 * L
                    parts.append((F, nn, int(rng.f() * 3), 'l', c, 0.42 * L, g[0]))
                    break
            good = []
            for p_ in parts:
                F, nn, pick, kind, c, rad, at = p_
                if not part_ok(F, k, c, rad, under, at, nn): rej['part'] += 1; continue
                good.append(p_)
            if sum(1 for p_ in good if p_[3] == 'b') < 4: rej['few'] += 1; continue
            for F, nn, pick, kind, c, rad, at in good:
                for pts, ti in F:
                    role = (('petal', pick, ti) if ti < 2 else ('centre', ti - 2)) if kind == 'b' else ('leaf', pick, ti)
                    faces.append(([tuple(v) for v in pts], tuple(nn), role))
                placed.append((c, rad)); n_parts['blossoms' if kind == 'b' else 'leaves'] += 1
            centres.append((q, band)); quota[band] -= 1; big += sc > 1.0
            kept.append({'band': band, 'lobe': k, 'at': [round(q.x, 2), round(q.y, 2), round(q.z, 2)], 'scale': sc,
                         'blossoms': sum(1 for p_ in good if p_[3] == 'b'), 'leaves': sum(1 for p_ in good if p_[3] == 'l'),
                         'lantern_clear': round(lclear(tuple(q)), 2)})
    notes.update({'clusters': len(kept), 'bigger_clusters': big, 'by_band': {kk: sum(1 for c in kept if c['band'] == kk) for kk in ('rim', 'under', 'top')},
                  'parts': n_parts, 'rejected': dict(rej, **why), 'cluster_list': kept})
    return faces, notes

def cluster_cache():
    if not hasattr(cluster_cache, 'v'): cluster_cache.v = cluster_faces()
    return cluster_cache.v

def canopy_blossoms(variant):
    faces, notes = cluster_cache(); pet = PETALS[variant]
    b = Build('CanopyBlossoms' + variant); p = b.piece('Clusters'); M = Mesh12(p); used = {}
    for pts, out, role in faces:
        if role[0] == 'petal': col = pet[role[1] % len(pet)][role[2]]
        elif role[0] == 'centre': col = CENTRES[role[1]]
        else: col = LEAVES[role[1] % 3][role[2]]
        used[col] = used.get(col, 0) + 1
        M.f([M.v(q) for q in pts], col, out)
    M.done()
    b.notes.update({k: v for k, v in notes.items() if k != 'cluster_list'}); b.notes['clusters_at'] = notes['cluster_list']
    b.notes['colours'] = {c: K.PAL[c] for c in used}; b.kind = 'blossoms'
    return b

# =============================================================== checks
def inside(tree, q, dirs=((0.137, 0.211, 0.967), (0.71, -0.31, 0.63), (-0.52, 0.66, 0.54))):
    """Map point q inside the closed shell (ray parity, majority of three rays)."""
    o0 = Vector(B(tuple(q))); votes = 0
    for d in dirs:
        d = Vector(d).normalized(); n = 0; o = o0
        for _ in range(64):
            h = tree.ray_cast(o, d)
            if h[0] is None: break
            n += 1; o = h[0] + d * 1e-4
        votes += n % 2
    return votes >= 2

def depth(tree, q):
    d = tree.find_nearest(B(tuple(q)))[3]
    return d if inside(tree, q) else -d

def gap_both(a_bm, a_tree, b_bm, b_tree):
    ga = min((b_tree.find_nearest(v.co)[3] for v in a_bm.verts), default=1e9)
    gb = min((a_tree.find_nearest(v.co)[3] for v in b_bm.verts), default=1e9)
    return min(ga, gb), len(a_tree.overlap(b_tree))

def trunk_build():
    if not hasattr(trunk_build, 'v'):
        del K2.TIPS[:]; t = K2.blossom_trunk(); t.finish()
        rx, rz, cx, cz, rot = K2.trunk_at(20.0)
        trunk_build.v = (t, [tuple(v) for v in K2.TIPS] + [(cx, K2.TRUNK_TOP, cz)])
    return trunk_build.v

def nearest_reserved(b):
    return K2.colour_report(b)['nearest_reserved']

def s15_check(canopy, blossoms):
    """Every set 15 check for one variant, printed and returned as a dict with 'ok'."""
    out = {}; ok = True
    cbm = bmesh_of(canopy); ctree = BVHTree.FromBMesh(cbm)
    lob = canopy.pieces['Lobes'].bm.copy(); bmesh.ops.triangulate(lob, faces=lob.faces[:]); lob.normal_update(); ltree = BVHTree.FromBMesh(lob)
    bbm = bmesh_of(blossoms); btree = BVHTree.FromBMesh(bbm)
    # triangles, bounds
    vs = [R3(v.co) for v in cbm.verts]; lo = [min(q[i] for q in vs) for i in range(3)]; hi = [max(q[i] for q in vs) for i in range(3)]
    size = [hi[i] - lo[i] for i in range(3)]; cen = [(lo[i] + hi[i]) / 2 for i in range(3)]
    out['canopy'] = {'triangles': len(cbm.faces), 'cap': CAP['CanopyFacet'], 'size': [round(v, 3) for v in size], 'size_today': list(TODAY_SIZE),
                     'size_diff': [round(size[i] - TODAY_SIZE[i], 3) for i in range(3)], 'centre': [round(v, 3) for v in cen], 'centre_today': list(TODAY_CENTRE),
                     'centre_diff': [round(cen[i] - TODAY_CENTRE[i], 3) for i in range(3)]}
    ok = ok and len(cbm.faces) <= CAP['CanopyFacet'] and all(abs(d) <= 1.0 for d in out['canopy']['size_diff'])
    fit = canopy.notes['lobes']
    out['lobe_fit'] = {'max_centre_err_pct': max(f['centre_err_pct_of_radius'] for f in fit), 'max_radius_err_pct': max(max(abs(v) for v in f['radii_err_pct']) for f in fit),
                       'per_lobe': [{k: f[k] for k in ('lobe', 'faces', 'centre', 'radii', 'radii_err_pct')} for f in fit]}
    ok = ok and out['lobe_fit']['max_centre_err_pct'] <= 5 and out['lobe_fit']['max_radius_err_pct'] <= 5
    out['shell'] = canopy.notes['shell']; ok = ok and canopy.notes['shell']['non_manifold_edges'] == 0
    # twig tips
    tips = canopy.notes['twig_tips']; out['twig_tips'] = {'max_error': max(t['error'] for t in tips), 'tips': tips}
    ok = ok and out['twig_tips']['max_error'] <= TWIG_TOL
    # trunk
    t, tpts = trunk_build(); deps = [round(depth(ltree, q), 3) for q in tpts]
    tb = bmesh_of(t); poke = []
    for v in tb.verts:
        q = R3(v.co)
        if q[1] > CUT + 1e-4 and not inside(ltree, q): poke.append([round(c, 3) for c in q])
    tbv = [R3(v.co) for v in tb.verts]
    tlo = [min(q[i] for q in tbv) for i in range(3)]; thi = [max(q[i] for q in tbv) for i in range(3)]
    tcen = [round((tlo[i] + thi[i]) / 2, 3) for i in range(3)]
    out['trunk'] = {'tips': len(tpts), 'tip_depth_min': min(deps), 'tip_depth_max': max(deps), 'tip_depths': deps,
                    'verts_above_cut': sum(1 for q in tbv if q[1] > CUT + 1e-4), 'verts_outside_above_cut': len(poke), 'outside_at': poke[:10],
                    'trunk_bounds_centre': tcen, 'placed_at': list(TRUNK_PART)}
    ok = ok and min(deps) >= TIP_NEED and not poke
    tb.free()
    # lanterns
    lt, bodies, whole = lantern_trees(); per = []
    for i, bb in enumerate(bodies):
        btr = BVHTree.FromBMesh(bb)
        gc, xc = gap_both(bb, btr, lob, ltree); gb, xb = gap_both(bb, btr, bbm, btree)
        per.append({'lantern': i + 1, 'body_canopy_min': round(gc, 3), 'body_canopy_crossings': xc, 'body_blossoms_min': round(gb, 3), 'body_blossoms_crossings': xb})
    wtree = lt; gwc, xwc = gap_both(whole, wtree, lob, ltree); gwb, xwb = gap_both(whole, wtree, bbm, btree)
    out['lanterns'] = {'body_canopy_min': min(e['body_canopy_min'] for e in per), 'body_blossoms_min': min(e['body_blossoms_min'] for e in per),
                       'with_hook_canopy_min': round(gwc, 3), 'with_hook_blossoms_min': round(gwb, 3), 'with_hook_blossoms_crossings': xwb, 'per_lantern': per}
    ok = ok and out['lanterns']['body_canopy_min'] >= LAN_CANOPY and out['lanterns']['body_blossoms_min'] >= LAN_BLOSSOM
    ok = ok and all(e['body_canopy_crossings'] == 0 and e['body_blossoms_crossings'] == 0 for e in per) and xwb == 0
    # blossoms on the surface
    hts = []
    for v in bbm.verts:
        loc, nrm, idx, dist = ltree.find_nearest(v.co); hts.append(dist if (v.co - loc).dot(nrm) >= 0 else -dist)
    bv = [R3(v.co) for v in bbm.verts]; blo = [min(q[i] for q in bv) for i in range(3)]; bhi = [max(q[i] for q in bv) for i in range(3)]
    out['blossoms'] = {'triangles': len(bbm.faces), 'cap': CAP['CanopyBlossoms'], 'clusters': blossoms.notes['clusters'], 'by_band': blossoms.notes['by_band'],
                       'bigger_clusters': blossoms.notes['bigger_clusters'], 'parts': blossoms.notes['parts'],
                       'height_over_surface_min': round(min(hts), 3), 'height_over_surface_max': round(max(hts), 3), 'lowest_y': round(blo[1], 3),
                       'cluster_centre_to_lantern_min': min(c['lantern_clear'] for c in blossoms.notes['clusters_at']),
                       'size': [round(bhi[i] - blo[i], 3) for i in range(3)], 'centre': [round((blo[i] + bhi[i]) / 2, 3) for i in range(3)]}
    ok = ok and len(bbm.faces) <= CAP['CanopyBlossoms'] and max(hts) <= 1.2 and blossoms.notes['clusters'] >= 36
    # coplanar pairs, colours
    cc = close_pairs(cbm); cb = close_pairs(bbm)
    both = bmesh.new(); both.faces.layers.int.new('col'); both.faces.layers.int.new('sm')
    for src in (cbm, bbm):
        me = bpy.data.meshes.new('t'); src.to_mesh(me); both.from_mesh(me); bpy.data.meshes.remove(me)
    both.faces.ensure_lookup_table(); both.normal_update(); cx = close_pairs(both); both.free()
    out['coplanar_pairs'] = {'canopy': sum(e['n'] for e in cc.values()), 'blossoms': sum(e['n'] for e in cb.values()),
                             'canopy_and_blossoms_together': sum(e['n'] for e in cx.values()), 'detail': {'canopy': cc, 'blossoms': cb, 'together': cx}}
    ok = ok and not cc and not cb and not cx
    out['nearest_reserved'] = {'canopy': nearest_reserved(canopy), 'blossoms': nearest_reserved(blossoms)}
    ok = ok and out['nearest_reserved']['canopy'][0] >= 70 and out['nearest_reserved']['blossoms'][0] >= 70
    out['ok'] = bool(ok)
    cbm.free(); bbm.free(); lob.free()
    v = canopy.name[-1]
    for k_, e in out.items():
        if k_ == 'ok': continue
        if isinstance(e, dict):
            print('S15', v, k_, ':', {kk: vv for kk, vv in e.items() if kk not in ('per_lobe', 'tips', 'per_lantern', 'tip_depths', 'detail', 'outside_at')})
        else: print('S15', v, k_, ':', e)
    for f in fit: print('S15', v, 'lobe', f['lobe'], 'faces', f['faces'], 'centre', f['centre'], 'puff', f['puff_centre'], 'radii', f['radii'], 'puff', f['puff_radii'], 'err %', f['radii_err_pct'])
    for t_ in tips: print('S15', v, 'twig tip', t_)
    for e in out['lanterns']['per_lantern']: print('S15', v, 'lantern', e)
    print('S15', v, 'trunk tip depths', out['trunk']['tip_depths'])
    print('S15', v, 'OK' if ok else 'FAIL')
    return out

# =============================================================== renders
def to_piece(name, bm):
    p = Piece(name); p.bm.free(); p.bm = bm; p.col = bm.faces.layers.int['col']; p.sm = bm.faces.layers.int['sm']; return p

def context_parts(glow=True):
    """Render-only context: BlossomTrunk and the ten set 14 lanterns (body, hook and glow core) as placed."""
    if not hasattr(context_parts, 'v'):
        t, _ = trunk_build(); parts = [to_piece('Trunk', bmesh_of(t))]
        lb, body, hook, core, cfo = lantern_meshes()
        for i, (M, hp) in enumerate(lantern_mats()):
            parts.append(to_piece(f'Lantern{i}', bmesh_of(lb, M))); parts.append(to_piece(f'Core{i}', bmesh_of(core, M)))
        context_parts.v = parts
    return context_parts.v

def backdrop_parts():
    """Set 13 houses, trees and treelines placed (render only), loaded from kit2_set13.py without its run line."""
    if not hasattr(backdrop_parts, 'v'):
        path = os.path.join(HERE, 'kit2_set13.py'); src = open(path).read().rstrip(); tail = 'run()'
        assert src.endswith(tail)
        S13 = types.ModuleType('kit2_set13'); S13.__file__ = path; exec(compile(src[:-len(tail)], path, 'exec'), S13.__dict__)
        parts = []
        for fn in S13.BUILDERS_13:
            b = fn(); bm = bmesh_of(b, Matrix.Translation(B(tuple(b.pivot)))); parts.append(to_piece('BD' + b.name, bm))
        backdrop_parts.v = parts
    return backdrop_parts.v

def today_parts():
    if not hasattr(today_parts, 'v'):
        cp = today_canopy()[0]; bb = K2.canopy_blossoms(); bb.finish()
        today_parts.v = [to_piece('TodayCanopy', cp.bm.copy()), to_piece('TodayBlossoms', bmesh_of(bb))]
    return today_parts.v

def set_look(world, floor):
    sc = bpy.context.scene
    sc.world.node_tree.nodes['Background'].inputs[0].default_value = world + (1,)
    bpy.data.materials['floor'].node_tree.nodes['Principled BSDF'].inputs['Base Color'].default_value = floor + (1,)

def render15(parts, shots, tag, floor_y=0.0, floor_r=400):
    sc = bpy.context.scene; cam = sc.camera; sun = bpy.data.objects['sun']; mat = bpy.data.materials['vc']; fmat = bpy.data.materials['floor']; obs = []
    for p in parts:
        ob = p.to_object(); ob.data.materials.append(mat); obs.append(ob)
    gm = bpy.data.meshes.new('floor'); r = floor_r
    gm.from_pydata([B((-r, floor_y, -r)), B((r, floor_y, -r)), B((r, floor_y, r)), B((-r, floor_y, r))], [], [(0, 1, 2, 3)])
    fl = bpy.data.objects.new('floor', gm); sc.collection.objects.link(fl); gm.materials.append(fmat); obs.append(fl)
    os.makedirs(QA, exist_ok=True)
    for name, eye, look, lens, res, light in shots:
        sc.render.resolution_x, sc.render.resolution_y = res; cam.data.type = 'PERSP'; cam.data.clip_start = 0.1; cam.data.clip_end = 2000
        cam.data.lens = lens; cam.location = B(eye); cam.rotation_euler = (B(look) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sun.rotation_euler = B(light).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(QA, f'{name}_{tag}.jpg'); bpy.ops.render.render(write_still=True)
    for o in obs:
        me = o.data; bpy.data.objects.remove(o)
        if me.users == 0: bpy.data.meshes.remove(me)

LT = (-0.5, -0.75, 0.4); LS = (0.45, -0.75, 0.5)   # LS: the sun behind spawn 1, so the spawn panels show the lit side
GREY = (0.42, 0.42, 0.42); WARM = (0.95, 0.9, 0.84); SKY = (0.55, 0.75, 0.95); LAWN = (0.30, 0.52, 0.27)
def renders(v, canopy, blossoms):
    mine = list(canopy.pieces.values()) + list(blossoms.pieces.values())
    set_look(WARM, GREY)
    render15(mine + context_parts(), [('front', (0, 24, -78), (0, 26, 0), 35, (900, 800), LT), ('quarter', (52, 30, -56), (0, 25, 0), 35, (900, 800), LT),
                                       ('under', (6, 5.6, -10), (0, 20, 0), 18, (1400, 900), LT),
                                       ('facets', (25.5, 25.5, -25.5), (15.5, 23.5, -12.5), 30, (1200, 900), LT),
                                       ('facets2', (-31, 27, 16), (-18.5, 24, 6), 30, (1200, 900), (0.5, -0.75, 0.4)),
                                       ('top', (34, 62, -40), (0, 28, 0), 30, (1200, 900), LT)], v)
    set_look(SKY, LAWN)
    render15(mine + context_parts() + backdrop_parts(), [('spawn', (-59.9, 5.6, -44.3), (0, 22, 0), 30, (1400, 900), LS)], v)

def render_today():
    set_look(SKY, LAWN)
    render15(today_parts() + context_parts() + backdrop_parts(), [('spawn', (-59.9, 5.6, -44.3), (0, 22, 0), 30, (1400, 900), LS)], 'today')
    set_look(WARM, GREY)
    render15(today_parts() + context_parts(), [('front', (0, 24, -78), (0, 26, 0), 35, (900, 800), LT), ('facets', (25.5, 25.5, -25.5), (15.5, 23.5, -12.5), 30, (1200, 900), LT)], 'today')

# =============================================================== run
def merged_entry(b, chk_part):
    m = K2.merged(b); lo, hi = m.lo, m.hi
    bl = [[round(lo.x, 3), round(lo.z, 3), round(-hi.y, 3)], [round(hi.x, 3), round(hi.z, 3), round(-lo.y, 3)]]
    e = {'name': m.name, 'triangles': m.tris, 'size': m.size, 'centre_from_origin': m.centre, 'pivot_map': [0.0, 0.0, 0.0],
         'placed': 'MeshPart pivot at the map origin, no rotation, CFrame = centre_from_origin; white part colour, SmoothPlastic, not Neon',
         'bounds_local': bl, 'bounds_map': bl, 'checks': chk_part, 'notes': {k: v for k, v in b.notes.items()}}
    return m, e

def run():
    if RENDER: K2.setup_render()
    results = {}; bad = False
    for v in VARIANTS:
        c = canopy_facet(v); c.finish(); bl = canopy_blossoms(v); bl.finish()
        chk = s15_check(c, bl); results[v] = (c, bl, chk); bad = bad or not chk['ok']
        if RENDER: renders(v, c, bl)
    if RENDER and '--today' in ARGV: render_today()
    if EXPORT15:
        assert not bad, 'a set 15 check failed: nothing written'
        import glb
        v = EXPORT15; c, bl, chk = results[v]; items = []; manifest = {'set': 15, 'variant': v, 'meshes': []}
        common = {k: chk[k] for k in ('trunk', 'lanterns', 'coplanar_pairs')}
        mc, ec = merged_entry(c, dict({k: chk[k] for k in ('canopy', 'lobe_fit', 'shell', 'twig_tips')}, nearest_reserved=chk['nearest_reserved']['canopy'], **common))
        mb, eb = merged_entry(bl, dict(blossoms=chk['blossoms'], nearest_reserved=chk['nearest_reserved']['blossoms'], **common))
        for m, e in ((mc, ec), (mb, eb)):
            manifest['meshes'].append(e); items.append((m.name, m.pieces[m.name].arrays()))
            print(f'KIT2 set15 export {m.name}: {m.tris} tris, size {m.size}, centre {m.centre}')
        path = os.path.join(OUT, f'grandmas_backyard_map_meshes_15{v.lower()}.glb'); glb.write_glb(path, items)
        manifest['glb'] = os.path.basename(path); manifest['glb_bytes'] = os.path.getsize(path)
        manifest['total_triangles'] = sum(e['triangles'] for e in manifest['meshes'])
        manifest['placement'] = ('Not placed. When chosen: move the kit 1 Canopy MeshPart (04_Dressing.Meshes.Tree.Canopy) and the set 12 '
                                 'CanopyBlossoms (Kit2.Detail7) to ServerStorage.I99Kit2Backup with a Set15_ prefix and I99OrigParent; put this '
                                 f'variant in 04_Dressing.Meshes.Kit2.Detail10 as Canopy (CanopyFacet{v}) and CanopyBlossoms (CanopyBlossoms{v}), each '
                                 'at its centre_from_origin without rotation. BlossomTrunk and the set 14 lanterns stay.')
        json.dump(manifest, open(os.path.join(OUT, f'manifest_15{v.lower()}.json'), 'w'), indent=1)
        print('KIT2 set15 export total', len(items), 'meshes', manifest['total_triangles'], 'tris', manifest['glb_bytes'], 'bytes')
    print('KIT2 set15', 'PROBLEMS FOUND' if bad else 'ok')

if __name__ == '__main__':
    run()
