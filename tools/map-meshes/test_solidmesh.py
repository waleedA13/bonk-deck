"""Specs for the union mesh decoder and the GLB writer.

Run: python3 -m unittest discover -s tools/map-meshes -p "test_*.py"
"""

import json
import os
import struct
import tempfile
import unittest

import glb
import solidmesh

# Render mesh of the union Pillar_8 (a 5.18 x 0.925 x 5.18 slab), copied from the Test place.
PILLAR_8 = bytes.fromhex(
    "0301e504000000000000e5040000536f6c69644d6573680000000010000000000000008fc225409a99993d8fc225c08f"
    "c225409a99993d8fc225408fc225409a9999bd8fc225c08fc225409a9999bd8fc225408fc225c09a99993d8fc225408f"
    "c225c09a99993d8fc225c08fc225c09a9999bd8fc225408fc225c09a9999bd8fc225c0b81e25c09a99993db81e25c0b8"
    "1e25c09a99993db81e2540b81e25c09699593fb81e25c0b81e25c09699593fb81e2540b81e25409a99993db81e25c0b8"
    "1e25409a99993db81e2540b81e25409699593fb81e25c0b81e25409699593fb81e254023000000000000000000803f00"
    "0000000000000000000000000000000000803f000080bf000000000000000000000000000080bf000000000000000000"
    "000000000080bf000000000000803f00000000000000000000803f00000000000000000000803f000000000000000000"
    "00803f00000000000000000000803f00000000000000000000803f00000000000000000000803f000000000000000000"
    "00803f00000000000000000000803f00000000000000000000803f00000000000000000000803f000000000000000000"
    "00803f00000000000000000000803f00000000000080bf0000000000000000000080bf0000000000000000000080bf00"
    "000000000000000000803f00000000000000000000803f00000000000000000000803f00000000000000000000000000"
    "00803f0000000000000000000000000000803f00000000000000000000803f00000000000000000000803f0000000000"
    "0000000000803f000080bf00000000000000000000000000000000000080bf0000000000000000000080bf0000000000"
    "000000000080bf0000000000000000000080bf0000803f000000000000000000000000000000001a00000000000000d1"
    "d0d03dd1d0d03db9b8383ed2d0d03dd2d0d03db9b8383ed2d0d03dd2d0d03db9b8383ed2d0d03dd2d0d03db9b8383ed2"
    "d0d03dd2d0d03db9b8383ed2d0d03dd2d0d03db9b8383ed1d0d03dd1d0d03db9b8383ed1d0d03dd1d0d03db9b8383ed1"
    "d0d03dd1d0d03db9b8383ed2d0d03dd2d0d03db9b8383ed2d0d03dd2d0d03db9b8383ed2d0d03dd2d0d03db9b8383ed2"
    "d0d03dd2d0d03db9b8383e0000803ffdfcfc3eb6b6363f0000803ffdfcfc3eb7b6363f0000803ffdfcfc3eb7b6363f00"
    "00803ffdfcfc3eb6b6363f0000803ffdfcfc3eb7b6363f0000803ffdfcfc3eb7b6363f0000803ffdfcfc3eb7b6363f00"
    "00803ffdfcfc3eb6b6363f0000803ffdfcfc3eb7b6363f0000803ffdfcfc3eb7b6363f0000803ffdfcfc3eb6b6363f00"
    "00803ffdfcfc3eb7b6363f0000803ffdfcfc3eb7b6363f5400000000000000000101007f027e037f0001027e0101007f"
    "02007b04007c01027b070079027e05037d7f057b097c770804757f0c750b0178047f7c7d0c7c027d04027f7e047b7f06"
    "7c7e04027b7e03017c02027e04007c05007e015400000000000000000000000000010000000000010000000000010000"
    "0000000100000000000100017f00027e03017c05017a0007790801770a0175000c01010101010101000001010001017e"
    "790a760b0101017f007800007e0c74000000000000000054000000000000000000000000000000000000000000000000"
    "000000000000000000000000000000017f00027e03017c05017a0007790801770a0175000c010101017e037d0000047c"
    "0005017a0007790801770a7600000000000b75"
)


class DecodeIndexTest(unittest.TestCase):
    def test_one_byte_steps_are_signed_7_bit(self):
        out, end = solidmesh.decode_idx(bytes([0x01, 0x01, 0x7F, 0x40]), 0, 4)
        self.assertEqual(out, [1, 2, 1, -63])
        self.assertEqual(end, 4)

    def test_three_byte_steps_are_signed_23_bit(self):
        data = bytes([0x80, 0x00, 0x44, 0xFF, 0xFF, 0xBC, 0x80, 0x13, 0x9B])
        out, end = solidmesh.decode_idx(data, 0, 3)
        self.assertEqual(out, [68, 0, 5019])
        self.assertEqual(end, 9)


class ParseTest(unittest.TestCase):
    def setUp(self):
        self.mesh = solidmesh.parse(PILLAR_8)

    def test_counts(self):
        self.assertEqual(len(self.mesh["V"]), 16)
        self.assertEqual(len(self.mesh["N"]), 35)
        self.assertEqual(len(self.mesh["C"]), 26)
        self.assertEqual(len(self.mesh["PI"]), 84)  # 28 triangles

    def test_indices_in_range(self):
        self.assertTrue(all(0 <= i < 16 for i in self.mesh["PI"]))
        self.assertTrue(all(0 <= i < 35 for i in self.mesh["NI"]))
        self.assertTrue(all(0 <= i < 26 for i in self.mesh["CI"]))

    def test_colours_are_the_palette_hex(self):
        hexes = {"%02X%02X%02X" % tuple(round(c * 255) for c in rgb) for rgb in self.mesh["C"]}
        self.assertEqual(hexes, {"FF7EB6", "1A1A2E"})

    def test_bounds_match_union_size(self):
        xs, ys, zs = zip(*self.mesh["V"])
        self.assertAlmostEqual(max(xs) - min(xs), 5.18, places=4)
        self.assertAlmostEqual(max(ys) - min(ys), 0.925, places=4)
        self.assertAlmostEqual(max(zs) - min(zs), 5.18, places=4)

    def test_rejects_other_blobs(self):
        with self.assertRaises(ValueError):
            solidmesh.parse(b"CSGPHS" + bytes(30))


class GlbTest(unittest.TestCase):
    def test_round_trip_counts_and_colours(self):
        mesh = solidmesh.parse(PILLAR_8)
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "pillar.glb")
            glb.write_glb(path, [("CafePillar8", mesh)])
            data = open(path, "rb").read()
        magic, version, total = struct.unpack_from("<III", data, 0)
        self.assertEqual((magic, version, total), (0x46546C67, 2, len(data)))
        jlen = struct.unpack_from("<I", data, 12)[0]
        gltf = json.loads(data[20 : 20 + jlen])
        prim = gltf["meshes"][0]["primitives"][0]
        self.assertEqual(gltf["nodes"][0]["name"], "CafePillar8")
        self.assertEqual(gltf["accessors"][prim["indices"]]["count"], 84)
        self.assertEqual(set(prim["attributes"]), {"POSITION", "NORMAL", "COLOR_0"})
        # Colours are written as stored (sRGB numbers), never converted to linear.
        binary = data[20 + jlen + 8 :]
        acc = gltf["accessors"][prim["attributes"]["COLOR_0"]]
        view = gltf["bufferViews"][acc["bufferView"]]
        cols = struct.unpack_from("<%df" % (acc["count"] * 3), binary, view["byteOffset"])
        hexes = {"%02X%02X%02X" % tuple(round(c * 255) for c in cols[i : i + 3]) for i in range(0, len(cols), 3)}
        self.assertEqual(hexes, {"FF7EB6", "1A1A2E"})

    def test_positions_are_turned_half_way_round_y(self):
        # Roblox's GLB import turns meshes 180 degrees about Y (glTF faces +Z, Roblox faces -Z).
        # The writer turns them the other way first, so the MeshPart lines up with the union.
        tri = {
            "V": [(1.0, 2.0, 3.0), (4.0, 2.0, 3.0), (1.0, 5.0, 3.0)],
            "N": [(0.0, 0.0, 1.0)],
            "C": [(1.0, 0.0, 0.0)],
            "PI": [0, 1, 2],
            "NI": [0, 0, 0],
            "CI": [0, 0, 0],
        }
        with tempfile.TemporaryDirectory() as d:
            path = os.path.join(d, "tri.glb")
            glb.write_glb(path, [("Tri", tri)])
            data = open(path, "rb").read()
        jlen = struct.unpack_from("<I", data, 12)[0]
        gltf = json.loads(data[20 : 20 + jlen])
        binary = data[20 + jlen + 8 :]
        prim = gltf["meshes"][0]["primitives"][0]["attributes"]

        def read(name):
            acc = gltf["accessors"][prim[name]]
            off = gltf["bufferViews"][acc["bufferView"]]["byteOffset"]
            return [struct.unpack_from("<3f", binary, off + 12 * i) for i in range(acc["count"])]

        self.assertEqual(read("POSITION"), [(-1.0, 2.0, -3.0), (-4.0, 2.0, -3.0), (-1.0, 5.0, -3.0)])
        self.assertEqual(read("NORMAL"), [(-0.0, 0.0, -1.0)] * 3)

if __name__ == "__main__":
    unittest.main()
