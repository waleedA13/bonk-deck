"""Decode the render mesh Roblox stores for a union (the SolidMeshHolder shared string).

Layout, worked out from the Test place's 254 unions (every blob decodes to its last byte):

    u8 3, u8 1, u32 size, u32 0, u32 size     header; size = bytes after these 14
    "SolidMesh", u32 0
    u64 nV,  nV  x float32[3]   positions, in the union's local space
    u64 nN,  nN  x float32[3]   normals
    u64 nUV, nUV x float32[2]   UVs (0 in every union here)
    u64 nC,  nC  x float32[3]   colours, stored as the sRGB numbers of the part colours
    4 x (u64 count, steps)      corner indices into positions, normals, UVs, colours

Each index array is a running sum of steps starting at 0. A step below 0x80 is one byte,
a signed 7-bit value (0x40 to 0x7F are negative). A byte of 0x80 or more starts a 3-byte
big-endian step whose low 23 bits are a signed value.
"""

import struct


def decode_idx(b, p, count):
    out = [0] * count
    acc = 0
    for i in range(count):
        x = b[p]
        if x < 0x80:
            d = x - 0x80 if x >= 0x40 else x
            p += 1
        else:
            v = ((x & 0x7F) << 16) | (b[p + 1] << 8) | b[p + 2]
            d = v - 0x800000 if v >= 0x400000 else v
            p += 3
        acc += d
        out[i] = acc
    return out, p


def parse(b):
    if len(b) < 35 or b[:2] != b"\x03\x01" or b[14:23] != b"SolidMesh":
        raise ValueError("not a SolidMesh blob")
    p = 27

    def u64():
        nonlocal p
        v = struct.unpack_from("<Q", b, p)[0]
        p += 8
        return v

    def floats(n, width):
        nonlocal p
        fmt = "<%df" % width
        out = [struct.unpack_from(fmt, b, p + 4 * width * i) for i in range(n)]
        p += 4 * width * n
        return out

    V = floats(u64(), 3)
    N = floats(u64(), 3)
    UV = floats(u64(), 2)
    C = floats(u64(), 3)
    arrays = []
    for _ in range(4):
        cnt = u64()
        a, p = decode_idx(b, p, cnt)
        arrays.append(a)
    if p != len(b):
        raise ValueError("trailing bytes: read %d of %d" % (p, len(b)))
    return {"V": V, "N": N, "UV": UV, "C": C, "PI": arrays[0], "NI": arrays[1], "UI": arrays[2], "CI": arrays[3]}
