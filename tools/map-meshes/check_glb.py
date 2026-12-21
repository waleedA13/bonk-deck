"""Check the GLBs in Blender: every manifest mesh present, triangle counts equal, colours kept.

Reads every <map>_map_meshes_NN.glb in the out dir (cafeteria_map_meshes_NN for Cafeteria Clash).

Usage: blender -b --factory-startup --python check_glb.py -- <out dir>
"""

import bpy, sys, glob, json, os
d = sys.argv[sys.argv.index('--') + 1]
man = {m['name']: m for m in json.load(open(os.path.join(d, 'manifest.json')))}
res = {'files': 0, 'objects': 0, 'tri_mismatch': [], 'missing': [], 'colour_attr_missing': []}
seen = set()
for f in sorted(glob.glob(os.path.join(d, '*_map_meshes_*.glb'))):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    bpy.ops.import_scene.gltf(filepath=f)
    res['files'] += 1
    for o in bpy.data.objects:
        if o.type != 'MESH': continue
        res['objects'] += 1
        name = o.name.split('.')[0]
        seen.add(name)
        me = o.data
        me.calc_loop_triangles()
        tris = len(me.loop_triangles)
        if name not in man or man[name]['tris'] != tris:
            res['tri_mismatch'].append((name, tris, man.get(name, {}).get('tris')))
        if not me.color_attributes:
            res['colour_attr_missing'].append(name)
res['missing'] = sorted(set(man) - seen)
print('RESULT', json.dumps(res))
