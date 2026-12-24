"""Builds the pack vending machine and the card pack from the approved model sheet.

    blender -b --factory-startup --python tools/blender/packs/build.py -- [--renders <dir>] [--only PackStrip,PackBody]

--only writes just those meshes: the uploaded .glb files are read-only, so they stay what the group has.

Run textures.py first. 1 unit = 1 stud, the front faces -Y (Roblox -Z after GLB export), origin at the floor.
Every part is textured with the sheet's own drawing, projected from the side it was drawn from. Moving parts
(button, bulbs, pack) are their own meshes. *_Outline meshes are the ink line: a slightly larger shell with its
faces turned inwards, so only its far side shows.
Exits 1 when a mesh fails a check.
"""
import json
import math
import os
import sys
import tempfile

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
sys.dont_write_bytecode = True
import layout as L  # noqa: E402

OUT = os.path.join(HERE, "export")
ONLY = sys.argv[sys.argv.index("--only") + 1].split(",") if "--only" in sys.argv else []
INK = 0.045  # outline thickness in studs
CORNER = 0.12  # depth of the bent corner facets; deeper ones cut into the side stickers
TAGS = ["front", "side", "back", "teal", "pink", "mint", "tray", "frame_edge"]


def X(px):
    return (px - 200) / 100


def Z(py):
    return (L.FLOOR_Y - py) / 100


def Y(sx):
    return (125 - sx) / 100


def ring_at(y):
    """The cabinet ring at any height, between the drawn ones."""
    for a, b in zip(L.RINGS, L.RINGS[1:]):
        if y <= b[0]:
            t = (y - a[0]) / (b[0] - a[0])
            return [p + (q - p) * t for p, q in zip(a, b)]
    return list(L.RINGS[-1])


def front_y(z):
    return Y(ring_at(L.FLOOR_Y - z * 100)[5])


# ------------------------------------------------------------------ mesh helpers
def new_object(name, bm, tags=TAGS):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    for t in tags:
        me.materials.append(bpy.data.materials.get(t) or bpy.data.materials.new(t))
    return ob


def loft(bm, rings, tag, cap=(None, None)):
    """Closed shell from rings of points. tag(segment) gives a face's tag; cap tags the first and last ring."""
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(rings[0])
    for a, b in zip(vs, vs[1:]):
        for i in range(n):
            f = bm.faces.new((a[i], a[(i + 1) % n], b[(i + 1) % n], b[i]))
            f.material_index = TAGS.index(tag(i))
    for r, c in ((vs[0], cap[0]), (vs[-1], cap[1])):
        if c:
            bm.faces.new(r).material_index = TAGS.index(c)
    return vs


def box_loft(bm, top, bottom, zs, ys, tag_top, sides=("front", "side", "back", "side")):
    """A block from a front quad and a side quad: (x0, x1) and (y front, y back) at the top and the bottom."""
    rings = []
    for (x0, x1), (yf, yb), z in zip((top, bottom), ys, zs):
        rings.append([(x0, yf, z), (x1, yf, z), (x1, yb, z), (x0, yb, z)])
    loft(bm, rings, lambda i: sides[i], (tag_top, tag_top))


def clean(bm):
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])


def cut(ob, cutter):
    m = ob.modifiers.new("cut", "BOOLEAN")
    m.operation, m.solver, m.object = "DIFFERENCE", "EXACT", cutter
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.modifier_apply(modifier=m.name)
    bpy.data.objects.remove(cutter)


def outline(name, sources, thickness=INK):
    """One ink shell around several closed meshes."""
    bm = bmesh.new()
    for ob in sources:
        part = bmesh.new()
        part.from_mesh(ob.data)
        bmesh.ops.remove_doubles(part, verts=part.verts, dist=1e-4)
        bmesh.ops.recalc_face_normals(part, faces=part.faces)
        part.normal_update()
        move = {v: v.normal * thickness * min(v.calc_shell_factor(), 1.6) for v in part.verts}
        for v, d in move.items():
            v.co += d
        bmesh.ops.reverse_faces(part, faces=part.faces)
        tmp = bpy.data.meshes.new("tmp")
        part.to_mesh(tmp)
        part.free()
        bm.from_mesh(tmp)
        bpy.data.meshes.remove(tmp)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    for f in bm.faces:
        f.material_index = 0
    ob = new_object(name, bm, ["ink"])
    return ob


def paint(ob, image, uv_of):
    """uv_of(face, tag, corner position) -> (u, v). Then one textured material for the whole mesh."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    layer = bm.loops.layers.uv.new("UVMap")
    for f in bm.faces:
        t = TAGS[f.material_index]
        for lp in f.loops:
            u, v = uv_of(f, t, lp.vert.co)
            lp[layer].uv = (min(max(u, 0), 1), min(max(v, 0), 1))
        f.material_index = 0
        f.smooth = False
    bm.to_mesh(me)
    bm.free()
    me.materials.clear()
    me.materials.append(flat_material(image))


def flat_material(image=None):
    """Unlit: the drawing already holds its own light and shadow."""
    name = image or "Ink"
    mat = bpy.data.materials.get(name)
    if mat:
        return mat
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    mat.use_backface_culling = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    em = nt.nodes.new("ShaderNodeEmission")
    mix = nt.nodes.new("ShaderNodeMixShader")
    clear = nt.nodes.new("ShaderNodeBsdfTransparent")
    geo = nt.nodes.new("ShaderNodeNewGeometry")
    if image:
        tex = nt.nodes.new("ShaderNodeTexImage")
        tex.image = bpy.data.images.load(os.path.join(OUT, image + ".png"), check_existing=True)
        nt.links.new(tex.outputs[0], em.inputs[0])
    else:
        em.inputs[0].default_value = (0.004, 0.004, 0.005, 1)
    nt.links.new(geo.outputs["Backfacing"], mix.inputs[0])
    nt.links.new(em.outputs[0], mix.inputs[1])
    nt.links.new(clear.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs[0])
    return mat


# ------------------------------------------------------------------ parts
def cabinet():
    bm = bmesh.new()
    rings = []
    for y, l, fl, fr, r, sf, sb in L.RINGS:
        z, yf, yb = Z(y), Y(sf), Y(sb)
        inset = 0.12
        rings.append([(X(fl), yf, z), (X(fr), yf, z), (X(r), yf + CORNER, z), (X(r), yb - CORNER, z),
                      (X(r) - inset, yb, z), (X(l) + inset, yb, z), (X(l), yb - CORNER, z), (X(l), yf + CORNER, z)])
    loft(bm, rings, lambda i: ("front", "front", "side", "back", "back", "back", "side", "front")[i], ("teal", "teal"))
    clean(bm)
    body = new_object("Body", bm)
    shell = body.copy()
    shell.data = body.data.copy()
    bpy.context.scene.collection.objects.link(shell)

    x0, y0, x1, y1 = L.WINDOW
    bm = bmesh.new()
    box_loft(bm, (X(x0), X(x1)), (X(x0), X(x1)), (Z(y0), Z(y1)), ((-3, 0.28), (-3, 0.28)), "mint", ("mint",) * 4)
    clean(bm)
    cut(body, new_object("WindowCut", bm))

    t = L.TRAY
    bm = bmesh.new()
    box_loft(bm, (X(t[0][0]), X(t[1][0])), (X(t[3][0]), X(t[2][0])), (Z(t[0][1]), Z(t[2][1])),
             ((-3, 0.1), (-3, 0.1)), "tray", ("tray",) * 4)
    clean(bm)
    cut(body, new_object("TrayCut", bm))

    bm = bmesh.new()
    bm.from_mesh(body.data)
    bpy.data.objects.remove(body)
    # Plinth and feet.
    b, s = L.BASE_FRONT, L.BASE_SIDE
    box_loft(bm, (X(b[0][0]), X(b[1][0])), (X(b[3][0]), X(b[2][0])), (Z(b[0][1]), Z(b[2][1])),
             ((Y(s[1][0]), Y(s[0][0])), (Y(s[2][0]), Y(s[3][0]))), "pink")
    for ft, fb in L.FEET_FRONT:
        for st, sb in L.FEET_SIDE:
            box_loft(bm, (X(ft[0]), X(ft[1])), (X(fb[0]), X(fb[1])), (Z(600), 0),
                     ((Y(st[1]), Y(st[0])), (Y(sb[1]), Y(sb[0]))), "tray")
    # The steel frame round the tray stands 0.1 proud of the front.
    o, i = L.TRAY_FRAME, L.TRAY
    back = [[bm.verts.new((X(p[0]), front_y(Z(p[1])) + 0.05, Z(p[1]))) for p in q] for q in (o, i)]
    face = [[bm.verts.new((X(p[0]), front_y(Z(p[1])) - 0.1, Z(p[1]))) for p in q] for q in (o, i)]
    for k in range(4):
        j = (k + 1) % 4
        for quad, tag in (((face[0][k], face[0][j], face[1][j], face[1][k]), "front"),
                          ((back[0][k], back[0][j], back[1][j], back[1][k]), "frame_edge"),
                          ((face[0][k], face[0][j], back[0][j], back[0][k]), "frame_edge"),
                          ((face[1][k], face[1][j], back[1][j], back[1][k]), "frame_edge")):
            bm.faces.new(quad).material_index = TAGS.index(tag)
    clean(bm)
    ob = new_object("Cabinet", bm)

    size, A, S = L.CABINET_SIZE, L.CABINET, L.CABINET_SWATCH
    wx0, wy0, wx1, wy1 = L.WINDOW_WALL

    def uv_of(f, tag, p):
        fx, py, sx = p.x * 100 + 200, L.FLOOR_Y - p.z * 100, 125 - p.y * 100
        n = f.normal
        if tag == "front":
            return L.uv(A, size, "front", fx, py)
        if tag == "side":
            return L.uv(A, size, "side", sx, py)
        if tag == "back":
            return L.uv(A, size, "back", 200 - (fx - 200) + 2, py)
        if tag in ("teal", "pink"):
            return L.swatch_uv(S, size, tag, (p.x + 2) / 4, (p.y + 1.5) / 3)
        if tag == "frame_edge":
            return L.swatch_uv(S, size, "tray_side", (p.x + 2) / 4, 0.5)
        depth = (p.y + 1) / 1.4
        if tag == "mint":
            if n.y < -0.5:
                u, v = (p.x - X(x0)) / (X(x1) - X(x0)), (Z(y0) - p.z) / (Z(y0) - Z(y1))
                return L.uv(A, size, "wall", wx0 + u * (wx1 - wx0), wy0 + v * (wy1 - wy0))
            if abs(n.x) > 0.5:
                return L.swatch_uv(S, size, "mint_side", depth, (Z(y0) - p.z) / (Z(y0) - Z(y1)))
            return L.swatch_uv(S, size, "mint_floor" if n.z > 0 else "mint_top", (p.x - X(x0)) / (X(x1) - X(x0)), depth)
        u, v = (p.x + 1.1) / 2.3, (Z(477) - p.z) / 0.62
        if n.y < -0.5:
            return L.swatch_uv(S, size, "tray_back", u % 1, min(max(v, 0), 1))
        if abs(n.x) > 0.5:
            return L.swatch_uv(S, size, "tray_side", min(max(depth, 0), 1), min(max(v, 0), 1))
        return L.swatch_uv(S, size, "tray_floor" if n.z > 0 else "tray_back", min(max(u, 0), 1), min(max(depth, 0), 1))

    paint(ob, "PackMachine_Cabinet", uv_of)

    bm = bmesh.new()
    bm.from_mesh(ob.data)
    ink_parts = [shell]
    plinth = bmesh.new()
    box_loft(plinth, (X(b[0][0]), X(b[1][0])), (X(b[3][0]), X(b[2][0])), (Z(b[0][1]), Z(b[2][1])),
             ((Y(s[1][0]), Y(s[0][0])), (Y(s[2][0]), Y(s[3][0]))), "pink")
    for ft, fb in L.FEET_FRONT:
        for st, sb in L.FEET_SIDE:
            box_loft(plinth, (X(ft[0]), X(ft[1])), (X(fb[0]), X(fb[1])), (Z(600), 0),
                     ((Y(st[1]), Y(st[0])), (Y(sb[1]), Y(sb[0]))), "tray")
    ink_parts.append(new_object("PlinthInk", plinth))
    bm.free()
    return ob, ink_parts


def marquee_y(z):
    """The sign leans forward towards its foot."""
    return Y(193 + (Z(82) - z) * 100 * 20 / 108)


def sign():
    bm = bmesh.new()
    f = [bm.verts.new((X(x), marquee_y(Z(y)), Z(y))) for x, y in L.MARQUEE]
    b = [bm.verts.new((X(x), marquee_y(Z(y)) + 0.34, Z(y))) for x, y in L.MARQUEE]
    bm.faces.new(f).material_index = TAGS.index("front")
    bm.faces.new(b).material_index = TAGS.index("pink")
    for i in range(4):
        j = (i + 1) % 4
        bm.faces.new((f[i], f[j], b[j], b[i])).material_index = TAGS.index("pink")
    clean(bm)
    ob = new_object("Sign", bm)

    def uv_of(face, tag, p):
        if tag == "front":
            return L.uv(L.DETAIL, L.DETAIL_SIZE, "marquee", p.x * 100 + 200, L.FLOOR_Y - p.z * 100)
        return L.swatch_uv(L.DETAIL_SWATCH, L.DETAIL_SIZE, "pink", (p.x + 1.3) / 3, (p.z - 4.4) / 1.5 + (p.y + 0.9) / 3)

    ink = ob.copy()
    ink.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(ink)
    paint(ob, "PackMachine_Details", uv_of)
    return ob, ink


def bulbs(name, which):
    """Every other bulb, so the two meshes can blink in turn."""
    bm = bmesh.new()
    for x, y in [p for i, p in enumerate(L.BULBS) if i % 2 == which]:
        g = bmesh.ops.create_icosphere(bm, subdivisions=2, radius=0.09)
        for v in g["verts"]:
            v.co += Vector((X(x), marquee_y(Z(y)) - 0.02, Z(y)))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    ob = new_object(name, bm)
    paint(ob, "PackMachine_Details", lambda f, t, p: L.swatch_uv(
        L.DETAIL_SWATCH, L.DETAIL_SIZE, "bulb", (p.x * 5) % 1 * 0.5 + 0.25, (p.z * 5) % 1 * 0.5 + 0.25))
    return ob


def button():
    """The fat wedge: the drawn face on top, the drawn hatching on its underside."""
    prof = [(392, 205, 157, 272), (387, 224, 157, 272), (431, 243, 147, 281), (451, 236, 149, 279), (454, 205, 149, 279)]
    rings = [[(X(l), Y(sx), Z(y)), (X(r), Y(sx), Z(y))] for y, sx, l, r in prof]
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in r] for r in rings]
    n = len(vs)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((vs[i][0], vs[i][1], vs[j][1], vs[j][0])).material_index = TAGS.index("front" if i in (1, 2) else "pink")
    for side in (0, 1):
        bm.faces.new([v[side] for v in vs]).material_index = TAGS.index("pink")
    clean(bm)
    ob = new_object("Button", bm)
    ink = ob.copy()
    ink.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(ink)

    def uv_of(face, tag, p):
        if tag == "front":
            y = L.FLOOR_Y - p.z * 100
            return L.uv(L.DETAIL, L.DETAIL_SIZE, "button", p.x * 100 + 200, 394 if y < 390 else y)
        return L.swatch_uv(L.DETAIL_SWATCH, L.DETAIL_SIZE, "gold", (p.y + 1.3) / 0.6, (p.z - 1.7) / 0.8)

    paint(ob, "PackMachine_Details", uv_of)
    return ob, ink


def straw():
    """A bendy straw: up out of the roof, then over to the side and towards the player, with six ribs in the bend."""
    path = [(101, 152, 138), (101, 120, 138), (100, 100, 139), (96, 84, 141), (88, 68, 146), (76, 55, 154), (60, 46, 165),
            (42, 39, 179), (26, 34, 192)]
    pts = [Vector((X(a), Y(c), Z(b))) for a, b, c in path]

    def at(t):
        """Catmull-Rom through the points."""
        f = t * (len(pts) - 1)
        i = min(int(f), len(pts) - 2)
        u = f - i
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        return 0.5 * (2 * p1 + (p2 - p0) * u + (2 * p0 - 5 * p1 + 4 * p2 - p3) * u * u + (3 * p1 - p0 - 3 * p2 + p3) * u ** 3)

    stations = [(0, 0.17), (0.2, 0.17)]
    for i in range(6):
        stations += [(0.28 + 0.075 * i, 0.165), (0.3175 + 0.075 * i, 0.205)]
    stations += [(0.74, 0.17), (0.86, 0.175), (1, 0.19)]
    seg = 12
    bm = bmesh.new()
    rings, ref = [], Vector((0, -1, 0))

    def ring(c, tan, r, back=0.0):
        nonlocal ref
        side = (ref - tan * ref.dot(tan)).normalized()
        ref = side
        up = tan.cross(side)
        return [bm.verts.new(c - tan * back + (side * math.cos(2 * math.pi * k / seg) + up * math.sin(2 * math.pi * k / seg)) * r)
                for k in range(seg)]

    uvs = {}
    for t, r in stations:
        tan = (at(min(t + 0.01, 1)) - at(max(t - 0.01, 0))).normalized()
        rings.append((ring(at(t), tan, r), t))
    tan = (at(1) - at(0.98)).normalized()
    mouth = ring(at(1), tan, 0.135)
    inside = ring(at(1), tan, 0.12, 0.2)
    layer = bm.loops.layers.uv.new("UVMap")

    def swatch_face(vs, name, coords):
        f = bm.faces.new(vs)
        f.smooth = name == "straw"
        for lp, (u, v) in zip(f.loops, coords):
            lp[layer].uv = L.swatch_uv(L.DETAIL_SWATCH, L.DETAIL_SIZE, name, u, v)

    for (a, ta), (b, tb) in zip(rings, rings[1:]):
        for k in range(seg):
            j = (k + 1) % seg
            swatch_face((a[k], a[j], b[j], b[k]), "straw", ((k / seg, ta), ((k + 1) / seg, ta), ((k + 1) / seg, tb), (k / seg, tb)))
    last = rings[-1][0]
    for k in range(seg):
        j = (k + 1) % seg
        swatch_face((last[k], last[j], mouth[j], mouth[k]), "straw", ((0.05, 0.1), (0.1, 0.1), (0.1, 0.15), (0.05, 0.15)))
        swatch_face((mouth[k], mouth[j], inside[j], inside[k]), "ink", ((0.5, 0.5),) * 4)
    swatch_face(inside, "ink", ((0.5, 0.5),) * seg)
    swatch_face(list(reversed(rings[0][0])), "ink", ((0.5, 0.5),) * seg)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3])
    ob = new_object("Straw", bm, [])
    ob.data.materials.append(flat_material("PackMachine_Details"))
    ink = ob.copy()
    ink.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(ink)
    return ob, ink


def rail():
    """The rod across the window and a hook per pack."""
    bm = bmesh.new()

    def rod(points, r, seg=6):
        rings = []
        for i, p in enumerate(points):
            tan = (points[min(i + 1, len(points) - 1)] - points[max(i - 1, 0)]).normalized()
            side = Vector((0, 1, 0))
            up = tan.cross(side)
            rings.append([p + (side * math.cos(2 * math.pi * k / seg) + up * math.sin(2 * math.pi * k / seg)) * r for k in range(seg)])
        loft(bm, rings, lambda i: "front", ("front", "front"))

    y, z = Y(L.PACK_SX), Z(L.RAIL_Y)
    rod([Vector((X(L.WINDOW[0]) + 0.02, y, z)), Vector((X(L.WINDOW[2]) - 0.02, y, z))], 0.035)
    for x in L.PACK_X:
        rod([Vector((X(x) + dx, y, z + dz)) for dx, dz in
             ((-0.075, -0.02), (-0.05, 0.06), (0.02, 0.075), (0.07, 0.01), (0.05, -0.08), (0, -0.14), (0, -0.3))], 0.022, 5)
    clean(bm)
    ob = new_object("Rail", bm)
    paint(ob, "PackMachine_Details", lambda f, t, p: L.swatch_uv(L.DETAIL_SWATCH, L.DETAIL_SIZE, "rail", (p.x * 3) % 1, (p.z * 3) % 1))
    return ob


def shine():
    """The two white streaks on the glass, thin enough to read as flat."""
    bm = bmesh.new()
    for poly in L.SHINE:
        rings = [[(X(x), front_y(Z(y)) + d, Z(y)) for x, y in poly] for d in (0.02, 0.04)]
        loft(bm, rings, lambda i: "front", ("front", "front"))
    clean(bm)
    ob = new_object("Shine", bm)
    paint(ob, "PackMachine_Details", lambda f, t, p: L.swatch_uv(L.DETAIL_SWATCH, L.DETAIL_SIZE, "shine", 0.5, 0.5))
    return ob


# Pack silhouette in sheet pixels: (y, left, right, half thickness in studs). Teeth are 12 tips, 22 px apart.
PACK_ROWS = [(676, 382, 634, 0.02), (706, 382, 633, 0.03), (724, 385, 630, 0.12), (754, 389, 624, 0.22), (800, 387, 625, 0.30),
             (862, 388, 625, 0.33), (924, 386, 626, 0.31), (970, 385, 625, 0.22), (1005, 384, 629, 0.11), (1021, 382, 633, 0.03),
             (1050, 381, 633, 0.02)]
PACK_MID = (508, 862.5)


PACK_COLS = [0.0] + [(387 + 11 * i - 381) / 254 for i in range(23)] + [1.0]


def pack_row(y, x0, x1, half, sign, teeth=0, jag=None):
    """One line of points across the front (sign 1) or back (-1) of the pack. jag lifts each point, in px."""
    out = []
    for i, u in enumerate(PACK_COLS):
        tip = teeth * 11 if i % 2 == 1 else 0
        edge = max(0.0, 1 - abs(2 * u - 1) ** 3)
        wob = 0.018 * math.sin(i * 1.7 + y * 0.05) * (half > 0.1) * edge
        out.append(Vector(((x0 + (x1 - x0) * u - PACK_MID[0]) / 100, sign * -(half * (0.12 + 0.88 * edge) * (edge > 0) + wob),
                           (PACK_MID[1] - y + tip + (jag[i] if jag else 0)) / 100)))
    return out


def pack_uv(face, tag, p):
    px, py = p.x * 100 + PACK_MID[0], PACK_MID[1] - p.z * 100
    if tag == "mint":  # the torn foil's pale edge: the cream of the burst
        return (90 / 1024, 1 - 330 / 1024)
    if tag in ("tray", "ink"):  # inside the pack, and its outline: the sheet's empty dark corner
        return (0.5, 0.1)
    if tag == "front":
        return L.uv(L.PACK, L.PACK_SIZE, "front", min(max(px, 383), 632), py)
    bx = 812 + (635 - px) * 1.0
    return L.uv(L.PACK, L.PACK_SIZE, "back", min(max(bx, 815), 1061), py)


def card_pack():
    bm = bmesh.new()
    grids = []
    for sign in (1, -1):
        rows = [pack_row(PACK_ROWS[0][0], *PACK_ROWS[0][1:3], 0.012, sign, 1)] + [pack_row(*r, sign) for r in PACK_ROWS[1:-1]]
        rows.append(pack_row(PACK_ROWS[-1][0], *PACK_ROWS[-1][1:3], 0.012, sign, -1))
        grids.append(rows)
    nr, nc = len(grids[0]), len(PACK_COLS)
    front = [[bm.verts.new(p) for p in r] for r in grids[0]]
    # The side edges are shared, the toothed ends are closed with a thin strip.
    back = [[front[i][j] if j in (0, nc - 1) else bm.verts.new(grids[1][i][j]) for j in range(nc)] for i in range(nr)]
    fi, bi = TAGS.index("front"), TAGS.index("back")
    for i in range(nr - 1):
        for j in range(nc - 1):
            bm.faces.new((front[i][j], front[i + 1][j], front[i + 1][j + 1], front[i][j + 1])).material_index = fi
            bm.faces.new((back[i][j], back[i][j + 1], back[i + 1][j + 1], back[i + 1][j])).material_index = bi
    for i in (0, nr - 1):
        for j in range(nc - 1):
            q = [front[i][j], front[i][j + 1], back[i][j + 1], back[i][j]]
            bm.faces.new(list(dict.fromkeys(q))).material_index = fi
    clean(bm)
    ob = new_object("CardPack", bm)
    ink = ob.copy()
    ink.data = ob.data.copy()
    bpy.context.scene.collection.objects.link(ink)

    paint(ob, "CardPack", pack_uv)
    return ob, ink


# The tear, in px up or down per column: big uneven teeth, so it reads as ripped by hand and not as a cut.
TEAR = [0, 5, -4, 7, 1, -6, 3, 9, -2, -7, 4, 8, -3, 2, -8, 5, 9, -1, -5, 6, 0, -7, 7, -3, 0]


def pack_half(name):
    """The pack after the rip: "PackStrip" (the crimped top) or "PackBody" (open, dark inside). Same axes as CardPack,
    so the two line up with it at the moment of the rip. The ink shell is part of the mesh: one upload each."""
    body = name == "PackBody"
    bm = bmesh.new()

    def band(sign):  # (points, tag of the faces down to the next line), top to bottom
        if not body:
            return [(pack_row(676, 382, 634, 0.012, sign, 1), None), (pack_row(700, 382, 633, 0.03, sign), None),
                    (pack_row(712, 383, 632, 0.06, sign, 0, TEAR), "mint"), (pack_row(722, 384, 631, 0.05, sign, 0, TEAR), None)]
        y = 730 if sign == 1 else 716  # the back stands higher, so the player looks into the mouth
        return ([(pack_row(800, 396, 616, 0.05, sign), "tray"), (pack_row(y, 387, 627, 0.2, sign, 0, TEAR), "mint"),
                 (pack_row(y + 11, 388, 626, 0.24, sign, 0, TEAR), None), (pack_row(766, 388, 625, 0.27, sign), None)]
                + [(pack_row(*r, sign), None) for r in PACK_ROWS[4:-1]]
                + [(pack_row(PACK_ROWS[-1][0], *PACK_ROWS[-1][1:3], 0.012, sign, -1), None)])

    f_rows, b_rows = band(1), band(-1)
    last = len(PACK_COLS) - 1
    front = [[bm.verts.new(p) for p in r] for r, _ in f_rows]
    back = []
    for i, (r, _) in enumerate(b_rows):
        ends = (0, last)
        back.append([front[i][j] if j in ends else bm.verts.new(p) for j, p in enumerate(r)])
    for lines, rows, tag in ((front, f_rows, "front"), (back, b_rows, "back")):
        for i in range(len(rows) - 1):
            for j in range(last):
                bm.faces.new((lines[i][j], lines[i + 1][j], lines[i + 1][j + 1], lines[i][j + 1])).material_index = TAGS.index(rows[i][1] or tag)
    for i, tag in ((0, "tray" if body else "front"), (len(f_rows) - 1, "front" if body else "mint")):
        for j in range(last):
            q = [front[i][j], front[i][j + 1], back[i][j + 1], back[i][j]]
            bm.faces.new(list(dict.fromkeys(q))).material_index = TAGS.index(tag)
    clean(bm)
    ob = new_object(name, bm)
    ink = outline(name + "_Outline", [ob], 0.03)
    paint(ob, "CardPack", pack_uv)
    paint(ink, "CardPack", lambda f, t, p: pack_uv(f, "ink", p))
    return ob, ink


# ------------------------------------------------------------------ checks, renders, export
def check(ob, shell=False):
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uv = bm.loops.layers.uv.active
    r = {
        "tris": len(bm.faces),
        "size": [round(d, 3) for d in ob.dimensions],
        "open_edges": sum(1 for e in bm.edges if not e.is_manifold),
        "bad_normals": sum(1 for e in bm.edges if e.is_manifold and not e.is_contiguous),
        "tiny_faces": sum(1 for f in bm.faces if f.calc_area() < 1e-7),
        "volume": round(bm.calc_volume(signed=True), 3),
        "uv_outside": 0 if not uv else sum(1 for f in bm.faces for lp in f.loops if not (0 <= lp[uv].uv.x <= 1 and 0 <= lp[uv].uv.y <= 1)),
        "materials": len(ob.data.materials),
    }
    bm.free()
    r["ok"] = (not r["open_edges"] and not r["bad_normals"] and not r["tiny_faces"] and not r["uv_outside"]
               and r["materials"] == 1 and (r["volume"] < 0) == shell)
    return r


def export(ob):
    if ONLY and ob.name not in ONLY:
        return
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, ob.name + ".glb"), export_format="GLB", use_selection=True,
                              export_apply=True, export_materials="NONE", export_yup=True)


def render(folder, name, cam_at, look, scale, size=(900, 1100), bg=(0.10, 0.02, 0.22)):
    s = bpy.context.scene
    cam = bpy.data.objects.get("Cam") or bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    if cam.name not in s.collection.objects:
        s.collection.objects.link(cam)
    cam.data.type, cam.data.lens = "PERSP", 70
    look = Vector(look)
    d = Vector(cam_at).normalized()
    cam.location = look + d * scale
    cam.rotation_euler = (-d).to_track_quat("-Z", "Y").to_euler()
    s.camera = cam
    s.world = s.world or bpy.data.worlds.new("W")
    s.world.use_nodes = True
    s.world.node_tree.nodes["Background"].inputs[0].default_value = (*bg, 1)
    s.render.engine = "CYCLES"
    s.cycles.samples, s.cycles.use_denoising = 12, False
    s.cycles.transparent_max_bounces = 32
    s.view_settings.view_transform = "Standard"
    s.render.resolution_x, s.render.resolution_y = size
    s.render.filepath = os.path.join(folder, name + ".png")
    bpy.ops.render.render(write_still=True)


def main():
    args = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    folder = args[args.index("--renders") + 1] if "--renders" in args else tempfile.mkdtemp(prefix="packs_")
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)

    cab, ink_parts = cabinet()
    sg, sg_ink = sign()
    st, st_ink = straw()
    bt, bt_ink = button()
    pk, pk_ink = card_pack()
    solid = [cab, sg, bulbs("BulbsA", 0), bulbs("BulbsB", 1), rail(), shine(), st, bt, pk]
    shells = [outline("Machine_Outline", ink_parts + [sg_ink, st_ink]), outline("Button_Outline", [bt_ink], 0.03),
              outline("CardPack_Outline", [pk_ink], 0.03)]
    for ob in ink_parts + [sg_ink, st_ink, bt_ink, pk_ink]:
        bpy.data.objects.remove(ob)
    for ob in shells:
        ob.data.materials.clear()
        ob.data.materials.append(flat_material())

    report = {"units": "1 unit = 1 stud, front = Roblox -Z", "meshes": {}}
    for ob in solid + shells:
        report["meshes"][ob.name] = check(ob, ob in shells)
        export(ob)
    # The two halves of the rip: checked as solid and shell, then joined into one mesh each.
    halves = []
    for name in ("PackStrip", "PackBody"):
        ob, shell = pack_half(name)
        report["meshes"][name], report["meshes"][shell.name] = check(ob), check(shell, True)
        bpy.ops.object.select_all(action="DESELECT")
        ob.select_set(True)
        shell.select_set(True)
        bpy.context.view_layer.objects.active = ob
        bpy.ops.object.join()
        lo, hi = ([f(v.co[k] for v in ob.data.vertices) for k in range(3)] for f in (min, max))
        c = [(a + b) / 2 for a, b in zip(lo, hi)]
        report["meshes"][name]["middle"] = [round(c[0], 3), round(c[2], 3), round(-c[1], 3)]  # `at` in PacksArt
        export(ob)
        halves.append(ob)
    # Where the hanging packs sit inside the window, in Roblox axes, and their scale.
    report["packs"] = {"scale": L.PACK_SCALE, "at": [[round(X(x), 3), round(Z(L.PACK_Y), 3), round(Y(L.PACK_SX), 3)] for x in L.PACK_X]}
    report["total_tris"] = sum(m["tris"] for m in report["meshes"].values())
    with open(os.path.join(OUT, "report.json"), "w") as f:
        json.dump(report, f, indent=1)
    print("REPORT", json.dumps(report))

    hang = []
    for x in L.PACK_X:
        for src in (pk, shells[2]):
            c = src.copy()
            c.scale = (L.PACK_SCALE,) * 3
            c.location = (X(x), Y(L.PACK_SX), Z(L.PACK_Y))
            bpy.context.scene.collection.objects.link(c)
            hang.append(c)
    pk.hide_render = shells[2].hide_render = True
    mid = (0, 0, 3.05)
    render(folder, "machine_three_quarter", (-0.55, -1, 0.12), mid, 16)
    render(folder, "machine_front", (0, -1, 0), mid, 16)
    render(folder, "machine_side", (-1, 0, 0), mid, 16)
    render(folder, "machine_right", (0.6, -1, 0.25), mid, 16)
    render(folder, "machine_back", (0.4, 1, 0.1), mid, 16)
    for ob in bpy.context.scene.objects:
        ob.hide_render = ob not in (pk, shells[2])
    pk.hide_render = shells[2].hide_render = False
    render(folder, "pack_tilted", (-0.45, -1, 0.2), (0, 0, 0), 10.5)
    render(folder, "pack_front", (0, -1, 0), (0, 0, 0), 10.5)
    render(folder, "pack_back", (0.3, 1, 0.1), (0, 0, 0), 10.5)
    render(folder, "pack_edge", (-1, -0.12, 0), (0, 0, 0), 10.5)
    for ob in bpy.context.scene.objects:
        ob.hide_render = ob not in halves
    render(folder, "rip_closed", (0, -1, 0), (0, 0, 0), 10.5)
    halves[0].location = (0.9, 0, 0.9)
    halves[0].rotation_euler = (0, 0.5, 0)
    render(folder, "rip_open", (0, -1, 0), (0, 0, 0.3), 11.5)
    render(folder, "rip_open_tilted", (-0.3, -1, 0.35), (0, 0, 0.3), 11.5)
    bad = [n for n, m in report["meshes"].items() if not m["ok"]]
    if bad:
        print("FAILED CHECKS", bad)
        sys.exit(1)


main()
