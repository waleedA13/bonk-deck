"""Builds Lil Rizzler's source model (issue #121) on Forge's body and skeleton, lightened to 5,000 triangles.

Run headless (Blender 5.x), from the repo root:
    blender -b --factory-startup --python-exit-code 1 --python tools/art/skins/lil_rizzler.py -- <out dir>

Writes <out dir>/LilRizzler.glb (copy it to tools/art/skins/source/ and convert it with skinned_to_r15.py) and review
renders: four views, head close-ups and a mid-stride pose from three sides (view_*, head_*, stride_*.jpg), to catch stretching before
any upload.

What it does to tools/art/skins/source/Forge.glb:
- keeps the body, its skeleton and its skin weights (boots, belt, wristbands, fists, tee), so he moves like the others;
- drops the head, the plume and the cape (with their bones) and Forge's chest emblem;
- recolours every face by body region and old palette cell (each face sits in one cell of an 8 x 8 palette),
  onto a new 8 x 8 palette of the colours from the approved concept;
- adds a hood-up head (soft peaked cloth hood with a back seam, turquoise lining, face, wraparound shades, smile, hair
  swoop), a collar with drawstrings, a belt and a sparkle emblem, each rigid on one bone;
- welds the body and collapses its edges per region (lighten), so the whole model fits the 5,000 triangle target.
  Hands and the folded boot cuffs keep every triangle.
1 Blender unit = 1 stud, Z up, the character faces -Y (as Forge does).
"""
import collections
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector
from mathutils.bvhtree import BVHTree

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), "source", "Forge.glb")
NAME = "LilRizzler"
TRI_TARGET = 5000  # the issue's target (#121); the build fails over it

# Concept palette (vault Design/Bonk Deck Lil Rizzler Skin). Shades are the base colour about 10 % darker.
PALETTE = {
    "tee": "#F3DDC3", "tee_shade": "#DFC6A9", "sleeve": "#EFE1D5", "sleeve_shade": "#D8C8BA",
    "belt": "#03BEBC", "panel": "#F4DDC3", "silver": "#C3C0C0",
    "band": "#01A2A9", "band_dark": "#017A80", "skin": "#DA8E4D", "skin_shade": "#B8703A", "skin_light": "#E8A56A",
    "pants": "#1440A8", "boot": "#F5DEC4", "boot_shade": "#DCC3A6", "strap": "#01B8B8", "lace": "#04A6B6",
    "midsole": "#F0D8BD", "sole": "#1E284D",
    "hood": "#FCE6CE", "seam": "#D9BE9F", "rim": "#00BBB7", "string": "#04D5CD", "sparkle": "#04D0C8",
    "shades": "#292D41", "shine": "#F5F3FF", "face": "#D68B49", "hair": "#593F38", "ink": "#1A1A2E",
}
DROP_BONES = ("Head", "Plume", "Cape", "Cape hem")  # faces led by these go, and the bones too (Head stays as a bone)
REGION = {"Upper arm": "UpperArm", "Forearm": "Forearm", "Hand": "Hand", "Thigh": "Thigh", "Shin": "Shin", "Foot": "Foot"}

# (region, old cell) -> new colour; None deletes the face. Old cells are Forge's (column, row from the bottom).
RECOLOUR = {
    ("Chest", (0, 3)): None,  # Forge's emblem; the sparkle replaces it
    ("Chest", (0, 5)): "tee", ("Chest", (6, 6)): "tee_shade", ("Chest", (4, 4)): "tee_shade",
    ("Chest", (1, 4)): "sleeve",
    ("Chest", (1, 2)): None, ("Chest", (5, 2)): None, ("Chest", (6, 2)): None,  # cape top and its trim
    ("UpperArm", (0, 5)): "tee", ("UpperArm", (6, 6)): "tee_shade",
    ("UpperArm", (0, 6)): "sleeve", ("UpperArm", (4, 6)): "sleeve_shade",
    ("Forearm", (0, 6)): "sleeve", ("Forearm", (4, 6)): "sleeve_shade",
    ("Forearm", (3, 7)): "band", ("Forearm", (4, 7)): "band_dark", ("Forearm", (3, 6)): "silver",
    ("Hand", (0, 7)): "skin", ("Hand", (1, 7)): "skin_shade", ("Hand", (2, 7)): "skin_light",
    ("Hips", (4, 5)): "pants", ("Hips", (1, 4)): "panel", ("Hips", (0, 4)): "panel", ("Hips", (7, 4)): "panel",
    ("Hips", (0, 5)): "tee", ("Hips", (6, 6)): "tee_shade",
    ("Thigh", (4, 5)): "pants",
    ("Shin", (4, 5)): "pants", ("Shin", (1, 6)): "boot", ("Shin", (7, 6)): "boot", ("Shin", (2, 5)): "boot_shade",
    ("Shin", (1, 5)): "boot_shade", ("Shin", (3, 5)): "lace", ("Shin", (2, 6)): "sole", ("Shin", (3, 6)): "silver",
    ("Shin", (5, 6)): "strap",
    ("Foot", (7, 7)): "boot", ("Foot", (1, 6)): "boot", ("Foot", (1, 5)): "boot_shade", ("Foot", (2, 5)): "boot_shade",
    ("Foot", (6, 7)): "sole", ("Foot", (4, 7)): "sole", ("Foot", (2, 6)): "sole", ("Foot", (5, 7)): "midsole",
    ("Foot", (3, 5)): "lace",
}
BELT_Z = 2.29  # height of the belt over the tee
TAIL_COLS, TAIL_DROP = 10, 0.24  # the shirt tail over the back: columns, and how far its middle hangs under the belt
CUFF_Z = 0.85 # boot shells wholly above this are the folded cuff
CELLS = {name: (i % 8, i // 8) for i, name in enumerate(PALETTE)}  # new palette cell of each colour
assert len(CELLS) <= 64


def hex_rgb(h):
    return tuple(int(h[i:i + 2], 16) / 255 for i in (1, 3, 5))


def cell_uv(name):
    c, r = CELLS[name]
    return (c + 0.5) / 8, (r + 0.5) / 8


def region_of(bone):
    for k, v in REGION.items():
        if bone.startswith(k):
            return v
    return bone


# ---------------------------------------------------------------- body
def load_body():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    for o in [o for o in bpy.context.scene.objects if o.type == "MESH" and not o.modifiers]:
        bpy.data.objects.remove(o, do_unlink=True)  # the importer's Icosphere bone-shape helper
    body = next(o for o in bpy.context.scene.objects if o.type == "MESH")
    rig = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    return body, rig


def shells(bm):
    """Yields each connected shell as a list of faces."""
    seen = set()
    # glTF splits vertices at hard edges and UV seams, so shells are walked by position, not by shared vertex.
    at = collections.defaultdict(list)
    for f in bm.faces:
        for v in f.verts:
            at[tuple(round(c, 4) for c in v.co)].append(f)
    for start in bm.faces:
        if start in seen:
            continue
        shell, todo = [], [start]
        seen.add(start)
        while todo:
            f = todo.pop()
            shell.append(f)
            for v in f.verts:
                for g in at[tuple(round(c, 4) for c in v.co)]:
                    if g not in seen:
                        seen.add(g)
                        todo.append(g)
        yield shell


def cuff_faces(bm):
    """Faces of the folded boot cuffs: separate shells that sit wholly above CUFF_Z and below the knee."""
    cuff = set()
    for shell in shells(bm):
        zs = [v.co.z for f in shell for v in f.verts]
        if min(zs) > CUFF_Z and max(zs) < 1.3:
            cuff.update(shell)
    return cuff


def strip_and_recolour(body):
    me = body.data
    gname = {g.index: g.name for g in body.vertex_groups}
    bm = bmesh.new()
    bm.from_mesh(me)
    dl = bm.verts.layers.deform.active
    uvl = bm.loops.layers.uv.active
    cuff = cuff_faces(bm)
    kill, unknown, emblem = [], collections.Counter(), []
    for f in bm.faces:
        score = collections.Counter()
        for v in f.verts:
            for gi, w in v[dl].items():
                score[gname[gi]] += w
        bone = score.most_common(1)[0][0]
        if bone in DROP_BONES:
            kill.append(f)
            continue
        u, v = f.loops[0][uvl].uv
        key = (region_of(bone), (int(u * 8), int(v * 8)))
        if key not in RECOLOUR:
            unknown[key] += 1
            continue
        if key == ("Chest", (0, 3)):
            emblem.append(f.calc_center_median())
        new = RECOLOUR[key]
        if key == ("Shin", (1, 6)) and f in cuff:
            new = "strap"  # the whole cuff is turquoise in the concept, not only Forge's strap ends
        if new is None:
            kill.append(f)
            continue
        nu, nv = cell_uv(new)
        for lp in f.loops:  # keep each corner's offset inside its old cell, scaled into the new one
            ou, ov = lp[uvl].uv
            lp[uvl].uv = (nu + (ou * 8 % 1 - 0.5) / 8 * 0.5, nv + (ov * 8 % 1 - 0.5) / 8 * 0.5)
    assert not unknown, f"faces with no recolour rule: {dict(unknown)}"
    bmesh.ops.delete(bm, geom=kill, context="FACES")
    loose = [v for v in bm.verts if not v.link_faces]
    bmesh.ops.delete(bm, geom=loose, context="VERTS")
    bm.to_mesh(me)
    bm.free()
    centre = sum(emblem, Vector()) / len(emblem)
    return body.matrix_world @ centre


def drop_bones(rig):
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for n in ("Plume", "Cape hem", "Cape"):
        rig.data.edit_bones.remove(rig.data.edit_bones[n])
    bpy.ops.object.mode_set(mode="OBJECT")
    rig.name = rig.data.name = NAME


# Collapse ratio per body region. Edges on a border with a neighbour collapse too, so each region ends a little
# under its ratio and the thighs lose a few triangles. Hands are not listed and share no vertex with the forearms:
# they stay whole, and so do the folded boot cuffs (see lighten). Foot under 0.45 lifts the soles off the floor.
LITE = {"Foot": 0.45, "Shin": 0.4, "Forearm": 0.55, "UpperArm": 0.55, "Chest": 0.58, "Hips": 0.58}


def keep_whole(bm, region):
    # The folded cuffs are thin rings: collapsing them leaves a toothed rim that shows from above (knee up in a run).
    return cuff_faces(bm) if region == "Shin" else set()


def lighten(body, lite=LITE, keep_whole=keep_whole):
    """Welds the body (the file splits it at every colour edge), keeps its hard edges, and collapses edges per region."""
    me = body.data
    gname = {g.index: g.name for g in body.vertex_groups}
    normals = [Vector(n.vector) for n in me.corner_normals]
    bm = bmesh.new()
    bm.from_mesh(me)
    n0 = bm.loops.layers.float_vector.new("n0")
    i = 0
    for f in bm.faces:
        f.smooth = True
        for lp in f.loops:
            lp[n0] = normals[i]
            i += 1
    before = len(bm.verts)
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    for e in bm.edges:  # an edge is hard where the file's normals differed across it
        if len(e.link_faces) == 2:
            e.smooth = all(a[n0].dot(b[n0]) > 0.98 for v in e.verts
                           for a, b in [[lp for lp in v.link_loops if lp.face in e.link_faces]])
    hard = sum(1 for e in bm.edges if not e.smooth)
    print("LR_WELD", before, "->", len(bm.verts), "verts,", hard, "hard edges of", len(bm.edges))
    bm.loops.layers.float_vector.remove(n0)
    bm.to_mesh(me)
    bm.free()
    if "custom_normal" in me.attributes:
        me.attributes.remove(me.attributes["custom_normal"])  # stale after the weld; the hard edges carry the shading now
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.mode_set(mode="EDIT")
    bpy.ops.mesh.select_mode(type="FACE")
    for region, keep in lite.items():
        bm = bmesh.from_edit_mesh(me)
        dl = bm.verts.layers.deform.active
        for f in bm.faces:
            f.select_set(False)
        n = 0
        whole = keep_whole(bm, region)
        for f in bm.faces:
            score = collections.Counter()
            for v in f.verts:
                for gi, w in v[dl].items():
                    score[gname[gi]] += w
            if f not in whole and region_of(score.most_common(1)[0][0]) == region:
                f.select_set(True)
                n += 1
        bmesh.update_edit_mesh(me)
        bpy.ops.mesh.decimate(ratio=keep, use_symmetry=True, symmetry_axis="X")
        print("LR_LITE", region, n, "->", sum(1 for f in bmesh.from_edit_mesh(me).faces if f.select))
    bpy.ops.object.mode_set(mode="OBJECT")
    print("LR_BODY", sum(len(p.vertices) - 2 for p in me.polygons), "hard edges left", sum(1 for e in me.edges if e.use_edge_sharp))


# ---------------------------------------------------------------- head pieces
PIECES = []  # (object, bone)


def piece(ob, colour, bone="Head", smooth=True):
    """Flat colour (every UV on the colour's cell centre), smooth shading, rigid on one bone."""
    me = ob.data
    if not me.uv_layers:
        me.uv_layers.new(name="UVMap")
    u, v = cell_uv(colour)
    for lp in me.uv_layers[0].data:
        lp.uv = (u, v)
    for p in me.polygons:
        p.use_smooth = smooth
    PIECES.append((ob, bone))
    return ob


def mesh_from_bm(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def ellipsoid(name, centre, radii, segs=24, rings=16):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=segs, v_segments=rings, radius=1.0)
    bmesh.ops.scale(bm, vec=radii, verts=bm.verts)
    bmesh.ops.translate(bm, vec=centre, verts=bm.verts)
    return bm


def rounded_box(name, centre, size, bevel=0.03):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=size, verts=bm.verts)
    bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", profile=0.5)
    bmesh.ops.translate(bm, vec=centre, verts=bm.verts)
    return mesh_from_bm(name, bm)


def spline(points, n):
    """n + 1 points along a Catmull-Rom curve through points (any dimension), evenly spaced by length."""
    pts = [Vector(p) for p in points]
    ext = [2 * pts[0] - pts[1], *pts, 2 * pts[-1] - pts[-2]]
    fine = []
    for i in range(1, len(ext) - 2):
        p0, p1, p2, p3 = ext[i - 1:i + 3]
        for k in range(16):
            t = k / 16
            fine.append(0.5 * (2 * p1 + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                               + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    fine.append(pts[-1])
    run = [0.0]
    for p, q in zip(fine, fine[1:]):
        run.append(run[-1] + (q - p).length)
    out, j = [], 0
    for i in range(n + 1):
        want = run[-1] * i / n
        while j < len(run) - 2 and run[j + 1] < want:
            j += 1
        out.append(fine[j].lerp(fine[j + 1], (want - run[j]) / max(1e-9, run[j + 1] - run[j])))
    return out


def grid(name, rows, close_u=False, close_v=False):
    """Quads over rows of points (rows run along v). Normals are made consistent and outward."""
    bm = bmesh.new()
    vs = [[bm.verts.new(p) for p in row] for row in rows]
    nu, nv = len(vs), len(vs[0])
    for i in range(nu if close_u else nu - 1):
        for j in range(nv if close_v else nv - 1):
            bm.faces.new((vs[i][j], vs[(i + 1) % nu][j], vs[(i + 1) % nu][(j + 1) % nv], vs[i][(j + 1) % nv]))
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-4)
    bmesh.ops.dissolve_degenerate(bm, edges=bm.edges, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return mesh_from_bm(name, bm)


def tube(name, points, radii, sides=6, closed=False):
    """A round tube along points, one radius each (or one for all). Open ends are pinched shut."""
    pts = [Vector(p) for p in points]
    if not isinstance(radii, (list, tuple)):
        radii = [radii] * len(pts)
    n, rows, side = len(pts), [], None
    for i, p in enumerate(pts):
        a, b = (pts[i - 1], pts[(i + 1) % n]) if closed else (pts[max(0, i - 1)], pts[min(n - 1, i + 1)])
        along = (b - a).normalized()
        if side is None:
            side = along.orthogonal()
        side = (side - along * side.dot(along)).normalized()  # carry the frame along, so the tube never twists
        up = along.cross(side)
        rows.append([p + (side * math.cos(t) + up * math.sin(t)) * radii[i]
                     for t in (2 * math.pi * k / sides for k in range(sides))])
    if not closed:
        rows = [[pts[0]] * sides, *rows, [pts[-1]] * sides]
    return grid(name, rows, close_u=closed, close_v=True)


# Head measurements, read off the approved concept (hood 1.45 studs tall). x is sideways, -y is forward.
OPEN_Z, OPEN_RX, OPEN_RZ = 3.84, 0.50, 0.51  # face opening
HALF = 14  # hood columns on each side, from the peak round to the chin
OUTLINE = ((0, 4.64), (0.12, 4.605), (0.29, 4.46), (0.44, 4.23), (0.55, 3.97), (0.615, 3.74), (0.59, 3.54),
           (0.51, 3.38), (0.36, 3.27), (0, 3.22))  # right half of the hood from the front, peak to hem
POLE = Vector((0, 0.56, 3.98))  # where the hood's columns meet, at the back
FACE_C = Vector((0.0, -0.15, 3.84))
FACE_R = Vector((0.46, 0.45, 0.47))


def rim(a, scale=1.0, back=0.0):
    """The opening's edge at angle a (0 = right, 90 degrees = top): mid-height sits back, so the cheeks show."""
    s = math.sin(a)
    point = 0.03 * max(0.0, -s) ** 6  # a slight V at the chin
    return Vector((OPEN_RX * scale * math.cos(a), -0.2 - 0.19 * s * s + back, OPEN_Z + OPEN_RZ * scale * s - point))


def hood_rows():
    """The hood's columns, each from the opening over the outline to the back pole."""
    half = spline(OUTLINE, HALF)
    cols = []
    for i in range(2 * HALF):
        k, side = (i, 1) if i <= HALF else (2 * HALF - i, -1)
        s = k / HALF  # 0 at the peak, 1 at the chin
        a = math.pi / 2 - side * math.pi * s
        x, z = side * half[k].x, half[k].y
        outline = Vector((x, 0.08 + 0.17 * (1 - s) ** 2, z))
        back = Vector((x * 0.66, 0.47 - 0.1 * s ** 4, POLE.z + (z - POLE.z) * 0.68))
        col = spline((rim(a), rim(a).lerp(outline, 0.55) + Vector((x * 0.06, -0.02, (z - OPEN_Z) * 0.07)), outline, back,
                      POLE), 8)
        # Three big folds a side, gathered at the neck and fading out up the back.
        low = max(0.0, min(1.0, (s - 0.35) / 0.25)) * (1 - max(0.0, (s - 0.93) / 0.07))
        for j, p in enumerate(col):
            t = j / 8
            depth = 0.11 * low * math.sin(math.pi * min(1.0, max(0.0, (t - 0.2) / 0.72))) * math.cos(s * 2 * math.pi * 3.2)
            p += (p - Vector((0, 0.1, 3.9))).normalized() * depth
        cols.append(col)
    return cols


def on_face(theta, z, lift=0.0):
    """Face surface at height z, theta radians round from the front (+ = the character's left), pushed out by lift."""
    k = math.sqrt(max(0.0, 1 - ((z - FACE_C.z) / FACE_R.z) ** 2))
    return Vector((FACE_C.x + (FACE_R.x * k + lift) * math.sin(theta), FACE_C.y - (FACE_R.y * k + lift) * math.cos(theta), z))


def build_head():
    cols = hood_rows()
    piece(grid("Hood", cols, close_u=True), "hood")
    # The seam: a thin raised line over the peak and down the back into the collar.
    line = [p + Vector((0, 0.1, 0.1)) * 0.02 for p in cols[0]] + [p + Vector((0, 0.004, 0)) for p in cols[HALF][-2:2:-1]]
    piece(tube("Seam", line, 0.011, sides=3), "seam")

    turn = [2 * math.pi * i / 20 for i in range(20)]
    piece(tube("Lip", [rim(a, 1.0, 0.01) for a in turn], 0.045, sides=4, closed=True), "hood")
    piece(tube("Trim", [rim(a, 0.93, 0.02) for a in turn], 0.034, sides=4, closed=True), "rim")
    piece(grid("Lining", [[rim(a, 0.95, 0.03), rim(a, 0.86, 0.22)] for a in turn], close_u=True), "rim")

    bm = ellipsoid("Face", FACE_C, FACE_R, segs=16, rings=10)
    # The back of the face is sealed inside the hood by the lining, so it is never seen.
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if min(v.co.y for v in f.verts) > 0.1], context="FACES")
    piece(mesh_from_bm("Face", bm), "face")

    # Hair: a cap under the hood, and one swoop that curls back above the shades.
    bm = ellipsoid("Cap", FACE_C + Vector((0, 0.0, 0.015)), FACE_R * 1.05, segs=12, rings=8)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.calc_center_median().z < 4.2], context="FACES")
    piece(mesh_from_bm("Cap", bm), "hair")
    swoop = spline([(*on_face(th, z, 0.03), r) for th, z, r in (
        (0.8, 4.12, 0.015), (0.62, 4.15, 0.06), (0.42, 4.17, 0.085), (0.05, 4.18, 0.1), (-0.3, 4.13, 0.085), (-0.36, 4.07, 0.06),
        (-0.15, 4.045, 0.035), (0.02, 4.06, 0.01))], 9)
    piece(tube("Swoop", [p.xyz for p in swoop], [p.w for p in swoop], sides=5), "hair")

    # Shades: one wraparound bar, deep over each eye and shallow at the bridge.
    top, rows = 4.005, []
    for i in range(21):
        th = math.radians(-76 + 7.6 * i)
        d = abs(th)
        low = 3.885 - 0.145 * min(1.0, max(0.0, (d - 0.1) / 0.16)) + 0.1 * max(0.0, (d - 0.75) / 0.55)
        peak = top - 0.02 * math.exp(-(d / 0.15) ** 2)
        out = 0.0 if i in (0, 20) else min(1.0, (1.5 - d) / 0.5)  # the arms thin out and close against the head
        rows.append([on_face(th, low, 0.0), on_face(th, low, 0.05 * out), on_face(th, (low + peak) / 2, 0.07 * out),
                     on_face(th, peak, 0.065 * out), on_face(th, peak, 0.0)])
    piece(grid("Shades", rows), "shades", smooth=False)
    for mid in (-0.42, 0.42):
        # A slanted strip that follows the lens's bulge, with its edges sunk into the lens.
        strip = []
        for k in range(4):
            z, th = 3.79 + 0.06 * k, mid - 0.09 + 0.05 * k
            lift = 0.0765 - 0.011 * abs(z - 3.87) / 0.1
            strip.append([on_face(th, z, 0.04), on_face(th, z, lift), on_face(th + 0.09, z, lift),
                          on_face(th + 0.09, z, 0.04)])
        piece(grid("Shine", strip), "shine", smooth=False)

    smile = spline([(*on_face(th, z, 0.006), r) for th, z, r in (
        (-0.42, 3.655, 0.008), (-0.25, 3.61, 0.016), (0.02, 3.59, 0.019), (0.27, 3.62, 0.017), (0.42, 3.69, 0.01))], 7)
    piece(tube("Smile", [p.xyz for p in smile], [p.w for p in smile], sides=4), "ink")


def build_collar():
    """The hood's gathered base on the shoulders, with the drawstrings. It rides the chest, so the head turns in it."""
    rows = []
    for i in range(20):
        a = 2 * math.pi * i / 20
        c, s = math.cos(a), math.sin(a)
        dip = 0.07 * max(0.0, -s) ** 8  # lower at the front, where the strings come out
        wave = 0.012 * math.cos(5 * a)
        rows.append([(0.6 * c, 0.43 * s, 3.17 - dip + wave), (0.62 * c, 0.46 * s, 3.23 - dip + wave),
                     (0.55 * c, 0.42 * s, 3.33 - dip), (0.36 * c, 0.3 * s, 3.36 - dip)])
    piece(grid("Collar", rows, close_u=True), "hood", bone="Chest")
    for s in (-1, 1):
        x = s * 0.16
        string = [(x, -0.39, 3.26), (x * 1.04, -0.455, 3.2), (x * 1.05, -0.44, 3.12), (x * 1.05, -0.42, 3.07)]
        piece(tube("String", spline(string, 3), 0.027, sides=4), "string", bone="Chest")
        tip = Vector(string[-1])
        piece(tube("Tip", [tip + Vector((0, 0, 0.02)), tip - Vector((0, 0, 0.09))], 0.042, sides=4), "string", bone="Chest")


def build_belt(body):
    """A belt round the tee's waist with a plain buckle, as in the concept. Forge's own is hidden by the tee."""
    bm = bmesh.new()
    bm.from_mesh(body.data)
    dl = bm.verts.layers.deform.active
    torso = {g.index for g in body.vertex_groups if g.name in ("Chest", "Hips")}
    arms = [v for v in bm.verts if sum(w for gi, w in v[dl].items() if gi in torso) < 0.5]
    bmesh.ops.delete(bm, geom=arms, context="VERTS")
    tree = BVHTree.FromBMesh(bm)
    bm.free()
    inv = body.matrix_world.inverted()
    rows = []
    for i in range(18):
        a = 2 * math.pi * i / 18
        d = Vector((math.cos(a), math.sin(a), 0))
        reach = []
        for z in (BELT_Z - 0.06, BELT_Z, BELT_Z + 0.06):
            hit = tree.ray_cast(inv @ (d * 0.8 + Vector((0, 0, z))), (inv.to_3x3() @ -d).normalized(), 0.8)[0]
            reach.append((body.matrix_world @ hit).xy.length if hit else 0.0)
        assert max(reach) > 0, f"belt ray {i} missed the torso"
        r = max(reach) + 0.03  # room for the lightened torso, which bulges between the rays when he leans
        rows.append([d * rr + Vector((0, 0, z)) for rr, z in (
            (r - 0.05, BELT_Z - 0.07), (r + 0.025, BELT_Z - 0.065), (r + 0.025, BELT_Z + 0.065), (r - 0.05, BELT_Z + 0.07))])
    # Shirt tail: one clean curtain over the back, because the body's own hem there is ragged and shows the
    # trousers through a notch, which reads as a dark line in game.
    def reach(d, z):
        hit = tree.ray_cast(inv @ (d * 0.8 + Vector((0, 0, z))), (inv.to_3x3() @ -d).normalized(), 0.8)[0]
        return (body.matrix_world @ hit).xy.length if hit else 0.0

    top, tail = BELT_Z - 0.05, []
    for i in range(TAIL_COLS + 1):
        t = i / TAIL_COLS
        a = math.radians(15 + 150 * t)  # the back is +Y
        d = Vector((math.cos(a), math.sin(a), 0))
        low = top - 0.03 - TAIL_DROP * math.sin(math.pi * t) ** 0.6
        r = max(reach(d, low + (top - low) * k / 4) for k in range(5)) + 0.015
        assert r > 0.015, f"tail ray {i} missed the torso"
        tail.append([d * rr + Vector((0, 0, z)) for rr, z in ((r - 0.04, top), (r, top - 0.03), (r, low), (r - 0.04, low + 0.005))])
    piece(grid("Tail", tail), "tee", bone="Hips")
    front = min(p.y for row in rows for p in row)
    piece(grid("Belt", rows, close_u=True), "belt", bone="Hips")
    piece(rounded_box("Buckle", (0, front - 0.005, BELT_Z), (0.2, 0.06, 0.16), 0.015), "silver", bone="Hips", smooth=False)


def build_sparkle(centre):
    """Four-point star on the chest, where Forge's emblem was, a little proud of the tee."""
    bm = bmesh.new()
    pts = []
    for i in range(8):
        a = math.pi / 2 + i * math.pi / 4
        r = 0.2 if i % 2 == 0 else 0.078
        pts.append(bm.verts.new((r * math.cos(a), 0.0, r * math.sin(a))))
    face = bm.faces.new(pts)
    ext = bmesh.ops.extrude_face_region(bm, geom=[face])
    bmesh.ops.translate(bm, vec=(0, 0.04, 0), verts=[v for v in ext["geom"] if isinstance(v, bmesh.types.BMVert)])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    bmesh.ops.translate(bm, vec=centre + Vector((0, -0.045, -0.07)), verts=bm.verts)
    piece(mesh_from_bm("Sparkle", bm), "sparkle", bone="Chest", smooth=False)


def join_pieces(body):
    for ob, bone in PIECES:
        g = ob.vertex_groups.new(name=bone)
        g.add(list(range(len(ob.data.vertices))), 1.0, "REPLACE")
        if ob.data.materials:
            ob.data.materials.clear()
    bpy.ops.object.select_all(action="DESELECT")
    for ob, _ in PIECES:
        ob.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()


def make_material(body):
    img = bpy.data.images.new(NAME + "_Palette", 128, 128)
    px = [1.0] * (128 * 128 * 4)
    for name, (c, r) in CELLS.items():
        rgb = hex_rgb(PALETTE[name])
        for y in range(r * 16, r * 16 + 16):
            for x in range(c * 16, c * 16 + 16):
                px[(y * 128 + x) * 4:(y * 128 + x) * 4 + 3] = rgb
    img.pixels = px
    # A generated image loses its pixels on pack or export: save it and load it back as a real file.
    path = os.path.join(OUT, NAME + "_Palette.png")
    img.filepath_raw, img.file_format = path, "PNG"
    img.save()
    bpy.data.images.remove(img)
    img = bpy.data.images.load(path)
    img.colorspace_settings.name = "sRGB"
    img.pack()
    mat = bpy.data.materials.new(NAME)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes["Principled BSDF"]
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = img
    tex.interpolation = "Closest"
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.8
    body.data.materials.clear()
    body.data.materials.append(mat)


# ---------------------------------------------------------------- checks and renders
def checks(body, rig):
    me = body.data
    tris = sum(len(p.vertices) - 2 for p in me.polygons)
    bones = [b.name for b in rig.data.bones]
    # Groups of the dropped cape and plume bones stay on the mesh, so only weight on a live bone counts.
    live = {g.index for g in body.vertex_groups if g.name in bones}
    no_weight = sum(1 for v in me.vertices if not any(g.weight > 0 and g.group in live for g in v.groups))
    zmin = min((body.matrix_world @ v.co).z for v in me.vertices)
    report = {"tris": tris, "under_5000": tris <= 5000, "unweighted_verts": no_weight, "lowest_z": round(zmin, 3),
              "bones": bones}
    print("LR_REPORT", report)
    assert any(m.type == "ARMATURE" and m.object == rig for m in body.modifiers), "the body lost its skin"
    assert no_weight == 0, f"{no_weight} vertices have no bone"
    assert abs(zmin) < 0.02, f"feet at z {zmin}, not on the floor"
    assert tris <= TRI_TARGET, f"{tris} triangles"
    return report


def setup_render():
    sc = bpy.context.scene
    sc.render.engine = "BLENDER_EEVEE"
    sc.view_settings.view_transform = "Standard"  # true palette colours
    sc.render.resolution_x, sc.render.resolution_y = 600, 760
    sc.render.film_transparent = False
    sc.render.image_settings.file_format = "JPEG"
    sc.render.image_settings.quality = 92
    sc.world = bpy.data.worlds.new("bg")
    sc.world.use_nodes = True
    sc.world.node_tree.nodes["Background"].inputs[0].default_value = (0.5, 0.5, 0.57, 1)
    for energy, turn in ((1.5, (50, 0, 35)), (0.5, (60, 0, -60)), (0.9, (55, 0, 180))):
        sun = bpy.data.objects.new("Sun", bpy.data.lights.new("Sun", "SUN"))
        sun.data.energy, sun.data.angle = energy, 0.3
        sun.rotation_euler = [math.radians(t) for t in turn]
        sc.collection.objects.link(sun)
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    sc.collection.objects.link(cam)
    sc.camera = cam
    cam.data.type = "ORTHO"
    cam.data.ortho_scale = 5.4
    return cam


def shoot(cam, angle_deg, path, height=2.35, scale=5.4):
    a = math.radians(angle_deg)
    target = Vector((0, 0, height))
    cam.data.ortho_scale = scale
    cam.location = target + Vector((math.sin(a) * 12, -math.cos(a) * 12, 0.4))
    cam.rotation_euler = (target - cam.location).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def pose_stride(rig, on):
    turns = {"Thigh.L": -35, "Thigh.R": 35, "Shin.L": 45, "Shin.R": 10, "Upper arm.L": 40, "Upper arm.R": -40,
             "Forearm.L": -50, "Forearm.R": -20, "Chest": 8}
    for b in rig.pose.bones:
        b.rotation_mode = "XYZ"
        b.rotation_euler = (math.radians(turns.get(b.name, 0)) if on else 0.0, 0.0, 0.0)
    bpy.context.view_layer.update()


def main():
    os.makedirs(OUT, exist_ok=True)
    body, rig = load_body()
    sparkle_at = strip_and_recolour(body)
    lighten(body)
    drop_bones(rig)
    build_head()
    build_collar()
    build_belt(body)
    build_sparkle(sparkle_at)
    join_pieces(body)
    body.name = body.data.name = NAME
    make_material(body)
    report = checks(body, rig)

    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME + ".glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_animations=False, export_skins=True,
                              export_draco_mesh_compression_enable=False)

    cam = setup_render()
    for ang in (0, 35, 90, 180):
        shoot(cam, ang, os.path.join(OUT, f"view_{ang}.jpg"))
        shoot(cam, ang, os.path.join(OUT, f"head_{ang}.jpg"), height=3.85, scale=2.1)
    pose_stride(rig, True)
    for ang in (0, 90, 180):
        shoot(cam, ang, os.path.join(OUT, f"stride_{ang}.jpg"))
    pose_stride(rig, False)
    print("LR_DONE", report["tris"])


if __name__ == "__main__":
    main()
