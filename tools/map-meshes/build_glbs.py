"""Turn the Cafeteria Clash unions of a saved place file into GLB files for upload.

Usage: python3 build_glbs.py <place.rbxl> <out dir>

Writes cafeteria_map_meshes_NN.glb (at most 40 meshes and 60,000 triangles each) and
manifest.json: for every unique mesh its node name, triangle count, the centre of its
bounds in the union's local space, and the union paths that use it. Identical meshes are
uploaded once. The textured shell wall faces stay unions (their brick material needs UVs).
"""

import hashlib
import json
import os
import re
import sys

import glb
import rbxl
import solidmesh

MAP_ROOT = "Workspace.CafeteriaClash."
KEEP_AS_UNION = {"WallFace_E", "WallFace_W", "WallFace_S"}
MAX_MESHES, MAX_TRIS = 40, 60000


def collect(place_path):
    place = rbxl.Place(place_path)
    blobs = {}
    for ref, cname in place.class_of.items():
        if cname != "UnionOperation":
            continue
        path = place.path(ref)
        if not path.startswith(MAP_ROOT) or path.split(".")[-1] in KEEP_AS_UNION:
            continue
        blob = place.shared_string(ref, "SolidMeshHolder")
        blobs.setdefault(blob, []).append(path)
    return blobs


def build(place_path, out_dir):
    items, used = [], set()
    for blob, paths in sorted(collect(place_path).items(), key=lambda kv: sorted(kv[1])[0]):
        paths = sorted(paths)
        base = re.sub(r"[^A-Za-z0-9]", "", paths[0].split(".")[-1])[:40] or "Mesh"
        name, k = "Cafe" + base, 2
        while name in used:
            name, k = "Cafe%s%d" % (base, k), k + 1
        used.add(name)
        mesh = solidmesh.parse(blob)
        xs, ys, zs = zip(*mesh["V"])
        centre = [(max(a) + min(a)) / 2 for a in (xs, ys, zs)]
        items.append({"name": name, "md5": hashlib.md5(blob).hexdigest(), "tris": len(mesh["PI"]) // 3,
                      "centre": centre, "paths": paths, "mesh": mesh})
    groups, cur, tris = [], [], 0
    for it in sorted(items, key=lambda i: i["name"]):
        if cur and (len(cur) >= MAX_MESHES or tris + it["tris"] > MAX_TRIS):
            groups.append(cur)
            cur, tris = [], 0
        cur.append(it)
        tris += it["tris"]
    groups.append(cur)
    os.makedirs(out_dir, exist_ok=True)
    manifest = []
    for gi, group in enumerate(groups, 1):
        fn = "cafeteria_map_meshes_%02d.glb" % gi
        size = glb.write_glb(os.path.join(out_dir, fn), [(it["name"], it["mesh"]) for it in group])
        print("%s: %d meshes, %d triangles, %d bytes" % (fn, len(group), sum(i["tris"] for i in group), size))
        for it in group:
            manifest.append({k: it[k] for k in ("name", "md5", "tris", "centre", "paths")} | {"file": fn})
    with open(os.path.join(out_dir, "manifest.json"), "w") as f:
        json.dump(manifest, f, indent=1)
    print("%d meshes for %d unions" % (len(manifest), sum(len(m["paths"]) for m in manifest)))


if __name__ == "__main__":
    build(sys.argv[1], sys.argv[2])
