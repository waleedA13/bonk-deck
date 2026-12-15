"""Builds Capy Bara-Ba, a round capybara in sunglasses, as a skinned source model.

Run headless (Blender 5.x), from the repo root:
    blender -b --factory-startup --python-exit-code 1 --python tools/art/skins/capy_bara_ba.py -- <out dir>

Writes CapyBaraBa_source.glb (one skinned mesh on a humanoid skeleton named like the Sir Yapsalot source:
Hips, Chest, Head, Thigh/Shin/Foot and Upper arm/Forearm/Hand with .L and .R) plus review renders.
Feed the GLB to skinned_to_r15.py to get the Roblox R15 body. 1 unit = 1 stud, Z up, faces -Y, .L is +X.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

OUT = os.path.abspath(sys.argv[sys.argv.index("--") + 1])
NAME = "CapyBaraBa"
TRIS = 3300  # body only; with the patches and glasses the whole skin stays under the 5,000 target

PALETTE = {  # one flat colour per texture cell
    "fur": "#B27C48", "belly": "#EBD2A4", "dark": "#5F3D2A", "ear": "#7C4334",
    "black": "#17171C", "nose": "#2A1B14", "lens": "#0E0E12",
}
CELLS = list(PALETTE)
GRID = 4  # 4 x 4 cells

# joint: (position, parent)
JOINTS = {"Hips": ((0, 0, 1.3), None), "Chest": ((0, 0, 2.0), "Hips"), "Head": ((0, 0, 3.15), "Chest")}
for s, sx in ((".L", 1), (".R", -1)):
    JOINTS["Upper arm" + s] = ((0.92 * sx, 0, 2.8), "Chest")
    JOINTS["Forearm" + s] = ((1.1 * sx, -0.03, 2.25), "Upper arm" + s)
    JOINTS["Hand" + s] = ((1.18 * sx, -0.06, 1.8), "Forearm" + s)
    JOINTS["Thigh" + s] = ((0.48 * sx, 0, 1.2), "Hips")
    JOINTS["Shin" + s] = ((0.49 * sx, 0, 0.75), "Thigh" + s)
    JOINTS["Foot" + s] = ((0.5 * sx, 0, 0.3), "Shin" + s)

# bone: (segment end, radius of the flesh around it), used for the skin weights
SEGMENTS = {"Hips": ((0, 0, 2.0), 1.0), "Chest": ((0, 0, 3.15), 0.95), "Head": ((0, -0.2, 4.1), 0.85)}
for s, sx in ((".L", 1), (".R", -1)):
    SEGMENTS["Upper arm" + s] = (JOINTS["Forearm" + s][0], 0.3)
    SEGMENTS["Forearm" + s] = (JOINTS["Hand" + s][0], 0.28)
    SEGMENTS["Hand" + s] = ((1.22 * sx, -0.09, 1.4), 0.3)
    SEGMENTS["Thigh" + s] = (JOINTS["Shin" + s][0], 0.46)
    SEGMENTS["Shin" + s] = (JOINTS["Foot" + s][0], 0.42)
    SEGMENTS["Foot" + s] = ((0.5 * sx, -0.5, 0.1), 0.4)


def blob(bm, c, r, seg=24):
    made = bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=seg // 2, radius=1.0)
    for v in made["verts"]:
        v.co = Vector((v.co.x * r[0] + c[0], v.co.y * r[1] + c[1], v.co.z * r[2] + c[2]))


def limb(bm, a, b, ra, rb, n=5):
    for i in range(n + 1):
        t = i / n
        r = ra + (rb - ra) * t
        blob(bm, Vector(a).lerp(Vector(b), t), (r, r, r), seg=16)


def box(bm, c, size):
    made = bmesh.ops.create_cube(bm, size=1.0)
    for v in made["verts"]:
        v.co = Vector((v.co.x * size[0] + c[0], v.co.y * size[1] + c[1], v.co.z * size[2] + c[2]))


def new_object(name, bm):
    me = bpy.data.meshes.new(name)
    bm.to_mesh(me)
    bm.free()
    ob = bpy.data.objects.new(name, me)
    bpy.context.scene.collection.objects.link(ob)
    return ob


def activate(ob):
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    bpy.context.view_layer.objects.active = ob


def body():
    bm = bmesh.new()
    blob(bm, (0, 0.02, 2.1), (0.8, 0.92, 1.1))          # round belly and back, narrow enough to clear the arms
    blob(bm, (0, 0, 3.0), (0.78, 0.68, 0.55))           # shoulders, no neck
    blob(bm, (0, -0.02, 3.75), (0.8, 0.76, 0.68))       # head
    blob(bm, (0, -0.6, 3.55), (0.56, 0.52, 0.44))       # muzzle
    blob(bm, (0, 0.8, 1.6), (0.14, 0.14, 0.14))         # tail nub
    for sx in (1, -1):
        blob(bm, (0.5 * sx, 0.12, 4.38), (0.18, 0.1, 0.18))                       # ear
        limb(bm, (0.95 * sx, 0, 2.8), (1.1 * sx, -0.03, 2.25), 0.3, 0.27)
        limb(bm, (1.1 * sx, -0.03, 2.25), (1.18 * sx, -0.06, 1.8), 0.27, 0.26)
        blob(bm, (1.2 * sx, -0.08, 1.58), (0.27, 0.27, 0.3))                      # paw
        limb(bm, (0.48 * sx, 0, 1.2), (0.5 * sx, 0, 0.4), 0.36, 0.34)             # short leg, with a gap between the two
        blob(bm, (0.5 * sx, -0.22, 0.2), (0.4, 0.55, 0.2))                        # foot
    ob = new_object(NAME, bm)
    activate(ob)
    ob.data.remesh_voxel_size = 0.04
    bpy.ops.object.voxel_remesh()  # fuses the blobs into one skin
    smooth = ob.modifiers.new("Smooth", "LAPLACIANSMOOTH")
    smooth.iterations, smooth.lambda_factor = 6, 1.2
    bpy.ops.object.modifier_apply(modifier=smooth.name)
    # QuadriFlow gives even quads. Decimating left uneven triangles that shade patchy in Studio, and a
    # coarse voxel remesh glued the arms to the belly.
    ob.data.remesh_voxel_size = 0.07  # smoothing can leave the skin non-manifold, which QuadriFlow refuses
    bpy.ops.object.voxel_remesh()
    before = len(ob.data.polygons)
    pre = ob.modifiers.new("Pre", "DECIMATE")  # thin out first so QuadriFlow stays fast
    pre.ratio = 12 * (TRIS // 2) / before
    bpy.ops.object.modifier_apply(modifier=pre.name)
    res = bpy.ops.object.quadriflow_remesh(target_faces=TRIS // 2, use_mesh_symmetry=False, use_preserve_sharp=False,
                                           use_preserve_boundary=False, smooth_normals=False, seed=1)
    assert "FINISHED" in res, "QuadriFlow refused the mesh"
    assert sum(len(f.vertices) - 2 for f in ob.data.polygons) <= TRIS * 1.1, "QuadriFlow overshot the body budget"
    smooth = ob.modifiers.new("Smooth", "LAPLACIANSMOOTH")
    smooth.iterations, smooth.lambda_factor = 2, 0.6
    bpy.ops.object.modifier_apply(modifier=smooth.name)
    bpy.ops.object.shade_smooth()
    return ob


def details():
    # colour marks are patches that poke just out of the body, so their edges are clean curves
    parts = []
    bm = bmesh.new()
    blob(bm, (0, -0.3, 2.1), (0.7, 0.66, 0.92), seg=20)        # belly
    parts.append((new_object("Belly", bm), "belly"))
    bm = bmesh.new()
    blob(bm, (0, -0.62, 3.53), (0.56, 0.54, 0.42), seg=20)     # muzzle
    for sx in (1, -1):
        blob(bm, (1.2 * sx, -0.08, 1.56), (0.29, 0.29, 0.3), seg=12)             # paw
        blob(bm, (0.5 * sx, 0.06, 4.38), (0.11, 0.07, 0.11), seg=8)              # inner ear
        for dx in (-0.2, 0, 0.2):
            blob(bm, (0.5 * sx + dx, -0.68, 0.14), (0.11, 0.13, 0.12), seg=8)    # toe
    parts.append((new_object("Marks", bm), "dark"))
    bm = bmesh.new()
    for sx in (1, -1):
        box(bm, (0.35 * sx, -0.8, 4.02), (0.6, 0.07, 0.34))    # lens
    parts.append((new_object("Lenses", bm), "lens"))
    bm = bmesh.new()
    box(bm, (0, -0.8, 4.1), (0.2, 0.06, 0.09))                 # bridge
    box(bm, (0, -0.81, 4.2), (1.38, 0.07, 0.07))               # top bar
    for sx in (1, -1):
        box(bm, (0.66 * sx, -0.36, 4.2), (0.06, 0.9, 0.07))    # temple
    parts.append((new_object("Frame", bm), "black"))
    bm = bmesh.new()
    for sx in (1, -1):
        blob(bm, (0.15 * sx, -1.11, 3.66), (0.07, 0.04, 0.05), seg=8)  # nostril
    box(bm, (0, -1.08, 3.3), (0.34, 0.06, 0.035))              # mouth line
    parts.append((new_object("Nose", bm), "nose"))
    return parts


def cell_uv(key):
    i = CELLS.index(key)
    return ((i % GRID + 0.5) / GRID, (i // GRID + 0.5) / GRID)


def paint(ob, pick):
    uv = ob.data.uv_layers.new(name="UVMap")
    for poly in ob.data.polygons:
        at = cell_uv(pick(poly.center, poly.normal))
        for li in poly.loop_indices:
            uv.data[li].uv = at


def palette_material():
    px = 16
    img = bpy.data.images.new(NAME + "_Colors", GRID * px, GRID * px)
    buf = [0.0, 0.0, 0.0, 1.0] * (GRID * px) ** 2
    for i, key in enumerate(CELLS):
        h = PALETTE[key].lstrip("#")
        rgb = [int(h[k:k + 2], 16) / 255 for k in (0, 2, 4)]
        for y in range((i // GRID) * px, (i // GRID + 1) * px):
            for x in range((i % GRID) * px, (i % GRID + 1) * px):
                buf[(y * GRID * px + x) * 4:(y * GRID * px + x) * 4 + 3] = rgb
    img.pixels = buf
    img.filepath_raw = os.path.join(OUT, NAME + "_Colors.png")
    img.file_format = "PNG"
    img.save()
    mat = bpy.data.materials.new(NAME)
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes["Principled BSDF"]
    tex = mat.node_tree.nodes.new("ShaderNodeTexImage")
    tex.image, tex.interpolation = img, "Closest"
    mat.node_tree.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = 0.9
    return mat


def seg_dist(p, a, b):
    ab = b - a
    t = max(0.0, min(1.0, (p - a).dot(ab) / ab.length_squared))
    return (p - (a + ab * t)).length


def skin(ob):
    rig = bpy.data.objects.new("Armature", bpy.data.armatures.new("Armature"))
    bpy.context.scene.collection.objects.link(rig)
    activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")
    for name, (pos, parent) in JOINTS.items():  # dict order puts parents first
        b = rig.data.edit_bones.new(name)
        b.head, b.tail = pos, SEGMENTS[name][0]
        b.parent = rig.data.edit_bones[parent] if parent else None
    bpy.ops.object.mode_set(mode="OBJECT")
    groups = {name: ob.vertex_groups.new(name=name) for name in JOINTS}
    segs = {name: (Vector(JOINTS[name][0]), Vector(end), r) for name, (end, r) in SEGMENTS.items()}

    def smooth(t):
        t = max(0.0, min(1.0, t))
        return t * t * (3 - 2 * t)

    def weights(co):
        # A limb vertex follows its own limb and fades into the trunk at the joint. Blending to the nearest
        # bones anywhere made the belly stretch after the arms and legs.
        if co.z > 3.3 or (co.z > 3.1 and co.y < -0.6):
            return {"Head": 1.0}  # head, glasses and nose stay rigid
        side = ".L" if co.x > 0 else ".R"
        arm = ["Upper arm" + side, "Forearm" + side, "Hand" + side]
        chest = smooth((co.z - 1.7) / 0.6)
        out = {"Hips": 1 - chest, "Chest": chest}
        if abs(co.x) > 0.8 and min(seg_dist(co, *segs[n][:2]) for n in arm) < 0.38:
            # near the shoulder the inner side stays with the chest; lower down the whole arm moves
            limb = arm
            t = smooth((2.95 - co.z) / 0.4) * max(smooth((abs(co.x) - 0.8) / 0.2), smooth((2.75 - co.z) / 0.3))
        else:
            limb = ["Thigh" + side, "Shin" + side, "Foot" + side]
            # only the crotch stays with the hips; below it the whole leg moves, inner side and toes too.
            # By distance to the leg, not by x: the belly's bottom is far from both legs and stays on the hips,
            # where splitting it by the sign of x tore it when the legs swung apart.
            leg_d = min(seg_dist(co, *segs[n][:2]) for n in limb)
            t = smooth((1.45 - co.z) / 0.5) * smooth((0.5 - leg_d) / 0.12)
        near = sorted((max(0.05, seg_dist(co, *segs[n][:2])), n) for n in limb)[:2]
        w = [1 / d ** 4 for d, _ in near]
        out = {name: wi * (1 - t) for name, wi in out.items()}
        for (_, name), wi in zip(near, w):
            out[name] = t * wi / sum(w)
        return {name: wi for name, wi in out.items() if wi > 0.01}

    for v in ob.data.vertices:
        w = weights(v.co)
        for name, wi in w.items():
            groups[name].add([v.index], wi / sum(w.values()), "REPLACE")
    ob.parent = rig
    ob.modifiers.new("Armature", "ARMATURE").object = rig
    return rig


def render(ob):
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "TEXTURE"
    scene.display.shading.show_specular_highlight = False
    scene.render.resolution_x = scene.render.resolution_y = 768
    scene.render.film_transparent = True
    cam = bpy.data.objects.new("Cam", bpy.data.cameras.new("Cam"))
    scene.collection.objects.link(cam)
    scene.camera = cam
    cam.data.type, cam.data.ortho_scale = "ORTHO", 5.6
    for view, angle in (("front", 0), ("three_quarter", 35), ("side", 90), ("back", 180)):
        a = math.radians(angle)
        cam.location = (12 * math.sin(a), -12 * math.cos(a), 2.3)
        cam.rotation_euler = (math.radians(90), 0, a)
        scene.render.filepath = os.path.join(OUT, f"{NAME}_{view}.png")
        bpy.ops.render.render(write_still=True)
    # One mid-stride pose, to see stretching before anything is uploaded.
    rig = ob.parent
    for name, deg in (
            ("Upper arm.L", 55), ("Upper arm.R", -55), ("Forearm.L", 40), ("Thigh.L", -50), ("Thigh.R", 50),
            ("Shin.R", -45), ("Foot.R", -40)):
        pb = rig.pose.bones[name]
        pb.rotation_mode = "XYZ"
        pb.rotation_euler = (math.radians(deg), 0, 0)
    for view, angle in (("pose_front", 20), ("pose_side", 90), ("pose_back", 200)):
        a = math.radians(angle)
        cam.location = (12 * math.sin(a), -12 * math.cos(a), 2.3)
        cam.rotation_euler = (math.radians(90), 0, a)
        scene.render.filepath = os.path.join(OUT, f"{NAME}_{view}.png")
        bpy.ops.render.render(write_still=True)
    for pb in rig.pose.bones:
        pb.rotation_euler = (0, 0, 0)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    os.makedirs(OUT, exist_ok=True)
    ob = body()
    paint(ob, lambda c, n: "fur")
    extra = details()
    for part, key in extra:
        paint(part, lambda c, n, key=key: key)
    activate(ob)
    for part, _ in extra:
        part.select_set(True)
    bpy.ops.object.join()
    bpy.ops.object.shade_smooth()
    ob.data.materials.append(palette_material())
    tris = sum(len(p.vertices) - 2 for p in ob.data.polygons)
    lo = min(v.co.z for v in ob.data.vertices)
    hi = max(v.co.z for v in ob.data.vertices)
    wide = max(abs(v.co.x) for v in ob.data.vertices) * 2
    assert tris <= 5000, f"{tris} triangles is over the 5,000 target"
    assert abs(lo) < 0.05, f"feet are at z={lo:.3f}, not on the floor"
    rig = skin(ob)
    assert all(v.groups for v in ob.data.vertices), "a vertex has no weights"
    print(f"CAPY tris {tris} height {hi - lo:.2f} width {wide:.2f}")
    render(ob)
    bpy.ops.object.select_all(action="DESELECT")
    ob.select_set(True)
    rig.select_set(True)
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME + "_source.glb"), export_format="GLB",
                              use_selection=True, export_yup=True, export_animations=False)


main()
