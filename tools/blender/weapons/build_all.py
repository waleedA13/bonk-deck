"""Builds the four Bonk Deck weapon assets from scratch, checks them, renders QA views and exports GLBs.

    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup \
        --python tools/blender/weapons/build_all.py -- [--renders <dir>] [--no-export] [--only <Name>]

Idempotent: every asset starts from an empty scene and overwrites its outputs.
Outputs:
    tools/blender/weapons/export/<Name>.glb          one mesh, flat colours as vertex colours
    tools/blender/weapons/export/<Name>_parts.glb    same geometry, one mesh per colour (fallback)
    tools/blender/weapons/export/report.json         triangles, sizes, grip and muzzle points, checks
    <renders dir>/<Name>_*.png                       QA renders (default: a temp folder, never the repo)
"""
import importlib
import json
import math
import os
import sys
import tempfile

import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import weapon_lib as wl  # noqa: E402

ARGV = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []


def arg(key, default=None):
    return ARGV[ARGV.index(key) + 1] if key in ARGV else default


RENDERS = os.path.abspath(arg("--renders", os.path.join(tempfile.gettempdir(), "bonk_deck_weapon_renders")))
EXPORT = os.path.join(HERE, "export")
ONLY = arg("--only")
DO_EXPORT = "--no-export" not in ARGV
ASSETS = ["chicken_blaster", "noodle_sniper", "projectile_chicken", "projectile_noodle"]
HAND = Vector((-1.5, -1.75, 3.5))   # right hand centre of the stand-in character (it faces -Y, its right is -X)


def qa_renders(scene, ob, meta, is_weapon):
    name = ob.name
    rep = wl.mesh_report(ob)
    lo, hi = Vector(rep["bbox_min_blender"]), Vector(rep["bbox_max_blender"])
    c = (lo + hi) / 2
    size = max(hi - lo)
    out = lambda tag: os.path.join(RENDERS, f"{name}_{tag}.png")  # noqa: E731
    s = size * 1.25
    wl.render(scene, out("side"), c + Vector((-20, 0, 0)), c, ortho_scale=s)
    wl.render(scene, out("front"), c + Vector((0, -20, 0)), c, ortho_scale=s)
    wl.render(scene, out("top"), c + Vector((0, 0.001, 20)), c, ortho_scale=s)
    wl.render(scene, out("under"), c + Vector((-0.8, -1, -0.7)).normalized() * size * 2.2, c, fov_deg=40)
    wl.render(scene, out("three_quarter"), c + Vector((-0.8, -1, 0.55)).normalized() * size * 2.2, c, fov_deg=40)
    wl.render(scene, out("back_three_quarter"), c + Vector((0.9, 1, 0.5)).normalized() * size * 2.2, c, fov_deg=40)
    wl.render(scene, out("silhouette64"), c + Vector((-20, 0, 0)), c, w=64, h=64, ortho_scale=s, silhouette=True)
    wl.render(scene, out("silhouette64_tq"), c + Vector((-0.8, -1, 0.55)).normalized() * 20, c, w=64, h=64,
              ortho_scale=s * 1.1, silhouette=True)
    # in the hand of a 5-stud stand-in, and from gameplay distance on arena colours
    dummy = wl.add_dummy(tuple(HAND))
    floor = wl.add_floor()
    if is_weapon:
        ob.location = HAND
    else:
        ob.location = HAND + Vector((0, -6.0, 0.4))   # a shot in flight, 6 studs out of the muzzle
    bpy.context.view_layer.update()
    focus = Vector((-0.6, -1.5, 2.9))
    wl.render(scene, out("hand_side"), focus + Vector((-13, -1.0, 1.0)), focus, w=900, h=700, fov_deg=40,
              bg="#FFE9A8")
    wl.render(scene, out("hand_over_shoulder"), Vector((-3.2, 9.5, 6.2)), Vector((-1.0, -4, 3.0)), w=844, h=390,
              fov_deg=70, bg="#FFE9A8")
    wl.render(scene, out("hand_front"), focus + Vector((2.5, -13, 1.5)), focus, w=900, h=700, fov_deg=40,
              bg="#FFE9A8")
    # phone frame (844 x 390 points, vertical FOV 70) from 30 and 100 studs, camera a little above head height
    for dist in (30, 100):
        d = Vector((-0.75, -0.66, 0.0)).normalized() * dist
        wl.render(scene, out(f"phone_{dist}studs"), focus + d + Vector((0, 0, 4)), focus, w=844, h=390, fov_deg=70,
                  bg="#FFE9A8")
    ob.location = (0, 0, 0)
    bpy.context.view_layer.update()
    for o in (dummy, floor):
        me = o.data
        bpy.data.objects.remove(o, do_unlink=True)
        bpy.data.meshes.remove(me)
    return rep


def main():
    os.makedirs(RENDERS, exist_ok=True)
    report = {"units": "1 Blender unit = 1 stud", "axes": "origin = grip point; barrel -Y Blender = -Z Roblox; up +Z "
              "Blender = +Y Roblox", "assets": {}}
    for mod_name in ASSETS:
        mod = importlib.import_module(mod_name)
        if ONLY and mod.NAME != ONLY:
            continue
        scene = wl.reset_scene()
        ob, meta = mod.build()
        is_weapon = "muzzle_blender" in meta
        rep = qa_renders(scene, ob, meta, is_weapon)
        rep["budget_tris"] = meta["class_budget"]
        rep["within_budget"] = rep["tris"] <= meta["class_budget"]
        centre = Vector(rep["bbox_centre_blender"])
        if is_weapon:
            muzzle = Vector(meta["muzzle_blender"])
            rep["origin"] = "grip point (middle of the handle)"
            rep["muzzle_from_grip_roblox"] = wl.to_roblox(muzzle)
            # Roblox places a MeshPart by its bounding-box centre, so the programmer needs both offsets from there
            rep["grip_from_part_centre_roblox"] = wl.to_roblox(-centre)
            rep["muzzle_from_part_centre_roblox"] = wl.to_roblox(muzzle - centre)
        else:
            rep["origin"] = "centre; flies along -Y Blender = -Z Roblox"
            rep["origin_from_part_centre_roblox"] = wl.to_roblox(-centre)
        rep["clean"] = (rep["non_manifold_edges"] == 0 and rep["loose_verts"] == 0 and rep["loose_edges"] == 0
                        and rep["degenerate_faces"] == 0 and rep["inward_shells"] == 0
                        and rep["inconsistent_normal_edges"] == 0 and rep["transforms_applied"])
        if DO_EXPORT:
            p = wl.export_glb([ob], os.path.join(EXPORT, f"{mod.NAME}.glb"), srgb_vertex_colours=True)
            parts = wl.split_by_colour(ob)
            p2 = wl.export_glb(parts, os.path.join(EXPORT, f"{mod.NAME}_parts.glb"))
            rep["export"] = {os.path.basename(p): os.path.getsize(p), os.path.basename(p2): os.path.getsize(p2)}
            rep["parts_mesh_count"] = len(parts)
        rep["mesh_count"] = 1
        report["assets"][mod.NAME] = rep
        print("ASSET", json.dumps(rep))
    if DO_EXPORT and not ONLY:
        with open(os.path.join(EXPORT, "report.json"), "w") as f:
            json.dump(report, f, indent=2)
            f.write("\n")
    bad = [n for n, r in report["assets"].items() if not (r["clean"] and r["within_budget"])]
    print("RESULT", "FAIL " + ",".join(bad) if bad else "PASS")
    if bad:
        sys.exit(1)


main()
