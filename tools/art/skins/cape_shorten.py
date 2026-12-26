"""Shortens the cape of a bucket-head skin in its source GLB, so the back leg clears the hem when running.

Why: the game does not animate the cape bones, so the cape is a stiff board on the chest. At full length (down to
the knees, 1 stud behind the body) the back boot swings through it. Ending it at the hips keeps it out of the legs.

Run (plain Python with numpy, or Blender's Python), from the repo root:
    python tools/art/skins/cape_shorten.py tools/art/skins/source/Forge.glb [out.glb]
Without an out path it rewrites the file. Only the places of the cape's points change (slid along the cape towards
its top); faces, colours, weights and bones stay. Run it once per file: a second run shortens again (git holds the
original).
"""
import json
import struct
import sys

import numpy as np

CAPE = ("Cape", "Cape hem")
KEEP = 0.66  # share of the cape's length that stays: the hem ends near hip height (1.79 studs on Sir Yapsalot) instead of the knees
CT = {5121: "B", 5123: "H", 5126: "f"}


def main(src, dst):
    raw = open(src, "rb").read()
    n = struct.unpack("<I", raw[12:16])[0]
    j = json.loads(raw[20:20 + n])
    body = bytearray(raw[20 + n + 8:])
    prims = [p for me in j["meshes"] for p in me["primitives"] if "JOINTS_0" in p["attributes"]]
    assert len(prims) == 1, "expected one skinned mesh"
    at = prims[0]["attributes"]

    def view(i):
        a = j["accessors"][i]
        bv = j["bufferViews"][a["bufferView"]]
        assert "byteStride" not in bv, "interleaved buffers are not handled"
        k = {"VEC3": 3, "VEC4": 4}[a["type"]]
        return bv.get("byteOffset", 0) + a.get("byteOffset", 0), np.dtype("<" + CT[a["componentType"]]), (a["count"], k)

    def read(i):
        off, dt, shape = view(i)
        return np.frombuffer(body, dt, shape[0] * shape[1], off).reshape(shape).copy()

    pos, jn, wt = read(at["POSITION"]).astype(float), read(at["JOINTS_0"]).astype(int), read(at["WEIGHTS_0"]).astype(float)
    names = [j["nodes"][i]["name"] for i in j["skins"][0]["joints"]]
    ids = [names.index(c) for c in CAPE]
    w = np.where(np.isin(jn, ids), wt, 0).sum(1)  # how much of each point is cape
    full = w > 0.5
    assert full.sum() > 50, "no cape found"
    # glTF: y is up. The cape runs from its top edge to its hem in the y-z plane.
    y = pos[full, 1]
    top = pos[full][y > y.max() - 0.15].mean(0)
    hem = pos[full][y < y.min() + 0.15].mean(0)
    top[0] = hem[0] = 0
    along = (hem - top) / np.linalg.norm(hem - top)
    slide = ((pos - top) @ along).clip(0) * (1 - KEEP)  # points above the top edge stay
    new = pos - (w * slide)[:, None] * along
    off, dt, shape = view(at["POSITION"])
    body[off:off + new.size * 4] = new.astype("<f").tobytes()
    acc = j["accessors"][at["POSITION"]]
    acc["min"], acc["max"] = [float(v) for v in new.astype("<f").min(0)], [float(v) for v in new.astype("<f").max(0)]
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * (-len(js) % 4)
    out = struct.pack("<4sII", b"glTF", 2, 12 + 8 + len(js) + 8 + len(body)) + struct.pack("<I4s", len(js), b"JSON") + js
    out += struct.pack("<I4s", len(body), b"BIN\0") + bytes(body)
    open(dst, "wb").write(out)
    print(f"CAPE_SHORTEN hem {pos[full, 1].min():.2f} -> {new[full, 1].min():.2f} studs up, "
          f"reach behind {-pos[full, 2].min():.2f} -> {-new[full, 2].min():.2f}, {int((w > 0.01).sum())} points moved, wrote {dst}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2] if len(sys.argv) > 2 else sys.argv[1])
