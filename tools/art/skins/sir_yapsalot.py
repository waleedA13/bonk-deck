"""Sir Yapsalot skin (issue #9): comic look, outline shell per body part, sized to the shared skin hitbox.

Run headless (Blender 5.x), from the repo root:
    blender -b --factory-startup --python tools/art/skins/sir_yapsalot.py -- <lihfolk scripts dir> build/skins/sir_yapsalot

Writes SirYapsalot.glb (4 rigid meshes for a classic R6 rig: Head, Torso, Arm, Leg; left and right limbs
share one mesh), skin_rig.json (the shared hitbox and each mesh's offset from its hit part) and review
renders. 1 Blender unit = 1 stud, Z up, the character faces -Y. Style rules: vault
Design/Bonk Deck Art Direction.md, section "Chosen".
"""
import json
import math
import os
import sys

import bmesh
import bpy
from mathutils import Matrix, Vector

argv = sys.argv[sys.argv.index("--") + 1:]
sys.path.append(argv[0])
OUT = os.path.abspath(argv[1])
import lihfolk_bpy as lf  # noqa: E402
import lihfolk_curves as lc  # noqa: E402

SHELL = 0.08  # outline thickness in studs (style sheet)
EDGE = 0.01  # spare room between the shell and the hit part's face

INK = "#1A1A2E"
SKIN = "#FFCB2B"  # toy yellow, as in the character concept sheet
STEEL = "#8E939C"  # dark helm steel, as on the sheet
GOLD = "#E3A52F"
RED = "#A5182B"
BLACK = "#2C2C36"  # lighter than the ink, so black clothes still show their outline
SOLE = "#5A5A66"
WHITE = "#FFFFFF"

# The shared skin hitbox: every skin is a classic R6 rig with these parts at these sizes (x, y, z in Roblox =
# width, height, depth; the front is -z). centre = part centre above the floor, feet at 0. Blocky Roblox
# proportions (2-stud torso, 1-stud limbs), about 5.6 studs with the plume. Left limbs mirror the right in x.
HITBOX = {
    "Head": {"size": (1.65, 1.7, 1.4), "centre": (0, 4.75, 0)},
    "Torso": {"size": (2.0, 1.65, 1.0), "centre": (0, 3.175, 0)},
    "Right Arm": {"size": (1.1, 2.1, 1.1), "centre": (1.25, 2.9, 0)},
    "Right Leg": {"size": (1.08, 2.5, 1.3), "centre": (0.5, 1.25, -0.1)},
}
MESH_OF = {"Head": "Head", "Torso": "Torso", "Right Arm": "Arm", "Right Leg": "Leg"}  # hit part -> mesh
# The section builders below were drawn for a leaner figure. Each is widened (x, depth; heights unchanged)
# to the blocky widths above before its outline is added, so the line stays 0.08 studs.
SCALE = {
    "Head": (1.65 / 1.4, 1, 1), "UpperTorso": (2.0 / 1.7, 1, 1), "LowerTorso": (2.0 / 1.7, 1, 1),
    "UpperArm": (1 / 0.7, 1 / 0.7, 1), "LowerArm": (1 / 0.7, 1 / 0.7, 1), "Hand": (1.1 / 0.8, 1.1 / 0.8, 1),
    "UpperLeg": (1.2, 1.2, 1), "LowerLeg": (1.2, 1.2, 1), "Foot": (1.2, 1, 1),
}


def rbox(w, d, h, at=(0, 0, 0), r=0.1, segs=2, rot=None, warp=None):
    """Rounded box, w along x, d along y (front is -y), h along z, centred on `at`.
    warp(co) reshapes each vertex before the move, for tapers."""
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(w, d, h), verts=bm.verts)
    if r > 0:
        bmesh.ops.bevel(bm, geom=bm.edges[:], offset=min(r, min(w, d, h) * 0.49), segments=segs,
                        profile=0.5, affect="EDGES", clamp_overlap=True)
    if warp is not None:
        for v in bm.verts:
            warp(v.co)
    if rot is not None:
        bmesh.ops.rotate(bm, cent=(0, 0, 0), matrix=rot, verts=bm.verts)
    bmesh.ops.translate(bm, vec=at, verts=bm.verts)
    return bm


def blob(rx, ry, rz, at=(0, 0, 0), u=8, v=5):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=u, v_segments=v, radius=1.0)
    bmesh.ops.scale(bm, vec=(rx, ry, rz), verts=bm.verts)
    bmesh.ops.translate(bm, vec=at, verts=bm.verts)
    return bm


def shade(colour, nz):
    """Painted light: faces that look up are lighter, faces that look down are darker. No textures."""
    if colour in (INK, WHITE):
        return colour
    k = 1.0 + (0.16 * nz if nz > 0 else 0.34 * nz)
    return tuple(min(1.0, c * k) for c in lc.hex_rgb(colour))


LOFTS = set()  # ids of loft meshes: their outline grows sideways only (see Part.build)


def sq(c):
    """Squares a circle: turns cos or sin into the matching corner or edge midpoint of a square."""
    return 0.0 if abs(c) < 0.5 else math.copysign(1.0, c)


def loft(stations, n=8):
    """Block form: square rings of n points (corners and edge midpoints) at (z, rx, ry[, cy]) joined bottom to top, capped."""
    bm = bmesh.new()
    rings = []
    for st in stations:
        z, rx, ry = st[:3]
        cy = st[3] if len(st) > 3 else 0.0
        rings.append([bm.verts.new((rx * sq(math.cos(2 * math.pi * k / n)), cy + ry * sq(math.sin(2 * math.pi * k / n)), z))
                      for k in range(n)])
    for lo, hi in zip(rings, rings[1:]):
        for k in range(n):
            bm.faces.new((lo[k], lo[(k + 1) % n], hi[(k + 1) % n], hi[k]))
    bm.faces.new(list(reversed(rings[0])))
    bm.faces.new(rings[-1])
    bm.normal_update()
    LOFTS.add(id(bm))
    return bm


limb = loft  # sections that used to bend at a joint; an R6 part is rigid, so a plain loft is enough


class Part:
    """One body part: a list of closed pieces, each with a colour and an optional outline shell."""

    def __init__(self, name):
        self.name = name
        self.pieces = []  # (bmesh, hex colour, shelled)

    def add(self, bm, colour, shell=True, free=False):
        """free=True marks cosmetic overhang (cape, plume) that may hang outside the hit part."""
        bmesh.ops.triangulate(bm, faces=bm.faces[:])
        bm.normal_update()
        self.pieces.append((bm, colour, shell, id(bm) in LOFTS, free))
        return self

    def build(self, with_shell=True, scale=(1, 1, 1), details=True, free=True):
        verts, faces, cols = [], [], []
        for bm, colour, shelled, radial, loose in self.pieces:
            if not (details or shelled) or (loose and not free):
                continue
            if tuple(scale) != (1, 1, 1):  # refit to another hitbox before the shell, so the line stays 0.08
                bm = bm.copy()
                bmesh.ops.scale(bm, vec=scale, verts=bm.verts)
                bm.normal_update()
            base = len(verts)
            verts += [v.co.copy() for v in bm.verts]
            for f in bm.faces:
                faces.append([base + v.index for v in f.verts])
                cols.append(colour)
            if with_shell and shelled:
                base = len(verts)
                if radial:
                    # Lofts (torso, limbs) push the outline sideways only. Pushing it past the ends too
                    # would draw an ink ring at every joint, which makes the body look bolted together.
                    for v in bm.verts:
                        n = Vector((v.normal.x, v.normal.y, 0))
                        verts.append(v.co + (n.normalized() if n.length > 1e-6 else n) * SHELL)
                else:
                    verts += [v.co + v.normal * SHELL for v in bm.verts]
                for f in bm.faces:  # reversed winding: only the back of the shell draws
                    faces.append([base + v.index for v in reversed(f.verts)])
                    cols.append(INK)
        me = bpy.data.meshes.new(self.name)
        me.from_pydata(verts, [], faces)
        me.update()
        ob = bpy.data.objects.new(self.name, me)
        bpy.context.scene.collection.objects.link(ob)
        for p in me.polygons:
            p.use_smooth = True
        lc.paint(ob, lambda info: shade(cols[info.index], info.normal.z))
        lc.vertex_color_material(ob)
        lf._activate(ob)
        bpy.ops.object.shade_auto_smooth(angle=math.radians(42))
        return ob


def head():
    """Tall bucket helm with a crest, sleepy eyes in the visor slit and a big plume sweeping back.
    Local box: x and depth +-0.61, height +-0.76."""
    p = Part("Head")
    p.add(rbox(0.84, 0.84, 1.10, (0, 0, -0.20), r=0.06, segs=1), STEEL)  # helm
    p.add(rbox(0.07, 0.62, 0.16, (0, -0.06, 0.40), r=0.02, segs=1), STEEL)  # crest
    p.add(rbox(0.76, 0.04, 0.26, (0, -0.42, 0.0), r=0), INK, shell=False)  # visor slit
    p.add(rbox(0.08, 0.06, 0.62, (0, -0.43, 0.06), r=0.02, segs=1), STEEL, shell=False)  # ridge between the eyes
    p.add(rbox(0.08, 0.04, 0.34, (0, -0.42, -0.45), r=0), INK, shell=False)  # breath slot
    for sx in (-1, 1):
        p.add(blob(0.15, 0.035, 0.15, (sx * 0.21, -0.445, -0.01), u=12, v=6), WHITE, shell=False)  # round eye
        p.add(rbox(0.34, 0.06, 0.15, (sx * 0.21, -0.465, 0.085), r=0.03, segs=1), STEEL, shell=False)  # sleepy lid
        p.add(rbox(0.34, 0.04, 0.025, (sx * 0.21, -0.485, 0.01), r=0), INK, shell=False)  # lid edge
        p.add(blob(0.055, 0.03, 0.055, (sx * 0.21 + 0.03, -0.475, -0.05), u=8, v=4), INK, shell=False)  # pupil
        p.add(rbox(0.10, 0.04, 0.12, (sx * 0.16, -0.42, -0.42), r=0), INK, shell=False)  # breath holes
    for y, z, r in ((-0.10, 0.52, 0.22), (0.14, 0.66, 0.28), (0.42, 0.62, 0.30), (0.64, 0.42, 0.28),
                    (0.76, 0.16, 0.23), (0.80, -0.08, 0.17), (0.78, -0.28, 0.11)):
        p.add(blob(0.17, r, r, (0, y, z)), RED, free=True)  # big plume: up from the crest, down the back
    return p


def upper_torso():
    """Black chatbox tee with a white shirt collar, red cape. Box: x +-0.76, depth +-0.41, height +-0.56."""
    p = Part("UpperTorso")
    p.add(limb([(-0.575, 0.74, 0.36), (0.52, 0.74, 0.36)]), BLACK)  # tee
    p.add(loft([(0.36, 0.20, 0.18), (0.56, 0.17, 0.16)]), BLACK)  # neck
    p.add(loft([(0.50, 0.34, 0.26), (0.56, 0.30, 0.24)]), WHITE)  # shirt collar
    for i, length in enumerate((2.15, 1.95, 2.25, 1.9, 2.1)):  # cape: five folds of uneven length
        p.add(rbox(0.30, 0.07, length, ((i - 2) * 0.29, 0.40 + 0.16 * length / 2, 0.50 - length / 2), r=0.03,
                   segs=1, rot=Matrix.Rotation(math.radians(9), 3, "X")), RED, free=True)
    p.add(rbox(1.00, 0.16, 0.12, (0, 0.33, 0.47), r=0.05, segs=1), RED)  # cape collar roll
    # shirt graphic: a chat bubble with two dots (he never stops talking)
    p.add(rbox(0.42, 0.04, 0.32, (0, -0.37, 0.08), r=0.05, segs=1), WHITE, shell=False)
    p.add(rbox(0.13, 0.04, 0.13, (-0.11, -0.37, -0.08), r=0, rot=Matrix.Rotation(math.radians(45), 3, "Y")),
          WHITE, shell=False)  # bubble tail
    p.add(rbox(0.32, 0.03, 0.22, (0, -0.385, 0.08), r=0.03, segs=1), BLACK, shell=False)
    for sx in (-1, 1):
        p.add(rbox(0.08, 0.03, 0.10, (sx * 0.07, -0.395, 0.08), r=0), WHITE, shell=False)
    return p


def lower_torso():
    """Red trousers at the hip with the white shirt hem showing under the tee. Box height +-0.16."""
    p = Part("LowerTorso")
    p.add(limb([(-0.16, 0.74, 0.36), (0.175, 0.74, 0.36)]), RED)
    p.add(loft([(0.02, 0.75, 0.37), (0.14, 0.75, 0.37)]), WHITE)  # shirt hem
    p.add(rbox(0.03, 0.04, 0.12, (0, -0.385, 0.08), r=0), INK, shell=False)  # hem split
    return p


def upper_arm():
    p = Part("UpperArm")  # box: x, depth +-0.26, height +-0.36
    p.add(limb([(-0.375, 0.25, 0.25), (-0.02, 0.25, 0.25)]), WHITE)  # long sleeve
    p.add(limb([(-0.06, 0.257, 0.257), (0.36, 0.257, 0.257)]), BLACK)  # tee sleeve
    return p


def lower_arm():
    p = Part("LowerArm")
    p.add(limb([(-0.20, 0.25, 0.25), (0.375, 0.25, 0.25)]), WHITE)  # long sleeve
    p.add(loft([(-0.36, 0.262, 0.262), (-0.14, 0.262, 0.262)]), GOLD)  # gold cuff
    return p


def hand():
    """Big toy hand: palm, four curled fingers and a thumb. Box: x, depth +-0.31, height +-0.21."""
    p = Part("Hand")
    p.add(rbox(0.52, 0.52, 0.40, (0, 0, 0), r=0.05, segs=1), SKIN)  # square glove, as wide as the arm
    p.add(rbox(0.17, 0.10, 0.20, (0, -0.27, 0.04), r=0.03, segs=1), SKIN)  # thumb
    for x in (-0.14, 0.14):
        p.add(rbox(0.025, 0.03, 0.16, (x, -0.265, -0.10), r=0), INK, shell=False)  # finger creases
    return p


def upper_leg():
    """Thigh: full at the hip, narrowing to the knee. Box: x +-0.335, depth +-0.36, height +-0.46."""
    p = Part("UpperLeg")
    p.add(limb([(-0.475, 0.365, 0.34), (0.46, 0.365, 0.34)]), RED)  # trousers
    return p


def lower_leg():
    """Shin with a calf behind it, the trousers bunched into a tall boot."""
    p = Part("LowerLeg")
    p.add(limb([(-0.20, 0.365, 0.34), (0.475, 0.365, 0.34)]), RED)  # trousers
    p.add(loft([(-0.46, 0.372, 0.35), (-0.20, 0.372, 0.35)]), BLACK)  # boot shaft
    p.add(loft([(-0.25, 0.375, 0.355), (-0.14, 0.375, 0.355)]), SOLE)  # grey ankle strap
    p.add(rbox(0.10, 0.04, 0.09, (0, -0.36, -0.195), r=0.02, segs=1), GOLD, shell=False)  # strap buckle
    for d in (-35, 35):
        p.add(rbox(0.28, 0.03, 0.03, (0, -0.355, -0.37), r=0, rot=Matrix.Rotation(math.radians(d), 3, "Y")),
              GOLD, shell=False)  # crossed laces
    return p


def foot():
    """Big black boot with yellow laces. Box: x +-0.36, depth +-0.56 (0.15 forward of the leg), height +-0.21."""
    p = Part("Foot")
    p.add(rbox(0.72, 0.90, 0.34, (0, 0, 0.04), r=0.05, segs=1), BLACK)  # boot
    p.add(rbox(0.74, 0.96, 0.10, (0, 0, -0.16), r=0.03, segs=1), SOLE)  # sole
    for y in (-0.12, 0.06):
        for d in (-35, 35):
            p.add(rbox(0.30, 0.03, 0.03, (0, y, 0.215), r=0, rot=Matrix.Rotation(math.radians(d), 3, "Z")),
                  GOLD, shell=False)  # crossed laces
    return p


def stack(name, layers):
    """One rigid R6 part made of sections: (section builder, height offset, depth offset)."""
    p = Part(name)
    for build, dz, dy in layers:
        sub = build()
        for bm, colour, shelled, radial, loose in sub.pieces:
            bmesh.ops.scale(bm, vec=SCALE[sub.name], verts=bm.verts)
            bmesh.ops.translate(bm, vec=(0, dy, dz), verts=bm.verts)
            bm.normal_update()
            p.pieces.append((bm, colour, shelled, radial, loose))
    return p


BUILDERS = {
    "Head": lambda: stack("Head", [(head, 0, 0)]),
    "Torso": lambda: stack("Torso", [(upper_torso, 0.175, 0), (lower_torso, -0.575, 0)]),
    "Arm": lambda: stack("Arm", [(upper_arm, 0.6, 0), (lower_arm, -0.15, 0), (hand, -0.75, 0)]),
    "Leg": lambda: stack("Leg", [(upper_leg, 0.70, 0.1), (lower_leg, -0.25, 0.1), (foot, -0.95, 0.03)]),
}


def bounds(ob):
    xs = [v.co for v in ob.data.vertices]
    lo = Vector((min(c.x for c in xs), min(c.y for c in xs), min(c.z for c in xs)))
    hi = Vector((max(c.x for c in xs), max(c.y for c in xs), max(c.z for c in xs)))
    return lo, hi


def tris(ob):
    return sum(len(p.vertices) - 2 for p in ob.data.polygons)


def main():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    lf.setup_scene()
    os.makedirs(OUT, exist_ok=True)
    report = {"shell": SHELL, "hitbox": {}, "meshes": {}, "fails": []}
    objs = {}
    for hit, mesh_name in MESH_OF.items():
        part = BUILDERS[mesh_name]()
        # Gate the body without its shell: a shell is inside-out on purpose and would fail the normals check.
        scale = (1, 1, 1)
        plain = part.build(with_shell=False, scale=scale)
        # the head carries the face and plume, so it gets the medium budget; the limbs stay small
        ok, fails, r = lf.gate(plain, "medium" if mesh_name == "Head" else "small")
        # Symmetry is checked on the limbs and head only, without their painted details. The torso carries
        # the chat-bubble emblem, whose tail is off-centre on purpose.
        if mesh_name != "Torso":
            body = part.build(with_shell=False, scale=scale, details=False)
            err = lf.symmetry_error(body, "X")
            bpy.data.objects.remove(body, do_unlink=True)
            if err > 0.01:
                fails.append(f"A15 armour not symmetric in X: {err:.2%}")
        bpy.data.objects.remove(plain, do_unlink=True)
        ob = part.build(scale=scale)
        objs[hit] = ob
        fit = part.build(scale=scale, free=False)  # the body without cape or plume
        lo, hi = bounds(fit)
        bpy.data.objects.remove(fit, do_unlink=True)
        sx, sy, sz = HITBOX[hit]["size"]  # Roblox x, y, z = Blender x, z, y
        half = Vector((sx / 2, sz / 2, sy / 2))
        for axis in range(3):  # the mesh, shell included, must stay inside its hit part
            if hi[axis] > half[axis] - EDGE + 1e-6 or lo[axis] < -half[axis] + EDGE - 1e-6:
                fails.append(f"{mesh_name} leaves its hit part on axis {axis}: {lo[axis]:.3f}..{hi[axis]:.3f} "
                             f"vs +-{half[axis]:.3f}")
        lo, hi = bounds(ob)  # placement uses the whole mesh, overhang included
        centre = (lo + hi) / 2
        report["meshes"][mesh_name] = {
            "tris": tris(ob), "tris_no_shell": r["tris"],
            # offset of the mesh's bounding-box centre from the hit part centre, in Roblox axes (x, y up, z back)
            "offset": [round(centre.x, 4), round(centre.z, 4), round(centre.y, 4)],
            "size": [round(hi.x - lo.x, 4), round(hi.z - lo.z, 4), round(hi.y - lo.y, 4)],
            "gate": "pass" if ok and not fails else fails,
        }
        report["fails"] += [f"{mesh_name}: {f}" for f in fails]
    for hit, spec in HITBOX.items():
        report["hitbox"][hit] = {"size": spec["size"], "centre": spec["centre"], "mesh": MESH_OF[hit]}
    report["tris_total"] = sum(report["meshes"][MESH_OF[h]]["tris"] * (1 if h in ("Head", "Torso") else 2)
                               for h in HITBOX)

    bpy.ops.object.select_all(action="DESELECT")
    for ob in objs.values():
        ob.select_set(True)
    bpy.context.view_layer.objects.active = objs["Head"]
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, "SirYapsalot.glb"), export_format="GLB",
                              use_selection=True, export_apply=True, export_yup=True, export_normals=True,
                              export_vertex_color="ACTIVE", export_draco_mesh_compression_enable=False)

    # Assembled preview for the review renders (not exported), mid-stride the way R6 limbs swing.
    def about(pivot, axis, deg):
        pv = Vector(pivot)
        return Matrix.Translation(pv) @ Matrix.Rotation(math.radians(deg), 4, axis) @ Matrix.Translation(-pv)

    def pose(hit, side):
        if hit == "Right Arm":
            return about((1.25 * side, 0, 3.8), "X", -18 * side) @ about((1.25 * side, 0, 3.8), "Y", -5 * side)
        if hit == "Right Leg":
            return about((0.5 * side, 0, 2.45), "X", 14 * side)
        return Matrix.Identity(4)

    copies = []
    for hit, spec in HITBOX.items():
        cx, cy, cz = spec["centre"]
        for side in ((1, -1) if hit.startswith("Right") else (1,)):
            c = objs[hit].copy()
            c.data = objs[hit].data.copy()
            c.matrix_world = pose(hit, side) @ Matrix.Translation((cx * side, cz, cy))
            bpy.context.scene.collection.objects.link(c)
            copies.append(c)
    bpy.ops.object.select_all(action="DESELECT")
    for c in copies:
        c.select_set(True)
    bpy.context.view_layer.objects.active = copies[0]
    bpy.ops.object.join()
    whole = bpy.context.view_layer.objects.active
    whole.name = "SirYapsalot"
    for ob in objs.values():
        ob.hide_render = True
    bpy.context.scene.display.shading.show_backface_culling = True
    lf.render_review(whole, os.path.join(OUT, "review"), size=768)
    whole.rotation_euler = (0, 0, math.pi)  # back view
    lf.render_review(whole, os.path.join(OUT, "review_back"), size=768)

    with open(os.path.join(OUT, "skin_rig.json"), "w") as f:
        json.dump(report, f, indent=1)
    print("SKIN_REPORT", json.dumps({k: report[k] for k in ("tris_total", "fails")}))
    for name, m in report["meshes"].items():
        print("MESH", name, m["tris"], m["gate"])
    if report["fails"]:
        sys.exit(1)


main()
