"""Turns a skinned character GLB into a Roblox R15 skinned body (issue #9).

Run headless (Blender 5.x), from the repo root:
    blender -b --factory-startup --python-exit-code 1 --python tools/art/skins/skinned_to_r15.py -- <lihfolk scripts dir> <source.glb> <out dir> <Name> [turn]

The source is one skinned mesh on a humanoid skeleton (Hips, Chest, Head, Thigh/Shin/Foot, Upper arm/Forearm/Hand,
.L and .R). This reduces it to the character triangle ceiling, rebuilds the skeleton with the R15 names and
unrotated rest frames (so stock R15 animations drive it), splits the mesh into the 15 `<Part>_Geo` pieces by
dominant bone and writes <Name>.glb, <Name>_report.json and review renders. Weights are kept, so joints still
bend smoothly across the cuts. 1 Blender unit = 1 stud, Z up, the character faces -Y (optional 5th argument: degrees to turn it about Z).
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix

argv = sys.argv[sys.argv.index("--") + 1:]
sys.path.append(argv[0])
SRC, OUT, NAME = os.path.abspath(argv[1]), os.path.abspath(argv[2]), argv[3]
import lihfolk_bpy as lf  # noqa: E402

TRI_CEILING = 10742  # Roblox's R15 body total, also our character ceiling (vault art direction)
TEX_MAX = 1024
R15 = {"Hips": "LowerTorso", "Chest": "UpperTorso", "Head": "Head"}
for side, s in (("Left", ".L"), ("Right", ".R")):
    R15.update({"Upper arm" + s: side + "UpperArm", "Forearm" + s: side + "LowerArm", "Hand" + s: side + "Hand",
                "Thigh" + s: side + "UpperLeg", "Shin" + s: side + "LowerLeg", "Foot" + s: side + "Foot"})
EXTRA = {"Cape": "UpperTorso", "Cape hem": "UpperTorso", "Plume": "Head"}  # extra bones -> the part that carries them


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lf.setup_scene()
    os.makedirs(OUT, exist_ok=True)
    bpy.ops.import_scene.gltf(filepath=SRC)
    # The importer adds an "Icosphere" bone-shape helper mesh: keep only the skinned mesh.
    meshes = [o for o in bpy.context.scene.objects if o.type == "MESH" and any(m.type == "ARMATURE" for m in o.modifiers)]
    for o in [o for o in bpy.context.scene.objects if o.type == "MESH" and o not in meshes]:
        bpy.data.objects.remove(o, do_unlink=True)
    old = next(o for o in bpy.context.scene.objects if o.type == "ARMATURE")
    assert len(meshes) == 1, [o.name for o in meshes]
    ob = meshes[0]
    missing = [b for b in R15 if b not in old.data.bones]
    assert not missing, f"source skeleton lacks {missing}"
    report = {"source": os.path.basename(SRC), "tris_source": sum(len(p.vertices) - 2 for p in ob.data.polygons)}

    # 1. Reduce to the ceiling, before the armature so the weights are interpolated with the mesh.
    if report["tris_source"] > TRI_CEILING:
        lf._activate(ob)
        mod = ob.modifiers.new("Decimate", "DECIMATE")
        mod.ratio = (TRI_CEILING - 300) / report["tris_source"]
        bpy.ops.object.modifier_move_to_index(modifier=mod.name, index=0)
        bpy.ops.object.modifier_apply(modifier=mod.name)

    # 2. New skeleton: same joint positions, R15 names, every bone pointing straight up (unrotated rest frame).
    # Studio's importer turns a GLB half a turn, so a source facing -Y (glTF +Z) lands facing Roblox forward.
    # Pass 180 only for a source that faces +Y (measured in Studio 2026-12-13: a turned copy walked backwards).
    turn = Matrix.Rotation(math.radians(float(argv[4]) if len(argv) > 4 else 0.0), 4, "Z")
    heads = {b.name: turn @ old.matrix_world @ b.head_local for b in old.data.bones}
    parents = {b.name: b.parent.name if b.parent else None for b in old.data.bones}
    new_name = lambda n: R15.get(n, n.replace(" ", ""))  # noqa: E731
    rig = bpy.data.objects.new("Armature", bpy.data.armatures.new("Armature"))
    bpy.context.scene.collection.objects.link(rig)
    lf._activate(rig)
    bpy.ops.object.mode_set(mode="EDIT")

    def bone(name, head, parent):
        b = rig.data.edit_bones.new(name)
        b.head, b.tail = head, (head[0], head[1], head[2] + 0.2)
        b.parent = rig.data.edit_bones.get(parent) if parent else None

    bone("Root", (0, 0, 0), None)
    bone("HumanoidRootNode", (0, 0, 0), "Root")
    todo = [n for n in heads if n in R15 or n in EXTRA]
    while todo:  # parents before children
        for n in list(todo):
            par = parents[n]
            if par in R15 or par in EXTRA:
                if par in todo:
                    continue
                bone(new_name(n), heads[n], new_name(par))
            else:
                bone(new_name(n), heads[n], "HumanoidRootNode")
            todo.remove(n)
    bpy.ops.object.mode_set(mode="OBJECT")

    # 3. Point the mesh at the new skeleton.
    for g in list(ob.vertex_groups):  # a copy: groups are removed inside the loop
        if g.name in R15 or g.name in EXTRA:
            g.name = new_name(g.name)
        else:
            ob.vertex_groups.remove(g)  # root or helper bones must not deform the body
    ob.data.transform(turn @ ob.matrix_world)  # bake the turn and any object transform into the mesh
    ob.parent = rig
    ob.matrix_world = Matrix.Identity(4)
    for m in ob.modifiers:
        if m.type == "ARMATURE":
            m.object = rig
    bpy.data.objects.remove(old, do_unlink=True)

    # 4. Split into the 15 R15 pieces by each face's dominant bone.
    part_of = {new_name(k): v for k, v in R15.items()}
    part_of.update({new_name(k): v for k, v in EXTRA.items()})
    gname = {g.index: g.name for g in ob.vertex_groups}
    face_part = []
    for poly in ob.data.polygons:
        score = {}
        for vi in poly.vertices:
            for ge in ob.data.vertices[vi].groups:
                p = part_of.get(gname[ge.group])
                if p:
                    score[p] = score.get(p, 0.0) + ge.weight
        assert score, f"face {poly.index} has no weights"
        face_part.append(max(score, key=score.get))
    # Keep the whole body's shading normals, or every cut between two parts shows as a hard seam.
    normals = [[tuple(ob.data.corner_normals[li].vector) for li in poly.loop_indices] for poly in ob.data.polygons]
    pieces = {}
    for part in sorted(set(R15.values())):
        piece = ob.copy()
        piece.data = ob.data.copy()
        piece.name = piece.data.name = part + "_Geo"
        bpy.context.scene.collection.objects.link(piece)
        bm = bmesh.new()
        bm.from_mesh(piece.data)
        bm.faces.ensure_lookup_table()
        bmesh.ops.delete(bm, geom=[f for f in bm.faces if face_part[f.index] != part], context="FACES")
        bm.to_mesh(piece.data)
        bm.free()
        assert piece.data.polygons, f"{part} got no faces"
        kept = [n for i, face in enumerate(normals) if face_part[i] == part for n in face]
        assert len(kept) == len(piece.data.loops), f"{part}: normals do not match the kept faces"
        piece.data.normals_split_custom_set(kept)
        pieces[part] = piece
    bpy.data.objects.remove(ob, do_unlink=True)

    # 5. Textures no larger than 1024.
    report["textures"] = {}
    for img in bpy.data.images:
        if img.size[0] > TEX_MAX or img.size[1] > TEX_MAX:
            k = TEX_MAX / max(img.size)
            img.scale(int(img.size[0] * k), int(img.size[1] * k))
        if img.size[0]:
            report["textures"][img.name] = list(img.size)

    report["parts"] = {p: sum(len(f.vertices) - 2 for f in o.data.polygons) for p, o in pieces.items()}
    report["tris_total"] = sum(report["parts"].values())
    report["bones"] = [b.name for b in rig.data.bones]
    report["max_influences"] = max(len(v.groups) for o in pieces.values() for v in o.data.vertices)
    report["fails"] = []
    if report["tris_total"] > TRI_CEILING:
        report["fails"].append(f"{report['tris_total']} triangles is over the {TRI_CEILING} ceiling")
    if report["max_influences"] > 4:
        report["fails"].append(f"{report['max_influences']} bone influences on a vertex, Roblox allows 4")

    with open(os.path.join(OUT, NAME + "_report.json"), "w") as f:
        json.dump(report, f, indent=1)
    print("R15_REPORT", json.dumps(report))
    if report["fails"]:
        sys.exit(1)

    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    for o in pieces.values():
        o.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME + ".glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_animations=False, export_draco_mesh_compression_enable=False)

    # Review renders of the split result, textures on.
    copies = []
    for o in pieces.values():
        c = o.copy()
        c.data = o.data.copy()
        bpy.context.scene.collection.objects.link(c)
        copies.append(c)
        o.hide_render = True
    bpy.ops.object.select_all(action="DESELECT")
    for c in copies:
        c.select_set(True)
    bpy.context.view_layer.objects.active = copies[0]
    bpy.ops.object.join()
    whole = bpy.context.view_layer.objects.active
    whole.name = NAME
    bpy.context.scene.display.shading.color_type = "TEXTURE"
    lf.render_review(whole, os.path.join(OUT, "review"), size=768)



main()
