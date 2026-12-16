"""Write meshes with vertex colours to a binary glTF (GLB) file, one node per mesh."""

import struct, json

def mesh_arrays(m):
    """Expand per-corner (position, normal, colour) into glTF vertices.

    Positions and normals are turned 180 degrees about Y (x and z negated). Roblox's GLB import
    turns the mesh the same amount the other way, so the uploaded mesh keeps the union's
    orientation. A turn keeps the triangle winding, so the faces still point outwards.
    """
    remap = {}; P = []; N = []; C = []; I = []
    for k in range(len(m['PI'])):
        key = (m['PI'][k], m['NI'][k], m['CI'][k] if m['CI'] else -1)
        idx = remap.get(key)
        if idx is None:
            idx = len(P); remap[key] = idx
            v = m['V'][key[0]]
            P.append((-v[0], v[1], -v[2]))
            n = m['N'][key[1]]
            l = (n[0]**2 + n[1]**2 + n[2]**2) ** 0.5
            N.append((-n[0]/l, n[1]/l, -n[2]/l) if l > 0 else (0.0, 1.0, 0.0))
            C.append(m['C'][key[2]] if key[2] >= 0 else (1.0, 1.0, 1.0))
        I.append(idx)
    return P, N, C, I

def write_glb(path, items):
    """items: list of (name, mesh dict). Each becomes its own node and mesh."""
    bin_ = bytearray(); views = []; accs = []; meshes = []; nodes = []
    def add_view(data, target):
        while len(bin_) % 4: bin_.append(0)
        views.append({'buffer': 0, 'byteOffset': len(bin_), 'byteLength': len(data), 'target': target})
        bin_.extend(data); return len(views) - 1
    def add_acc(view, ctype, count, typ, mn=None, mx=None):
        a = {'bufferView': view, 'componentType': ctype, 'count': count, 'type': typ}
        if mn is not None: a['min'] = mn; a['max'] = mx
        accs.append(a); return len(accs) - 1
    for name, m in items:
        P, N, C, I = mesh_arrays(m)
        pv = add_view(b''.join(struct.pack('<3f', *p) for p in P), 34962)
        mn = [min(p[i] for p in P) for i in range(3)]; mx = [max(p[i] for p in P) for i in range(3)]
        pa = add_acc(pv, 5126, len(P), 'VEC3', mn, mx)
        na = add_acc(add_view(b''.join(struct.pack('<3f', *n) for n in N), 34962), 5126, len(N), 'VEC3')
        ca = add_acc(add_view(b''.join(struct.pack('<3f', *c) for c in C), 34962), 5126, len(C), 'VEC3')
        if len(P) < 65536:
            ia = add_acc(add_view(struct.pack('<%dH' % len(I), *I), 34963), 5123, len(I), 'SCALAR')
        else:
            ia = add_acc(add_view(struct.pack('<%dI' % len(I), *I), 34963), 5125, len(I), 'SCALAR')
        meshes.append({'name': name, 'primitives': [{'attributes': {'POSITION': pa, 'NORMAL': na, 'COLOR_0': ca}, 'indices': ia, 'material': 0}]})
        nodes.append({'name': name, 'mesh': len(meshes) - 1})
    while len(bin_) % 4: bin_.append(0)
    gltf = {'asset': {'version': '2.0'}, 'scene': 0, 'scenes': [{'nodes': list(range(len(nodes)))}],
            'nodes': nodes, 'meshes': meshes, 'accessors': accs, 'bufferViews': views,
            'buffers': [{'byteLength': len(bin_)}],
            'materials': [{'name': 'Cafeteria', 'pbrMetallicRoughness': {'baseColorFactor': [1, 1, 1, 1], 'metallicFactor': 0, 'roughnessFactor': 1}}]}
    js = json.dumps(gltf, separators=(',', ':')).encode()
    while len(js) % 4: js += b' '
    out = struct.pack('<III', 0x46546C67, 2, 12 + 8 + len(js) + 8 + len(bin_))
    out += struct.pack('<II', len(js), 0x4E4F534A) + js + struct.pack('<II', len(bin_), 0x004E4942) + bytes(bin_)
    open(path, 'wb').write(out)
    return len(out)
