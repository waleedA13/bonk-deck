"""Smooths Capy Bara-Ba's bone weights round the shoulders and hips, in the source GLB itself.

Why: his suit is one continuous skin. At the armpits and hips the weights jumped from one bone to the next between
points 0.06 studs apart, so raised arms and tucked knees stretched those edges up to 6.7 times (the other skins are
built from separate shells and stay under 2.4). This spreads each jump over the neighbouring points.

Run (plain Python with numpy, or Blender's Python; no Blender scene needed), from the repo root:
    python tools/art/skins/capy_weights.py tools/art/skins/source/CapyBaraBa.glb [out.glb]
Without an out path it rewrites the file. Only JOINTS_0 and WEIGHTS_0 change: same points, faces and colours.
Running it again smooths further, so run it once on the original file (git holds it).
"""
import json
import struct
import sys

import numpy as np

JOINTS = ("Upper arm.L", "Upper arm.R", "Thigh.L", "Thigh.R")  # smooth round these joints
RADIUS = 0.75   # studs round each joint that take part
ROUNDS = 24     # smoothing passes; each spreads a jump about one edge further
KEEP = 4        # bones per point at most (Roblox reads 4)
CT = {5121: "B", 5123: "H", 5126: "f"}


def main(src, dst):
    raw = bytearray(open(src, "rb").read())
    n = struct.unpack("<I", raw[12:16])[0]
    j = json.loads(raw[20:20 + n])
    base = 20 + n + 8
    prims = [p for me in j["meshes"] for p in me["primitives"] if "JOINTS_0" in p["attributes"]]
    assert len(prims) == 1, "expected one skinned mesh"
    at = prims[0]["attributes"]

    def view(i):
        a = j["accessors"][i]
        bv = j["bufferViews"][a["bufferView"]]
        assert "byteStride" not in bv, "interleaved buffers are not handled"
        k = {"SCALAR": 1, "VEC3": 3, "VEC4": 4}[a["type"]]
        off = base + bv.get("byteOffset", 0) + a.get("byteOffset", 0)
        dt = np.dtype("<" + CT[a["componentType"]])
        return off, dt, (a["count"], k), a

    def read(i):
        off, dt, shape, _ = view(i)
        return np.frombuffer(raw, dt, shape[0] * shape[1], off).reshape(shape).copy()

    pos, jn, wt = read(at["POSITION"]).astype(float), read(at["JOINTS_0"]).astype(int), read(at["WEIGHTS_0"]).astype(float)
    assert view(at["WEIGHTS_0"])[1] == np.dtype("<f"), "weights must be floats"
    tris = read(prims[0]["indices"]).reshape(-1, 3)
    skin = j["skins"][0]
    names = [j["nodes"][i]["name"] for i in skin["joints"]]
    a = j["accessors"][skin["inverseBindMatrices"]]
    bv = j["bufferViews"][a["bufferView"]]
    mats = np.frombuffer(raw, "<f", a["count"] * 16, base + bv.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, 4, 4)
    place = np.array([np.linalg.inv(m.T)[:3, 3] for m in mats])  # glTF stores matrices by column

    # One row of weights per place in space, so points doubled at colour edges stay together.
    key = {}
    vid = np.array([key.setdefault(tuple(np.round(p, 4)), len(key)) for p in pos])
    full = np.zeros((len(key), len(names)))
    for k in range(4):
        np.add.at(full, (vid, jn[:, k]), wt[:, k])
    counts = np.bincount(vid, minlength=len(key))[:, None]
    full /= counts
    full /= full.sum(1, keepdims=True)
    wp = np.zeros((len(key), 3))
    wp[vid] = pos
    edges = set()
    for t in vid[tris]:
        for u, v in ((t[0], t[1]), (t[1], t[2]), (t[2], t[0])):
            if u != v:
                edges.add((min(u, v), max(u, v)))
    e = np.array(sorted(edges))
    near = np.zeros(len(key), bool)
    for name in JOINTS:
        near |= np.linalg.norm(wp - place[names.index(name)], axis=1) < RADIUS
    deg = np.bincount(e.ravel(), minlength=len(key))[:, None].astype(float)
    start = full.copy()
    for _ in range(ROUNDS):
        acc = np.zeros_like(full)
        np.add.at(acc, e[:, 0], full[e[:, 1]])
        np.add.at(acc, e[:, 1], full[e[:, 0]])
        smooth = 0.5 * full + 0.5 * acc / np.maximum(deg, 1)
        full[near] = smooth[near]
    # keep the strongest KEEP bones per place
    order = np.argsort(-full, axis=1)[:, :KEEP]
    top = np.take_along_axis(full, order, 1)
    top[top < 0.005] = 0
    top /= top.sum(1, keepdims=True)
    order[top == 0] = 0
    new_j, new_w = order[vid], top[vid]
    assert np.abs(new_w.sum(1) - 1).max() < 1e-6 and (new_w >= 0).all()
    off, dt, shape, _ = view(at["JOINTS_0"])
    raw[off:off + new_j.size * dt.itemsize] = new_j.astype(dt).tobytes()
    off, dt, shape, _ = view(at["WEIGHTS_0"])
    raw[off:off + new_w.size * 4] = new_w.astype("<f").tobytes()
    open(dst, "wb").write(raw)
    moved = int((np.abs(full - start).max(1) > 0.01).sum())
    print(f"CAPY_WEIGHTS {moved} of {len(key)} places changed, most bones on one point {int((top > 0).sum(1).max())}, wrote {dst}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else sys.argv[1])
