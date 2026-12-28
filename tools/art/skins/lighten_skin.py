"""Lightens a bucket-head skin (Sir Yapsalot, Forge, Iris, Rook, Gilt) with the Lil Rizzler recipe.

It welds the mesh, keeps its hard edges and collapses edges per body region. Hands, the folded boot cuffs, the cape
and closed ring shells on the head (glasses frames, bands) keep every triangle: thin rings turn toothed when
collapsed. A dense skin (DENSE, Sir Yapsalot) is the exception: his hands, cape and cuffs are thinned like the rest.
Bones, weights, colours and textures stay. It renders the same views before and after for the review.

Run (Blender 5.x, headless), from the repo root; a skin with a cape goes through cape_shorten.py first:
    blender -b --factory-startup --python-exit-code 1 --python tools/art/skins/lighten_skin.py -- <in.glb> <out dir> [Region=ratio ...]
e.g. `... -- tools/art/skins/source/Iris.glb build/skins/iris_lite Head=0.4`. Writes <out dir>/<name>.glb,
before_*.jpg and after_*.jpg, and prints LS_REPORT. Copy the GLB over the source file only after the pictures pass.
Run it once per file: a second run lightens the lighter file again (git holds the original).
Forge.glb is also the body lil_rizzler.py builds on: replace it with a lighter copy and Lil Rizzler's next build
collapses a collapsed body and still passes its 5,000 check. Keep Forge's full file for that build.
LS_REPORT counts Blender's triangles. At the export Blender warns that the collapsed mesh is not valid and writes it
without a few small faces at the lace openings and the hip front (27 on Sir Yapsalot: 7,154 printed, 7,127 written),
so count the written file for the real number. The cause lies in the collapse (lil_rizzler.lighten), not found yet.
"""
import os
import sys

import bmesh
import bpy

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import lil_rizzler as lr  # noqa: E402  (its loader, weld and collapse, cuff rule and review camera)

ARGS = sys.argv[sys.argv.index("--") + 1:]
SRC, OUT = os.path.abspath(ARGS[0]), os.path.abspath(ARGS[1])
NAME = os.path.splitext(os.path.basename(SRC))[0]
TRI_TARGET = 5000  # the skin budget (#121); reported, not enforced: the pictures decide how far each head can go
# Share of each region's triangles that stays. The body ratios are Lil Rizzler's. Head and Plume are first guesses.
RATIO = {**lr.LITE, "Head": 0.45, "Plume": 0.45}
DENSE = {"Sir_Yapsalot": 0.5}  # his mesh has about twice the triangles of the others on the same shapes
dense = next((v for k, v in DENSE.items() if NAME.startswith(k)), 1.0)  # the file name may carry a step suffix (_cape)
RATIO = {k: min(1.0, v * dense) for k, v in RATIO.items()}
if dense < 1.0:  # the parts the others keep whole are as dense as the rest here: bring them to the others' count
    RATIO.update({"Hand": dense, "Cape": dense, "Cape hem": dense})
# Picked from the pictures (#264): lower ratios flatten his ringed sleeves, dent the helmet and square the chest dots.
TUNED = {"Sir_Yapsalot": {"Head": 0.45, "Plume": 0.3, "Chest": 0.42, "Forearm": 0.8, "UpperArm": 0.45}}
RATIO.update(next((v for k, v in TUNED.items() if NAME.startswith(k)), {}))
for a in ARGS[2:]:  # ratios given on the command line are taken as they are
    k, v = a.split("=")
    RATIO[k] = float(v)


def keep_whole(bm, region):
    whole = lr.keep_whole(bm, region)
    if region in ("Head", "Plume"):
        for shell in lr.shells(bm):  # closed rings: every edge has two faces, and points - edges + faces = 0
            edges = {e for f in shell for e in f.edges}
            if all(len(e.link_faces) == 2 for e in edges) and len({v for f in shell for v in f.verts}) - len(edges) + len(shell) == 0:
                whole.update(shell)
    return whole


def thin_cuffs(body, ratio):
    """The folded boot cuffs of a dense skin, which lr.lighten left whole."""
    bpy.ops.object.mode_set(mode="EDIT")
    bm = bmesh.from_edit_mesh(body.data)
    cuffs = lr.cuff_faces(bm)
    for f in bm.faces:
        f.select_set(f in cuffs)
    bmesh.update_edit_mesh(body.data)
    bpy.ops.mesh.decimate(ratio=ratio, use_symmetry=True, symmetry_axis="X")
    bpy.ops.object.mode_set(mode="OBJECT")
    print("LS_CUFFS", len(cuffs), "faces at ratio", ratio)


def tris(body):
    return sum(len(p.vertices) - 2 for p in body.data.polygons)


def shots(cam, rig, tag):
    for ang in (0, 35, 90, 180):
        lr.shoot(cam, ang, os.path.join(OUT, f"{tag}_view_{ang}.jpg"))
    for ang in (0, 35, 180):
        lr.shoot(cam, ang, os.path.join(OUT, f"{tag}_head_{ang}.jpg"), height=3.85, scale=2.1)
    lr.pose_stride(rig, True)
    for ang in (90, 180):
        lr.shoot(cam, ang, os.path.join(OUT, f"{tag}_stride_{ang}.jpg"))
    lr.pose_stride(rig, False)


def main():
    os.makedirs(OUT, exist_ok=True)
    lr.SRC = SRC
    body, rig = lr.load_body()
    cam = lr.setup_render()
    before = tris(body)
    shots(cam, rig, "before")
    lr.lighten(body, lite=RATIO, keep_whole=keep_whole)
    if dense < 1.0:
        thin_cuffs(body, RATIO.get("Cuff", dense))
    after = tris(body)
    me = body.data
    no_weight = sum(1 for v in me.vertices if not any(g.weight > 0 for g in v.groups))
    zmin = min((body.matrix_world @ v.co).z for v in me.vertices)
    assert any(m.type == "ARMATURE" and m.object == rig for m in body.modifiers), "the body lost its skin"
    assert no_weight == 0, f"{no_weight} vertices have no bone"
    assert abs(zmin) < 0.02, f"feet at z {zmin}, not on the floor"
    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME + ".glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_animations=False, export_skins=True,
                              export_draco_mesh_compression_enable=False)
    shots(cam, rig, "after")
    print("LS_REPORT", NAME, before, "->", after, "triangles,", "under" if after <= TRI_TARGET else "OVER", TRI_TARGET,
          "ratios", RATIO)


main()
