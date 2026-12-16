"""Minimal reader for Roblox binary place files: instance classes, names, parents, shared strings."""

import struct


def lz4_block(src):
    dst = bytearray()
    i, n = 0, len(src)
    while i < n:
        t = src[i]
        i += 1
        lit = t >> 4
        if lit == 15:
            while True:
                x = src[i]
                i += 1
                lit += x
                if x != 255:
                    break
        dst += src[i : i + lit]
        i += lit
        if i >= n:
            break
        off = src[i] | (src[i + 1] << 8)
        i += 2
        ml = t & 15
        if ml == 15:
            while True:
                x = src[i]
                i += 1
                ml += x
                if x != 255:
                    break
        ml += 4
        start = len(dst) - off
        for k in range(ml):
            dst.append(dst[start + k])
    return bytes(dst)


def chunks(data):
    if data[:8] != b"<roblox!":
        raise ValueError("not a binary Roblox file")
    p = 32
    while p < len(data):
        name = data[p : p + 4]
        clen, ulen = struct.unpack_from("<II", data, p + 4)
        p += 16
        if clen:
            raw = data[p : p + clen]
            p += clen
            if raw[:4] == b"\x28\xb5\x2f\xfd":
                import zstandard  # only needed for zstd-compressed chunks

                body = zstandard.ZstdDecompressor().decompress(raw, max_output_size=ulen)
            else:
                body = lz4_block(raw)
        else:
            body = data[p : p + ulen]
            p += ulen
        yield name, body
        if name == b"END\x00":
            break


def _interleaved(b, off, count):
    planes = [b[off + k * count : off + (k + 1) * count] for k in range(4)]
    vals = [(planes[0][i] << 24) | (planes[1][i] << 16) | (planes[2][i] << 8) | planes[3][i] for i in range(count)]
    return vals, off + 4 * count


def _refs(b, off, count):
    vals, off = _interleaved(b, off, count)
    out, acc = [], 0
    for v in vals:
        acc += (v >> 1) ^ -(v & 1)
        out.append(acc)
    return out, off


class Place:
    def __init__(self, path):
        data = open(path, "rb").read()
        classes, self.names, self.parent, self.shared, self.sstr = {}, {}, {}, {}, []
        for name, body in chunks(data):
            if name == b"SSTR":
                p = 4
                cnt = struct.unpack_from("<I", body, p)[0]
                p += 4
                for _ in range(cnt):
                    p += 16
                    n = struct.unpack_from("<I", body, p)[0]
                    p += 4
                    self.sstr.append(body[p : p + n])
                    p += n
            elif name == b"INST":
                cid, n = struct.unpack_from("<iI", body, 0)
                cname = body[8 : 8 + n].decode()
                p = 8 + n + 1
                cnt = struct.unpack_from("<I", body, p)[0]
                r, _ = _refs(body, p + 4, cnt)
                classes[cid] = (cname, r)
            elif name == b"PROP":
                cid, n = struct.unpack_from("<iI", body, 0)
                pname = body[8 : 8 + n].decode()
                p = 8 + n
                ptype = body[p]
                p += 1
                _, r = classes[cid]
                if ptype == 0x01 and pname == "Name":
                    for ref in r:
                        n = struct.unpack_from("<I", body, p)[0]
                        p += 4
                        self.names[ref] = body[p : p + n].decode("utf-8", "replace")
                        p += n
                elif ptype == 0x1C:
                    idx, _ = _interleaved(body, p, len(r))
                    for ref, i in zip(r, idx):
                        self.shared.setdefault(ref, {})[pname] = i
            elif name == b"PRNT":
                cnt = struct.unpack_from("<I", body, 1)[0]
                ch, p = _refs(body, 5, cnt)
                pa, _ = _refs(body, p, cnt)
                self.parent.update(zip(ch, pa))
        self.class_of = {ref: cname for cname, refs in classes.values() for ref in refs}

    def path(self, ref):
        parts = []
        while ref in self.names:
            parts.append(self.names[ref])
            ref = self.parent.get(ref)
        return ".".join(reversed(parts))

    def shared_string(self, ref, prop):
        i = self.shared.get(ref, {}).get(prop)
        return None if i is None else self.sstr[i]
