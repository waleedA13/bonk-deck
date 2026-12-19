# Grandma's Backyard mesh kit (#99 task 4). Headless:
#   blender -b --factory-startup --python tools/map-meshes/grandmas_backyard/kit.py -- <out dir> [--render] [name ...]
# Roblox space in every call: x east, y up, z south, studs. Each prop is one merged mesh with flat
# vertex colours (sRGB numbers stored as they are, like the #85 map meshes), origin at bottom centre.
import bpy, bmesh, sys, os, json, math
from mathutils import Vector, Matrix

argv = sys.argv[sys.argv.index('--') + 1:]
OUT = argv[0]
RENDER = '--render' in argv
ONLY = [a for a in argv[1:] if not a.startswith('--')]
os.makedirs(OUT, exist_ok=True)
sys.path.insert(0, os.path.join(os.path.dirname(os.path.abspath(__file__)), '..'))  # tools/map-meshes/glb.py
sys.dont_write_bytecode = True

def hx(h):
    h = h.lstrip('#'); return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))
PAL = dict(
    SageL='B4D6AE', Sage='8FBF8A', SageS='76A872', SageD='5E8E5B',
    HedgeL='7DAE92', Hedge='4F8A6B', HedgeS='3E7257', HedgeD='2F5A44',
    WoodL='DDBFA5', Wood='C49A78', WoodS='A67E5E', WoodD='876448',
    CocoaL='A9826A', Cocoa='8A6248', CocoaS='704E39', CocoaD='563A2A',
    TerraL='F0AC93', Terra='E0896A', TerraS='C46F52', TerraD='A3583F',
    StoneL='ECE8DF', Stone='D8D2C4', StoneS='BDB6A6', StoneD='A09987',
    SkyL='A6DDFB', Sky='5BC0F8', SkyS='3BA3DE', SkyD='2B84B8',
    BerryL='FFB3D3', Berry='FF7EB6', BerryS='E85F9C', BerryD='C24680',
    LavL='D4C5F2', Lav='B49AE6', LavS='957BCC', LavD='7760AE',
    White='FFFFFF', Daisy='FFF7EC', DaisyS='EFE3CE', DaisyD='D9C9AE',
    Ink='1A1A2E', Slate='7E8CB8', Butter='FFE9A8', Steel='B8C4D6')
NAMES = list(PAL)
RGB = [hx(PAL[n]) for n in NAMES]
def ci(name): return NAMES.index(name)

def B(v):  # Roblox (x, y, z) -> Blender (x, -z, y)
    return Vector((v[0], -v[2], v[1]))

class Prop:
    def __init__(self, name):
        self.name = name
        self.bm = bmesh.new()
        self.col = self.bm.faces.layers.int.new('col')
        self.sm = self.bm.faces.layers.int.new('sm')
        self.notes = {}
    def _merge(self, t):
        me = bpy.data.meshes.new('t'); t.to_mesh(me); t.free()
        self.bm.from_mesh(me); bpy.data.meshes.remove(me)
    def _tmp(self):
        t = bmesh.new(); t.faces.layers.int.new('col'); t.faces.layers.int.new('sm'); return t
    def _paint(self, t, color, smooth, tone=None):
        c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
        t.normal_update()
        for f in t.faces:
            f[s] = 1 if smooth else 0
            if tone:
                up = f.normal.z
                f[c] = ci(tone[0]) if up > 0.5 else (ci(tone[2]) if up < -0.2 else ci(tone[1]))
            else:
                f[c] = ci(color)
    def box(self, sx, sy, sz, x, y, z, color, bevel=0.08, rot=None, bottom=True):
        """y is the bottom unless bottom=False (then the centre). rot = (rx, ry, rz) degrees, Roblox axes."""
        t = self._tmp()
        bmesh.ops.create_cube(t, size=1.0)
        bmesh.ops.scale(t, vec=(sx, sz, sy), verts=t.verts)
        if bevel > 0:
            b = min(bevel, 0.45 * min(sx, sy, sz))
            bmesh.ops.bevel(t, geom=t.edges[:], offset=b, segments=1, affect='EDGES', profile=0.5)
        self._xf(t, rot, (x, y + (sy / 2 if bottom else 0), z))
        self._paint(t, color, False); self._merge(t)
    def _xf(self, t, rot, loc):
        if rot:
            m = (Matrix.Rotation(math.radians(rot[1]), 4, 'Z') @ Matrix.Rotation(math.radians(-rot[2]), 4, 'Y')
                 @ Matrix.Rotation(math.radians(rot[0]), 4, 'X'))
            bmesh.ops.transform(t, matrix=m, verts=t.verts)
        bmesh.ops.translate(t, vec=B(loc), verts=t.verts)
    def blob(self, rx, ry, rz, x, y, z, color=None, tone=None, sub=2, rot=None, cut_below=None, cap=None):
        """Ellipsoid centred on (x, y, z). tone = (light, base, shade) by face normal."""
        t = self._tmp()
        bmesh.ops.create_icosphere(t, subdivisions=sub + 1, radius=1.0)
        if tone:
            for zc in (0.48, -0.22):
                bmesh.ops.bisect_plane(t, geom=t.verts[:] + t.edges[:] + t.faces[:], plane_co=(0, 0, zc), plane_no=(0, 0, 1))
            c = t.faces.layers.int['col']; s_ = t.faces.layers.int['sm']
            for f in t.faces:
                zc = f.calc_center_median().z
                f[c] = ci(tone[0]) if zc > 0.48 else (ci(tone[2]) if zc < -0.22 else ci(tone[1])); f[s_] = 1
        bmesh.ops.scale(t, vec=(rx, rz, ry), verts=t.verts)
        self._xf(t, rot, (x, y, z))
        if not tone: self._paint(t, color, True, None)
        if cut_below is not None:
            r = bmesh.ops.bisect_plane(t, geom=t.verts[:] + t.edges[:] + t.faces[:], plane_co=(0, 0, cut_below),
                                       plane_no=(0, 0, 1), clear_inner=True)
            edges = [e for e in r['geom_cut'] if isinstance(e, bmesh.types.BMEdge)]
            if edges and cap:
                f = bmesh.ops.triangle_fill(t, edges=edges, use_beauty=True)
                c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
                for g in f['geom']:
                    if isinstance(g, bmesh.types.BMFace):
                        g[c] = ci(cap); g[s] = 0
                bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
        self._merge(t)
    def lathe(self, profile, x, y, z, color, sides=12, colors=None, smooth=True, rot=None, cap_top=True, cap_bottom=False, phase=0.0):
        """profile = [(radius, height), ...] bottom to top, heights from y. colors = one name per band."""
        t = self._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
        rings = []
        for (r, h) in profile:
            rings.append([t.verts.new((r * math.cos(phase + 2 * math.pi * i / sides), r * math.sin(phase + 2 * math.pi * i / sides), h)) for i in range(sides)])
        for k in range(len(rings) - 1):
            for i in range(sides):
                j = (i + 1) % sides
                f = t.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
                f[c] = ci(colors[k] if colors else color); f[s] = 1 if smooth else 0
        if cap_top:
            f = t.faces.new(rings[-1]); f[c] = ci(colors[-1] if colors else color); f[s] = 0
        if cap_bottom:
            f = t.faces.new(list(reversed(rings[0]))); f[c] = ci(colors[0] if colors else color); f[s] = 0
        self._xf(t, rot, (x, y, z)); self._merge(t)
    def limb(self, p0, p1, r0, r1, color, sides=8, smooth=True):
        a = B(p0); b = B(p1); d = (b - a); L = d.length
        t = self._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
        q = Vector((0, 0, 1)).rotation_difference(d.normalized()).to_matrix().to_4x4()
        r_a = [t.verts.new((r0 * math.cos(2 * math.pi * i / sides), r0 * math.sin(2 * math.pi * i / sides), 0)) for i in range(sides)]
        r_b = [t.verts.new((r1 * math.cos(2 * math.pi * i / sides), r1 * math.sin(2 * math.pi * i / sides), L)) for i in range(sides)]
        for i in range(sides):
            j = (i + 1) % sides
            f = t.faces.new((r_a[i], r_a[j], r_b[j], r_b[i])); f[c] = ci(color); f[s] = 1 if smooth else 0
        f = t.faces.new(r_b); f[c] = ci(color); f[s] = 0
        f = t.faces.new(list(reversed(r_a))); f[c] = ci(color); f[s] = 0
        bmesh.ops.transform(t, matrix=Matrix.Translation(a) @ q, verts=t.verts)
        self._merge(t)
    def prism(self, outline, h, x, y, z, color, rot=None, side_color=None):
        """Flat shape: outline = [(u, v)] in the x/z plane (counter-clockwise seen from above), extruded up by h."""
        t = self._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
        lo = [t.verts.new((u, -v, 0)) for (u, v) in outline]; hi = [t.verts.new((u, -v, h)) for (u, v) in outline]
        n = len(outline)
        f = t.faces.new(hi); f[c] = ci(color)
        f = t.faces.new(list(reversed(lo))); f[c] = ci(side_color or color)
        for i in range(n):
            j = (i + 1) % n
            f = t.faces.new((lo[i], lo[j], hi[j], hi[i])); f[c] = ci(side_color or color)
        bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
        self._xf(t, rot, (x, y, z)); self._merge(t)

    # ---- output
    def finish(self):
        bm = self.bm
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.normal_update()
        zs = [v.co.z for v in bm.verts]; xs = [v.co.x for v in bm.verts]; ys = [v.co.y for v in bm.verts]
        self.bbox = ((min(xs), min(ys), min(zs)), (max(xs), max(ys), max(zs)))
        self.tris = len(bm.faces)
    def arrays(self):
        """Mesh dict for glb.py, in Roblox axes, with angle-split normals (45 degrees) on smooth faces."""
        bm = self.bm; col = self.col; sm = self.sm
        V = []; N = []; C = [list(c) for c in RGB]; PI = []; NI = []; CI = []; nmap = {}
        for v in bm.verts:
            V.append((v.co.x, v.co.z, -v.co.y))
        cos_lim = math.cos(math.radians(46))
        for f in bm.faces:
            for l in f.loops:
                v = l.vert
                if f[sm]:
                    n = Vector((0, 0, 0))
                    for g in v.link_faces:
                        if g[sm] and g.normal.dot(f.normal) > cos_lim:
                            n += g.normal * g.calc_area()
                    n = n.normalized() if n.length > 1e-9 else f.normal
                else:
                    n = f.normal
                key = (round(n.x, 3), round(n.z, 3), round(-n.y, 3))
                k = nmap.get(key)
                if k is None:
                    k = len(N); nmap[key] = k; N.append(key)
                PI.append(v.index); NI.append(k); CI.append(f[col])
        return {'V': V, 'N': N, 'C': C, 'PI': PI, 'NI': NI, 'CI': CI}
    def to_object(self):
        me = bpy.data.meshes.new(self.name); self.bm.to_mesh(me)
        a = me.color_attributes.new('Col', 'BYTE_COLOR', 'CORNER')
        cols = me.attributes['col'].data
        for p in me.polygons:
            c = RGB[cols[p.index].value]
            for li in p.loop_indices:
                a.data[li].color_srgb = (c[0], c[1], c[2], 1.0)
            p.use_smooth = bool(me.attributes['sm'].data[p.index].value)
        me.color_attributes.active_color = a
        ob = bpy.data.objects.new(self.name, me); bpy.context.scene.collection.objects.link(ob)
        return ob

# =============================================================== props
P3 = ('BerryL', 'Berry', 'BerryS'); H3 = ('HedgeL', 'Hedge', 'HedgeS')

CANOPY_PUFFS = [  # x, y, z, rx, ry, rz
    (0, 25, 0, 16, 13, 16), (11, 25, -6, 9.5, 8, 9.5), (-10.5, 26, 7, 10.5, 8.5, 10.5), (4, 35, 9, 8.5, 7.5, 8.5),
    (-7, 35, -8, 9, 8, 9), (10, 31, 8, 8, 7, 8), (-12, 24, -8, 8.5, 7, 8.5), (2, 24, 14, 8.5, 7, 8.5), (3, 37, -2, 9, 7, 9)]
CANOPY_CUT = 16.8
def canopy_radius(az, y):
    dx, dz = math.sin(az), -math.cos(az)
    t = 32.0
    while t > 0:
        px, pz = dx * t, dz * t
        for (cx, cy, cz, rx, ry, rz) in CANOPY_PUFFS:
            if ((px - cx) / rx) ** 2 + ((y - cy) / ry) ** 2 + ((pz - cz) / rz) ** 2 <= 1: return t
        t -= 0.05
    return 0
LANTERN_AZ = [10, 48, 84, 122, 160, 196, 232, 268, 306, 342]
LANTERN_Y = [24.6, 23.6, 24.8, 23.4, 24.4, 23.8, 24.9, 23.5, 24.5, 23.7]
def lantern_points():
    pts = []
    for a, y in zip(LANTERN_AZ, LANTERN_Y):
        az = math.radians(a); r = canopy_radius(az, y)
        pts.append((a, y, r))
    return pts

def canopy():
    p = Prop('GrandmasBackyardCanopy')
    for (x, y, z, rx, ry, rz) in CANOPY_PUFFS:
        p.blob(rx, ry, rz, x, y, z, tone=P3, sub=3, cut_below=CANOPY_CUT, cap='BerryD')
    # blossom tufts: small pale puffs sitting on the crown
    k = 0
    for (x, y, z, rx, ry, rz) in CANOPY_PUFFS:
        for j in range(2):
            k += 1
            az = math.radians((k * 97) % 360); el = math.radians(18 + (k * 41) % 50)
            d = (math.cos(el) * math.sin(az), math.sin(el), -math.cos(el) * math.cos(az))
            px, py, pz = x + d[0] * rx * 0.97, y + d[1] * ry * 0.97, z + d[2] * rz * 0.97
            if py > 20 and not any(((px - cx) / (ax * 0.93)) ** 2 + ((py - cy) / (ay * 0.93)) ** 2 + ((pz - cz) / (az2 * 0.93)) ** 2 < 1
                                   for (cx, cy, cz, ax, ay, az2) in CANOPY_PUFFS if (cx, cy, cz) != (x, y, z)):
                p.blob(2.6, 1.1, 2.6, px, py, pz, color='BerryL' if k % 3 else 'White', sub=1)
    # lantern stubs: short twigs poking out of the crown, a lantern hangs from each tip
    hang = []
    for (a, y, r) in lantern_points():
        az = math.radians(a); dx, dz = math.sin(az), -math.cos(az)
        p0 = (dx * (r - 1.5), y, dz * (r - 1.5)); p1 = (dx * (r + 1.3), y + 0.3, dz * (r + 1.3))
        p.limb(p0, p1, 0.32, 0.22, 'Cocoa', sides=6)
        hang.append([round(p1[0], 3), round(p1[1], 3), round(p1[2], 3)])
    p.notes['lantern_hang_points'] = hang
    return p

def trunk():
    p = Prop('GrandmasBackyardTrunk')
    ph = 0.0
    p.lathe([(7.4, 0), (6.5, 2.4), (5.6, 5.5), (5.2, 9), (5.2, 19.5)], 0, 0, 0, 'Cocoa', sides=8, smooth=False,
            colors=['CocoaS', 'Cocoa', 'Cocoa', 'Cocoa'], phase=ph)
    for i in range(8):  # bark ridges on the flats
        a = math.radians(22.5 + 45 * i); r = 4.82
        p.box(0.9, 9.5 + (i % 3) * 1.6, 0.5, math.cos(a) * r, 3.4 + (i % 2) * 1.2, math.sin(a) * r, 'CocoaS', bevel=0.12, rot=(0, -math.degrees(a) + 90, 0))
    for i, a in enumerate((70, 200, 320)):  # pale knots
        ar = math.radians(a + 22.5 * (i % 2)); r = 4.95
        p.lathe([(0.75, 0), (0.75, 0.3), (0.45, 0.3)], math.cos(ar) * r, 7.5 + i * 2.2, math.sin(ar) * r, 'CocoaL', sides=8,
                colors=['CocoaD', 'CocoaL'], rot=(90, -a - 22.5 * (i % 2) + 90 + 180, 0), cap_top=True)
    for a, r1, y1 in ((35, 12, 18.8), (125, 11, 19.2), (205, 12.5, 18.6), (300, 11.5, 19.4)):  # boughs up into the crown
        az = math.radians(a); dx, dz = math.sin(az), -math.cos(az)
        p.limb((dx * 4.0, 12.2, dz * 4.0), (dx * r1, y1, dz * r1), 1.5, 1.0, 'Cocoa')
        p.limb((dx * r1 * 0.62, 15.4, dz * r1 * 0.62), (dx * r1 * 0.62 + dz * 3.2, 18.6, dz * r1 * 0.62 - dx * 3.2), 0.7, 0.5, 'CocoaS', sides=6)
    return p

def lantern():
    p = Prop('GrandmasBackyardLantern')  # origin = hang point at the top; body hangs below
    p.box(0.1, 1.3, 0.1, 0, -1.3, 0, 'Ink', bevel=0)
    p.lathe([(0.3, -1.55), (0.42, -1.3)], 0, 0, 0, 'CocoaS', sides=8, colors=['CocoaS'])
    p.lathe([(0.42, -2.95), (0.78, -2.6), (0.92, -2.1), (0.78, -1.6), (0.42, -1.3)], 0, 0, 0, 'Butter', sides=10,
            colors=['DaisyS', 'Butter', 'Butter', 'Daisy'], cap_top=False)
    p.lathe([(0.3, -3.15), (0.42, -2.95)], 0, 0, 0, 'CocoaS', sides=8, colors=['CocoaS'], cap_top=False, cap_bottom=True)
    p.box(0.14, 0.5, 0.14, 0, -3.65, 0, 'BerryS', bevel=0.03)
    return p

def hedge():
    p = Prop('GrandmasBackyardHedge')  # nominal 4.3 x 9.8 x 22.3, covers a 4 x 9 x 22 box
    p.box(4.3, 8.9, 22.3, 0, 0.0, 0, 'Hedge', bevel=0.5)
    p.box(4.42, 1.2, 22.42, 0, 0, 0, 'HedgeD', bevel=0.15)
    n = 7
    for i in range(n):
        z = -11.15 + 22.3 * (i + 0.5) / n
        p.blob(2.25, 1.25 + 0.25 * (i % 2), 1.9, 0.15 * (-1) ** i, 8.55, z, tone=H3, sub=2)
    k = 0
    for side in (-1, 1):
        for i in range(9):
            k += 1
            z = -10 + 20 * (i + 0.5) / 9 + 0.5 * math.sin(k * 2.1)
            y = 2.6 + ((k * 37) % 9) * 0.55
            p.blob(0.34, 0.95, 1.25, side * 2.12, y, z, color='HedgeL' if k % 3 else 'HedgeS', sub=1)
    for i, (y, z, s) in enumerate(((5.6, -7.4, 1), (3.4, 2.2, 1), (6.4, 8.3, -1), (4.2, -3.1, -1), (6.9, 4.4, 1), (2.9, -9.2, -1))):
        flower(p, s * 2.3, y, z, 'Daisy' if i % 2 else 'LavL', 0.42, face=s)
    return p

def scallop(r, lobes=5):
    pts = []
    for i in range(lobes):
        a0 = 2 * math.pi * i / lobes
        cx, cy = 0.56 * r * math.cos(a0), 0.56 * r * math.sin(a0)
        for d in (-80, -40, 0, 40, 80):
            a = a0 + math.radians(d)
            pts.append((cx + 0.46 * r * math.cos(a), cy + 0.46 * r * math.sin(a)))
        am = a0 + math.pi / lobes
        pts.append((0.4 * r * math.cos(am), 0.4 * r * math.sin(am)))
    return pts

def flower(p, x, y, z, petal, r, face=0, tilt=0):
    """A flat chunky flower head. face = +1/-1: head faces east/west (on a wall); 0: faces up."""
    rot = (0, 0, -90 * face) if face else (tilt, 0, 0)
    p.prism(scallop(r), 0.14, x, y, z, petal, rot=rot)
    if face:
        p.lathe([(r * 0.36, 0), (r * 0.3, 0.12)], x + face * 0.13, y, z, 'Butter', sides=8, rot=(0, 0, -90 * face))
    else:
        p.lathe([(r * 0.36, 0), (r * 0.3, 0.12)], x, y + 0.13, z, 'Butter', sides=8, rot=rot)

def flower_clump(kind, petal):
    p = Prop('GrandmasBackyardFlowers' + kind)
    for (x, z, h, r, tl) in ((0, 0, 1.25, 0.5, 14), (0.55, 0.35, 0.85, 0.42, -18), (-0.5, 0.3, 0.95, 0.44, 20), (0.1, -0.55, 0.7, 0.4, -10)):
        p.box(0.14, h, 0.14, x, -0.1, z, 'HedgeS', bevel=0.03)
        flower(p, x, h - 0.1, z, petal, r, tilt=tl)
    for (x, z, a) in ((0.42, -0.2, 30), (-0.4, -0.3, 140), (0.0, 0.6, 250)):
        p.blob(0.5, 0.12, 0.24, x, 0.28, z, color='HedgeL', sub=1, rot=(0, a, 18))
    p.blob(0.75, 0.3, 0.75, 0, 0.0, 0, color='Hedge', sub=1, cut_below=0.0)
    return p

def cabbage():
    p = Prop('GrandmasBackyardCabbage')
    p.blob(0.62, 0.55, 0.62, 0, 0.32, 0, color='SageL', sub=2)
    for i in range(6):
        a = math.radians(60 * i + 10)
        p.blob(0.5, 0.42, 0.2, math.cos(a) * 0.52, 0.3, math.sin(a) * 0.52, color='HedgeL' if i % 2 else 'Hedge', sub=1, rot=(0, -math.degrees(a) + 90, 0))
    return p

def pot_body(p, s=1.0):
    p.lathe([(0.62 * s, 0), (0.95 * s, 1.35 * s), (1.08 * s, 1.35 * s), (1.08 * s, 1.75 * s), (0.9 * s, 1.75 * s), (0.9 * s, 1.6 * s)], 0, 0, 0, 'Terra',
            sides=12, colors=['Terra', 'TerraD', 'TerraL', 'TerraL', 'TerraS'], cap_top=False, cap_bottom=True)
    p.lathe([(0.9 * s, 1.6 * s)], 0, 0, 0, 'CocoaS', sides=12)
    p.lathe([(0.8 * s, 0.55 * s), (0.87 * s, 0.8 * s)], 0, 0, 0, 'TerraS', sides=12, colors=['TerraS'], cap_top=False)

def pot_shrub():
    p = Prop('GrandmasBackyardPotShrub'); pot_body(p)
    p.blob(1.05, 0.95, 1.05, 0, 2.3, 0, tone=H3, sub=2)
    p.blob(0.62, 0.55, 0.62, 0.55, 3.0, 0.2, tone=H3, sub=2)
    p.blob(0.55, 0.5, 0.55, -0.5, 2.9, -0.3, tone=H3, sub=2)
    return p

def pot_flowers():
    p = Prop('GrandmasBackyardPotFlowers'); pot_body(p)
    p.blob(0.85, 0.4, 0.85, 0, 1.7, 0, color='Hedge', sub=1)
    for i, (x, z, h, c, tl) in enumerate(((0, 0, 1.35, 'Berry', 12), (0.5, 0.3, 0.95, 'Daisy', -20), (-0.45, 0.35, 1.05, 'Lav', 22), (0.05, -0.55, 0.8, 'Daisy', -12))):
        p.box(0.14, h, 0.14, x, 1.6, z, 'HedgeS', bevel=0.03)
        flower(p, x, 1.6 + h, z, c, 0.48, tilt=tl)
    return p

def watering_can():
    p = Prop('GrandmasBackyardWateringCan')
    p.lathe([(0.72, 0), (0.72, 0.12), (0.68, 0.12), (0.68, 1.25), (0.74, 1.25), (0.74, 1.4), (0.6, 1.4)], 0, 0, 0, 'Sky', sides=12,
            colors=['SkyD', 'SkyD', 'Sky', 'SkyL', 'SkyL', 'SkyL'], cap_bottom=True)
    p.lathe([(0.6, 1.32)], 0, 0, 0, 'SkyD', sides=12)
    p.limb((0.55, 0.45, 0), (1.75, 1.45, 0), 0.2, 0.13, 'Sky', sides=8)
    p.limb((1.68, 1.4, 0), (2.0, 1.66, 0), 0.34, 0.4, 'SkyL', sides=8)
    for (a, b) in (((-0.62, 1.2, 0), (-1.25, 1.15, 0)), ((-1.25, 1.15, 0), (-1.3, 0.5, 0)), ((-1.3, 0.5, 0), (-0.66, 0.3, 0))):
        p.limb(a, b, 0.11, 0.11, 'SkyS', sides=6)
    for (a, b) in (((0, 1.4, -0.5), (0, 1.95, 0)), ((0, 1.95, 0), (0, 1.4, 0.5))):
        p.limb(a, b, 0.1, 0.1, 'SkyS', sides=6)
    flower(p, 0, 0.7, -0.7, 'Daisy', 0.3, tilt=90)
    return p

def basket():
    p = Prop('GrandmasBackyardBasket')
    p.lathe([(0.95, 0), (1.25, 1.25), (1.35, 1.25), (1.35, 1.45), (1.15, 1.45)], 0, 0, 0, 'WoodL', sides=12,
            colors=['WoodL', 'Wood', 'Wood', 'WoodS'], cap_top=False, cap_bottom=True)
    for h, r in ((0.35, 1.06), (0.8, 1.17)):
        p.lathe([(r, h), (r + 0.02, h + 0.14)], 0, 0, 0, 'WoodS', sides=12, colors=['WoodS'], cap_top=False)
    p.blob(0.95, 0.5, 0.9, 0.1, 1.45, 0, color='LavL', sub=2)
    p.blob(0.6, 0.4, 0.7, -0.4, 1.7, 0.2, color='White', sub=2)
    p.blob(0.5, 0.32, 0.5, 0.5, 1.72, -0.3, color='SkyL', sub=2)
    for s in (-1, 1):
        p.box(0.2, 0.3, 0.7, s * 1.36, 1.05, 0, 'WoodS', bevel=0.05)
    return p

def knitting():
    p = Prop('GrandmasBackyardKnitting')
    p.lathe([(0.55, 0), (0.85, 0.6), (0.92, 0.6), (0.92, 0.72), (0.78, 0.72)], 0, 0, 0, 'Wood', sides=10,
            colors=['Wood', 'WoodS', 'WoodL', 'WoodS'], cap_top=False, cap_bottom=True)
    p.lathe([(0.78, 0.62)], 0, 0, 0, 'WoodD', sides=10)
    for (x, z, r, c) in ((0.28, 0.1, 0.42, 'Berry'), (-0.32, 0.22, 0.38, 'Lav'), (-0.05, -0.36, 0.36, 'Sky')):
        p.blob(r, r, r, x, 0.62 + r * 0.8, z, color=c, sub=2)
        p.lathe([(r * 1.01, 0), (r * 1.01, 0.08)], x, 0.62 + r * 0.8 - 0.04, z, 'White', sides=10, cap_top=False)
    p.limb((-0.5, 0.75, -0.3), (0.75, 1.55, 0.45), 0.05, 0.05, 'Daisy', sides=6)
    p.limb((-0.5, 0.75, 0.4), (0.7, 1.6, -0.45), 0.05, 0.05, 'Daisy', sides=6)
    p.blob(0.09, 0.09, 0.09, 0.77, 1.57, 0.46, color='BerryS', sub=1); p.blob(0.09, 0.09, 0.09, 0.72, 1.62, -0.46, color='BerryS', sub=1)
    return p

def tea_set():
    p = Prop('GrandmasBackyardTeaSet')
    p.box(2.6, 0.12, 1.7, 0, 0, 0, 'WoodL', bevel=0.05)
    p.box(2.3, 0.05, 1.4, 0, 0.12, 0, 'Wood', bevel=0)
    p.lathe([(0.3, 0.12), (0.52, 0.3), (0.55, 0.55), (0.42, 0.8), (0.3, 0.84)], -0.55, 0, 0, 'Daisy', sides=10,
            colors=['DaisyS', 'Daisy', 'Daisy', 'White'])
    p.lathe([(0.3, 0.84), (0.2, 0.92)], -0.55, 0, 0, 'Lav', sides=10, colors=['Lav'])
    p.blob(0.1, 0.1, 0.1, -0.55, 1.0, 0, color='LavS', sub=1)
    p.limb((-0.15, 0.4, 0), (0.25, 0.72, 0), 0.11, 0.07, 'Daisy', sides=6)
    for (a, b) in (((-1.05, 0.68, 0), (-1.32, 0.6, 0)), ((-1.32, 0.6, 0), (-1.3, 0.38, 0)), ((-1.3, 0.38, 0), (-1.05, 0.32, 0))):
        p.limb(a, b, 0.06, 0.06, 'Daisy', sides=6)
    flower(p, -0.55, 0.5, -0.56, 'Lav', 0.2, tilt=90)
    for (x, z) in ((0.6, -0.35), (0.75, 0.38)):
        p.lathe([(0.3, 0.12), (0.34, 0.17), (0.2, 0.17)], x, 0, z, 'Daisy', sides=10, colors=['DaisyS', 'Daisy'], cap_top=False)
        p.lathe([(0.14, 0.14), (0.24, 0.42), (0.2, 0.42), (0.2, 0.36)], x, 0, z, 'Daisy', sides=10, colors=['Daisy', 'White', 'DaisyS'], cap_top=False)
        p.lathe([(0.2, 0.36)], x, 0, z, 'WoodS', sides=10)
        p.limb((x + 0.22, 0.34, z), (x + 0.38, 0.28, z), 0.045, 0.045, 'Lav', sides=6)
    return p

QUILT = ['Lav', 'SkyL', 'Daisy', 'BerryL', 'LavL', 'Sky', 'White', 'Lav', 'BerryL', 'Daisy', 'LavS', 'SkyL']
def quilt():
    p = Prop('GrandmasBackyardQuilt')  # hangs over the line: 1.72 thick (x), 7.9 tall, 4.8 long (z); origin bottom centre
    cols, rows = 4, 6
    pw = 4.8 / cols; ph = 7.2 / rows
    for r in range(rows):
        for c in range(cols):
            p.box(1.72, ph - 0.06, pw - 0.06, 0, 0.35 + r * ph, -2.4 + pw * (c + 0.5), QUILT[(r * 5 + c * 3) % len(QUILT)], bevel=0.1)
    p.box(1.6, 7.3, 4.84, 0, 0.3, 0, 'LavD', bevel=0)
    p.box(1.78, 0.3, 4.9, 0, 0.2, 0, 'LavD', bevel=0.06)
    p.box(1.95, 0.5, 4.9, 0, 7.55, 0, 'LavS', bevel=0.16)
    return p

def bloomers():
    p = Prop('GrandmasBackyardBloomers')  # 1.78 thick (x), raised on a full white sheet; z along the line
    p.box(1.78, 2.9, 5.8, 0, 3.6, 0, 'LavL', bevel=0.7)
    p.box(1.8, 1.0, 4.9, 0, 5.6, 0, 'LavL', bevel=0.3)
    p.box(1.86, 0.55, 5.0, 0, 6.35, 0, 'Daisy', bevel=0.2)
    for k in range(6):
        p.blob(0.96, 0.3, 0.46, 0, 6.95, -2.05 + k * 0.82, color='Daisy', sub=1)
    for s in (-1, 1):
        p.box(1.78, 2.6, 2.7, 0, 1.75, s * 1.55, 'LavL', bevel=0.7)
        for k in range(4):
            p.blob(0.97, 0.46, 0.5, 0, 1.6, s * 1.55 + (k - 1.5) * 0.74, color='Daisy', sub=1)
        p.box(1.84, 0.22, 2.5, 0, 2.15, s * 1.55, 'Lav', bevel=0.06)
        for f in (-1, 1):  # a bow on each hip
            p.blob(0.14, 0.3, 0.42, f * 0.92, 5.9, s * 1.9 - 0.36, color='Berry', sub=1)
            p.blob(0.14, 0.3, 0.42, f * 0.92, 5.9, s * 1.9 + 0.36, color='Berry', sub=1)
            p.blob(0.16, 0.18, 0.18, f * 0.94, 5.9, s * 1.9, color='BerryS', sub=1)
    for i, (y, z) in enumerate(((5.0, -0.9), (5.1, 0.7), (4.2, -2.0), (4.3, 0.0), (4.1, 1.9), (3.1, -1.4), (3.0, 1.5), (2.7, -2.2), (2.9, 2.3))):
        for s in (-1, 1):
            p.lathe([(0.27, 0), (0.22, 0.06)], s * 0.89, y, z, 'Lav', sides=8, rot=(0, 0, -90 * s))
    for z in (-1.9, 1.9):
        p.box(0.3, 0.6, 0.3, 0, 6.9, z, 'WoodL', bevel=0.05)
    return p

def parasol():
    p = Prop('GrandmasBackyardParasol')  # origin = bottom centre of the canopy (top of the pole)
    sides = 8; R = 5.6; H = 2.3
    t = p._tmp(); c = t.faces.layers.int['col']; s = t.faces.layers.int['sm']
    apex = t.verts.new((0, 0, H)); rim = [t.verts.new((R * math.cos(2 * math.pi * i / sides), R * math.sin(2 * math.pi * i / sides), 0.5)) for i in range(sides)]
    low = [t.verts.new((R * math.cos(2 * math.pi * i / sides), R * math.sin(2 * math.pi * i / sides), 0.0)) for i in range(sides)]
    hub = t.verts.new((0, 0, 0.9))
    for i in range(sides):
        j = (i + 1) % sides
        f = t.faces.new((apex, rim[i], rim[j])); f[c] = ci('Daisy' if i % 2 else 'Lav')
        f = t.faces.new((rim[i], low[i], low[j], rim[j])); f[c] = ci('LavL' if i % 2 else 'LavS')
        f = t.faces.new((hub, low[j], low[i])); f[c] = ci('DaisyD' if i % 2 else 'LavD')
    bmesh.ops.recalc_face_normals(t, faces=t.faces[:])
    p._merge(t)
    for i in range(sides):
        a = 2 * math.pi * (i + 0.5) / sides
        p.blob(0.5, 0.34, 0.5, R * 0.93 * math.cos(a), 0.05, R * 0.93 * math.sin(a), color='LavL' if i % 2 else 'LavS', sub=1)
    p.blob(0.34, 0.34, 0.34, 0, H + 0.2, 0, color='LavD', sub=1)
    p.lathe([(0.24, -0.4), (0.24, 0.95)], 0, 0, 0, 'WoodS', sides=8, cap_top=False)
    return p

def shrub():
    p = Prop('GrandmasBackyardShrub')
    p.blob(1.15, 0.95, 1.05, 0, 0.7, 0, tone=H3, sub=2, cut_below=0.0)
    p.blob(0.75, 0.7, 0.75, 0.85, 0.55, 0.3, tone=H3, sub=2, cut_below=0.0)
    p.blob(0.7, 0.62, 0.7, -0.8, 0.5, -0.25, tone=H3, sub=2, cut_below=0.0)
    for (x, y, z, c) in ((0.2, 1.55, 0.4, 'Daisy'), (-0.5, 1.3, -0.5, 'LavL'), (0.95, 1.15, -0.2, 'Daisy')):
        flower(p, x, y, z, c, 0.26, tilt=12)
    return p

def rose():
    p = Prop('GrandmasBackyardRose')  # faces east (+x); origin at the back centre
    p.lathe([(0.55, 0), (0.5, 0.16)], 0, 0, 0, 'BerryD', sides=8, rot=(0, 0, -90))
    p.lathe([(0.38, 0), (0.33, 0.14)], 0.14, 0.03, 0.02, 'Berry', sides=7, rot=(0, 0, -90))
    p.lathe([(0.2, 0), (0.16, 0.12)], 0.26, 0.05, 0.0, 'BerryL', sides=6, rot=(0, 0, -90))
    p.blob(0.08, 0.2, 0.42, 0.04, -0.36, 0.42, color='HedgeL', sub=1, rot=(35, 0, 0))
    p.blob(0.08, 0.2, 0.4, 0.04, -0.3, -0.46, color='Hedge', sub=1, rot=(-40, 0, 0))
    return p

def log_wall():
    p = Prop('GrandmasBackyardLogWall')  # 9 long (z), 8.3 tall, faces east (+x); origin bottom centre of the back face
    p.box(0.12, 8.3, 9.0, 0.06, 0, 0, 'CocoaD', bevel=0)
    rows = [(0.78, 6), (0.72, 6), (0.8, 6), (0.7, 6), (0.76, 6), (0.74, 6)]
    y = 0.0; k = 0
    for ri, (r, n) in enumerate(rows):
        step = 9.0 / n
        off = 0.0 if ri % 2 == 0 else step / 2
        cnt = n if ri % 2 == 0 else n - 1
        for i in range(cnt):
            k += 1
            z = -4.5 + step * (i + 0.5) + off
            rr = min(r * (0.9 + 0.2 * ((k * 53) % 7) / 7), step / 2 - 0.02)
            d = 0.32 + 0.22 * ((k * 31) % 5) / 5
            p.lathe([(rr, 0), (rr, d), (rr * 0.82, d), ], 0.1, y + 0.7, z, 'CocoaS', sides=8, colors=['CocoaS', 'CocoaL'], rot=(0, 0, -90), smooth=False)
            p.lathe([(rr * 0.42, 0), (rr * 0.38, 0.03)], 0.1 + d, y + 0.7, z, 'Cocoa', sides=6, rot=(0, 0, -90), smooth=False)
        y += 1.38
    return p

BUILDERS = [canopy, trunk, lantern, hedge, lambda: flower_clump('Berry', 'Berry'), lambda: flower_clump('Lavender', 'Lav'),
            lambda: flower_clump('Daisy', 'Daisy'), cabbage, pot_shrub, pot_flowers, watering_can, basket, knitting, tea_set,
            quilt, bloomers, parasol, shrub, rose, log_wall]

# =============================================================== run
def setup_render():
    sc = bpy.context.scene
    for o in list(bpy.data.objects): bpy.data.objects.remove(o)
    sc.render.engine = 'BLENDER_WORKBENCH'
    sh = sc.display.shading; sh.light = 'STUDIO'; sh.color_type = 'VERTEX'; sh.show_cavity = True; sh.cavity_type = 'WORLD'
    sh.show_shadows = False; sh.show_object_outline = False
    sc.render.resolution_x = 640; sc.render.resolution_y = 640; sc.render.film_transparent = False
    sc.world = bpy.data.worlds.new('w'); sc.world.color = (0.55, 0.6, 0.66)
    sc.view_settings.view_transform = 'Standard'
    cam = bpy.data.objects.new('cam', bpy.data.cameras.new('cam')); sc.collection.objects.link(cam); sc.camera = cam
    return cam

def render(p, cam):
    ob = p.to_object()
    (x0, y0, z0), (x1, y1, z1) = p.bbox
    c = Vector(((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2)); r = max(x1 - x0, y1 - y0, z1 - z0) * 0.5 + 0.2
    cam.data.lens = 50
    for tag, az, el in (('front', 215, 18), ('back', 35, 28)):
        a = math.radians(az); e = math.radians(el); d = r * 4.6
        cam.location = c + Vector((math.cos(a) * math.cos(e) * d, math.sin(a) * math.cos(e) * d, math.sin(e) * d))
        cam.rotation_euler = (c - cam.location).to_track_quat('-Z', 'Y').to_euler()
        bpy.context.scene.render.filepath = os.path.join(OUT, 'qa', f'{p.name}_{tag}.png')
        bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(ob)

def main():
    import glb
    cam = setup_render() if RENDER else None
    items = []; manifest = {'meshes': []}
    for b in BUILDERS:
        p = b()
        if ONLY and not any(o in p.name for o in ONLY): continue
        p.finish()
        (x0, y0, z0), (x1, y1, z1) = p.bbox
        # Roblox-space bounds: x = x, y = z_b, z = -y_b
        size = [round(x1 - x0, 4), round(z1 - z0, 4), round(y1 - y0, 4)]
        centre = [round((x0 + x1) / 2, 4), round((z0 + z1) / 2, 4), round(-(y0 + y1) / 2, 4)]
        entry = {'name': p.name, 'triangles': p.tris, 'size': size, 'centre_from_origin': centre}
        entry.update(p.notes); manifest['meshes'].append(entry)
        items.append((p.name, p.arrays()))
        print(f'KIT {p.name}: {p.tris} tris, size {size}, centre {centre}')
        if RENDER: render(p, cam)
    if not ONLY:
        path = os.path.join(OUT, 'grandmas_backyard_map_meshes_01.glb')
        glb.write_glb(path, items)
        manifest['glb'] = os.path.basename(path); manifest['glb_bytes'] = os.path.getsize(path)
        manifest['total_triangles'] = sum(m['triangles'] for m in manifest['meshes'])
        json.dump(manifest, open(os.path.join(OUT, 'manifest.json'), 'w'), indent=1)
        print('KIT total', manifest['total_triangles'], 'tris', manifest['glb_bytes'], 'bytes')

if __name__ == '__main__':  # kit2.py imports this file for Prop, PAL and the helpers
    main()
