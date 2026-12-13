"""Builds five skins (Lil Rizzler, NPC 47, Grandma Sigma, Toast Malone, Gooberino) on Sir Yapsalot's body.

Run headless (Blender 5.x), from the repo root:
    blender -b --factory-startup --python-exit-code 1 --python tools/art/skins/blocky_skins.py -- tools/art/skins/source/Sir_Yapsalot.glb <out dir> [key ...]   (keys: lil_rizzler npc_47 grandma_sigma toast_malone gooberino)

Each skin is the Sir Yapsalot source model with the helmet, plume, cape and emblem removed, the rest recoloured,
and a new head and chest details added. The body keeps his skeleton and skin weights, so it moves exactly like
him. Writes <out dir>/<Name>/<Name>_source.glb and review renders; feed each GLB to skinned_to_r15.py.
1 unit = 1 stud, Z up, faces -Y, .L is +X.
"""
import math
import os
import sys
from collections import Counter, defaultdict

import bmesh
import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = os.path.abspath(ARGS[0]), os.path.abspath(ARGS[1])
GRID = 8  # palette texture is 8 x 8 flat cells
TRI_CEILING = 20000  # Roblox per-mesh limit; skinned_to_r15.py reduces to the character ceiling
DROP_BONES = {"Head", "Plume", "Cape", "Cape hem"}
DROP_COLOURS = {"#A6092C", "#C91433"}  # the cape collar sits on the chest bone
NECK = Vector((0, 0, 2.9))  # head pieces are authored around this neck point, then scaled and lifted onto the body
HEAD_SCALE, HEAD_LIFT = 0.85, 0.45


def shade(hexc, f):
    return "#" + "".join(f"{min(255, round(int(hexc[i:i + 2], 16) * f)):02X}" for i in (1, 3, 5))


def roles(top, sleeve, pants, hand, cuff, shoe, sole, trim):
    return {"top": top, "top_dark": shade(top, 0.7), "sleeve": sleeve, "sleeve_shade": shade(sleeve, 0.85),
            "pants": pants, "pants_dark": shade(pants, 0.75), "hand": hand, "hand_trim": shade(hand, 0.8),
            "cuff": cuff, "cuff_trim": trim, "cuff_dark": shade(cuff, 0.7), "shoe": shoe,
            "shoe_dark": shade(shoe, 0.75), "sole": sole, "shoe_trim": trim, "buckle": trim}


def role_of(bone, hexc):
    """Which part of the outfit one piece of Sir Yapsalot is, from its bone and its original colour."""
    arm = bone == "Forearm"
    if bone == "Hips" and hexc in ("#D9CBD0", "#B5A8B7"):
        return "top_dark"  # the shirt tail under the tunic: bare-arm skins would show it as a bare belly
    return {"#292531": "top", "#191621": "top_dark", "#16131D": "top_dark" if bone == "Chest" else "shoe_dark",
            "#D9CBD0": "sleeve", "#B5A8B7": "sleeve_shade", "#76102F": "pants", "#551128": "pants_dark",
            "#E39B31": "hand", "#AE5F1B": "hand_trim", "#EDAC40": "hand_trim",
            "#A76222": "cuff" if arm else "shoe_trim", "#F1AD3D": "cuff_trim" if arm else "shoe_trim",
            "#201C28": "cuff_dark" if arm else "shoe_dark", "#F7AD25": "shoe_trim", "#302939": "shoe",
            "#3C3545": "shoe", "#393543": "shoe_dark", "#45414F": "shoe_dark", "#514856": "sole",
            "#F7EDE6": "buckle"}[hexc]


class Kit:
    """Collects the new pieces as (bmesh, bone, colour); each is rigid on one bone."""

    def __init__(self, name, palette):
        self.name, self.palette, self.pieces = name, palette, []
        assert len(palette) <= GRID * GRID, "too many colours for the palette texture"

    def cell(self, colour):
        i = list(self.palette).index(colour)
        return ((i % GRID + 0.5) / GRID, (i // GRID + 0.5) / GRID)

    def _add(self, bm, bone, colour, c, rot):
        assert colour in self.palette, colour
        m = Matrix.Translation(c)
        if rot:
            m = m @ Matrix.Rotation(math.radians(rot[1]), 4, rot[0])
        bm.transform(m)
        if bone == "Head":
            bmesh.ops.scale(bm, vec=(HEAD_SCALE,) * 3, space=Matrix.Translation(-NECK), verts=bm.verts)
            bmesh.ops.translate(bm, vec=(0, 0, HEAD_LIFT), verts=bm.verts)
        self.pieces.append((bm, bone, colour))

    def box(self, bone, colour, c, size, bevel=0.08, rot=None):
        bm = bmesh.new()
        bmesh.ops.create_cube(bm, size=1.0)
        bmesh.ops.scale(bm, vec=size, verts=bm.verts)
        b = min(bevel, min(size) * 0.45)
        if b > 0.005:
            bmesh.ops.bevel(bm, geom=bm.edges[:], offset=b, segments=2, affect="EDGES", profile=0.5)
        self._add(bm, bone, colour, c, rot)

    def blob(self, bone, colour, c, r, seg=12, rot=None):
        bm = bmesh.new()
        bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=max(4, seg // 2), radius=1.0)
        bmesh.ops.scale(bm, vec=r, verts=bm.verts)
        self._add(bm, bone, colour, c, rot)

    def build(self, uv_name):
        me = bpy.data.meshes.new(self.name + "_extras")
        ob = bpy.data.objects.new(self.name + "_extras", me)
        bpy.context.scene.collection.objects.link(ob)
        whole = bmesh.new()
        uv = whole.loops.layers.uv.new(uv_name)
        dv = whole.verts.layers.deform.new()
        groups = {}
        for bm, bone, colour in self.pieces:
            if bone not in groups:
                groups[bone] = ob.vertex_groups.new(name=bone)
            new = {v: whole.verts.new(v.co) for v in bm.verts}
            for v in new.values():
                v[dv][groups[bone].index] = 1.0
            for f in bm.faces:
                face = whole.faces.new([new[v] for v in f.verts])
                face.smooth = True
                for loop in face.loops:
                    loop[uv].uv = self.cell(colour)
            bm.free()
        whole.normal_update()
        whole.to_mesh(me)
        whole.free()
        return ob


def shades(k, colour, y, z, half=0.4, lens=(0.72, 0.1, 0.42), arm=0.95):
    for sx in (1, -1):
        k.box("Head", colour, (half * sx, y, z), lens, 0.05)
        k.box("Head", colour, ((half + lens[0] / 2 + 0.08) * sx, y + arm / 2 - 0.025, z + 0.1), (0.06, arm, 0.1), 0.02)
    k.box("Head", colour, (0, y, z + 0.1), (0.3, 0.08, 0.1), 0.02)


def lil_rizzler():
    skin = "#E0A06A"
    k = Kit("LilRizzler", {**roles(top="#1D1C21", sleeve=skin, pants="#2C2B33", hand=skin, cuff=skin, shoe="#EFE9DD",
                                   sole="#C9A15A", trim="#F2B31C"),
                           "skin": skin, "hair": "#6B3F22", "black": "#0E0E12", "gold": "#F2B31C", "white": "#EFE9DD"})
    k.box("Head", "skin", (0, 0, 3.75), (1.7, 1.6, 1.6), 0.16)
    k.box("Head", "hair", (0, 0.06, 4.48), (1.8, 1.7, 0.5), 0.14)          # hair cap
    k.box("Head", "hair", (0, 0.76, 3.95), (1.76, 0.3, 1.25), 0.12)        # back of the hair
    for i, x in enumerate((-0.62, -0.31, 0.0, 0.31, 0.62)):
        k.blob("Head", "hair", (x, -0.62, 4.72 + 0.06 * (i % 2)), (0.26, 0.42, 0.3), 8, ("X", -25))  # front spikes
    for x in (-0.5, 0.0, 0.5):
        k.blob("Head", "hair", (x, 0.1, 4.82), (0.34, 0.5, 0.24), 8)       # top tufts
    shades(k, "black", -0.84, 3.95)
    k.box("Head", "white", (0, -0.81, 3.33), (0.62, 0.06, 0.17), 0.03)     # grin
    for sx in (1, -1):
        k.box("Chest", "gold", (0.13 * sx, -0.36, 3.0), (0.06, 0.05, 0.42), 0.02, ("Y", -32 * sx))  # chain
    k.box("Chest", "gold", (0, -0.37, 2.78), (0.15, 0.06, 0.15), 0.03)     # pendant
    return k


def npc_47():
    hoodie = "#2F2C3A"
    k = Kit("NPC47", {**roles(top=hoodie, sleeve=hoodie, pants="#1E1D25", hand="#DAD7E8", cuff="#3A3745", shoe="#E9E6F0",
                              sole="#B9B6CC", trim="#B9B6CC"),
                      "head": "#DAD7E8", "hoodie": hoodie, "dark": "#1B1A22", "cuff2": "#3A3745", "print": "#B9B6CC"})
    k.box("Head", "head", (0, 0, 3.75), (1.7, 1.6, 1.6), 0.3)
    k.box("Head", "dark", (0, 0.02, 4.42), (1.76, 1.66, 0.62), 0.28)       # beanie
    k.box("Head", "cuff2", (0, 0.02, 4.16), (1.82, 1.72, 0.3), 0.1)        # beanie cuff
    for sx in (1, -1):
        k.box("Head", "dark", (0.3 * sx, -0.81, 3.62), (0.22, 0.06, 0.46), 0.09)  # eyes
    k.blob("Chest", "hoodie", (0, 0.3, 3.2), (0.5, 0.3, 0.24), 10)         # hood
    k.box("Chest", "cuff2", (0, -0.35, 2.42), (0.7, 0.03, 0.24), 0.02)     # pocket
    # "47" in blocks: the 4 on the screen left (-X), the 7 on the right
    k.box("Chest", "print", (-0.13, -0.36, 2.88), (0.05, 0.04, 0.32), 0.01)
    k.box("Chest", "print", (-0.31, -0.36, 2.94), (0.05, 0.04, 0.2), 0.01)
    k.box("Chest", "print", (-0.22, -0.36, 2.85), (0.24, 0.04, 0.05), 0.01)
    k.box("Chest", "print", (0.2, -0.36, 3.02), (0.26, 0.04, 0.05), 0.01)
    k.box("Chest", "print", (0.23, -0.36, 2.87), (0.05, 0.04, 0.32), 0.01, ("Y", 18))
    return k


def grandma_sigma():
    suit = "#6A2FB8"
    k = Kit("GrandmaSigma", {**roles(top=suit, sleeve=suit, pants=suit, hand="#E0B08E", cuff="#F2EEF8", shoe="#F08DB8",
                                     sole="#F2EEF8", trim="#F2EEF8"),
                             "skin": "#E0B08E", "hair": "#BDBAC6", "trim": "#F2EEF8", "frame": "#2A2433",
                             "lens": "#DCE4F2", "mouth": "#B9566A"})
    k.box("Head", "skin", (0, 0, 3.75), (1.7, 1.6, 1.6), 0.16)
    k.box("Head", "hair", (0, 0.1, 4.42), (1.8, 1.62, 0.55), 0.2)          # hair cap
    k.box("Head", "hair", (0, 0.76, 3.9), (1.76, 0.3, 1.3), 0.12)          # back of the hair
    k.blob("Head", "hair", (0, 0.45, 4.78), (0.42, 0.42, 0.38), 12)        # bun
    for sx in (1, -1):
        k.blob("Head", "frame", (0.4 * sx, -0.8, 3.8), (0.34, 0.05, 0.34), 14)              # glasses rim
        k.blob("Head", "lens", (0.4 * sx, -0.83, 3.8), (0.27, 0.05, 0.27), 14)              # lens
        k.blob("Head", "frame", (0.4 * sx, -0.87, 3.78), (0.07, 0.03, 0.09), 8)             # eye
        k.box("Head", "frame", (0.86 * sx, -0.35, 3.85), (0.05, 0.9, 0.07), 0.02)           # temple
    k.box("Head", "frame", (0, -0.82, 3.82), (0.16, 0.05, 0.06), 0.02)     # glasses bridge
    k.box("Head", "mouth", (0, -0.81, 3.32), (0.34, 0.05, 0.08), 0.03)     # small smile
    k.box("Chest", "trim", (0, -0.35, 2.72), (0.05, 0.04, 1.0), 0.01)      # zip
    return k


def toast_malone():
    jacket = "#1B1A20"
    k = Kit("ToastMalone", {**roles(top=jacket, sleeve=jacket, pants="#24232B", hand="#F0CE93", cuff="#E8B33A",
                                    shoe="#C7372F", sole="#EFE9DD", trim="#E8B33A"),
                            "crust": "#9A5B2C", "crumb": "#F0CE93", "gold": "#E8B33A", "black": "#0E0E12",
                            "mouth": "#5A2E1A"})
    k.box("Head", "crust", (0, 0, 3.7), (1.6, 0.72, 1.5), 0.16)            # the slice
    for sx in (1, -1):
        k.blob("Head", "crust", (0.42 * sx, 0, 4.42), (0.52, 0.36, 0.34), 12)               # top of the loaf
        k.blob("Head", "crumb", (0.42 * sx, 0, 4.4), (0.42, 0.4, 0.26), 10)
        k.box("Chest", "gold", (0.14 * sx, -0.35, 2.9), (0.05, 0.04, 0.5), 0.01, ("Y", -14 * sx))  # lapel
    k.box("Head", "crumb", (0, -0.34, 3.7), (1.32, 0.08, 1.22), 0.12)      # front of the slice
    k.box("Head", "crumb", (0, 0.34, 3.7), (1.32, 0.08, 1.22), 0.12)       # back
    shades(k, "black", -0.42, 3.9, half=0.36, lens=(0.6, 0.08, 0.36), arm=0.6)  # the slice is thin: full arms poke out the back
    k.box("Head", "mouth", (0, -0.39, 3.36), (0.46, 0.05, 0.12), 0.04)     # grin
    return k


def gooberino():
    goo, deep = "#6C2BE0", "#4E1DB4"
    k = Kit("Gooberino", {**roles(top=goo, sleeve=goo, pants=deep, hand=goo, cuff=goo, shoe=deep, sole=deep, trim="#9D6CFF"),
                          "goo": goo, "shine": "#9D6CFF", "eye": "#190D38"})
    k.blob("Head", "goo", (0, 0, 3.7), (1.0, 0.96, 1.0), 16)               # dome
    k.blob("Head", "goo", (0, 0, 4.72), (0.17, 0.17, 0.24), 8)             # drip on top
    k.blob("Head", "shine", (-0.45, -0.62, 4.15), (0.2, 0.1, 0.3), 8)      # highlight
    for sx in (1, -1):
        k.blob("Head", "eye", (0.34 * sx, -0.88, 3.8), (0.14, 0.08, 0.27), 10)  # eyes
    k.box("Head", "eye", (0, -0.93, 3.4), (0.42, 0.06, 0.09), 0.04)        # smile
    return k


SKINS = {k.__name__: k for k in (lil_rizzler, npc_47, grandma_sigma, toast_malone, gooberino)}


def palette_material(kit, out):
    px = 8
    img = bpy.data.images.new(kit.name + "_Colors", GRID * px, GRID * px)
    buf = [0.0, 0.0, 0.0, 1.0] * (GRID * px) ** 2
    for i, hexc in enumerate(kit.palette.values()):
        h = hexc.lstrip("#")
        rgb = [int(h[n:n + 2], 16) / 255 for n in (0, 2, 4)]
        for y in range((i // GRID) * px, (i // GRID + 1) * px):
            for x in range((i % GRID) * px, (i % GRID + 1) * px):
                buf[(y * GRID * px + x) * 4:(y * GRID * px + x) * 4 + 3] = rgb
    img.pixels = buf
    img.filepath_raw = os.path.join(out, kit.name + "_Colors.png")
    img.file_format = "PNG"
    img.save()
    mat = bpy.data.materials.new(kit.name)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image, tex.interpolation = img, "Closest"
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.9
    return mat


def redress(ob, kit):
    """Drops the knight's own pieces from the body and moves every other piece to its new colour."""
    img = next(i for i in bpy.data.images if i.name.endswith("_Colors"))  # the source palette; ours is made later
    w, h = img.size
    px = list(img.pixels)
    bm = bmesh.new()
    bm.from_mesh(ob.data)
    uv = bm.loops.layers.uv.active
    dv = bm.verts.layers.deform.active
    names = {g.index: g.name for g in ob.vertex_groups}
    # The file keeps hard edges as doubled vertices, so pieces are found by position, not by shared vertices.
    at = defaultdict(list)
    for v in bm.verts:
        at[tuple(round(c, 4) for c in v.co)].append(v)
    seen, drop = set(), []
    for start in bm.faces:
        if start in seen:
            continue
        seen.add(start)
        stack, piece = [start], []
        while stack:
            f = stack.pop()
            piece.append(f)
            for v in f.verts:
                for twin in at[tuple(round(c, 4) for c in v.co)]:
                    for g in twin.link_faces:
                        if g not in seen:
                            seen.add(g)
                            stack.append(g)
        verts = {v for f in piece for v in f.verts}
        weight = Counter()
        for v in verts:
            for g, wt in v[dv].items():
                weight[names[g]] += wt
        bone = weight.most_common(1)[0][0]
        u = piece[0].loops[0][uv].uv
        p = (min(h - 1, int(u.y % 1 * h)) * w + min(w - 1, int(u.x % 1 * w))) * 4
        hexc = "#%02X%02X%02X" % tuple(round(c * 255) for c in px[p:p + 3])
        emblem = bone == "Chest" and max(v.co.y for v in verts) < -0.2 and min(v.co.z for v in verts) > 2.5
        if bone in DROP_BONES or hexc in DROP_COLOURS or emblem:
            drop += piece
            continue
        cell = kit.cell(role_of(bone.replace(".L", "").replace(".R", ""), hexc))
        for f in piece:
            for loop in f.loops:
                loop[uv].uv = cell
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    bm.to_mesh(ob.data)
    bm.free()


def swing(rig, bone, deg):
    """Turns a pose bone about the X axis through its joint."""
    pb = rig.pose.bones[bone]
    pivot = Matrix.Translation(pb.matrix.translation)
    pb.matrix = pivot @ Matrix.Rotation(math.radians(deg), 4, "X") @ pivot.inverted() @ pb.matrix
    bpy.context.view_layer.update()


def render(name, rig, out):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.display.shading.show_specular_highlight = False
    scene.render.resolution_x = scene.render.resolution_y = 640
    scene.render.film_transparent = True
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type, cam.data.ortho_scale = "ORTHO", 6.2

    def shot(view, angle):
        a = math.radians(angle)
        cam.location = (12 * math.sin(a), -12 * math.cos(a), 2.7)
        cam.rotation_euler = (math.radians(90), 0, a)
        scene.render.filepath = os.path.join(out, f"{name}_{view}.png")
        bpy.ops.render.render(write_still=True)

    for view, angle in (("front", 0), ("three_quarter", 35), ("back", 180)):
        shot(view, angle)
    for bone, deg in (("Upper arm.L", -50), ("Upper arm.R", 50), ("Forearm.L", -40), ("Thigh.L", 45), ("Thigh.R", -45),
                      ("Shin.R", 40)):  # mid-stride, parents before children
        swing(rig, bone, deg)
    shot("pose", 60)


def build(make):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    rig = next(o for o in bpy.data.objects if o.type == "ARMATURE")
    ob = next(o for o in bpy.data.objects if o.type == "MESH" and o.find_armature() == rig)
    for other in [o for o in bpy.data.objects if o not in (rig, ob)]:
        bpy.data.objects.remove(other)
    assert all(abs(a - b) < 1e-4 for ra, rb in zip(ob.matrix_world, Matrix.Identity(4)) for a, b in zip(ra, rb)), \
        "the source mesh is moved or scaled"
    kit = make()
    out = os.path.join(OUT, kit.name)
    os.makedirs(out, exist_ok=True)
    redress(ob, kit)
    mat = palette_material(kit, out)
    ob.data.materials.clear()
    ob.data.materials.append(mat)

    extras = kit.build(ob.data.uv_layers.active.name)
    extras.data.materials.append(mat)
    bpy.context.view_layer.objects.active = extras
    extras.select_set(True)
    normals = extras.modifiers.new("Normals", "WEIGHTED_NORMAL")  # flat faces stay flat, bevels stay soft
    normals.keep_sharp = False
    bpy.ops.object.modifier_apply(modifier=normals.name)
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob
    bpy.ops.object.join()

    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name in DROP_BONES - {"Head"}:
        rig.data.edit_bones.remove(rig.data.edit_bones[name])
    bpy.ops.object.mode_set(mode="OBJECT")
    for name in DROP_BONES - {"Head"}:
        ob.vertex_groups.remove(ob.vertex_groups[name])

    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    lo = min(v.co.z for v in ob.data.vertices)
    hi = max(v.co.z for v in ob.data.vertices)
    wide = max(abs(v.co.x) for v in ob.data.vertices) * 2
    assert tris <= TRI_CEILING, f"{kit.name}: {tris} triangles is over {TRI_CEILING}"
    assert abs(lo) < 0.06, f"{kit.name}: feet are at z={lo:.3f}, not on the floor"
    assert all(sum(g.weight for g in v.groups) > 0.99 for v in ob.data.vertices), f"{kit.name}: a vertex has no bone"
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    rig.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, kit.name + "_source.glb"), export_format="GLB",
                              use_selection=True, export_yup=True, export_animations=False)
    render(kit.name, rig, out)
    print(f"SKIN {kit.name} tris {tris} height {hi - lo:.2f} width {wide:.2f}")


for wanted in ARGS[2:] or list(SKINS):
    assert wanted in SKINS, f"unknown skin {wanted!r}, use one of: {' '.join(SKINS)}"
    build(SKINS[wanted])
