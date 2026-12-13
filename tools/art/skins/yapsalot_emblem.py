"""One-off edit of the Sir Yapsalot source model: the chest emblem's two dark squares read as a brand
logo (HANDOFF rule 8), so a plate in the bubble's colour covers them and three dark dots are added.

    blender -b --factory-startup --python-exit-code 1 --python tools/art/skins/yapsalot_emblem.py -- <in.glb> <out.glb>

Already applied to tools/art/skins/source/Sir_Yapsalot.glb; running it on that file again fails the assert.
"""
import math
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

SRC, OUT = sys.argv[sys.argv.index("--") + 1:][:2]
SQUARES = ((-0.16, -0.02), (0.02, 0.16))  # x ranges of the two squares; both span z 2.82 to 2.98
DOTS_X, DOT_Z, DOT_R = (-0.12, 0.0, 0.12), 2.9, 0.04

bpy.ops.wm.read_factory_settings(use_empty=True)
bpy.ops.import_scene.gltf(filepath=SRC)
ob = next(o for o in bpy.data.objects if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers))
rig = ob.find_armature()
bm = bmesh.new()
bm.from_mesh(ob.data)
uv = bm.loops.layers.uv.active
dv = bm.verts.layers.deform.active


def cell(face):
    u = face.loops[0][uv].uv
    return (int(u.x * 8), int(u.y * 8))


def in_emblem(face, xr, zr):
    c = face.calc_center_median()
    return xr[0] < c.x < xr[1] and zr[0] < c.z < zr[1] and c.y < -0.25 and face.normal.y < -0.5

# The squares are holes in the bubble that show the dark shirt behind it.
around = [f for f in bm.faces if in_emblem(f, (-0.22, 0.22), (2.76, 3.04))]
bubble, dark = (7, 0), (2, 0)  # palette cells of the grey bubble and the dark shirt in this model
bubble_faces = [f for f in around if cell(f) == bubble]
assert bubble_faces and any(cell(f) == dark for f in around), "bubble or shirt not found: the model changed"
front = min(v.co.y for f in bubble_faces for v in f.verts)
assert not any(cell(f) == dark and f.calc_center_median().y < front for f in around), "the emblem is already edited"
bubble_uv = bubble_faces[0].loops[0][uv].uv.copy()
dark_uv = next(f for f in around if cell(f) == dark).loops[0][uv].uv.copy()
print("EMBLEM bubble", bubble, "dark", dark, "front y %.3f" % front)


def paint(verts, at):
    for v in verts:
        for g, w in anchor[dv].items():
            v[dv][g] = w  # new pieces ride on the same bones as the bubble
        for f in v.link_faces:
            if f.normal.y > 0:
                f.normal_flip()
            for loop in f.loops:
                loop[uv].uv = at


anchor = min((v for f in around for v in f.verts), key=lambda v: (v.co - Vector((0, front, DOT_Z))).length)
x0, x1, z0, z1 = SQUARES[0][0] - 0.01, SQUARES[1][1] + 0.01, 2.81, 2.99
plate = [bm.verts.new((x, front - 0.004, z)) for x, z in ((x0, z0), (x1, z0), (x1, z1), (x0, z1))]
bm.faces.new(plate).normal_update()  # a plate in the bubble's colour covers both holes
paint(plate, bubble_uv)
for x in DOTS_X:
    made = bmesh.ops.create_circle(bm, cap_ends=True, segments=12, radius=DOT_R,
                                   matrix=Matrix.Translation((x, front - 0.012, DOT_Z)) @ Matrix.Rotation(math.radians(90), 4, "X"))
    bm.normal_update()
    paint(made["verts"], dark_uv)
bm.to_mesh(ob.data)
bm.free()

bpy.ops.object.select_all(action="DESELECT")
ob.select_set(True)
rig.select_set(True)
bpy.ops.export_scene.gltf(filepath=OUT, export_format="GLB", use_selection=True, export_yup=True, export_animations=False)
