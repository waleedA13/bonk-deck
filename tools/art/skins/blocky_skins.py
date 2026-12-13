"""Builds the blocky skins (Lil Rizzler, NPC 47, Grandma Sigma, Toast Malone, Gooberino) as skinned source models.

Run headless (Blender 5.x), from the repo root:
    blender -b --factory-startup --python-exit-code 1 --python tools/art/skins/blocky_skins.py -- <out dir> [Name ...]

For each skin it writes <out dir>/<Name>/<Name>_source.glb and review renders, one of them a mid-stride pose.
Feed each GLB to skinned_to_r15.py. Every piece is rigid on one bone (classic blocky joints), so nothing can
stretch. Bone names match the Sir Yapsalot source. 1 unit = 1 stud, Z up, faces -Y, .L is +X.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

ARGS = sys.argv[sys.argv.index("--") + 1:]
OUT = os.path.abspath(ARGS[0])
GRID = 4  # palette texture is 4 x 4 flat cells
TRI_TARGET = 5000

JOINTS = {"Hips": ((0, 0, 1.5), None), "Chest": ((0, 0, 1.9), "Hips"), "Head": ((0, 0, 2.9), "Chest")}
for s, sx in ((".L", 1), (".R", -1)):
    JOINTS["Upper arm" + s] = ((1.15 * sx, 0, 2.8), "Chest")
    JOINTS["Forearm" + s] = ((1.15 * sx, 0, 2.25), "Upper arm" + s)
    JOINTS["Hand" + s] = ((1.15 * sx, 0, 1.77), "Forearm" + s)
    JOINTS["Thigh" + s] = ((0.42 * sx, 0, 1.5), "Hips")
    JOINTS["Shin" + s] = ((0.42 * sx, 0, 1.0), "Thigh" + s)
    JOINTS["Foot" + s] = ((0.42 * sx, 0, 0.4), "Shin" + s)
SIDES = ((".L", 1), (".R", -1))


class Kit:
    """Collects pieces as (bmesh, bone, colour) and joins them into one skinned mesh."""

    def __init__(self, name, palette, head_scale=1.2):
        self.name, self.palette, self.pieces, self.head_scale = name, palette, [], head_scale
        assert len(palette) <= GRID * GRID, "too many colours for the palette texture"

    def _add(self, bm, bone, colour, c, rot):
        assert bone in JOINTS and colour in self.palette, (bone, colour)
        m = Matrix.Translation(c)
        if rot:
            m = m @ Matrix.Rotation(math.radians(rot[1]), 4, rot[0])
        bm.transform(m)
        if bone == "Head":  # big chibi head: everything on the head grows from the neck joint
            neck = Vector(JOINTS["Head"][0])
            bmesh.ops.scale(bm, vec=(self.head_scale,) * 3, space=Matrix.Translation(-neck), verts=bm.verts)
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

    def build(self):
        cells = list(self.palette)
        me = bpy.data.meshes.new(self.name)
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        whole = bmesh.new()
        uv = whole.loops.layers.uv.new("UVMap")
        dv = whole.verts.layers.deform.new()
        groups = {bone: ob.vertex_groups.new(name=bone) for bone in JOINTS}
        for bm, bone, colour in self.pieces:
            i = cells.index(colour)
            at = ((i % GRID + 0.5) / GRID, (i // GRID + 0.5) / GRID)
            new = {v: whole.verts.new(v.co) for v in bm.verts}
            for v in new.values():
                v[dv][groups[bone].index] = 1.0
            for f in bm.faces:
                face = whole.faces.new([new[v] for v in f.verts])
                face.smooth = True
                for loop in face.loops:
                    loop[uv].uv = at
            bm.free()
        whole.normal_update()
        whole.to_mesh(me)
        whole.free()
        return ob


def body(k, c, head_bevel=0.12, head=True):
    """The 15 R15 blocks. c maps head, chest, hips, upper_arm, forearm, hand, thigh, shin, foot to colours."""
    if head:
        k.box("Head", c["head"], (0, 0, 3.75), (1.7, 1.6, 1.6), head_bevel)
    k.box("Chest", c["chest"], (0, 0, 2.4), (1.7, 0.9, 1.0), 0.1)
    k.box("Hips", c["hips"], (0, 0, 1.7), (1.6, 0.86, 0.44), 0.08)
    for s, sx in SIDES:
        k.box("Upper arm" + s, c["upper_arm"], (1.15 * sx, 0, 2.55), (0.56, 0.6, 0.62), 0.1)
        k.box("Forearm" + s, c["forearm"], (1.15 * sx, 0, 2.0), (0.52, 0.56, 0.52), 0.1)
        k.box("Hand" + s, c["hand"], (1.15 * sx, 0, 1.55), (0.6, 0.62, 0.46), 0.14)
        k.box("Thigh" + s, c["thigh"], (0.42 * sx, 0, 1.25), (0.72, 0.76, 0.52), 0.08)
        k.box("Shin" + s, c["shin"], (0.42 * sx, 0, 0.7), (0.68, 0.72, 0.62), 0.08)
        k.box("Foot" + s, c["foot"], (0.42 * sx, -0.12, 0.2), (0.74, 1.02, 0.4), 0.12)


def shades(k, colour, y, z, half=0.4, lens=(0.72, 0.1, 0.42)):
    for sx in (1, -1):
        k.box("Head", colour, (half * sx, y, z), lens, 0.05)
        k.box("Head", colour, ((half + lens[0] / 2 + 0.08) * sx, y + 0.45, z + 0.1), (0.06, 0.95, 0.1), 0.02)
    k.box("Head", colour, (0, y, z + 0.1), (0.3, 0.08, 0.1), 0.02)


def lil_rizzler():
    k = Kit("LilRizzler", {"skin": "#E0A06A", "tee": "#1D1C21", "pants": "#2C2B33", "hair": "#6B3F22", "black": "#0E0E12",
                           "gold": "#F2B31C", "white": "#EFE9DD", "sole": "#C9A15A"})
    body(k, {"head": "skin", "chest": "tee", "hips": "pants", "upper_arm": "tee", "forearm": "skin", "hand": "skin",
             "thigh": "pants", "shin": "pants", "foot": "white"})
    k.box("Head", "hair", (0, 0.06, 4.48), (1.8, 1.7, 0.5), 0.14)          # hair cap
    k.box("Head", "hair", (0, 0.76, 3.95), (1.76, 0.3, 1.25), 0.12)        # back of the hair
    for i, x in enumerate((-0.62, -0.31, 0.0, 0.31, 0.62)):
        k.blob("Head", "hair", (x, -0.62, 4.72 + 0.06 * (i % 2)), (0.26, 0.42, 0.3), 8, ("X", -25))  # front spikes
    for x in (-0.5, 0.0, 0.5):
        k.blob("Head", "hair", (x, 0.1, 4.82), (0.34, 0.5, 0.24), 8)       # top tufts
    shades(k, "black", -0.84, 3.95)
    k.box("Head", "white", (0, -0.81, 3.33), (0.62, 0.06, 0.17), 0.03)     # grin
    for sx in (1, -1):
        k.box("Chest", "gold", (0.22 * sx, -0.47, 2.63), (0.09, 0.06, 0.62), 0.02, ("Y", -38 * sx))  # chain
        k.box("Foot" + (".L" if sx > 0 else ".R"), "gold", (0.42 * sx, -0.5, 0.25), (0.76, 0.3, 0.32), 0.08)
        k.box("Foot" + (".L" if sx > 0 else ".R"), "sole", (0.42 * sx, -0.12, 0.05), (0.78, 1.06, 0.1), 0.03)
    k.box("Chest", "gold", (0, -0.48, 2.3), (0.2, 0.07, 0.2), 0.04)        # pendant
    return k


def npc_47():
    k = Kit("NPC47", {"head": "#DAD7E8", "hoodie": "#2F2C3A", "dark": "#1B1A22", "cuff": "#3A3745", "print": "#B9B6CC",
                      "pants": "#1E1D25", "white": "#E9E6F0"})
    body(k, {"head": "head", "chest": "hoodie", "hips": "hoodie", "upper_arm": "hoodie", "forearm": "hoodie",
             "hand": "head", "thigh": "pants", "shin": "pants", "foot": "white"}, head_bevel=0.3)
    k.box("Head", "dark", (0, 0.02, 4.42), (1.76, 1.66, 0.62), 0.28)       # beanie
    k.box("Head", "cuff", (0, 0.02, 4.16), (1.82, 1.72, 0.3), 0.1)         # beanie cuff
    for sx in (1, -1):
        k.box("Head", "dark", (0.3 * sx, -0.81, 3.62), (0.22, 0.06, 0.46), 0.09)  # eyes
    k.blob("Chest", "hoodie", (0, 0.42, 2.92), (0.72, 0.42, 0.3), 10)      # hood
    k.box("Chest", "cuff", (0, -0.46, 2.08), (0.95, 0.03, 0.34), 0.02)     # pocket
    # "47" in blocks: the 4 on the screen left (-X), the 7 on the right
    k.box("Chest", "print", (-0.2, -0.47, 2.6), (0.07, 0.05, 0.42), 0.01)
    k.box("Chest", "print", (-0.44, -0.47, 2.68), (0.07, 0.05, 0.26), 0.01)
    k.box("Chest", "print", (-0.32, -0.47, 2.56), (0.32, 0.05, 0.07), 0.01)
    k.box("Chest", "print", (0.3, -0.47, 2.78), (0.34, 0.05, 0.07), 0.01)
    k.box("Chest", "print", (0.34, -0.47, 2.58), (0.07, 0.05, 0.42), 0.01, ("Y", 18))
    return k


def grandma_sigma():
    k = Kit("GrandmaSigma", {"skin": "#E0B08E", "hair": "#BDBAC6", "suit": "#6A2FB8", "trim": "#F2EEF8", "frame": "#2A2433",
                             "lens": "#DCE4F2", "pink": "#F08DB8", "mouth": "#B9566A", "suit_dark": "#55239A"})
    body(k, {"head": "skin", "chest": "suit", "hips": "suit", "upper_arm": "suit", "forearm": "suit", "hand": "skin",
             "thigh": "suit", "shin": "suit", "foot": "pink"})
    k.box("Head", "hair", (0, 0.1, 4.42), (1.8, 1.62, 0.55), 0.2)          # hair cap
    k.box("Head", "hair", (0, 0.76, 3.9), (1.76, 0.3, 1.3), 0.12)          # back of the hair
    k.blob("Head", "hair", (0, 0.45, 4.78), (0.42, 0.42, 0.38), 12)        # bun, set back so she is not too tall
    for sx in (1, -1):
        s = ".L" if sx > 0 else ".R"
        k.blob("Head", "frame", (0.4 * sx, -0.8, 3.8), (0.34, 0.05, 0.34), 14)              # glasses rim
        k.blob("Head", "lens", (0.4 * sx, -0.83, 3.8), (0.27, 0.05, 0.27), 14)              # lens
        k.blob("Head", "frame", (0.4 * sx, -0.87, 3.78), (0.07, 0.03, 0.09), 8)             # eye
        k.box("Head", "frame", (0.86 * sx, -0.35, 3.85), (0.05, 0.9, 0.07), 0.02)           # temple
        k.box("Upper arm" + s, "trim", (1.44 * sx, 0, 2.55), (0.04, 0.2, 0.6), 0.01)        # sleeve stripe
        k.box("Forearm" + s, "trim", (1.42 * sx, 0, 2.0), (0.04, 0.2, 0.5), 0.01)
        k.box("Thigh" + s, "trim", (0.79 * sx, 0, 1.25), (0.04, 0.2, 0.5), 0.01)            # leg stripe
        k.box("Shin" + s, "trim", (0.77 * sx, 0, 0.7), (0.04, 0.2, 0.6), 0.01)
        k.box("Forearm" + s, "suit_dark", (1.15 * sx, 0, 1.79), (0.56, 0.6, 0.1), 0.03)     # cuff
        k.blob("Foot" + s, "pink", (0.42 * sx, -0.4, 0.3), (0.4, 0.34, 0.26), 10)           # fluffy slipper front
    k.box("Head", "frame", (0, -0.82, 3.82), (0.16, 0.05, 0.06), 0.02)     # glasses bridge
    k.box("Head", "mouth", (0, -0.81, 3.32), (0.34, 0.05, 0.08), 0.03)     # small smile
    k.box("Chest", "trim", (0, -0.46, 2.4), (0.07, 0.04, 0.98), 0.01)      # zip
    k.box("Chest", "suit_dark", (0, -0.1, 2.9), (1.1, 0.8, 0.14), 0.05)    # collar
    k.box("Hips", "suit_dark", (0, 0, 1.9), (1.72, 0.92, 0.1), 0.03)       # jacket hem
    return k


def toast_malone():
    k = Kit("ToastMalone", {"crust": "#9A5B2C", "crumb": "#F0CE93", "jacket": "#1B1A20", "gold": "#E8B33A", "black": "#0E0E12",
                            "pants": "#24232B", "red": "#C7372F", "white": "#EFE9DD", "mouth": "#5A2E1A"})
    body(k, {"head": "crumb", "chest": "jacket", "hips": "pants", "upper_arm": "jacket", "forearm": "jacket",
             "hand": "crumb", "thigh": "pants", "shin": "pants", "foot": "red"}, head=False)
    k.box("Head", "crust", (0, 0, 3.7), (1.6, 0.72, 1.5), 0.16)            # the slice
    for sx in (1, -1):
        s = ".L" if sx > 0 else ".R"
        k.blob("Head", "crust", (0.42 * sx, 0, 4.42), (0.52, 0.36, 0.34), 12)               # top of the loaf
        k.blob("Head", "crumb", (0.42 * sx, 0, 4.4), (0.42, 0.4, 0.26), 10)
        k.box("Forearm" + s, "gold", (1.15 * sx, 0, 1.8), (0.56, 0.6, 0.1), 0.03)           # cuff
        k.box("Chest", "gold", (0.16 * sx, -0.46, 2.55), (0.07, 0.04, 0.62), 0.01, ("Y", -14 * sx))  # lapel
        k.box("Foot" + s, "white", (0.42 * sx, -0.5, 0.22), (0.76, 0.3, 0.3), 0.08)         # toe cap
        k.box("Foot" + s, "white", (0.42 * sx, -0.12, 0.05), (0.78, 1.06, 0.1), 0.03)       # sole
    k.box("Head", "crumb", (0, -0.34, 3.7), (1.32, 0.08, 1.22), 0.12)      # front of the slice
    k.box("Head", "crumb", (0, 0.34, 3.7), (1.32, 0.08, 1.22), 0.12)       # back
    shades(k, "black", -0.42, 3.9, half=0.36, lens=(0.6, 0.08, 0.36))
    k.box("Head", "mouth", (0, -0.39, 3.36), (0.46, 0.05, 0.12), 0.04)     # grin
    k.box("Hips", "gold", (0, 0, 1.9), (1.72, 0.92, 0.08), 0.03)           # jacket hem
    return k


def gooberino():
    # One bell of goo: the body blobs overlap in one colour so they read as a single shape.
    k = Kit("Gooberino", {"goo": "#6C2BE0", "deep": "#4E1DB4", "shine": "#9D6CFF", "eye": "#190D38"}, head_scale=1.0)
    k.blob("Head", "goo", (0, 0, 3.45), (1.02, 0.98, 1.2), 16)             # dome
    k.blob("Head", "goo", (0, 0, 4.66), (0.17, 0.17, 0.24), 8)             # drip on top
    k.blob("Head", "shine", (-0.45, -0.66, 3.95), (0.2, 0.1, 0.3), 8)      # highlight
    k.blob("Chest", "goo", (0, 0, 2.45), (1.16, 1.08, 1.0), 16)            # bell
    k.blob("Hips", "goo", (0, 0, 1.6), (1.34, 1.22, 0.78), 16)             # skirt
    for sx in (1, -1):
        s = ".L" if sx > 0 else ".R"
        k.blob("Head", "eye", (0.34 * sx, -0.9, 3.6), (0.14, 0.08, 0.27), 10)               # eyes
        k.blob("Upper arm" + s, "goo", (1.12 * sx, 0, 2.5), (0.3, 0.3, 0.4), 10)            # stubby arm
        k.blob("Forearm" + s, "goo", (1.3 * sx, 0, 2.08), (0.27, 0.27, 0.34), 10)
        k.blob("Hand" + s, "goo", (1.36 * sx, 0, 1.7), (0.28, 0.28, 0.28), 10)
        k.blob("Thigh" + s, "goo", (0.42 * sx, 0, 1.25), (0.5, 0.5, 0.36), 10)
        k.blob("Shin" + s, "deep", (0.46 * sx, 0, 0.72), (0.5, 0.5, 0.42), 10)
        k.blob("Foot" + s, "deep", (0.55 * sx, -0.08, 0.18), (0.72, 0.82, 0.18), 12)        # puddle foot
    k.box("Head", "eye", (0, -0.95, 3.2), (0.42, 0.06, 0.09), 0.04)        # smile
    return k


SKINS = {k.__name__: k for k in (lil_rizzler, npc_47, grandma_sigma, toast_malone, gooberino)}


def palette_material(kit, out):
    px = 16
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


def rig_for(ob):
    rig = bpy.data.objects.new("Armature", bpy.data.armatures.new("Armature"))
    bpy.context.scene.collection.objects.link(rig)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (pos, parent) in JOINTS.items():  # dict order puts parents first
        b = rig.data.edit_bones.new(name)
        b.head, b.tail = pos, (pos[0], pos[1], pos[2] - 0.3 if name not in ("Hips", "Chest", "Head") else pos[2] + 0.3)
        b.parent = rig.data.edit_bones[parent] if parent else None
    bpy.ops.object.mode_set(mode="OBJECT")
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig
    return rig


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
    cam.data.type, cam.data.ortho_scale = "ORTHO", 6.0

    def shot(view, angle):
        a = math.radians(angle)
        cam.location = (12 * math.sin(a), -12 * math.cos(a), 2.6)
        cam.rotation_euler = (math.radians(90), 0, a)
        scene.render.filepath = os.path.join(out, f"{name}_{view}.png")
        bpy.ops.render.render(write_still=True)

    for view, angle in (("front", 0), ("three_quarter", 35), ("back", 180)):
        shot(view, angle)
    # One mid-stride pose: with rigid pieces nothing stretches, but gaps at the joints would show here.
    for bone, deg in (("Upper arm.L", -50), ("Upper arm.R", 50), ("Forearm.L", -40), ("Thigh.L", 45), ("Thigh.R", -45),
                      ("Shin.R", 40)):
        pb = rig.pose.bones[bone]
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (math.radians(deg), 0, 0)
    shot("pose", 60)


def build(make):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    kit = make()
    out = os.path.join(OUT, kit.name)
    os.makedirs(out, exist_ok=True)
    ob = kit.build()
    ob.data.materials.append(palette_material(kit, out))
    bpy.context.view_layer.objects.active = ob
    ob.select_set(True)
    normals = ob.modifiers.new("Normals", "WEIGHTED_NORMAL")  # flat faces stay flat, bevels stay soft
    normals.keep_sharp = False
    bpy.ops.object.modifier_apply(modifier=normals.name)
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    lo = min(v.co.z for v in ob.data.vertices)
    hi = max(v.co.z for v in ob.data.vertices)
    wide = max(abs(v.co.x) for v in ob.data.vertices) * 2
    assert tris <= TRI_TARGET, f"{kit.name}: {tris} triangles is over the {TRI_TARGET} target"
    assert abs(lo) < 0.05, f"{kit.name}: feet are at z={lo:.3f}, not on the floor"
    assert all(len(v.groups) == 1 for v in ob.data.vertices), f"{kit.name}: a vertex is not on exactly one bone"
    used = {ob.vertex_groups[v.groups[0].group].name for v in ob.data.vertices}
    assert used == set(JOINTS), f"{kit.name}: bones without geometry: {sorted(set(JOINTS) - used)}"
    rig = rig_for(ob)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    rig.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(out, kit.name + "_source.glb"), export_format="GLB",
                              use_selection=True, export_yup=True, export_animations=False)
    render(kit.name, rig, out)
    print(f"SKIN {kit.name} tris {tris} height {hi - lo:.2f} width {wide:.2f}")


for wanted in ARGS[1:] or list(SKINS):
    build(SKINS[wanted])
