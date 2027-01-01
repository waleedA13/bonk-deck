"""Shared helpers for the Bonk Deck weapon models (issue #8).

Headless Blender only:
    /Applications/Blender.app/Contents/MacOS/Blender -b --factory-startup --python tools/blender/weapons/build_all.py

Conventions
- 1 Blender unit = 1 stud.
- The model origin (0, 0, 0) is the grip point: the middle of the handle, where the palm sits.
- Barrel points along Blender -Y, up is +Z. After GLB export that is Roblox -Z (LookVector) and +Y.
- Flat colours only. Colour is carried as per-face vertex colours on ONE mesh (one draw call),
  so the MeshPart keeps Color = white and Material = SmoothPlastic. A second export splits the
  same geometry into one mesh per colour, for the case where vertex colours do not survive import.
- No outline shell, no textures, no UVs.
"""
import math
import os

import bmesh
import bpy
from mathutils import Matrix, Vector

# ---------------------------------------------------------------- palette (vault: Design/Bonk Deck Art Direction.md)
PALETTE = {
    "rubber": "#FFF1B5",      # Chicken Blaster body, fixed by the style sheet
    "rubber_dark": "#DDB95C",  # darker underside and wings, two tones under the body
    "beak": "#FF9A2E",        # orange, not a reserved hue
    "beak_dark": "#E97824",   # darker orange: lower beak, lower feathers, fold shadows
    "danger": "#FF5532",      # reserved: small accents only (comb, wattle)
    "hud": "#FFDC5A",         # reserved: small accents only (trigger)
    "ink": "#1A1A2E",
    "steel": "#B8C4D6",
    "white": "#FFFFFF",
    "berry": "#FF7EB6",       # Noodle Sniper foam
    "berry_dark": "#C94C86",  # darker underside of the foam
    "sky": "#5BC0F8",         # scope lens only: it is the map's table colour, so never a body colour
    "sky_dark": "#2E86C9",    # shared toy_grip handle, Noodle Sniper lower stock strut
    "sky_deep": "#1F5F96",    # darker underside, clamp and scope mounts
    "teal": "#2EC4B6",        # Starter pistol and its dart (#176): away from rarity colours and Curse green
    "teal_dark": "#1E8C82",   # darker underside of the teal
    "sniper_blue": "#3A9BE2",  # Noodle Sniper receiver and upper stock bar (#184): lifted off sky_dark so it
                               # reads on navy, still clearly darker than the table Sky
    "mint": "#39EF91",        # Noodle Sniper mint skin (#270): foam and butt pad, well away from Curse green
    "mint_dark": "#22C878",   # its grooves
    "mint_rim": "#8DF5BC",    # its pale open end
}


def srgb_to_linear(c):
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def hex_linear(h):
    h = h.lstrip("#")
    return tuple(srgb_to_linear(int(h[i:i + 2], 16) / 255.0) for i in (0, 2, 4)) + (1.0,)


def reset_scene():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    s = bpy.context.scene
    s.unit_settings.system = "NONE"
    s.unit_settings.scale_length = 1.0
    return s


# ---------------------------------------------------------------- builder
class Builder:
    """Collects closed shells into one bmesh. Every face gets a palette key."""

    def __init__(self):
        self.bm = bmesh.new()
        self.key = self.bm.faces.layers.int.new("pal")
        self.flat = self.bm.faces.layers.int.new("flat")
        self.keys = []
        self.warp = None   # optional f(Vector) -> Vector applied to every new vertex (bends)

    def _v(self, co):
        return self.bm.verts.new(self.warp(co) if self.warp else co)

    def _key_id(self, name):
        if name not in PALETTE:
            raise KeyError(name)
        if name not in self.keys:
            self.keys.append(name)
        return self.keys.index(name)

    def _face(self, verts, color, flat=False):
        try:
            f = self.bm.faces.new(verts)
        except ValueError:
            return None
        f[self.key] = self._key_id(color)
        f[self.flat] = 1 if flat else 0
        return f

    # -- loft: rings of nseg points around a path. radius (0, 0) makes a pole.
    def loft(self, stations, nseg, color, mat=None, tangent=None, flat=False):
        """stations: list of (centre Vector, rx, rz). color: key or f(ring_index, seg_index, mid_angle) -> key.
        Rings lie in the plane across the path. With tangent=(0, 1, 0), rx is along X and rz along Z."""
        mat = mat or Matrix.Identity(4)
        cs = [Vector(s[0]) for s in stations]
        rings = []
        last_t = Vector(tangent) if tangent else None
        for i, (c, rx, rz) in enumerate(stations):
            c = Vector(c)
            if tangent:
                t = Vector(tangent)
            else:
                a = cs[max(i - 1, 0)]
                b = cs[min(i + 1, len(cs) - 1)]
                t = b - a
                if t.length < 1e-6:
                    t = last_t or Vector((0, 1, 0))
            t = t.normalized()
            last_t = t
            x = Vector((1, 0, 0))
            u = x.cross(t).normalized()
            if rx < 1e-6 and rz < 1e-6:
                rings.append([self._v(mat @ c)])
            else:
                ring = []
                for k in range(nseg):
                    a = math.pi / 2 + 2 * math.pi * k / nseg
                    ring.append(self._v(mat @ (c + x * (rx * math.cos(a)) + u * (rz * math.sin(a)))))
                rings.append(ring)
        for i in range(len(rings) - 1):
            r0, r1 = rings[i], rings[i + 1]
            for k in range(nseg):
                k2 = (k + 1) % nseg
                mid = math.pi / 2 + 2 * math.pi * (k + 0.5) / nseg
                col = color(i, k, mid) if callable(color) else color
                if len(r0) == 1 and len(r1) == 1:
                    continue
                if len(r0) == 1:
                    self._face([r0[0], r1[k], r1[k2]], col, flat)
                elif len(r1) == 1:
                    self._face([r0[k], r1[0], r0[k2]], col, flat)
                else:
                    self._face([r0[k], r1[k], r1[k2], r0[k2]], col, flat)

    def lathe(self, profile, nseg, color, mat=None, flat=False):
        """profile: list of (y, r) around the Y axis of `mat`. r = 0 closes the shell with a pole."""
        st = [(Vector((0, y, 0)), r, r) for y, r in profile]
        self.loft(st, nseg, color, mat=mat, tangent=(0, 1, 0), flat=flat)

    def ellipsoid(self, centre, radii, nseg, nrings, color, mat=None):
        cx, cy, cz = centre
        rx, ry, rz = radii
        st = []
        for i in range(nrings + 1):
            t = math.pi * i / nrings
            s = math.sin(t)
            st.append((Vector((cx, cy - ry * math.cos(t), cz)), rx * s if 0 < i < nrings else 0, rz * s if 0 < i < nrings else 0))
        self.loft(st, nseg, color, mat=mat, tangent=(0, 1, 0))

    # -- prism: a YZ outline pushed out along X, with a chamfer. Flat shaded.
    def prism(self, outline, half_width, chamfer, color, mat=None, x_centre=0.0):
        mat = mat or Matrix.Identity(4)
        pts = [Vector((p[0], p[1])) for p in outline]
        n = len(pts)
        area = sum(pts[i].x * pts[(i + 1) % n].y - pts[(i + 1) % n].x * pts[i].y for i in range(n))
        if area < 0:
            pts.reverse()
        inset = []
        for i in range(n):
            p0, p1, p2 = pts[i - 1], pts[i], pts[(i + 1) % n]
            e1 = (p1 - p0).normalized()
            e2 = (p2 - p1).normalized()
            n1 = Vector((e1.y, -e1.x))
            n2 = Vector((e2.y, -e2.x))
            m = n1 + n2
            if m.length < 1e-6:
                m = n1
            m.normalize()
            d = max(m.dot(n1), 0.5)
            inset.append(p1 - m * (chamfer / d))
        hw = half_width
        layers = [(-hw, inset), (-hw + chamfer, pts), (hw - chamfer, pts), (hw, inset)]
        rings = [[self._v(mat @ Vector((x_centre + x, p.x, p.y))) for p in loop] for x, loop in layers]
        for a in range(3):
            for i in range(n):
                j = (i + 1) % n
                self._face([rings[a][i], rings[a][j], rings[a + 1][j], rings[a + 1][i]], color, True)
        self._face(list(reversed(rings[0])), color, True)
        self._face(rings[3], color, True)

    # -- finish: normals out, triangulate, sharp edges, vertex colours, one object
    def to_object(self, name, sharp_deg=55.0):
        bm = self.bm
        bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        bmesh.ops.triangulate(bm, faces=[f for f in bm.faces if len(f.verts) > 3],
                              quad_method="BEAUTY", ngon_method="EAR_CLIP")
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
        col = bm.loops.layers.float_color.new("Col")
        lin = [hex_linear(PALETTE[k]) for k in self.keys]
        for f in bm.faces:
            f.smooth = True
            c = lin[f[self.key]]
            for lp in f.loops:
                lp[col] = c
        lim = math.radians(sharp_deg)
        for e in bm.edges:
            fs = e.link_faces
            if len(fs) != 2:
                continue
            both_flat = fs[0][self.flat] and fs[1][self.flat]
            any_flat = fs[0][self.flat] or fs[1][self.flat]
            ang = fs[0].normal.angle(fs[1].normal, 0.0)
            if (any_flat and ang > math.radians(1.0)) or ang > lim:
                e.smooth = False
            if both_flat and ang <= math.radians(1.0):
                e.smooth = True
        me = bpy.data.meshes.new(name)
        bm.to_mesh(me)
        me.color_attributes.active_color = me.color_attributes["Col"]
        me.color_attributes.render_color_index = 0
        ob = bpy.data.objects.new(name, me)
        bpy.context.scene.collection.objects.link(ob)
        mat = bpy.data.materials.new(name + "_VertexColour")
        mat.use_nodes = True
        nt = mat.node_tree
        bsdf = next(n for n in nt.nodes if n.type == "BSDF_PRINCIPLED")
        attr = nt.nodes.new("ShaderNodeVertexColor")
        attr.layer_name = "Col"
        nt.links.new(attr.outputs["Color"], bsdf.inputs["Base Color"])
        bsdf.inputs["Roughness"].default_value = 0.8
        mat.use_backface_culling = True   # closed shells: export single-sided, so Studio does not draw back faces
        me.materials.append(mat)
        ob["palette_keys"] = ",".join(self.keys)
        return ob


# ---------------------------------------------------------------- checks
def mesh_report(ob):
    """Triangle count, bounding box, and the checks the issue asks for."""
    me = ob.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bm.verts.ensure_lookup_table()
    tris = sum(len(f.verts) - 2 for f in bm.faces)
    non_manifold = sum(1 for e in bm.edges if len(e.link_faces) != 2)
    loose_verts = sum(1 for v in bm.verts if not v.link_edges)
    loose_edges = sum(1 for e in bm.edges if not e.link_faces)
    degenerate = sum(1 for f in bm.faces if f.calc_area() < 1e-8)
    # flipped normals: every shell is closed, so its signed volume must be positive
    seen = set()
    shells = 0
    inward = 0
    for f in bm.faces:
        if f.index in seen:
            continue
        stack = [f]
        seen.add(f.index)
        vol = 0.0
        while stack:
            g = stack.pop()
            v = [x.co for x in g.verts]
            vol += v[0].dot(v[1].cross(v[2])) / 6.0
            for e in g.edges:
                for h in e.link_faces:
                    if h.index not in seen:
                        seen.add(h.index)
                        stack.append(h)
        shells += 1
        if vol <= 0:
            inward += 1
    inconsistent = 0
    for e in bm.edges:
        if len(e.link_faces) == 2:
            l0, l1 = e.link_loops[0], e.link_loops[1]
            if l0.vert == l1.vert:
                inconsistent += 1
    xs = [v.co.x for v in bm.verts]
    ys = [v.co.y for v in bm.verts]
    zs = [v.co.z for v in bm.verts]
    lo = Vector((min(xs), min(ys), min(zs)))
    hi = Vector((max(xs), max(ys), max(zs)))
    # visible-area share per palette key (surface area, a fair stand-in for visible area)
    key = bm.faces.layers.int.get("pal")
    keys = ob["palette_keys"].split(",")
    area = {}
    for f in bm.faces:
        k = keys[f[key]] if key else "?"
        area[k] = area.get(k, 0.0) + f.calc_area()
    total = sum(area.values()) or 1.0
    bm.free()
    return {
        "name": ob.name,
        "tris": tris,
        "verts": len(me.vertices),
        "shells": shells,
        "non_manifold_edges": non_manifold,
        "loose_verts": loose_verts,
        "loose_edges": loose_edges,
        "degenerate_faces": degenerate,
        "inward_shells": inward,
        "inconsistent_normal_edges": inconsistent,
        "transforms_applied": bool(ob.location.length < 1e-9 and tuple(ob.rotation_euler) == (0.0, 0.0, 0.0)
                                   and tuple(round(s, 9) for s in ob.scale) == (1.0, 1.0, 1.0)),
        "bbox_min_blender": [round(c, 3) for c in lo],
        "bbox_max_blender": [round(c, 3) for c in hi],
        "size_blender_xyz": [round(c, 3) for c in (hi - lo)],
        # Roblox axes: X = -Blender X, Y = Blender Z, Z = Blender Y
        "size_studs_roblox_xyz": [round(hi.x - lo.x, 3), round(hi.z - lo.z, 3), round(hi.y - lo.y, 3)],
        "bbox_centre_blender": [round(c, 3) for c in (lo + hi) / 2],
        "colour_area_share": {k: round(v / total, 3) for k, v in sorted(area.items(), key=lambda kv: -kv[1])},
    }


def to_roblox(v):
    """Blender point or offset -> Roblox axes (X right, Y up, -Z forward)."""
    return [round(-v[0], 3) + 0.0, round(v[2], 3) + 0.0, round(v[1], 3) + 0.0]   # + 0.0 turns -0.0 into 0.0


# ---------------------------------------------------------------- export
def _select_only(obs):
    bpy.ops.object.select_all(action="DESELECT")
    for o in obs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = obs[0]


def linear_to_srgb(c):
    return c * 12.92 if c <= 0.0031308 else 1.055 * c ** (1 / 2.4) - 0.055


def _vertex_colours_to_srgb(obs):
    """Rewrite each mesh's "Col" attribute from linear to sRGB values, in place.

    glTF says COLOR_0 is linear, and Blender renders it that way. Studio's importer shows the stored
    numbers as they are (checked in BONK DECK Test, 2026-12-13: linear values came in dark and
    oversaturated), so the file for Roblox has to carry sRGB values. Call this only right before
    the export. A mesh is converted once: a second call leaves it alone.
    """
    for ob in obs:
        col = ob.data.color_attributes.get("Col")
        if col is None or ob.get("col_is_srgb"):
            continue
        ob["col_is_srgb"] = True
        for d in col.data:
            r, g, b, a = d.color
            d.color = (linear_to_srgb(r), linear_to_srgb(g), linear_to_srgb(b), a)


def export_glb(obs, path, srgb_vertex_colours=False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    if srgb_vertex_colours:
        _vertex_colours_to_srgb(obs)
    _select_only(obs)
    bpy.ops.export_scene.gltf(filepath=path, export_format="GLB", use_selection=True, export_apply=True,
                              export_yup=True, export_normals=True, export_texcoords=False,
                              export_materials="EXPORT", export_vertex_color="ACTIVE",
                              export_all_vertex_colors=False, export_active_vertex_color_when_no_material=True,
                              export_draco_mesh_compression_enable=False, export_animations=False)
    return path


# ---------------------------------------------------------------- QA renders
def _setup_render(scene, w, h, bg, silhouette):
    scene.render.resolution_x = w
    scene.render.resolution_y = h
    scene.render.resolution_percentage = 100
    scene.render.film_transparent = False
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    if scene.world is None:
        scene.world = bpy.data.worlds.new("W")
    if silhouette:
        scene.render.engine = "BLENDER_WORKBENCH"
        sh = scene.display.shading
        sh.light = "FLAT"
        sh.color_type = "SINGLE"
        sh.single_color = (0, 0, 0)
        sh.show_cavity = False
        sh.show_shadows = False
        sh.show_object_outline = False
        scene.world.use_nodes = False
        scene.world.color = (1, 1, 1)
        return
    # Lit like a plain Roblox scene: strong white ambient plus one sun, so flat colours stay close to their hex.
    scene.render.engine = "BLENDER_EEVEE"
    world = scene.world
    world.use_nodes = True
    nt = world.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputWorld")
    mix = nt.nodes.new("ShaderNodeMixShader")
    path = nt.nodes.new("ShaderNodeLightPath")
    cam_bg = nt.nodes.new("ShaderNodeBackground")
    cam_bg.inputs["Color"].default_value = hex_linear(bg)
    amb = nt.nodes.new("ShaderNodeBackground")
    amb.inputs["Color"].default_value = (1, 1, 1, 1)
    amb.inputs["Strength"].default_value = 0.6
    nt.links.new(path.outputs["Is Camera Ray"], mix.inputs["Fac"])
    nt.links.new(amb.outputs["Background"], mix.inputs[1])
    nt.links.new(cam_bg.outputs["Background"], mix.inputs[2])
    nt.links.new(mix.outputs["Shader"], out.inputs["Surface"])
    if "QA_Sun" not in bpy.data.objects:
        sun_data = bpy.data.lights.new("QA_Sun", "SUN")
        sun_data.energy = 1.5
        sun_data.angle = math.radians(3)
        sun = bpy.data.objects.new("QA_Sun", sun_data)
        scene.collection.objects.link(sun)
        sun.rotation_euler = (math.radians(50), math.radians(-12), math.radians(-35))


def _camera(scene, loc, target, ortho_scale=None, fov_deg=None):
    cam_data = bpy.data.cameras.new("QA_Cam")
    cam = bpy.data.objects.new("QA_Cam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = Vector(loc)
    cam.rotation_euler = (Vector(target) - Vector(loc)).to_track_quat("-Z", "Y").to_euler()
    if ortho_scale:
        cam_data.type = "ORTHO"
        cam_data.ortho_scale = ortho_scale
    else:
        cam_data.sensor_fit = "VERTICAL"
        cam_data.angle_y = math.radians(fov_deg or 70.0)
    cam_data.clip_start = 0.05
    cam_data.clip_end = 2000
    scene.camera = cam
    return cam


def render(scene, path, loc, target, w=800, h=600, ortho_scale=None, fov_deg=None, bg="#D9DCE3", silhouette=False):
    _setup_render(scene, w, h, bg, silhouette)
    cam = _camera(scene, loc, target, ortho_scale, fov_deg)
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
    bpy.data.objects.remove(cam, do_unlink=True)
    return path


def add_dummy(grip_world=(-1.5, -1.75, 3.5)):
    """A 5-stud blocky R15-proportioned stand-in, facing -Y, right arm raised to the tool pose.
    Its right hand centre sits at grip_world. Returns the object (vertex coloured, grey)."""
    b = Builder()
    PALETTE.setdefault("dummy", "#8E97A8")
    PALETTE.setdefault("dummy_dark", "#6C7587")

    def box(lo, hi, col):
        (x0, y0, z0), (x1, y1, z1) = lo, hi
        outline = [(y0, z0), (y1, z0), (y1, z1), (y0, z1)]
        b.prism(outline, (x1 - x0) / 2, 0.06, col, x_centre=(x0 + x1) / 2)

    box((-1, -0.5, 2), (1, 0.5, 4), "dummy")              # torso
    box((-1, -0.5, 0), (-0.05, 0.5, 2), "dummy_dark")     # right leg
    box((0.05, -0.5, 0), (1, 0.5, 2), "dummy_dark")       # left leg
    box((-0.6, -0.6, 4), (0.6, 0.6, 5.0), "dummy")        # head
    box((1, -0.5, 2), (2, 0.5, 4), "dummy_dark")          # left arm, down
    gx, gy, gz = grip_world
    box((gx - 0.5, gy - 0.25, gz - 0.5), (gx + 0.5, 0.0, gz + 0.5), "dummy_dark")  # right arm, forward
    ob = b.to_object("Dummy_R15")
    return ob


def add_floor(size=400, color_key="floor"):
    PALETTE.setdefault("floor", "#F3E3C3")
    b = Builder()
    s = size / 2
    b.prism([(-s, -0.2), (s, -0.2), (s, 0.0), (-s, 0.0)], s, 0.01, "floor")
    return b.to_object("Floor")


# ---------------------------------------------------------------- shared weapon parts
def stud(b, x, y, z, r, color, n=5, depth=0.04):
    """Low dome pointing out along X: fasteners, bubbles and other small moulded dots."""
    m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.pi / 2, 4, "Z")
    b.ellipsoid((0, 0, 0), (r, depth, r), n, 2, color, mat=m)


def lens(b, x, y, z, half_len, half_h, thick, color, deg=0.0, n=8, rings=2):
    """A rounded leaf seen from the side: feathers, comb lobes, blush. Its thin axis is X."""
    m = (Matrix.Translation((x, y, z)) @ Matrix.Rotation(math.radians(deg), 4, "X")
         @ Matrix.Rotation(math.pi / 2, 4, "Z"))
    b.ellipsoid((0, 0, 0), (half_len, thick, half_h), n, rings, color, mat=m)


def toy_grip(b, handle, guard):
    """The handle both weapons share, centred on the origin: one broad plastic handle with an ink foot,
    a raised oval panel on each side, a chunky trigger guard and an oversized yellow trigger."""
    b.prism([(-0.48, 0.50), (-0.24, -0.32), (-0.17, -0.39), (0.31, -0.39), (0.37, -0.32), (0.24, 0.50)], 0.22, 0.06,
            handle)
    b.prism([(-0.23, -0.36), (-0.18, -0.48), (0.34, -0.48), (0.40, -0.36)], 0.25, 0.05, "ink")
    for sx in (-1, 1):
        m = Matrix.Translation((sx * 0.22, 0.00, 0.06)) @ Matrix.Rotation(math.radians(-14), 4, "X")
        b.ellipsoid((0, 0, 0), (0.035, 0.12, 0.20), 6, 2, guard, mat=m)
    b.prism([(-0.30, 0.04), (-0.30, -0.12), (-0.88, -0.12), (-1.00, 0.00), (-0.94, 0.64), (-0.78, 0.64),
             (-0.84, 0.08), (-0.80, 0.04)], 0.15, 0.04, guard)
    b.prism([(-0.52, 0.46), (-0.72, 0.46), (-0.71, 0.22), (-0.63, 0.13), (-0.53, 0.17)], 0.08, 0.025, "hud")


def scale_mesh(ob, s):
    """Uniform scale about the origin (the grip point), baked into the mesh so transforms stay applied."""
    ob.data.transform(Matrix.Scale(s, 4))
    ob.data.update()


def underside(top, bottom, limit=-0.45):
    """Colour picker for lofts: faces whose mid angle points down get the darker tone."""
    def pick(_ring, _seg, mid):
        return bottom if math.sin(mid) < limit else top
    return pick
