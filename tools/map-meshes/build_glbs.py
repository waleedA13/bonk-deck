"""Turn one map's unions of a saved place file into GLB files for upload.

Usage: python3 build_glbs.py <place.rbxl> <out dir> [--map NAME]

NAME is the map Model's name (default CafeteriaClash, no dots), found at ServerStorage.Maps.NAME
first and Workspace.NAME otherwise; manifest paths keep that location.

Writes <map>_map_meshes_NN.glb (at most 40 meshes and 60,000 triangles each) and
manifest.json: for every unique mesh its node name, triangle count, the centre of its
bounds in the union's local space, and the union paths that use it. Identical meshes are
uploaded once. Cafeteria Clash keeps the names it was uploaded with (cafeteria_map_meshes_NN,
meshes Cafe<Name>); other maps use their own name. Unions listed in KEEP_AS_UNION for the map
stay unions (Cafeteria Clash's textured shell wall faces: their brick material needs UVs).
"""

import argparse
import hashlib
import json
import os
import re

import glb
import rbxl
import solidmesh

KEEP_AS_UNION = {"CafeteriaClash": {"WallFace_E", "WallFace_W", "WallFace_S"}}
NAMES = {"CafeteriaClash": ("Cafe", "cafeteria_map_meshes")}
MAX_MESHES, MAX_TRIS = 40, 60000


def names(map_name):
    """Mesh name prefix and GLB file stem for a map: GrandmasBackyard, grandmas_backyard_map_meshes."""
    snake = re.sub(r"(?<!^)(?=[A-Z])", "_", map_name).lower()
    return NAMES.get(map_name, (map_name, snake + "_map_meshes"))


def map_root(paths, name):
    """The map's path prefix: ServerStorage.Maps.<name>. if that exists, else Workspace.<name>."""
    for root in ("ServerStorage.Maps." + name, "Workspace." + name):
        if root in paths:
            return root + "."
    raise SystemExit("map %s not found at ServerStorage.Maps.%s or Workspace.%s" % (name, name, name))


def collect(place_path, map_name):
    place = rbxl.Place(place_path)
    root = map_root({place.path(ref) for ref in place.class_of}, map_name)
    keep = KEEP_AS_UNION.get(map_name, set())
    blobs = {}
    for ref, cname in place.class_of.items():
        if cname != "UnionOperation":
            continue
        path = place.path(ref)
        if not path.startswith(root) or path.split(".")[-1] in keep:
            continue
        blob = place.shared_string(ref, "SolidMeshHolder")
        blobs.setdefault(blob, []).append(path)
    return blobs


def build(place_path, out_dir, map_name="CafeteriaClash"):
    prefix, stem = names(map_name)
    items, used = [], set()
    for blob, paths in sorted(collect(place_path, map_name).items(), key=lambda kv: sorted(kv[1])[0]):
        paths = sorted(paths)
        base = re.sub(r"[^A-Za-z0-9]", "", paths[0].split(".")[-1])[:40] or "Mesh"
        name, k = prefix + base, 2
        while name in used:
            name, k = "%s%s%d" % (prefix, base, k), k + 1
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
        fn = "%s_%02d.glb" % (stem, gi)
        size = glb.write_glb(os.path.join(out_dir, fn), [(it["name"], it["mesh"]) for it in group])
        print("%s: %d meshes, %d triangles, %d bytes" % (fn, len(group), sum(i["tris"] for i in group), size))
        for it in group:
            manifest.append({k: it[k] for k in ("name", "md5", "tris", "centre", "paths")} | {"file": fn})
    with open(os.path.join(out_dir, "manifest.json"), "w") as f:
        json.dump(manifest, f, indent=1)
    print("%d meshes for %d unions" % (len(manifest), sum(len(m["paths"]) for m in manifest)))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Turn one map's unions into GLB files for upload.")
    parser.add_argument("place", help="saved place file (.rbxl)")
    parser.add_argument("out_dir", help="where the GLBs and manifest.json go")
    parser.add_argument("--map", default="CafeteriaClash", help="map Model name (default CafeteriaClash)")
    args = parser.parse_args()
    if "." in args.map:
        parser.error("--map takes the map Model's name, which has no dots: %s" % args.map)
    build(args.place, args.out_dir, args.map)
