"""blender -b --factory-startup --python build.py -- <mode> [args]
  render <folder> [views...] [--noshadow] [--w 1280]     look-dev pictures from the pads and storm centres (an unknown view stops with an error)
  export <folder>                                        the checks, then GLBs, manifest.json and placements.json
  check                                                  every rule check (check_kit.py)"""
import json, math, os, pickle, sys, time
sys.dont_write_bytecode = True
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path[:0] = [HERE, os.path.join(HERE, 'plan')]
import kit, kit_bake  # noqa: E402
from kit_bake import Item, Studio, bake  # noqa: E402
from kit_lib import Mesh, rect, hx  # noqa: E402
from palette import RESERVED  # noqa: E402
from layout import ALCOVE, EYE, SPAWNS, STORMS, sun_dir  # noqa: E402

VIEWS = {f'spawn-{i}': dict(eye=(x, EYE, z), face=f) for i, x, z, f in SPAWNS}
for (n, x, z, _), (tag, f) in zip(STORMS, (('storm-main', 75), ('storm-e', 270), ('storm-sw', 60))):
    VIEWS[tag] = dict(eye=(x, EYE, z), face=f)
VIEWS.update({'storm-main-w': dict(eye=(-43, EYE, 8.5), face=262), 'storm-main-n': dict(eye=(-43, EYE, 8.5), face=20), 'storm-e-s': dict(eye=(45.5, EYE, -3.5), face=190), 'storm-e-n': dict(eye=(45.5, EYE, -3.5), face=335), 'storm-sw-n': dict(eye=(-18, EYE, 15), face=335),
              'tray': dict(eye=(19.5, EYE, -24.5), face=186), 'tray-n': dict(eye=(14, EYE, -15), face=12), 'inside-n': dict(eye=(9, EYE, 19), face=0), 'inside-s': dict(eye=(9, EYE, -6), face=180), 'overview': dict(eye=(-26, 112, 138), at=(-2, -4, 2), fov=50),
              'overview-n': dict(eye=(40, 95, 140), at=(6, 0, 0), fov=48)})


def shell():
    """the shell Parts that stay visible: grout behind the tiles and the glass"""
    from kit_pics import T, F as _F
    m = Mesh()
    g = kit_bake.mix(T[2], T[3], .35) if hasattr(kit_bake, 'mix') else T[2]
    m.sheet([(rect(-67, -4, 67, 60), g)], (0, 0, -50), (1, 0, 0), (0, 1, 0))
    m.sheet([(rect(-50, -4, 52, 60), g)], (65, 0, 0), (0, 0, 1), (0, 1, 0))
    glass = Mesh().sheet([(rect(-65, 0, 65, 15), hx('#DDF3F2'))], (0, 0, 50), (-1, 0, 0), (0, 1, 0))
    glass.sheet([(rect(-65, 0, 65, 15), hx('#DDF3F2'))], (0, 0, 50.4), (1, 0, 0), (0, 1, 0))
    a = Item('Grout', m.triangulate(), group='Shell', cast=False, refine=(.05, 3, 2))
    b = Item('Glass', glass.triangulate(), group='Shell', cast=False, ao=0)
    b.glass = .13
    return [a, b]


def baked(log=True):
    t = time.time()
    its = kit.items()
    raw = {i.name: i.mesh.tris() for i in its}
    sh = shell()
    bake([i for i in its] + sh[:1])
    kit_bake.keep_clear(its, [hx(h) for h in (*RESERVED.values(), '#F58CD0', '#D8438C')], {'Plate', 'ToasterTray', 'ColdLine'})
    sh[1].sky = [[0.0] * 3 for _ in sh[1].mesh.F]
    if log:
        tot = sum(i.mesh.tris() * len(i.places) for i in its)
        print(f'BUILT {len(its)} meshes, {sum(len(i.places) for i in its)} placed, {tot} triangles placed ({sum(raw[i.name] * len(i.places) for i in its)} before the painted shade), {time.time() - t:.0f} s', flush=True)
        for i in sorted(its, key=lambda i: -i.mesh.tris() * len(i.places))[:22]:
            print('  TOP', i.name, i.mesh.tris(), 'x', len(i.places), '=', i.mesh.tris() * len(i.places), 'raw', raw[i.name])
    return its, sh


SETS = (('01', ('Microwave', 'Plate', 'Toaster', 'Fridge')), ('02', ('Cover',)), ('03', ('Ground', 'Loose')), ('04', ('Walls', 'Guard', 'Room')))


def export(its, out):
    """one GLB per set, manifest.json (what check_glb.py and the uploader read) and placements.json (what the Studio placer reads)"""
    sys.path.insert(0, os.path.dirname(HERE))
    from glb import write_glb
    os.makedirs(out, exist_ok=True)
    man, places = [], []
    for num, groups in SETS:
        rows = []
        for it in its:
            if it.group not in groups:
                continue
            name = 'MicrowaveKitchen' + it.name
            lo, hi = it.mesh.bounds()
            d = kit_bake.arrays(it.mesh)
            rows.append((name, d))
            man.append(dict(name=name, set=num, tris=len(d['PI']) // 3, size=[round(b - a, 4) for a, b in zip(lo, hi)], centre_from_origin=[round((a + b) / 2, 4) for a, b in zip(lo, hi)]))
            for q in kit_bake.placed(it):
                places.append(dict(mesh=name, folder='03_Hooks/SpinningPlate' if it.group == 'Plate' else '04_Dressing/' + it.group, material='Neon' if it.neon else 'SmoothPlastic',
                                   color=kit.NEON.get(it.name) or kit.TINT.get(it.name, '#FFFFFF'), shadow=bool(it.cast and not it.neon), **q))
        size = write_glb(os.path.join(out, f'microwave_kitchen_map_meshes_{num}.glb'), rows)
        print(f'GLB {num}: {len(rows)} meshes, {size / 1e6:.2f} MB', groups)
    json.dump(man, open(os.path.join(out, 'manifest.json'), 'w'), indent=1)
    json.dump(places, open(os.path.join(out, 'placements.json'), 'w'), indent=0)
    print('EXPORTED', len(man), 'meshes,', len(places), 'places ->', out)


if __name__ == '__main__':
    a = sys.argv[sys.argv.index('--') + 1:]
    mode = a.pop(0)
    if mode == 'render':
        out = a.pop(0)
        w = int(a[a.index('--w') + 1]) if '--w' in a else 1280
        if '--w' in a:
            del a[a.index('--w'):a.index('--w') + 2]
        ns = '--noshadow' in a
        names = [x for x in a if not x.startswith('--')] or [f'spawn-{i}' for i in range(1, 7)]
        wrong = [n for n in names if n not in VIEWS] + [x for x in a if x.startswith('--') and x != '--noshadow']
        if wrong:
            sys.exit(f'ERROR: unknown view or option {", ".join(wrong)}. Views: {", ".join(VIEWS)}')
        os.makedirs(out, exist_ok=True)
        its, sh = baked()
        st = Studio(its + sh, sun_dir(), (w, w * 9 // 16), 48)
        for n in names:
            st.shot(os.path.join(out, n), **VIEWS[n], shadows=True)
            if ns and n.startswith('spawn'):
                st.shot(os.path.join(out, n + '-noshadow'), **VIEWS[n], shadows=False)
        print('RENDERED', len(names))
    elif mode in ('check', 'export'):
        its, _ = baked()
        import check_kit
        bad = check_kit.run(its, None)
        if mode == 'export':
            export(its, a.pop(0))
        sys.exit(1 if bad else 0)
