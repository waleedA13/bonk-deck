"""Builds the blocky Rook test model (issue #274): Rook's own head and hat on a 4 stud wide block body with 2 stud arms.

Run headless (Blender 5.x), from the repo root:
    blender -b --factory-startup --python-exit-code 1 --python tools/art/skins/rook_blocky.py -- <out dir>

Writes <out dir>/RookBlocky.glb (convert it with skinned_to_r15.py) and review renders: view_*.jpg, stride_*.jpg and
aim_*.jpg. The design is the vault note `Design/Bonk Deck Blocky Rook (Astra concept, 2026-12-23)`.

What it does to tools/art/skins/source/Rook.glb:
- keeps the head and the hat (faces led by the Head and Plume bones), 1.55 times larger, with their colours;
- drops the old body and the cape, and moves the joints to the new proportions (same bone names, so
  skinned_to_r15.py and the stock R15 animations still fit);
- builds the body from flat-coloured blocks, each rigid on one bone: tailcoat with raised lapels, shirt, bow tie,
  fan collar, a raised 67 on the back, split tails, cuffs, block hands, straight block legs, spats and shoes.
  Every colour is a cell that Rook's own palette already has.
The body is the classic block shape: torso 2 studs wide, arms and legs 1 stud thick and 2 long, 4 studs wide in all
(shakoifish-dotcom's choice, 2026-12-23). That is wider than the shared hit capsule (CombatConfig: radius 1.25), which
this script does not change: it prints how far each part stands outside it (LR_ROOK, "outside").
1 Blender unit = 1 stud, Z up, the character faces -Y, his left is +X.
"""
import math
import os
import sys

import bmesh
import bpy
from mathutils import Vector

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
import lil_rizzler as lr  # noqa: E402  (its loader, piece and join helpers, checks and review camera)

OUT = lr.OUT
NAME = "RookBlocky"
lr.SRC = os.path.join(HERE, "source", "Rook.glb")
CAPSULE_R = 1.25  # CombatConfig's body capsule: distance from the centre line that still counts as a hit

# Colours: (column, row from the top) of a cell in Rook's 8 x 8 palette, and the colour expected there.
CELL = {"coat": (0, 2, "#252333"), "band": (6, 3, "#181424"), "white": (1, 3, "#EEEEEF"), "shirt": (3, 2, "#D6D8DE"),
        "ink": (0, 5, "#120F1C"), "trousers": (3, 0, "#686578"), "hand": (0, 0, "#CCC6D1"), "sole": (1, 4, "#2D293A")}
lr.CELLS = {k: (c, 7 - r) for k, (c, r, _) in CELL.items()}  # lr.piece reads cells as (column, row from the bottom)

HEAD_SCALE = 1.55
NECK = Vector((0, 0, 4.0))
# Joint positions of the left side; the right side mirrors in x.
JOINT = {"Hips": (0, 0, 2.0), "Chest": (0, 0, 2.4), "Head": NECK,
         "Upper arm": (1.0, 0, 3.75), "Forearm": (1.5, 0, 2.95), "Hand": (1.5, 0, 2.3),
         "Thigh": (0.5, 0, 2.0), "Shin": (0.5, 0, 1.2), "Foot": (0.5, 0, 0.35)}
D = 0.5  # half the torso's depth: the front is the plane y = -D, the back y = D


# ---------------------------------------------------------------- head and skeleton
def check_palette(body):
    img = next(n.image for n in body.data.materials[0].node_tree.nodes if n.type == "TEX_IMAGE" and "Color" in n.image.name)
    w, h = img.size
    px = img.pixels[:]
    for name, (c, r) in lr.CELLS.items():
        i = (int((r + 0.5) * h / 8) * w + int((c + 0.5) * w / 8)) * 4
        got, want = px[i:i + 3], lr.hex_rgb(CELL[name][2])
        assert max(abs(a - b) for a, b in zip(got, want)) < 0.03, f"palette cell {name}: found {got}, expected {want}"


def keep_head(body, rig):
    """Deletes every face not led by the head or the hat, and scales what is left about the neck onto the new neck."""
    assert all(abs(o.matrix_world[i][j] - (i == j)) < 1e-6 for o in (body, rig) for i in range(4) for j in range(4))
    old_neck = rig.data.bones["Head"].head_local.copy()
    me = body.data
    gname = {g.index: g.name for g in body.vertex_groups}
    bm = bmesh.new()
    bm.from_mesh(me)
    dl = bm.verts.layers.deform.active
    drop = []
    for f in bm.faces:
        score = {}
        for v in f.verts:
            for gi, w in v[dl].items():
                score[gname[gi]] = score.get(gname[gi], 0.0) + w
        if max(score, key=score.get) not in ("Head", "Plume"):
            drop.append(f)
    bmesh.ops.delete(bm, geom=drop, context="FACES")
    for v in bm.verts:
        v.co = NECK + (v.co - old_neck) * HEAD_SCALE
    bm.to_mesh(me)
    bm.free()
    return old_neck


def move_joints(rig, old_neck):
    bpy.context.view_layer.objects.active = rig
    bpy.ops.object.mode_set(mode="EDIT")
    eb = rig.data.edit_bones
    for n in ("Cape hem", "Cape"):
        eb.remove(eb[n])
    for b in eb:
        b.use_connect = False  # or moving a joint drags its parent's tail along
    for b in eb:
        base = b.name.split(".")[0]
        head = Vector(b.head)
        if b.name == "Plume":
            head = NECK + (head - old_neck) * HEAD_SCALE
        elif base in JOINT:
            head = Vector(JOINT[base])
            if b.name.endswith(".R"):
                head.x = -head.x
        b.head, b.tail, b.roll = head, head + Vector((0, 0, 0.2)), 0.0
    bpy.ops.object.mode_set(mode="OBJECT")
    rig.name = rig.data.name = NAME


# ---------------------------------------------------------------- block pieces
def side(bone, s):
    return f"{bone}.{'L' if s > 0 else 'R'}"


def ring(z, x0, x1, y0, y1):
    return [(x0, y0, z), (x1, y0, z), (x1, y1, z), (x0, y1, z)]


def solid(name, pts, colour, bone, bevel=0.03, s=1):
    """The convex block round pts (x is mirrored when s is -1), with its edges cut off by bevel."""
    bm = bmesh.new()
    for x, y, z in pts:
        bm.verts.new((x * s, y, z))
    bmesh.ops.convex_hull(bm, input=bm.verts)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")
    bmesh.ops.dissolve_limit(bm, angle_limit=math.radians(1), verts=bm.verts, edges=bm.edges)  # the hull is triangles
    if bevel:
        bmesh.ops.bevel(bm, geom=list(bm.edges), offset=bevel, segments=1, affect="EDGES", profile=0.5, clamp_overlap=True)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return lr.piece(lr.mesh_from_bm(name, bm), colour, bone, smooth=False)


def slab(name, contours, out, thick, colour, bone="Chest"):
    """A flat raised shape on the torso's front (out = -1) or back (out = 1).

    contours are lists of (x, z) points: the first is the outline, any others are holes. No back face: it is buried.
    """
    bm = bmesh.new()
    yf, yb = out * (D + thick), out * (D - 0.02)
    rim = []
    for k, pts in enumerate(contours):
        area = sum(a[0] * b[1] - b[0] * a[1] for a, b in zip(pts, pts[1:] + pts[:1]))
        if (area > 0) != (k == 0):
            pts = pts[::-1]  # outline anticlockwise seen along +y, holes clockwise: the walls then wind the right way
        front = [bm.verts.new((x, yf, z)) for x, z in pts]
        back = [bm.verts.new((x, yb, z)) for x, z in pts]
        for i in range(len(pts)):
            j = (i + 1) % len(pts)
            quad = (front[i], front[j], back[j], back[i])
            bm.faces.new(quad if out > 0 else quad[::-1])
            rim.append(bm.edges.get((front[i], front[j])))
    for g in bmesh.ops.triangle_fill(bm, edges=rim, use_beauty=True)["geom"]:
        if isinstance(g, bmesh.types.BMFace):
            g.normal_update()
            if g.normal.y * out < 0:
                g.normal_flip()
    return lr.piece(lr.mesh_from_bm(name, bm), colour, bone, smooth=False)


def build_torso():
    solid("Chest", ring(2.4, -1.0, 1.0, -D, D) + ring(4.0, -1.0, 1.0, -D, D), "coat", "Chest", bevel=0.05)
    solid("Hips", ring(2.0, -1.0, 1.0, -D, D) + ring(2.42, -1.0, 1.0, -D, D), "coat", "Hips")
    solid("Waistband", ring(2.36, -1.02, 1.02, -D - 0.02, D + 0.02) + ring(2.46, -1.02, 1.02, -D - 0.02, D + 0.02), "band", "Hips", bevel=0)
    for s in (1, -1):
        slab("Lapel", [[(0.03 * s, 2.55), (0.8 * s, 3.72), (0.66 * s, 3.9), (0.26 * s, 3.9), (0.03 * s, 2.95)]], -1, 0.08, "white")
        # Tails: a pointed flap at the back and a shorter point at the front, each over a white lining that shows
        # under its tip. They end 0.15 under the hip joint, above the seat, so a raised thigh hardly meets them.
        back = [(0.06, 0.46, 2.40), (1.0, 0.46, 2.40), (0.06, 0.58, 2.40), (1.0, 0.58, 2.40), (0.06, 0.60, 2.05),
                (1.03, 0.58, 2.10), (0.70, 0.62, 1.85), (0.70, 0.72, 1.85)]
        front = [(0.15, -0.46, 2.40), (1.0, -0.46, 2.40), (0.15, -0.57, 2.40), (1.0, -0.57, 2.40),
                 (1.03, -0.55, 2.15), (0.75, -0.54, 1.98), (0.75, -0.61, 1.98)]
        for name, pts, tip_z, inward in (("Tail", back, 1.85, -0.03), ("Point", front, 1.98, 0.03)):
            solid(name, pts, "coat", "Hips", bevel=0.02, s=s)
            solid(name + "Lining", [(x, y + inward, z - (0.09 if z == tip_z else 0)) for x, y, z in pts], "white", "Hips", bevel=0, s=s)
    slab("Shirt", [[(-0.26, 3.9), (0.26, 3.9), (0.03, 2.95), (-0.03, 2.95)]], -1, 0.03, "shirt")
    slab("PocketSquare", [[(0.62, 3.4), (0.9, 3.4), (0.87, 3.52), (0.78, 3.46), (0.69, 3.54)]], -1, 0.03, "white")  # on his left
    for x in (-0.14, 0.14):  # the two buttons at the top of a tailcoat's tails
        solid("BackButton", ring(2.24, x - 0.05, x + 0.05, 0.57, 0.63) + ring(2.34, x - 0.05, x + 0.05, 0.57, 0.63), "white", "Hips", bevel=0)
    for z in (3.5, 3.2):
        solid("Button", ring(z - 0.05, -0.05, 0.05, -D - 0.07, -D) + ring(z + 0.05, -0.05, 0.05, -D - 0.07, -D), "ink", "Chest", bevel=0)
    solid("Knot", ring(3.8, -0.09, 0.09, -D - 0.16, -D + 0.01) + ring(3.98, -0.09, 0.09, -D - 0.16, -D + 0.01), "ink", "Chest", bevel=0.02)
    for s in (1, -1):
        solid("Bow", [(0.07, y, z) for y in (-D - 0.12, -D - 0.01) for z in (3.84, 3.94)]
              + [(0.42, y, z) for y in (-D - 0.14, -D) for z in (3.72, 3.99)], "ink", "Chest", bevel=0.02, s=s)


def build_collar():
    """A stiff fan of six folds behind the head, standing on the shoulders and wider than the head, so it shows from the front."""
    rings, folds = [], 6
    for k in range(folds + 1):
        a = math.radians(-105 + 210 * k / folds)  # 0 is straight behind the head
        r1, z1 = (1.32, 4.9) if k % 2 == 0 else (1.08, 4.62)  # ridges stand taller and wider than the folds between them
        rings.append([(r * math.sin(a), 0.06 + 0.8 * r * math.cos(a), z)
                      for r, z in ((0.78, 3.9), (r1, z1), (r1 - 0.06, z1 - 0.01), (0.72, 3.9))])
    # Each fold is its own closed wedge, white and light grey in turn, so the pleats read from far away.
    for k, (a, b) in enumerate(zip(rings, rings[1:])):
        solid("Collar", a + b, "white" if k % 2 == 0 else "shirt", "Chest", bevel=0)


# Varsity digits in the reader's frame: u to the reader's right, v up, 0.5 wide and 0.8 tall.
W, H, T, C = 0.5, 0.8, 0.16, 0.07  # width, height, stroke, corner cut
SIX = [[(C, 0), (W - C, 0), (W, C), (W, 0.5 - C), (W - C, 0.5), (T, 0.5), (T, H - T), (W, H - T), (W, H - C), (W - C, H),
        (C, H), (0, H - C), (0, C)],
       [(T, T), (W - T, T), (W - T, 0.5 - T), (T, 0.5 - T)]]
SEVEN = [[(0.12, 0), (0.30, 0), (W, 0.60), (W, H - C), (W - C, H), (C, H), (0, H - C), (0, H - T - 0.08), (0.14, H - T - 0.08),
          (0.14, H - T), (0.31, H - T)]]


def build_number():
    k, left, z0 = 1.5, 0.82, 2.6  # seen from behind, the reader's left is +x
    for name, glyph, u0 in (("Six", SIX, 0.0), ("Seven", SEVEN, W + 0.09)):
        slab(name, [[(left - k * (u0 + u), z0 + k * v) for u, v in c] for c in glyph], 1, 0.05, "white")


def build_limbs():
    for s in (1, -1):
        arm = lambda z, grow=0.0: ring(z, 1.01 - grow, 2.0 + grow, -0.5 - grow, 0.5 + grow)  # noqa: E731
        solid("UpperArm", arm(2.92) + arm(3.98), "coat", side("Upper arm", s), bevel=0.05, s=s)
        solid("LowerArm", arm(2.5, -0.02) + arm(2.98, -0.02), "coat", side("Forearm", s), s=s)  # nests in the upper arm
        solid("Cuff", arm(2.3, 0.015) + arm(2.52, 0.015), "white", side("Forearm", s), bevel=0.02, s=s)
        solid("Hand", ring(1.98, 1.04, 1.97, -0.47, 0.47) + ring(2.32, 1.04, 1.97, -0.47, 0.47), "hand", side("Hand", s), bevel=0.06, s=s)

        leg = lambda z, grow=0.0: ring(z, 0.01 - grow, 0.99 + grow, -0.49 - grow, 0.49 + grow)  # noqa: E731
        solid("UpperLeg", leg(1.18) + leg(2.02), "trousers", side("Thigh", s), bevel=0.04, s=s)
        solid("LowerLeg", leg(0.62, -0.015) + leg(1.24, -0.015), "trousers", side("Shin", s), s=s)  # nests in the upper leg
        for bone, z0, z1, x in (("Thigh", 1.2, 2.0, 0.99), ("Shin", 0.66, 1.2, 0.975)):  # the dark stripe down a dress trouser
            solid("Stripe", ring(z0, x - 0.02, x + 0.025, -0.11, 0.11) + ring(z1, x - 0.02, x + 0.025, -0.11, 0.11), "band", side(bone, s), bevel=0, s=s)
        # The spat is a white band round the bottom of the leg with a point up the front.
        solid("Spat", leg(0.3, 0.005) + leg(0.66, 0.005) + [(0.5, -0.5, 0.92)], "white", side("Shin", s), bevel=0.02, s=s)
        solid("Shoe", ring(0.1, 0.01, 0.99, -0.62, 0.5) + ring(0.34, 0.01, 0.99, -0.5, 0.5), "ink", side("Foot", s), s=s)
        solid("Sole", ring(0.0, 0.005, 1.0, -0.65, 0.52) + ring(0.1, 0.005, 1.0, -0.65, 0.52), "sole", side("Foot", s), bevel=0, s=s)


# ---------------------------------------------------------------- checks and renders
def checks(body, rig):
    report = lr.checks(body, rig)  # skin kept, every vertex on a bone, feet on the floor, 5,000 triangles at most
    gname = {g.index: g.name for g in body.vertex_groups}
    reach = {}
    for v in body.data.vertices:
        bone = gname[max(v.groups, key=lambda g: g.weight).group]
        reach[bone] = max(reach.get(bone, 0.0), math.hypot(v.co.x, v.co.y))
    missing = [b.name for b in rig.data.bones if b.name not in reach and b.name != "Root"]
    assert not missing, f"no faces on {missing}"
    xs, zs = [v.co.x for v in body.data.vertices], [v.co.z for v in body.data.vertices]
    head = [v.co.z for v in body.data.vertices if gname[max(v.groups, key=lambda g: g.weight).group] == "Head"]
    # The body is wider than the hit capsule on purpose (see the top of this file): report it, do not fail on it.
    report.update(width=round(max(xs) - min(xs), 3), height=round(max(zs), 3), head_centre_z=round((min(head) + max(head)) / 2, 3),
                  outside={b: round(r - CAPSULE_R, 3) for b, r in sorted(reach.items()) if r > CAPSULE_R})
    print("LR_ROOK", report)
    return report


def pose(rig, forward):
    """Turns bones forward by degrees (bones point straight up with no roll, so forward is a negative turn about x)."""
    for b in rig.pose.bones:
        b.rotation_mode = "XYZ"
        b.rotation_euler = (-math.radians(forward.get(b.name, 0)), 0.0, 0.0)
    bpy.context.view_layer.update()


STRIDE = {"Thigh.L": 35, "Thigh.R": -35, "Shin.L": -45, "Shin.R": -10, "Upper arm.L": -40, "Upper arm.R": 40,
          "Forearm.L": 20, "Forearm.R": 50}
AIM = {"Upper arm.L": 75, "Forearm.L": 10, "Upper arm.R": 45, "Forearm.R": 60}  # both arms up, to see the joints open


def main():
    os.makedirs(OUT, exist_ok=True)
    body, rig = lr.load_body()
    check_palette(body)
    move_joints(rig, keep_head(body, rig))
    build_torso()
    build_collar()
    build_number()
    build_limbs()
    lr.join_pieces(body)
    for p in body.data.polygons:  # join puts the pieces, which had no material, on a new empty slot
        p.material_index = 0
    while len(body.data.materials) > 1:
        body.data.materials.pop()
    body.name = body.data.name = NAME
    report = checks(body, rig)

    bpy.ops.object.select_all(action="DESELECT")
    rig.select_set(True)
    body.select_set(True)
    bpy.context.view_layer.objects.active = rig
    bpy.ops.export_scene.gltf(filepath=os.path.join(OUT, NAME + ".glb"), export_format="GLB", use_selection=True,
                              export_yup=True, export_animations=False, export_skins=True,
                              export_draco_mesh_compression_enable=False)

    cam = lr.setup_render()
    for label, turns, angles in (("view", {}, (0, 35, 90, 180)), ("stride", STRIDE, (0, 90, 180)), ("aim", AIM, (35, 90))):
        pose(rig, turns)
        for ang in angles:
            lr.shoot(cam, ang, os.path.join(OUT, f"{label}_{ang}.jpg"), height=3.1, scale=7.2)
    pose(rig, {})
    print("LR_DONE", report["tris"])


if __name__ == "__main__":
    main()
