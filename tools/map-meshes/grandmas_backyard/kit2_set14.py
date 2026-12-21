# Grandma's Backyard kit 2, set 14 (#99 style fix round 8): garden props inside the fence. Headless:
#   blender -b --factory-startup --python tools/map-meshes/grandmas_backyard/kit2_set14.py -- <out dir> [--render] [name ...]
#       builds and checks the set 14 props (or only the named ones) and, with --render, writes qa14/<prop>_<view>.jpg
#   ... kit2_set14.py -- <upload dir> --export14 [--render]
#       merges each prop into one mesh and writes grandmas_backyard_map_meshes_14.glb and manifest_14.json
# Set 14: the two patio screens (vertical planks like the fence bays), the tree lantern as a ribbed paper body with a
# Neon glow core, a flower trio that replaces the three kit 1 flower clumps at the same native size, and the six main
# slab paths as one mesh each (a mitred kerb ribbon with slabs cut on the bisectors). kit2.py is not changed: this
# module runs its source without the last line (its main) and reuses its Build, Piece, mesh, colour and check helpers.
# Roblox axes in every call (x east, y up, z south, studs), flat sRGB vertex colours, 1-segment bevels, no random
# module (Rng from kit2 is a fixed sequence, so the same script gives the same meshes).
import bpy, bmesh, sys, os, json, math, types
from mathutils import Vector, Matrix
from mathutils.bvhtree import BVHTree

_HERE = os.path.dirname(os.path.abspath(__file__))
_KIT2 = os.path.join(_HERE, 'kit2.py')
_SRC = open(_KIT2).read(); _TAIL = 'export_main() if EXPORT else main()'
assert _SRC.rstrip().endswith(_TAIL), 'kit2.py no longer ends with its main call'
K2 = types.ModuleType('kit2'); K2.__file__ = _KIT2
exec(compile(_SRC[:_SRC.rindex(_TAIL)], _KIT2, 'exec'), K2.__dict__)
K = K2.K
B, ci, Build, Rng = K2.B, K2.ci, K2.Build, K2.Rng
ext, loft, lathe2, hring, sweep, tube_loop, inset2, seg_dist = K2.ext, K2.loft, K2.lathe2, K2.hring, K2.sweep, K2.tube_loop, K2.inset2, K2.seg_dist
Mesh12, colour_report, merged, clip_check = K2.Mesh12, K2.colour_report, K2.merged, K2.clip_check

OUT = K.OUT; RENDER = K.RENDER; ONLY = K.ONLY; EXPORT14 = '--export14' in K.argv

for _n, _h in (('S14Paper', 'F7E3C8'), ('S14PaperL', 'FBEEDD'), ('S14PaperS', 'EDD2B0'), ('S14Rib', 'E6AA88'),
               ('S14LWood', '6B4A3A'), ('S14LWoodL', '86634E'), ('S14LWoodD', '533829'), ('S14Wire', '4A3D38'), ('S14Glow', 'D8A050'),
               ('S14Pink', 'F08CB4'), ('S14PinkL', 'F6AACB'), ('S14PinkD', 'D9709C')):
    if _n not in K.PAL: K.PAL[_n] = _h; K.NAMES.append(_n); K.RGB.append(K.hx(_h))

# =============================================================== map data read from Studio (read only, 2026-12-19)
# every bot link of the map (03_Hooks BotNode Links): (name, (x, z), (x, z))
S14_LINKS = (
    ('1-2', (11, -9), (0, -11)), ('1-7', (11, -9), (13, -22)), ('1-41', (11, -9), (-5, -31)),
    ('1-70', (11, -9), (13, -2)), ('2-7', (0, -11), (13, -22)), ('2-8', (0, -11), (-10, -10.5)),
    ('2-41', (0, -11), (-5, -31)), ('2-83', (0, -11), (-6, -15)), ('3-6', (-9.5, -4), (-8, 14)),
    ('3-8', (-9.5, -4), (-10, -10.5)), ('3-79', (-9.5, -4), (-14, -19)), ('3-83', (-9.5, -4), (-6, -15)),
    ('3-87', (-9.5, -4), (-16, -11)), ('4-5', (11.5, 3), (6, 12.5)), ('4-70', (11.5, 3), (13, -2)),
    ('4-75', (11.5, 3), (12, 9)), ('5-72', (6, 12.5), (7, 37)), ('5-75', (6, 12.5), (12, 9)),
    ('6-82', (-8, 14), (-8, 27)), ('7-41', (13, -22), (-5, -31)), ('7-71', (13, -22), (16, -32)),
    ('7-83', (13, -22), (-6, -15)), ('8-83', (-10, -10.5), (-6, -15)), ('8-87', (-10, -10.5), (-16, -11)),
    ('9-55', (39, 13), (40, -9)), ('9-61', (39, 13), (52, 12)), ('9-68', (39, 13), (31, 13)),
    ('9-80', (39, 13), (40, 23)), ('10-51', (34.5, -21.5), (24, -13)), ('10-67', (34.5, -21.5), (62, -24)),
    ('11-73', (30, -30), (43, -32)), ('11-76', (30, -30), (24, -29)), ('12-13', (-62, -47), (-62, -34)),
    ('12-20', (-62, -47), (-50, -42)), ('12-21', (-62, -47), (-50, -29)), ('12-28', (-62, -47), (-38, -47)),
    ('13-14', (-62, -34), (-62, -21)), ('13-20', (-62, -34), (-50, -42)), ('13-21', (-62, -34), (-50, -29)),
    ('13-29', (-62, -34), (-38, -34)), ('14-15', (-62, -21), (-62, -8)), ('14-20', (-62, -21), (-50, -42)),
    ('14-21', (-62, -21), (-50, -29)), ('14-84', (-62, -21), (-62, -15)), ('15-84', (-62, -8), (-62, -15)),
    ('16-17', (-62, 5), (-62, 18)), ('16-22', (-62, 5), (-50, 10)), ('16-74', (-62, 5), (-47, 4)),
    ('17-18', (-62, 18), (-62, 31)), ('17-22', (-62, 18), (-50, 10)), ('17-27', (-62, 18), (-39, 17)),
    ('18-19', (-62, 31), (-62, 44)), ('18-23', (-62, 31), (-50, 36)), ('18-30', (-62, 31), (-38, 31)),
    ('19-23', (-62, 44), (-50, 36)), ('19-25', (-62, 44), (-43, 47)), ('20-21', (-50, -42), (-50, -29)),
    ('20-26', (-50, -42), (-42, -18)), ('20-28', (-50, -42), (-38, -47)), ('20-29', (-50, -42), (-38, -34)),
    ('21-28', (-50, -29), (-38, -47)), ('21-29', (-50, -29), (-38, -34)), ('21-69', (-50, -29), (-29, -29)),
    ('21-81', (-50, -29), (-36, -15)), ('22-27', (-50, 10), (-39, 17)), ('22-74', (-50, 10), (-47, 4)),
    ('23-25', (-50, 36), (-43, 47)), ('23-30', (-50, 36), (-38, 31)), ('24-26', (-43, -4), (-42, -18)),
    ('24-74', (-43, -4), (-47, 4)), ('24-81', (-43, -4), (-36, -15)), ('25-30', (-43, 47), (-38, 31)),
    ('26-29', (-42, -18), (-38, -34)), ('26-79', (-42, -18), (-14, -19)), ('26-81', (-42, -18), (-36, -15)),
    ('27-32', (-39, 17), (-27, 22)), ('27-74', (-39, 17), (-47, 4)), ('28-29', (-38, -47), (-38, -34)),
    ('29-69', (-38, -34), (-29, -29)), ('29-81', (-38, -34), (-36, -15)), ('30-78', (-38, 31), (-26, 29)),
    ('31-81', (-31, -11), (-36, -15)), ('31-87', (-31, -11), (-16, -11)), ('32-38', (-27, 22), (-14, 26)),
    ('32-40', (-27, 22), (-9, 38)), ('32-78', (-27, 22), (-26, 29)), ('33-34', (-25, -47), (-25, -34)),
    ('33-39', (-25, -47), (-13, -42)), ('33-42', (-25, -47), (-1, -47)), ('34-36', (-25, -34), (-21, -21)),
    ('34-39', (-25, -34), (-13, -42)), ('34-69', (-25, -34), (-29, -29)), ('34-79', (-25, -34), (-14, -19)),
    ('35-37', (-24, 35), (-19, 47)), ('35-38', (-24, 35), (-14, 26)), ('35-78', (-24, 35), (-26, 29)),
    ('35-82', (-24, 35), (-8, 27)), ('35-88', (-24, 35), (-4, 33)), ('36-39', (-21, -21), (-13, -42)),
    ('36-79', (-21, -21), (-14, -19)), ('37-40', (-19, 47), (-9, 38)), ('37-43', (-19, 47), (1, 47)),
    ('37-72', (-19, 47), (7, 37)), ('38-40', (-14, 26), (-9, 38)), ('38-78', (-14, 26), (-26, 29)),
    ('38-82', (-14, 26), (-8, 27)), ('38-88', (-14, 26), (-4, 33)), ('39-41', (-13, -42), (-5, -31)),
    ('39-42', (-13, -42), (-1, -47)), ('39-45', (-13, -42), (7, -36)), ('39-79', (-13, -42), (-14, -19)),
    ('40-43', (-9, 38), (1, 47)), ('40-44', (-9, 38), (3, 33)), ('40-46', (-9, 38), (13, 42)),
    ('40-72', (-9, 38), (7, 37)), ('40-78', (-9, 38), (-26, 29)), ('40-82', (-9, 38), (-8, 27)),
    ('40-88', (-9, 38), (-4, 33)), ('41-42', (-5, -31), (-1, -47)), ('41-45', (-5, -31), (7, -36)),
    ('41-83', (-5, -31), (-6, -15)), ('42-45', (-1, -47), (7, -36)), ('42-47', (-1, -47), (14, -47)),
    ('42-71', (-1, -47), (16, -32)), ('43-44', (1, 47), (3, 33)), ('43-46', (1, 47), (13, 42)),
    ('43-50', (1, 47), (23, 33)), ('43-72', (1, 47), (7, 37)), ('43-88', (1, 47), (-4, 33)),
    ('44-72', (3, 33), (7, 37)), ('44-88', (3, 33), (-4, 33)), ('45-47', (7, -36), (14, -47)),
    ('45-76', (7, -36), (24, -29)), ('46-48', (13, 42), (15, 22)), ('46-72', (13, 42), (7, 37)),
    ('46-86', (13, 42), (22, 17)), ('47-71', (14, -47), (16, -32)), ('48-50', (15, 22), (23, 33)),
    ('48-53', (15, 22), (34, 26)), ('48-75', (15, 22), (12, 9)), ('48-86', (15, 22), (22, 17)),
    ('49-68', (22, 11), (31, 13)), ('49-86', (22, 11), (22, 17)), ('50-53', (23, 33), (34, 26)),
    ('50-86', (23, 33), (22, 17)), ('51-52', (24, -13), (29, -1)), ('51-76', (24, -13), (24, -29)),
    ('51-77', (24, -13), (30, -7)), ('51-85', (24, -13), (22, -1)), ('52-77', (29, -1), (30, -7)),
    ('52-85', (29, -1), (22, -1)), ('53-54', (34, 26), (35, 42)), ('53-80', (34, 26), (40, 23)),
    ('54-58', (35, 42), (47, 47)), ('55-62', (40, -9), (53, -14)), ('56-64', (41, -37), (57, -36)),
    ('56-67', (41, -37), (62, -24)), ('56-73', (41, -37), (43, -32)), ('57-63', (47, 24), (54, 35)),
    ('57-65', (47, 24), (60, 23)), ('57-80', (47, 24), (40, 23)), ('58-63', (47, 47), (54, 35)),
    ('58-66', (47, 47), (60, 47)), ('59-60', (48, -26), (50, -47)), ('59-62', (48, -26), (53, -14)),
    ('59-64', (48, -26), (57, -36)), ('59-67', (48, -26), (62, -24)), ('59-73', (48, -26), (43, -32)),
    ('60-64', (50, -47), (57, -36)), ('60-73', (50, -47), (43, -32)), ('61-65', (52, 12), (60, 23)),
    ('62-64', (53, -14), (57, -36)), ('62-67', (53, -14), (62, -24)), ('63-65', (54, 35), (60, 23)),
    ('63-66', (54, 35), (60, 47)), ('63-80', (54, 35), (40, 23)), ('64-67', (57, -36), (62, -24)),
    ('64-73', (57, -36), (43, -32)), ('65-66', (60, 23), (60, 47)), ('67-73', (62, -24), (43, -32)),
    ('68-77', (31, 13), (30, -7)), ('68-86', (31, 13), (22, 17)), ('70-85', (13, -2), (22, -1)),
    ('71-76', (16, -32), (24, -29)), ('72-88', (7, 37), (-4, 33)), ('76-77', (24, -29), (30, -7)),
    ('77-85', (30, -7), (22, -1)), ('78-88', (-26, 29), (-4, 33)), ('79-87', (-14, -19), (-16, -11)),
    ('81-84', (-36, -15), (-62, -15)), ('82-88', (-8, 27), (-4, 33)),)
# kit 1 flower MeshParts as placed: (path, kind, x, y, z, R00, R02, size x, y, z); turned about y only
S14_FLOWER_INST = (
    ('Flowers.FlowersDaisy', 'Daisy', -24.921, 1.066, 49.255, 0.682, 0.731, 2.444, 1.993, 2.609),
    ('Flowers.FlowersLavender', 'Lavender', -21.943, 1.066, 48.945, -0.07, 0.998, 2.444, 1.993, 2.609),
    ('Flowers.FlowersBerry', 'Berry', -19.001, 0.787, 49.5, -0.777, 0.629, 1.759, 1.435, 1.878),
    ('Flowers.FlowersDaisy', 'Daisy', -16.059, 0.787, 49.5, -0.99, -0.139, 1.759, 1.435, 1.878),
    ('Flowers.FlowersLavender', 'Lavender', -13.079, 0.787, 49.5, -0.574, -0.819, 1.759, 1.435, 1.878),
    ('Flowers.FlowersBerry', 'Berry', -10.049, 0.787, 49.5, 0.208, -0.978, 1.759, 1.435, 1.878),
    ('Flowers.FlowersDaisy', 'Daisy', -6.988, 0.787, 49.5, 0.857, -0.515, 1.759, 1.435, 1.878),
    ('Flowers.FlowersLavender', 'Lavender', 7.066, 1.066, 49.045, 0.961, 0.276, 2.444, 1.993, 2.609),
    ('Flowers.FlowersBerry', 'Berry', 10.077, 1.066, 49.233, 0.454, 0.891, 2.444, 1.993, 2.609),
    ('Flowers.FlowersDaisy', 'Daisy', -17.247, 2.739, 38.372, -0.94, -0.342, 1.692, 1.379, 1.806),
    ('Flowers.FlowersLavender', 'Lavender', 15.977, 1.066, 49.174, -0.921, 0.391, 2.444, 1.993, 2.609),
    ('Flowers.FlowersDaisy', 'Daisy', 20.753, 2.739, 40.372, -0.94, -0.342, 1.692, 1.379, 1.806),
    ('Flowers.FlowersBerry', 'Berry', 19.247, 2.739, 39.728, 0.94, 0.342, 1.692, 1.379, 1.806),
    ('Flowers.FlowersLavender', 'Lavender', 24.97, 1.066, 49.073, 0.469, -0.883, 2.444, 1.993, 2.609),
    ('Flowers.FlowersBerry', 'Berry', -64.5, 0.787, 11.872, 0.966, -0.259, 1.759, 1.435, 1.878),
    ('Flowers.FlowersDaisy', 'Daisy', -64.5, 0.787, 14.625, 0.848, 0.53, 1.759, 1.435, 1.878),
    ('Flowers.FlowersLavender', 'Lavender', -64.5, 0.787, 17.362, 0.191, 0.982, 1.759, 1.435, 1.878),
    ('Flowers.FlowersBerry', 'Berry', -64.5, 0.787, 20.123, -0.588, 0.809, 1.759, 1.435, 1.878),
    ('Flowers.FlowersDaisy', 'Daisy', 64.057, 1.066, 13.433, -0.993, 0.122, 2.444, 1.993, 2.609),
    ('Flowers.FlowersLavender', 'Lavender', 64.022, 1.066, 16.486, -0.766, -0.643, 2.444, 1.993, 2.609),
    ('Flowers.FlowersBerry', 'Berry', 64.036, 1.066, 19.547, -0.052, -0.999, 2.444, 1.993, 2.609),
    ('Flowers.FlowersDaisy', 'Daisy', 64.091, 1.066, 22.579, 0.695, -0.719, 2.444, 1.993, 2.609),
    ('Flowers.FlowersLavender', 'Lavender', 64.152, 1.066, 25.56, 1, 0.017, 2.444, 1.993, 2.609),
    ('Flowers.FlowersBerry', 'Berry', 64.179, 1.066, 28.503, 0.669, 0.743, 2.444, 1.993, 2.609),
    ('Flowers.FlowersBerry', 'Berry', -18.753, 2.739, 37.728, 0.94, 0.342, 1.692, 1.379, 1.806),
    ('Edges.FlowersDaisy', 'Daisy', -62.5, 0.731, 0.7, 0.342, 0.94, 2.068, 1.683, 2.211),
    ('Edges.FlowersLavender', 'Lavender', -60.7, 0.665, 0.9, -0.342, 0.94, 1.88, 1.53, 2.01),
    ('Edges.FlowersBerry', 'Berry', 60.95, 0.731, -33.8, -0.866, -0.5, 2.068, 1.683, 2.211),
    ('Edges.FlowersDaisy', 'Daisy', 62.75, 0.665, -33.6, 0.866, -0.5, 1.88, 1.53, 2.01),
    ('Edges.FlowersLavender', 'Lavender', 60.9, 0.731, 11.2, -0.94, -0.342, 2.068, 1.683, 2.211),
    ('Edges.FlowersBerry', 'Berry', 62.7, 0.665, 11.4, -0.94, 0.342, 1.88, 1.53, 2.01),
    ('Edges.FlowersBerry', 'Berry', 33.1, 0.731, 46.1, -0.866, -0.5, 2.068, 1.683, 2.211),
    ('Edges.FlowersDaisy', 'Daisy', 34.9, 0.665, 46.3, 0.866, -0.5, 1.88, 1.53, 2.01),
    ('Edges.FlowersDaisy', 'Daisy', -38.9, 0.731, 46.1, 0.342, 0.94, 2.068, 1.683, 2.211),
    ('Edges.FlowersLavender', 'Lavender', -37.1, 0.665, 46.3, -0.342, 0.94, 1.88, 1.53, 2.01),
    ('Tufts.FlowerClump', 'Lavender', -42.622, 0.399, -26.552, 0.237, -0.971, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Lavender', -52.239, 0.399, -24.875, 0.235, -0.972, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Berry', 38.318, 0.399, -37.169, 0.219, -0.976, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Lavender', 36.582, 0.399, -36.512, 0.921, 0.391, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Berry', 38.952, 0.399, -38.146, 0.774, 0.633, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Berry', 49.304, 0.399, 36.132, -0.252, -0.968, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Berry', -42.85, 0.399, 27.151, -0.845, -0.534, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Daisy', -56.846, 0.399, 35.996, 0.923, -0.385, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Lavender', 49.352, 0.399, 38.166, -0.5, 0.866, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Daisy', 53.739, 0.399, 30.076, 0.592, 0.806, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Daisy', -48.938, 0.399, -22.93, -0.643, -0.766, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Berry', -55.584, 0.399, -28.129, -1, 0.014, 1.128, 0.918, 1.206),
    ('Tufts.FlowerClump', 'Berry', -53.003, 0.399, -22.942, -0.497, 0.868, 1.128, 0.918, 1.206),
)
# old path slabs per MainPaths folder: (x, z, turn about y in degrees = walking direction, slab width, slab length)
S14_PATHS = {
    'P1': ((-54.772, -37.689, 29.055, 4, 2.84), (-53.315, -35.066, 29.055, 4, 2.84), (-51.798, -32.479, 32.775, 4, 2.84), (-50.109, -30.002, 36.119, 4, 2.84), (-48.279, -27.626, 39.123, 4, 2.84), (-46.333, -25.343, 41.82, 4, 2.84), (-44.3, -23.138, 43.815, 4, 2.84), (-42.197, -20.999, 45.785, 4, 2.84), (-40.027, -18.928, 47.726, 4, 2.84), (-37.794, -16.925, 49.635, 4, 2.84), (-35.481, -15.019, 57.946, 4, 2.84), (-32.922, -13.458, 67.085, 4, 2.84), (-30.147, -12.327, 76.669, 4, 2.84), (-27.221, -11.681, 86.186, 4, 2.84), (-24.228, -11.483, 86.514, 4, 2.84), (-21.233, -11.308, 87.026, 4, 2.84), (-18.235, -11.2, 90, 4, 2.84), (-15.367, -10.43, 65.072, 4, 2.84), (-12.865, -8.781, 53.393, 4, 2.84), (-10.567, -6.854, 48.576, 4, 2.84)),
    'P2': ((-54.123, 39.271, 128.29, 4, 2.84), (-51.768, 37.412, 128.29, 4, 2.84), (-49.191, 35.881, 117.224, 4, 2.84), (-46.484, 34.59, 113.607, 4, 2.84), (-43.705, 33.464, 110.772, 4, 2.84), (-40.878, 32.46, 108.399, 4, 2.84), (-38.015, 31.567, 106.099, 4, 2.84), (-35.12, 30.78, 103.876, 4, 2.84), (-32.2, 30.095, 101.733, 4, 2.84), (-29.262, 29.49, 101.31, 4, 2.84), (-26.32, 28.904, 100.869, 4, 2.84), (-23.373, 28.34, 100.408, 4, 2.84), (-20.422, 27.799, 99.926, 4, 2.84), (-17.468, 27.279, 104.792, 4, 2.84), (-14.581, 26.471, 111.332, 4, 2.84), (-11.863, 25.222, 120.296, 4, 2.84), (-9.659, 23.242, 147.973, 4, 2.84), (-8.445, 20.52, 161.328, 4, 2.84), (-8.1, 17.548, -180, 4, 2.84), (-8.1, 14.548, -180, 4, 2.84), (-8.1, 11.548, -180, 4, 2.84)),
    'P3a': ((54.42, -38.459, -46.061, 4, 2.84), (52.26, -36.377, -46.061, 4, 2.84), (49.758, -34.742, -64.179, 4, 2.84), (46.982, -33.62, -71.468, 4, 2.84), (44.074, -32.896, -77.593, 4, 2.84), (41.127, -32.338, -81.212, 4, 2.84), (38.16, -31.893, -82.959, 4, 2.84), (35.18, -31.55, -84.661, 4, 2.84), (32.193, -31.27, -84.661, 4, 2.84)),
    'P3b': ((13.153, -23.924, -38.784, 4, 1.54), (11.681, -22.092, -39.014, 4, 2.84), (9.788, -19.765, -39.259, 4, 2.84), (7.877, -17.452, -39.806, 4, 2.84), (6.234, -14.952, -27.872, 4, 2.84), (5.184, -12.152, -14.995, 4, 2.84)),
    'P4': ((54.856, 37.998, -150.255, 4, 2.84), (53.367, 35.393, -150.255, 4, 2.84), (51.752, 32.866, -146.104, 4, 2.84), (50.015, 30.42, -142.431, 4, 2.84), (48.104, 28.112, -136.937, 4, 2.84), (45.806, 26.203, -121.383, 4, 2.84), (43.023, 25.16, -100.158, 4, 2.84), (40.036, 25.024, -85.889, 4, 2.84), (37.059, 25.369, -81.158, 4, 2.84), (34.071, 25.605, -86.771, 4, 2.84), (31.073, 25.513, -95.837, 4, 2.84), (28.092, 25.182, -99.462, 4, 2.84), (25.135, 24.676, -101.441, 4, 2.84), (22.202, 24.05, -104.036, 4, 2.84), (19.315, 23.241, -107.571, 4, 2.84), (16.611, 21.986, -125.263, 4, 2.84), (14.679, 19.746, -152.608, 4, 2.84), (13.75, 16.908, -166.759, 3.5, 2.84), (13.154, 13.969, -171.641, 3.5, 2.84), (12.766, 10.997, -166.822, 3.5, 2.84), (11.617, 8.262, -144.583, 3.5, 2.84)),
    'P6': ((1.171, 40.658, 153.435, 4, 2.84), (2.51, 37.974, 154.011, 4, 2.84), (3.809, 35.27, 154.592, 4, 2.84), (5.056, 32.541, 155.772, 4, 2.84), (5.754, 29.633, 173.003, 4, 2.84), (6.067, 26.651, 177.138, 4, 2.84), (6.2, 23.654, -180, 4, 2.84), (6.2, 20.654, -180, 4, 2.84), (6.146, 17.654, -178.688, 4, 2.84), (6.003, 14.658, -176.634, 4, 2.84), (5.572, 11.697, -164.745, 4, 2.84)),
}
S14_LANTERN_CENTRES = ((2.995, 22.619, -16.988), (16.609, 21.619, -14.955), (20.935, 22.819, -2.2), (14.544, 21.419, 9.088), (7.901, 22.419, 21.707), (-5.623, 21.819, 19.61), (-19.109, 22.919, 14.93), (-19.538, 21.519, 0.682), (-19.538, 22.519, -14.195), (-5.315, 21.719, -16.358))   # the kit 1 lantern MeshParts (size 2.3 x 4.5625 x 2.187, no turn)
S14_TOPS = (0.030, 0.035, 0.060, 0.070, 0.100, 0.105, 0.115, 0.130, 0.140, 0.150, 0.155, 0.165, 0.200, 0.240)   # flat ground tops in the yard
S14_COURT = (((6.9, -9.7), (9.7, 9.7)), ((-9.7, -9.7), (-6.9, 9.7)), ((-9.7, 6.9), (9.7, 9.7)), ((-9.7, -9.7), (9.7, -6.9)))   # TreeCourt kerbs (x, z) lo, hi
S14_NEED = 1.2; S14_YLINK = 7.0

def link_min(pts):
    """Smallest plan distance from map points (x, y, z) below y 7 to any bot link: (distance, link, point)."""
    best = (1e9, None, None)
    for q in pts:
        if q[1] >= S14_YLINK: continue
        for nm, a, b_ in S14_LINKS:
            if abs(q[0] - a[0]) > best[0] + 60 and abs(q[0] - b_[0]) > best[0] + 60: continue
            d = seg_dist(q[0], q[2], a, b_)
            if d < best[0]: best = (d, nm, (round(q[0], 3), round(q[1], 3), round(q[2], 3)))
    return best

# =============================================================== small helpers
def wood(top, side, under=None):
    return lambda n, c: top if n[1] > 0.5 else ((under or side) if n[1] < -0.5 else side)

def sec8(x0, x1, z0, z1, c):
    """A rectangle (s, t) with its four corners cut by c."""
    return [(x0 + c, z0), (x1 - c, z0), (x1, z0 + c), (x1, z1 - c), (x1 - c, z1), (x0 + c, z1), (x0, z1 - c), (x0, z0 + c)]

def skin(p, rings, col, caps=(True, True), outward=None):
    """Faces over closed rings of Roblox points; side faces turned away from the ring centres (or along outward(q)).
    col = name or f(normal, centre). caps: close the first / last ring."""
    m = Mesh12(p); n = len(rings[0]); vs = [[m.v(q) for q in r] for r in rings]
    cen = [Vector(tuple(sum(q[i] for q in r) / n for i in range(3))) for r in rings]
    cf = col if callable(col) else (lambda nn, c: col)
    def face(ids, out):
        pts = [Vector(tuple(v.co)) for v in ids]
        a = pts[1] - pts[0]; b_ = pts[2] - pts[0]; nb = a.cross(b_)
        if nb.length < 1e-12 and len(pts) > 3: nb = (pts[2] - pts[1]).cross(pts[3] - pts[1])
        nr = Vector((nb.x, nb.z, -nb.y)); nr = nr.normalized() if nr.length > 1e-12 else nr
        if nr.dot(Vector(out)) < 0: nr = -nr
        cr = sum((Vector((v.co.x, v.co.z, -v.co.y)) for v in ids), Vector()) / len(ids)
        m.f(ids, cf(tuple(nr), tuple(cr)), tuple(out))
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n; ids = [vs[k][i], vs[k][j], vs[k + 1][j], vs[k + 1][i]]
            mid = (Vector(rings[k][i]) + Vector(rings[k][j]) + Vector(rings[k + 1][j]) + Vector(rings[k + 1][i])) / 4
            out = outward(tuple(mid)) if outward else tuple(mid - (cen[k] + cen[k + 1]) / 2)
            face(ids, out)
    if caps[0]: face(list(reversed(vs[0])), tuple(cen[0] - cen[1]))
    if caps[1]: face(vs[-1], tuple(cen[-1] - cen[-2]))
    m.done()

def bmesh_of(b, mat=None):
    """All pieces of a Build as one triangulated bmesh (Blender axes), moved by mat."""
    bm = bmesh.new(); bm.faces.layers.int.new('col'); bm.faces.layers.int.new('sm')
    for p in b.pieces.values():
        me = bpy.data.meshes.new('t'); p.bm.to_mesh(me); bm.from_mesh(me); bpy.data.meshes.remove(me)
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    if mat is not None: bmesh.ops.transform(bm, matrix=mat, verts=bm.verts)
    bm.faces.ensure_lookup_table(); bm.normal_update(); return bm

def R3(v): return (v.x, v.z, -v.y)

def close_pairs(bm, close_lim=0.02):
    """Same-facing faces of different colours closer than close_lim (as s12_check)."""
    tree = BVHTree.FromBMesh(bm); cl = bm.faces.layers.int['col']; close = {}
    for f in bm.faces:
        if f.calc_area() < 1e-6: continue
        nn = f.normal; cen = f.calc_center_median()
        for p0 in [cen] + [cen.lerp(v.co, 0.8) for v in f.verts]:
            o = p0 + nn * 1e-3; t0 = 0.0
            for _ in range(8):
                lim = close_lim + 1e-3 - t0
                if lim <= 0: break
                loc, nrm, idx, dist = tree.ray_cast(o - nn * t0, -nn, lim)
                if loc is None: break
                t0 += dist + 1e-5
                if idx == f.index: continue
                g_ = bm.faces[idx]
                if nrm.dot(nn) > 0.98 and g_[cl] != f[cl]:
                    k = K.NAMES[f[cl]] + ' over ' + K.NAMES[g_[cl]]
                    e = close.setdefault(k, {'n': 0, 'at': [round(c, 3) for c in R3(p0)], 'gap': round(t0 - 1e-3, 4)}); e['n'] += 1
    return close

def flat_tops(bm, mat_rows=None, lim=0.02):
    """Faces facing straight up or down whose height (Roblox y, after mat_rows) is within lim of a yard ground top."""
    hits = {}
    for f in bm.faces:
        if abs(f.normal.z) < 0.98 or f.calc_area() < 1e-6: continue
        y = f.calc_center_median().z
        for t in S14_TOPS:
            if abs(y - t) < lim - 1e-9: hits[round(y, 4)] = hits.get(round(y, 4), 0) + 1
    return hits

def cover_check(bm, lo, hi, faces=('west', 'east', 'north', 'south', 'top'), step=0.25):
    """As s12_check: for each visible box face, rays from outside on a 0.25 grid that skip faces turned away; a spot is
    open if the first face met is more than 0.3 inside the box face or missing. Box lo, hi in the mesh's own axes."""
    tree = BVHTree.FromBMesh(bm); cover = {}; ok = True
    def first_seen(o, d, lim):
        t0 = 0.0
        for _ in range(24):
            loc, nrm, idx, dist = tree.ray_cast(o + d * t0, d, lim - t0)
            if loc is None: return None
            if nrm.dot(d) < -1e-6: return t0 + dist
            t0 += dist + 1e-4
        return None
    for name, ax, sg in (('west', 0, -1), ('east', 0, 1), ('north', 2, -1), ('south', 2, 1), ('top', 1, 1)):
        if name not in faces: continue
        o1, o2 = [k for k in range(3) if k != ax]; n = [0, 0, 0]; n[ax] = sg; dn = Vector(B(n))
        cells = lambda a, c_: [a + step / 2 + step * i for i in range(int(round((c_ - a) / step)))]
        res = {'samples': 0, 'open': 0}; outer = []; first = None
        for a in cells(lo[o1], hi[o1]):
            for c_ in cells(lo[o2], hi[o2]):
                q = [0, 0, 0]; q[ax] = hi[ax] if sg > 0 else lo[ax]; q[o1] = a; q[o2] = c_
                hit = first_seen(Vector(B(q)) + dn * 20.0, -dn, 40.0); res['samples'] += 1
                proud = None if hit is None else 20.0 - hit
                if proud is None or proud < -0.3:
                    res['open'] += 1
                    if first is None: first = [round(v, 2) for v in q]
                else: outer.append(proud)
        res.update({'proud_min': round(min(outer), 3), 'proud_max': round(max(outer), 3),
                    'share_0.02_to_0.3': round(sum(1 for v in outer if 0.0199 <= v <= 0.3001) / max(1, len(outer)), 3)})
        if first: res['first_open'] = first
        cover[name] = res; ok = ok and res['open'] == 0
    return cover, ok

def yaw_mat(R00, R02):
    """A turn about y given by the Roblox CFrame entries R00 and R02 (R20 = -R02, R22 = R00), as a Blender matrix."""
    m = Matrix(((R00, 0, R02), (0, 1, 0), (-R02, 0, R00)))          # Roblox rows
    Pm = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))                 # Roblox -> Blender
    return (Pm @ m @ Pm.inverted()).to_4x4()

# =============================================================== 4. patio screens
SC_POSTZ = (-8.6, 0.0, 8.6)                     # post centres along z (local)
SC_BOX = ((-1.0, 0.0, -9.0), (1.0, 9.0, 9.0))   # 02_Cover.PatioScreen_W / _E in local axes (pivot at the box's bottom centre)
SC_PIVOT = {'ScreenW': (-30.0, 0.0, -41.0), 'ScreenE': (30.0, 0.0, -41.0)}
SC_PLANK = 0.90625; SC_GAP = 0.05; SC_FACE = 1.12; SC_BACK = 1.07

def patio_screen(tag, seed):
    """A patio privacy screen as built today (three 2.5 x 0.9 posts 8.6 apart, caps, a 2.3 wide cap rail at 9.0..9.45,
    a dark kick board to 0.7), with the infill as vertical planks like the fence bays: 8 planks a bay on each face, 0.906
    wide in two warm tones, over a dark core board 0.05 behind their faces (the gaps). Posts get a foot collar, a band
    and a cap with a low hip top. Map axes round the pivot (the cover box's bottom centre), placed without a turn."""
    b = Build(tag); rng = Rng(seed); pv = SC_PIVOT[tag]
    po = b.piece('Posts'); cl = b.piece('Collars'); cp = b.piece('Caps')
    for zc in SC_POSTZ:
        ext(po, sec8(-1.25, 1.25, zc - 0.45, zc + 0.45, 0.06), 'y', -0.07, 9.47, wood('WoodS', 'WoodS'))
        ext(cl, sec8(-1.29, 1.29, zc - 0.5, zc + 0.5, 0.05), 'y', -0.03, 0.48, wood('WoodL', 'WoodL'), ch1=0.04)
        ext(cl, sec8(-1.33, 1.33, zc - 0.56, zc + 0.56, 0.04), 'y', 9.40, 9.55, wood('WoodS', 'WoodS', 'WoodD'))
        ext(cp, sec8(-1.45, 1.45, zc - 0.65, zc + 0.65, 0.05), 'y', 9.55, 9.72, wood('WoodL', 'Wood', 'WoodS'), ch0=0.03, ch1=0.04)
        sk = K2.Sk(cp); y0, y1 = 9.72, 9.97; ax, az = 1.38, 0.58; rx = 0.62
        q = [(-ax, y0, zc - az), (ax, y0, zc - az), (ax, y0, zc + az), (-ax, y0, zc + az)]; r0 = (-rx, y1, zc); r1 = (rx, y1, zc)
        sk.f([q[0], q[1], r1, r0], 'WoodL', (0, 0.5, -1)); sk.f([q[2], q[3], r0, r1], 'WoodL', (0, 0.5, 1))
        sk.f([q[1], q[2], r1], 'Wood', (1, 0.6, 0)); sk.f([q[3], q[0], r0], 'Wood', (-1, 0.6, 0)); sk.done()
    rl = b.piece('Rail'); kb = b.piece('Kick'); core = b.piece('Core'); pl = b.piece('Planks')
    bays = [(SC_POSTZ[i] + 0.45, SC_POSTZ[i + 1] - 0.45) for i in range(2)]
    tones = []
    for za, zb in bays:
        ext(rl, [(-1.15, 9.0), (1.15, 9.0), (1.15, 9.38), (1.08, 9.45), (-1.08, 9.45), (-1.15, 9.38)], 'z', za - 0.08, zb + 0.08, wood('WoodL', 'WoodL', 'Wood'))
        ext(kb, [(-1.06, -0.05), (1.06, -0.05), (1.06, 0.64), (1.0, 0.7), (-1.0, 0.7), (-1.06, 0.64)], 'z', za - 0.13, zb + 0.13, 'WoodD')
        ext(core, [(-SC_BACK, 0.6), (SC_BACK, 0.6), (SC_BACK, 9.05), (-SC_BACK, 9.05)], 'z', za - 0.2, zb + 0.2, 'WoodD')
        n = 8; assert abs(n * SC_PLANK + (n + 1) * SC_GAP - (zb - za)) < 1e-6
        for side in (-1, 1):
            prev = None
            for i in range(n):
                z0 = za + SC_GAP + i * (SC_PLANK + SC_GAP); z1 = z0 + SC_PLANK; ch = 0.025
                tone = 'S11Board' if rng.f() < 0.42 else 'Wood'
                if tone == prev and rng.f() < 0.6: tone = 'Wood' if tone == 'S11Board' else 'S11Board'
                prev = tone; tones.append(tone)
                xs = [SC_BACK, SC_FACE - ch, SC_FACE, SC_FACE, SC_FACE - ch, SC_BACK]
                sec = [(side * xs[0], z0), (side * xs[1], z0), (side * xs[2], z0 + ch), (side * xs[3], z1 - ch), (side * xs[4], z1), (side * xs[5], z1)]
                ext(pl, sec, 'y', 0.62, 9.0, tone)
    b.forbid('Planks', 'Rail'); b.forbid('Planks', 'Posts'); b.forbid('Planks', 'Kick')
    b.notes.update({'pivot_map': list(pv), 'planks': len(tones), 'plank_tones': {t: tones.count(t) for t in set(tones)}, 'plank_width': SC_PLANK, 'gap': SC_GAP})
    b.kind = 'screen'; b.box = SC_BOX; b.map_mat = Matrix.Translation(B(pv))
    return b

def screen_shots(b):
    LT = (-0.55, -0.75, 0.35)
    render14(b, [('front', (16, 5.2, 0), (0, 4.8, 0), 30, (1400, 900), (-0.6, -0.7, 0.3)),
                 ('quarter', (11, 7.0, -21), (0, 4.6, -2), 32, (1300, 900), LT),
                 ('west', (-16, 5.2, 0), (0, 4.8, 0), 30, (1400, 900), (0.6, -0.7, 0.3)),
                 ('close', (5.0, 8.5, 5.5), (0.8, 8.2, 8.0), 35, (1300, 900), LT),
                 ('eye', (9, 5.5, 12), (0, 4.5, 1), 26, (1400, 900), LT)])

def _screen(tag, seed):
    b = patio_screen(tag, seed); b.pivot_note = 'map axes; pivot = the cover box bottom centre ' + str(SC_PIVOT[tag]) + ', placed without a turn'
    b.map_pivot = SC_PIVOT[tag]; b.shots = screen_shots; return b

# =============================================================== 5. tree lanterns
LN_HALF = 4.5625 / 2                            # today's lantern MeshPart: 2.3 x 4.5625 x 2.187, the hook point is its top
LN_YC = -2.92; LN_H = 1.17; LN_RM = 1.12; LN_HE = 1.404; LN_RIBS = 8; LN_SIDES = 10; LN_SLIT = 0.06
LN_HOOK_R = 0.28; LN_WIRE = 0.04; LN_TWIG_R = 0.22     # the canopy twig tip is 0.22 thick; the hook bend wraps it with about 0.02 to spare

def ln_r(y):
    """Paper radius at height y (local): a squashed sphere opening to about 0.62 at the cap and the base."""
    return LN_RM * math.sqrt(max(0.0, 1.0 - ((y - LN_YC) / LN_HE) ** 2))

def ln_ribs():
    top, bot = LN_YC + LN_H, LN_YC - LN_H; sp = (top - bot) / LN_RIBS
    return [top - sp * (k + 0.5) for k in range(LN_RIBS)], top, bot

def lantern_body():
    """The tree lantern as panel D: a round ribbed paper body (8 raised rings in a deep peach, cream-peach paper
    bands, faceted with 10 sides), a dark wood cap with an eye ring and a dark wood base with a finial, hung by an S hook
    whose top bend wraps the canopy twig tip. Local axes: pivot = the hook point (today's lantern top = the twig tip),
    +x along the twig (out of the canopy), so each lantern is placed by one CFrame (a turn about y). Between the ribs
    of the middle six bands the paper stops LN_SLIT short of the rib below, so the Neon core (LanternGlowCore, same
    pivot) shows as a glowing line above each rib."""
    b = Build('LanternBody'); n = LN_SIDES
    ribs, top, bot = ln_ribs()
    pa = b.piece('Paper'); rb = b.piece('Ribs')
    edges = [top] + ribs + [bot]
    for k in range(len(edges) - 1):
        ya = edges[k] - (0.0 if k == 0 else 0.03); yb = edges[k + 1] + (0.0 if k + 1 == len(edges) - 1 else 0.035)
        slit = 0 < k + 1 < len(edges) - 2 and k >= 1
        if slit: yb += LN_SLIT
        tone = 'S14PaperS' if k in (0, len(edges) - 2) else ('S14PaperL' if k in (3, 4) else 'S14Paper')
        ym = (ya + yb) / 2
        prof = [(ln_r(ya) - 0.004, ya), (ln_r(ym) + 0.02, ym), (ln_r(yb) - 0.004, yb)] if 0 < k < len(edges) - 2 else [(ln_r(ya) - 0.004, ya), (ln_r(yb) - 0.004, yb)]
        loft(pa, [hring(0, y, 0, r, r, n) for r, y in prof], tone)
    for y in ribs:
        r = ln_r(y)
        prof = [(r - 0.02, y + 0.04), (r + 0.032, y), (r - 0.02, y - 0.04)]
        loft(rb, [hring(0, yy, 0, rr, rr, n) for rr, yy in prof], 'S14Rib')
    cp = b.piece('Cap')
    lathe2(cp, 0, 0, [(0.6, top - 0.1), (0.72, top + 0.02), (0.72, top + 0.15), (0.62, top + 0.24), (0.47, top + 0.3)], n,
           ['S14LWoodD', 'S14LWood', 'S14LWood', 'S14LWoodL'], caps=(None, 'S14LWoodL'))
    bs = b.piece('Base')
    lathe2(bs, 0, 0, [(0.6, bot + 0.1), (0.7, bot - 0.02), (0.7, bot - 0.13), (0.5, bot - 0.2), (0.2, bot - 0.25), (0.08, bot - 0.3)], n,
           ['S14LWoodD', 'S14LWood', 'S14LWood', 'S14LWoodD', 'S14LWood'], caps=(None, 'S14LWoodD'))
    hk = b.piece('Hook')
    eye_R = 0.14; eye_y = top + 0.3 + eye_R + 0.035 - 0.03                   # an eye ring across the hook plane, sunk 0.03 into the cap
    tube_loop(hk, [(eye_R * math.cos(2 * math.pi * i / 8), eye_y + eye_R * math.sin(2 * math.pi * i / 8), 0.0) for i in range(8)], 0.035, 'S14Wire', sides=5, up=(0, 0, 1))
    R = LN_HOOK_R; pts = []
    for a in range(-40, 211, 25): pts.append((0.0, R * math.sin(math.radians(a)), R * math.cos(math.radians(a))))
    rc = 0.09; cy = eye_y + eye_R                                          # the lower curl hangs round the eye's top wire, 0.015 clear
    P0 = Vector(pts[-1]); P1 = P0 + Vector((0.0, -0.866, 0.5)) * 0.35; P3 = Vector((0.0, cy, -rc)); P2 = P3 + Vector((0.0, 0.4, 0.0))
    for k in range(1, 6):
        t = k / 5.0; pts.append(tuple(P0 * (1 - t) ** 3 + P1 * 3 * t * (1 - t) ** 2 + P2 * 3 * t * t * (1 - t) + P3 * t ** 3))
    for a in (215, 250, 285, 320, 355, 30, 60):
        pts.append((0.0, cy + rc * math.sin(math.radians(a)), rc * math.cos(math.radians(a))))
    sweep(hk, pts, [LN_WIRE] * len(pts), 'S14Wire', sides=5, up=(1, 0, 0))
    b.forbid('Hook', 'Paper'); b.forbid('Hook', 'Ribs')
    b.notes.update({'ribs': LN_RIBS, 'sides': n, 'slit': LN_SLIT, 'hook_inner_radius': round(R - LN_WIRE, 3), 'twig_radius': LN_TWIG_R,
                    'paper_top': round(top, 3), 'paper_bottom': round(bot, 3)})
    return b

def lantern_core():
    """The Neon glow core: a faceted spheroid 0.07 inside the paper, from the cap to the base, same pivot and axes as
    LanternBody (its Material is Neon when placed)."""
    b = Build('LanternGlowCore'); n = LN_SIDES; ribs, top, bot = ln_ribs()
    c = b.piece('Core'); ys = [top - 0.06 - (top - bot - 0.12) * k / 6 for k in range(7)]
    rings = [hring(0, y, 0, max(ln_r(y) - 0.07, 0.3), max(ln_r(y) - 0.07, 0.3), n) for y in ys]
    loft(c, rings, 'S14Glow', caps=('S14Glow', 'S14Glow'))
    return b

def ln_canopy():
    """The kit 1 canopy and the set 12 CanopyBlossoms (map axes) and the ten twig tips matched to the lanterns."""
    if not hasattr(ln_canopy, 'v'):
        bb = K2.canopy_blossoms(); bb.finish(); cp, off, size, twigs, tufts = bb.cb
        inst = []
        for (cx, cy, cz) in S14_LANTERN_CENTRES:
            hp = (cx, cy + LN_HALF, cz)
            p0, p1 = min(twigs, key=lambda t: math.dist(t[1], hp))
            d = Vector((p1[0] - p0[0], 0.0, p1[2] - p0[2])).normalized()
            inst.append({'hook_point': [round(v, 3) for v in hp], 'twig_tip': [round(v, 3) for v in p1], 'tip_to_hook': round(math.dist(p1, hp), 4),
                         'dir': (d.x, d.z), 'twig_rise_deg': round(math.degrees(math.atan2(p1[1] - p0[1], math.hypot(p1[0] - p0[0], p1[2] - p0[2]))), 2)})
        ln_canopy.v = (bb, cp, off, inst)
    return ln_canopy.v

def ln_mat(inst):
    """Map placement of a lantern (Blender matrix) and its Roblox CFrame rows: local +x along the twig."""
    dx, dz = inst['dir']; hp = inst['hook_point']
    rows = ((dx, 0.0, -dz), (0.0, 1.0, 0.0), (dz, 0.0, dx))
    return Matrix.Translation(B(hp)) @ yaw_mat(dx, -dz), rows

def ln_check(b, bm, vs):
    """Per placed lantern: size and hook point against today's, the clearance of the body (not the hook) from the canopy
    and from CanopyBlossoms (no face crossing, smallest vertex gap both ways, no vertex inside a canopy ball), and the hook's
    gap to the twig it hangs on (hook against the canopy, crossings counted)."""
    bb, cp, off, inst = ln_canopy()
    size = [round(b.hi.x - b.lo.x, 3), round(b.hi.z - b.lo.z, 3), round(b.hi.y - b.lo.y, 3)]
    out = {'size': size, 'size_today': [2.3, 4.5625, 2.187], 'size_diff_max': round(max(abs(size[0] - 2.3), abs(size[1] - 4.5625), abs(size[2] - 2.187)), 3),
           'hook_point_local': [0.0, 0.0, 0.0], 'top_above_hook_point': round(b.hi.z, 3), 'bottom': round(b.lo.z, 3)}
    if b.name == 'LanternGlowCore':
        return {'size': size, 'inside_paper_by': 0.07, 'top_local': round(b.hi.z, 3), 'bottom_local': round(b.lo.z, 3)}, True
    ok = out['size_diff_max'] <= 0.2
    cbm = cp.bm.copy(); bmesh.ops.triangulate(cbm, faces=cbm.faces[:]); cbm.normal_update(); ctree = BVHTree.FromBMesh(cbm)
    bbm = bmesh_of(bb); btree = BVHTree.FromBMesh(bbm)
    puffs = [(x + off[0], y + off[1], z + off[2], rx, ry, rz) for (x, y, z, rx, ry, rz) in K.CANOPY_PUFFS]
    hook_faces = set(); n0 = 0
    for nm, p in b.pieces.items():
        t = p.bm.copy(); bmesh.ops.triangulate(t, faces=t.faces[:]); k = len(t.faces); t.free()
        if nm == 'Hook': hook_faces = set(range(n0, n0 + k))
        n0 += k
    per = []
    for i, it in enumerate(inst):
        M, rows = ln_mat(it)
        lb = bm.copy(); bmesh.ops.transform(lb, matrix=M, verts=lb.verts); lb.faces.ensure_lookup_table(); lb.normal_update()
        body = bmesh.new(); hook = bmesh.new()
        for tgt, keep in ((body, False), (hook, True)):
            t = lb.copy(); t.faces.ensure_lookup_table()
            bmesh.ops.delete(t, geom=[f for f in t.faces if (f.index in hook_faces) != keep], context='FACES')
            me = bpy.data.meshes.new('t'); t.to_mesh(me); tgt.from_mesh(me); bpy.data.meshes.remove(me); t.free(); tgt.normal_update()
        btr = BVHTree.FromBMesh(body); htr = BVHTree.FromBMesh(hook)
        def gap(src, tree):
            return min((tree.find_nearest(v.co)[3] for v in src.verts), default=1e9)
        e = {'lantern': i + 1, 'hook_point_map': it['hook_point'], 'twig_tip_to_hook_point': it['tip_to_hook'], 'twig_rise_deg': it['twig_rise_deg'],
             'body_canopy_crossings': len(btr.overlap(ctree)), 'body_canopy_min': round(min(gap(body, ctree), gap(cbm, btr)), 3),
             'body_blossoms_crossings': len(btr.overlap(btree)), 'body_blossoms_min': round(min(gap(body, btree), gap(bbm, btr)), 3),
             'body_verts_in_canopy_balls': sum(1 for v in body.verts if any(((v.co.x - x) / rx) ** 2 + ((v.co.z - y) / ry) ** 2 + ((-v.co.y - z) / rz) ** 2 < 1
                                                                            for (x, y, z, rx, ry, rz) in puffs)),
             'hook_canopy_crossings': len(htr.overlap(ctree)), 'hook_canopy_min': round(gap(hook, ctree), 3),
             'hook_blossoms_crossings': len(htr.overlap(btree)),
             'cframe_rows': [[round(v, 4) for v in r] for r in rows]}
        ok = ok and e['body_canopy_crossings'] == 0 and e['body_blossoms_crossings'] == 0 and e['body_verts_in_canopy_balls'] == 0 and e['hook_blossoms_crossings'] == 0
        per.append(e); body.free(); hook.free(); lb.free()
    out['per_lantern'] = per
    out['body_canopy_min'] = min(e['body_canopy_min'] for e in per); out['body_blossoms_min'] = min(e['body_blossoms_min'] for e in per)
    cbm.free(); bbm.free()
    return out, ok

def lantern_shots(b):
    LT = (-0.5, -0.75, 0.4)
    if b.name == 'LanternBody':
        core = lantern_core(); core.finish(); extra = list(core.pieces.values())
    else:
        extra = []
    render14(b, [('front', (0, -2.6, -8.5), (0, -2.35, 0), 50, (900, 1100), LT), ('quarter', (5.5, -0.8, -6.2), (0, -2.3, 0), 50, (900, 1100), LT),
                 ('below', (3.5, -8.0, -4.5), (0, -2.6, 0), 45, (900, 1100), LT), ('hook', (2.2, 0.3, -1.6), (0, -0.5, 0), 40, (1000, 900), LT)],
             extra=extra, floor=-14.0)
    if b.name != 'LanternBody': return
    bb, cp, off, inst = ln_canopy(); parts = [cp] + list(bb.pieces.values())
    for it in inst:
        M, rows = ln_mat(it)
        for src in [b] + [core]:
            for p in src.pieces.values():
                q = K2.Piece(src.name + '_inst'); q.bm.free(); q.bm = p.bm.copy(); q.col = q.bm.faces.layers.int['col']; q.sm = q.bm.faces.layers.int['sm']
                bmesh.ops.transform(q.bm, matrix=M, verts=q.bm.verts); parts.append(q)
    tr = K2.Piece('Trunk'); tr.bm.free(); t1 = K2.blossom_trunk(); t1.finish(); tr.bm = bmesh_of(t1); tr.col = tr.bm.faces.layers.int['col']; tr.sm = tr.bm.faces.layers.int['sm']; parts.append(tr)
    LC = (-0.5, -0.75, 0.4)
    empty = Build('LanternInSitu')
    render14(empty, [('spawn', (-59.9, 5.6, -44.3), (0, 22, 0), 30, (1400, 900), LC), ('under', (6, 5.6, -10), (8, 21, -12), 30, (1400, 900), LC),
                     ('side', (34, 16, -28), (14, 22, -12), 30, (1400, 900), LC), ('close', (10.5, 20.5, -24.5), (3.0, 22.3, -16.9), 32, (1300, 900), LC)],
             extra=parts)

def _lantern(fn):
    b = fn(); b.kind = 'lantern'; b.extra_check = ln_check; b.shots = lantern_shots
    b.pivot_note = 'local axes; pivot = the hook point (top of today\'s lantern, the twig tip), +x along the twig; one CFrame per lantern (PLACEMENT)'
    return b

# =============================================================== 6. flower trio (replaces kit 1 FlowersBerry / FlowersDaisy / FlowersLavender)
FL_KIT1 = {'FlowerPink': ('Berry', 'Berry'), 'FlowerDaisy': ('Daisy', 'Daisy'), 'FlowerLavender': ('Lavender', 'Lav')}
FL_KIND = {'Berry': 'FlowerPink', 'Daisy': 'FlowerDaisy', 'Lavender': 'FlowerLavender'}

def fl_kit1(name):
    """The kit 1 clump this flower replaces: its vertices (Roblox, round its bounds centre) and native size."""
    if not hasattr(fl_kit1, 'c'): fl_kit1.c = {}
    if name not in fl_kit1.c:
        kind, petal = FL_KIT1[name]; pr = K.flower_clump(kind, petal)
        vs = [(v.co.x, v.co.z, -v.co.y) for v in pr.bm.verts]
        lo = [min(v[i] for v in vs) for i in range(3)]; hi = [max(v[i] for v in vs) for i in range(3)]
        c = [(lo[i] + hi[i]) / 2 for i in range(3)]
        fl_kit1.c[name] = ([tuple(v[i] - c[i] for i in range(3)) for v in vs], [hi[i] - lo[i] for i in range(3)], lo, hi, fl_hull([(v[0], v[2]) for v in vs])); pr.bm.free()
    return fl_kit1.c[name]

def fl_hull(pts):
    """Convex hull of plan points, counter-clockwise (x, z)."""
    pts = sorted(set((round(x, 5), round(z, 5)) for x, z in pts)); cr = lambda o, a, b: (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])
    lo_, up_ = [], []
    for q in pts:
        while len(lo_) >= 2 and cr(lo_[-2], lo_[-1], q) <= 0: lo_.pop()
        lo_.append(q)
    for q in reversed(pts):
        while len(up_) >= 2 and cr(up_[-2], up_[-1], q) <= 0: up_.pop()
        up_.append(q)
    return lo_[:-1] + up_[:-1]

def fl_shrink(H, m):
    """A convex polygon moved in by m on every edge (edges shorter than m dropped first)."""
    n = len(H); lines = []
    for i in range(n):
        a, b_ = Vector((*H[i], 0)), Vector((*H[(i + 1) % n], 0)); d = (b_ - a)
        if d.length < 1e-6: continue
        d.normalize(); nin = Vector((-d.y, d.x, 0)); lines.append((a + nin * m, d))
    out = []
    for i in range(len(lines)):
        (p1, d1), (p2, d2) = lines[i - 1], lines[i]; den = d1.x * d2.y - d1.y * d2.x
        if abs(den) < 1e-9: out.append((p2.x, p2.y)); continue
        t = ((p2.x - p1.x) * d2.y - (p2.y - p1.y) * d2.x) / den; q = p1 + d1 * t; out.append((q.x, q.y))
    return fl_hull(out)

def fl_clamp(q, H, o):
    """Plan point q pulled in along the ray from o until it lies inside convex polygon H; returns (point, moved by)."""
    best = 1.0; n = len(H); dx, dz = q[0] - o[0], q[1] - o[1]
    for i in range(n):
        a, b_ = H[i], H[(i + 1) % n]; ex, ez = b_[0] - a[0], b_[1] - a[1]; den = dx * ez - dz * ex
        if abs(den) < 1e-12: continue
        t = ((a[0] - o[0]) * ez - (a[1] - o[1]) * ex) / den; u = ((a[0] - o[0]) * dz - (a[1] - o[1]) * dx) / den
        if 0 < t < best and -1e-9 <= u <= 1 + 1e-9: best = t
    return (o[0] + dx * best, o[1] + dz * best), math.hypot(dx, dz) * (1 - best)

def fl_frame(tilt_az, tilt):
    """Axes of a head tilted by tilt degrees towards plan direction tilt_az: (u, v, n) with n the head's up."""
    a = math.radians(tilt_az); t = math.radians(tilt)
    n = Vector((math.sin(t) * math.cos(a), math.cos(t), math.sin(t) * math.sin(a)))
    u = Vector((1, 0, 0)) if abs(n.x) < 0.9 else Vector((0, 0, 1)); u = (u - n * u.dot(n)).normalized(); v = n.cross(u).normalized()
    return u, v, n

def fl_head(p, c, R, tilt_az, tilt, top, under, centre, spin=0.0, slim=False, tones=None):
    """A five-petal head: rounded faceted petals 0.05 thick, cupped (the tips 0.14 R above the base), with small notches
    between them, and a domed six-sided centre. c = the head centre (Roblox)."""
    u, v, n = fl_frame(tilt_az, tilt); C = Vector(c); m = Mesh12(p)
    w = 0.26 if slim else 0.34
    out2 = [(0.05, 0.0), (0.3, -0.18 * R / 0.5 * (0.85 if slim else 1)), (0.62 * R, -w * R), (0.9 * R, -0.24 * R), (1.02 * R, 0.0),
            (0.9 * R, 0.24 * R), (0.62 * R, w * R), (0.3, 0.18 * R / 0.5 * (0.85 if slim else 1))]
    out2 = [(a_, b_) for a_, b_ in out2]
    for k in range(5):
        a = math.radians(spin + 72 * k); du = u * math.cos(a) + v * math.sin(a); dv = -u * math.sin(a) + v * math.cos(a)
        lift = lambda r: 0.14 * R * (r / R) ** 2
        tp = [C + du * a_ + dv * b_ + n * (lift(a_) + 0.025) for a_, b_ in out2]
        bt = [q - n * 0.05 for q in tp]
        mid = C + du * (0.55 * R) + n * (lift(0.55 * R) + 0.035)
        col = (tones[k % len(tones)] if tones else top)
        vt = [m.v(tuple(q)) for q in tp]; vb = [m.v(tuple(q)) for q in bt]; vm = m.v(tuple(mid)); vmb = m.v(tuple(mid - n * 0.06))
        N = len(tp)
        for i in range(N):
            j = (i + 1) % N
            m.f([vm, vt[i], vt[j]], col, tuple(n))
            m.f([vmb, vb[j], vb[i]], under, tuple(-n))
            mp = (tp[i] + tp[j]) / 2; o = mp - (C + du * 0.55 * R)
            m.f([vt[i], vb[i], vb[j], vt[j]], under, tuple(o - n * o.dot(n)))
    m.done()
    r0, r1 = 0.3 * R, 0.17 * R
    ring = lambda r, h: [tuple(C + (u * math.cos(math.radians(60 * i + spin)) + v * math.sin(math.radians(60 * i + spin))) * r + n * h) for i in range(6)]
    loft(p, [ring(r0 * 0.9, 0.0), ring(r0, 0.07), ring(r1, 0.12)], centre)
    sk = K2.Sk(p); top_r = ring(r1, 0.12); apex = tuple(C + n * 0.145)
    for i in range(6): sk.f([top_r[i], top_r[(i + 1) % 6], apex], centre, tuple(n))
    sk.done()
    return u, v, n

def fl_stem(p, base, head_c, n, r=0.045):
    """A thin five-sided stem bowing from base (under the ground) up into the head's underside."""
    B0 = Vector(base); H = Vector(head_c) - n * 0.02
    mid = (B0 + H) / 2 + Vector((0, 0.0, 0)) + (H - B0).cross(Vector((0, 1, 0))).normalized() * 0.0
    P1 = B0 + Vector((0, (H - B0).y * 0.45, 0)); P2 = H - n * 0.3
    pts = [tuple(B0 * (1 - t) ** 3 + P1 * 3 * t * (1 - t) ** 2 + P2 * 3 * t * t * (1 - t) + H * t ** 3) for t in (0, 0.36, 0.7, 1.0)]
    sweep(p, pts, [r] * len(pts), 'SageD', sides=5, up=(1, 0, 0.3), caps=(False, False))

def fl_leaf(p, o, tip, rise, w, cols, base_r=0.06, droop=0.6):
    """A keeled leaf (triangular section, ridge up) from near the plant centre o (plan) out to the plan point tip,
    arching up to rise and drooping to the tip. cols = (left top, right top, under)."""
    a = math.atan2(tip[1] - o[1], tip[0] - o[0]); L = math.hypot(tip[0] - o[0], tip[1] - o[1]) - base_r
    d = Vector((math.cos(a), 0, math.sin(a))); s = Vector((-math.sin(a), 0, math.cos(a))); O = Vector((o[0], 0, o[1]))
    st = [(0.0, 0.35, -0.03), (0.3, 0.9, rise * 0.8), (0.62, 1.0, rise), (0.86, 0.6, rise * droop + 0.02)]
    rings = []
    for f_, ww, y in st:
        P = O + d * (base_r + f_ * L) + Vector((0, y, 0))
        rings.append([tuple(P - s * w * ww), tuple(P + Vector((0, 0.06 * ww + 0.012, 0))), tuple(P + s * w * ww), tuple(P - Vector((0, 0.03 * ww, 0)))])
    tip = (tip[0], rise * droop * 0.55 - 0.02, tip[1])
    m = Mesh12(p); vs = [[m.v(q) for q in r] for r in rings]; vt = m.v(tip)
    colk = [cols[0], cols[1], cols[2], cols[2]]
    for k in range(len(rings) - 1):
        for i in range(4):
            j = (i + 1) % 4; mp = (Vector(rings[k][i]) + Vector(rings[k][j])) / 2; cen = sum((Vector(q) for q in rings[k]), Vector()) / 4
            m.f([vs[k][i], vs[k][j], vs[k + 1][j], vs[k + 1][i]], colk[i], tuple(mp - cen))
    for i in range(4):
        j = (i + 1) % 4; cen = sum((Vector(q) for q in rings[-1]), Vector()) / 4; mp = (Vector(rings[-1][i]) + Vector(rings[-1][j])) / 2
        m.f([vs[-1][i], vs[-1][j], vt], colk[i], tuple(mp - cen + d * 0.3))
    m.f(list(reversed(vs[0])), cols[2], tuple(-d))
    m.done()

FL_HEADS = ((0.0, 0.18, 1.14, 0.5, 24, 0.0), (-0.42, -0.2, 0.86, 0.42, 32, 20.0), (0.42, -0.18, 0.98, 0.42, 30, 40.0))   # x, z from the plant centre, head height, R, tilt, spin
FL_TIPS = ((-0.9398, 0.1302), (0.9398, 0.2598), (0.1875, -1.0034), (-0.1236, 1.0034))   # kit 1 hull points on its bounds (round its bounds centre)
FL_MARGIN = 0.02

def fl_bloom(name):
    """FlowerPink / FlowerDaisy: three five-petal heads on thin stems (a tall one and two lower ones tilted outward)
    over a rosette of six keeled leaves; FlowerLavender: three spikes of stacked faceted buds over a rosette of
    eight narrow leaves. Built in kit 1's axes (ground y 0, stems 0.1 under). Four leaf tips end exactly on kit 1's
    outermost points (its bounds in x and z) and everything else is kept FL_MARGIN inside kit 1's plan hull, so the
    plan footprint never reaches past today's and the bounds match; then the height is fitted to kit 1's and the
    mesh is centred on its bounds (the MeshPart pivot)."""
    b = Build(name); rng = Rng({'FlowerPink': 1461, 'FlowerDaisy': 1462, 'FlowerLavender': 1463}[name])
    kvs, ksize, klo, khi, kH = fl_kit1(name); kc = [(klo[i] + khi[i]) / 2 for i in range(3)]
    O = (kc[0], kc[2]); tips = [(x + kc[0], z + kc[2]) for x, z in FL_TIPS]
    ro = b.piece('Rosette'); st = b.piece('Stems'); hd = b.piece('Heads')
    lc = lambda k: ('Sage' if k % 2 else 'SageS', 'SageS' if k % 2 else 'Sage', 'SageD')
    def extra(az, r): a = math.radians(az); return (O[0] + r * math.cos(a), O[1] + r * math.sin(a))
    if name != 'FlowerLavender':
        top, under, tones = (('S14Pink', 'S14PinkD', ('S14Pink', 'S14PinkL', 'S14Pink', 'S14PinkL', 'S14Pink')) if name == 'FlowerPink'
                             else ('Daisy', 'DaisyS', None))
        for (x, z, h, R, tl, spin) in FL_HEADS:
            az = math.degrees(math.atan2(z, x)); c = (O[0] + x, h, O[1] + z)
            u, v, n = fl_head(hd, c, R * (0.94 if name == 'FlowerDaisy' else 1.0), az, tl, top, under, 'Butter', spin=spin, slim=name == 'FlowerDaisy', tones=tones)
            fl_stem(st, (O[0] + x * 0.22, -0.1, O[1] + z * 0.22), c, n)
        leaves = tips + [extra(-138, 0.84), extra(52, 0.82)]
        for k, t in enumerate(leaves):
            fl_leaf(ro, O, t, 0.26 + rng.f() * 0.06, 0.14, lc(k))
    else:
        for (x, z, h, R, tl, spin) in ((0.02, 0.22, 1.4, 0, 6, 0), (-0.4, -0.24, 1.08, 0, 12, 30), (0.42, -0.2, 1.18, 0, 10, 60)):
            az = math.atan2(z, x); t = math.radians(tl)
            n = Vector((math.sin(t) * math.cos(az), math.cos(t), math.sin(t) * math.sin(az)))
            topc = Vector((O[0] + x, h, O[1] + z)); base = Vector((O[0] + x * 0.25, -0.1, O[1] + z * 0.25))
            sp0 = topc - n * 0.62
            fl_stem(st, tuple(base), tuple(sp0), n, r=0.04)
            u = (Vector((1, 0, 0)) - n * n.x).normalized(); v = n.cross(u)
            tiers = 7
            for k in range(tiers):
                f = k / (tiers - 1); P = sp0 + n * (0.62 * f); rr = 0.12 * (1 - 0.4 * f); bh = 0.17 * (1 - 0.3 * f)
                cnt = 3 if k < tiers - 1 else 1
                for j in range(cnt):
                    a = math.radians(spin + 60 * k + 120 * j)
                    off = (u * math.cos(a) + v * math.sin(a)) * (0.085 * (1 - 0.55 * f) if cnt > 1 else 0.0)
                    q = P + off; d = (off.normalized() * 0.5 + n).normalized() if cnt > 1 else n
                    e1 = (Vector((0, 0, 1)) - d * d.z).normalized() if abs(d.z) < 0.9 else (Vector((1, 0, 0)) - d * d.x).normalized(); e2 = d.cross(e1)
                    sk = K2.Sk(hd); lo_ = q - d * bh * 0.45; hi_ = q + d * bh * 0.55
                    ring = [q + (e1 * math.cos(math.radians(45 + 90 * i)) + e2 * math.sin(math.radians(45 + 90 * i))) * rr for i in range(4)]
                    for i in range(4):
                        r0_, r1_ = ring[i], ring[(i + 1) % 4]; mid = (r0_ + r1_) / 2 - q
                        sk.f([tuple(r0_), tuple(r1_), tuple(hi_)], 'LavL' if (i + k) % 2 else 'Lav', tuple(mid + d * 0.3))
                        sk.f([tuple(r1_), tuple(r0_), tuple(lo_)], 'LavS', tuple(mid - d * 0.3))
                    sk.done()
        leaves = tips + [extra(-132, 0.8), extra(-38, 0.8), extra(55, 0.8), extra(132, 0.8)]
        for k, t in enumerate(sorted(leaves, key=lambda q: math.atan2(q[1] - O[1], q[0] - O[0]))):
            fl_leaf(ro, O, t, 0.3 + rng.f() * 0.1, 0.075, lc(k), droop=0.45)
    # keep the plan footprint inside kit 1's (tips on its outermost points), fit the height, centre on the bounds
    Hm = fl_shrink(kH, FL_MARGIN); moved = []; nt = 0
    for p in b.pieces.values():
        for v in p.bm.verts:
            x, y, z = R3(v.co)
            if any(abs(x - t[0]) < 1e-6 and abs(z - t[1]) < 1e-6 for t in tips): nt += 1; continue
            (x2, z2), mv = fl_clamp((x, z), Hm, O)
            if mv > 0: moved.append(mv); v.co = B((x2, y, z2))
    vs = [R3(v.co) for p in b.pieces.values() for v in p.bm.verts]
    lo = [min(q[i] for q in vs) for i in range(3)]; hi = [max(q[i] for q in vs) for i in range(3)]
    sy = ksize[1] / (hi[1] - lo[1])
    M = Matrix.Translation(B(tuple(-kc[i] for i in range(3)))) @ Matrix.Translation(B((0, klo[1], 0))) @ Matrix.Diagonal((1.0, 1.0, sy, 1.0)) @ Matrix.Translation(B((0, -lo[1], 0)))
    for p in b.pieces.values(): bmesh.ops.transform(p.bm, matrix=M, verts=p.bm.verts)
    b.notes.update({'native_size_kit1': [round(v, 4) for v in ksize], 'built_size_before_height_fit': [round(hi[i] - lo[i], 4) for i in range(3)],
                    'fit_scale': [1.0, round(sy, 4), 1.0], 'tip_vertices_on_kit1_bounds': nt, 'verts_pulled_inside_kit1_hull': len(moved),
                    'largest_pull': round(max(moved + [0.0]), 3), 'kit1_ground_in_local_y': round(klo[1] + (0.0 - lo[1]) * sy - kc[1], 4)})
    b.forbid('Heads', 'Rosette')
    return b

def fl_place(row, v):
    """Map point of local vertex v for a placed instance row (path, kind, x, y, z, R00, R02, size x, y, z)."""
    _, kind, px, py, pz, r00, r02, sx, sy, sz = row; N = fl_kit1(FL_KIND[kind])[1]
    lx, ly, lz = v[0] * sx / N[0], v[1] * sy / N[1], v[2] * sz / N[2]
    return (px + r00 * lx + r02 * lz, py + ly, pz - r02 * lx + r00 * lz)

def fl_check(b, bm, vs):
    """Native size against kit 1, and per placed instance of the kind it replaces: the link minimum of the old kit 1
    mesh and the new one (the new one may not be worse), and flat faces near the ground tops."""
    kvs, ksize, klo, khi, kH = fl_kit1(b.name)
    size = [round(b.hi.x - b.lo.x, 4), round(b.hi.z - b.lo.z, 4), round(b.hi.y - b.lo.y, 4)]
    out = {'native_size_new': size, 'native_size_kit1': [round(v, 4) for v in ksize], 'size_diff_max': round(max(abs(size[i] - ksize[i]) for i in range(3)), 4)}
    ok = out['size_diff_max'] <= 0.002
    flats = [f.calc_center_median().z for f in bm.faces if abs(f.normal.z) > 0.98 and f.calc_area() > 1e-7]
    per = []; worse = 0; flat_hits = 0; kind = [k for k, v in FL_KIND.items() if v == b.name][0]
    for row in S14_FLOWER_INST:
        if row[1] != kind: continue
        old = link_min([fl_place(row, v) for v in kvs]); new = link_min([fl_place(row, v) for v in vs])
        ys = [row[3] + y * row[8] / ksize[1] for y in flats]
        fh = sum(1 for y in ys for t in S14_TOPS if abs(y - t) < 0.02); flat_hits += fh
        w = new[0] < min(old[0], S14_NEED) - 1e-6; worse += w
        per.append({'instance': row[0], 'at': [row[2], row[4]], 'link_old': round(old[0], 3), 'link_new': round(new[0], 3), 'link': new[1], 'flat_near_tops': fh})
    out.update({'instances': len(per), 'link_min_old': min(e['link_old'] for e in per), 'link_min_new': min(e['link_new'] for e in per),
                'instances_worse_than_today': worse, 'instances_under_1.2_today': sum(1 for e in per if e['link_old'] < S14_NEED),
                'instances_under_1.2_new': sum(1 for e in per if e['link_new'] < S14_NEED),
                'instances_closer_than_today': sum(1 for e in per if e['link_new'] < e['link_old'] - 1e-6),
                'largest_loss': round(max([e['link_old'] - e['link_new'] for e in per] + [0.0]), 3), 'flat_faces_near_tops': flat_hits, 'per_instance': per})
    ok = ok and worse == 0 and flat_hits == 0
    return out, ok

def flower_shots(b):
    LT = (-0.5, -0.75, 0.4)
    g = b.notes['kit1_ground_in_local_y']
    render14(b, [('front', (0, 0.7, -3.6), (0, 0.0, 0), 45, (900, 800), LT), ('quarter', (2.3, 1.6, -2.5), (0, -0.05, 0), 45, (900, 800), LT),
                 ('top', (0.3, 3.8, -0.9), (0, -0.1, 0), 40, (900, 800), LT)], floor=g)

def _flower(name):
    b = fl_bloom(name); b.kind = 'flower'; b.extra_check = fl_check; b.shots = flower_shots
    b.pivot_note = 'local axes; pivot = the bounds centre (as kit 1); same native size as the kit 1 clump it replaces, so each instance keeps its CFrame and Size'
    return b

# =============================================================== 7. main slab paths
PA_KERB_W = 0.6; PA_KERB_L = 0.2; PA_JOINT = 0.1; PA_END_IN = 0.1
PA_KERB_TOP = 0.115; PA_SLAB_TOP = 0.155; PA_BOTTOM = 0.075; PA_CH = 0.03
PA_COURT_ENDS = {'P1': 'end', 'P2': 'end', 'P3b': 'end', 'P4': 'end', 'P6': 'end'}   # path ends that meet the TreeCourt kerbs
PA_MIN_OVERLAP = 0.2                                   # least overlap (square studs) of a court end's last stud with the court kerbs
PA_MID_IN = 0.1                                        # and an end with a gap today: the middle of its end edge this far inside them
PA_TURN_STEP = 5.0                                     # one extra cross-section per 5 degrees of turn

def pa_court_polys():
    return [[(a[0], a[1]), (b_[0], a[1]), (b_[0], b_[1]), (a[0], b_[1])] for a, b_ in S14_COURT]

def pa_poly_area(P):
    return 0.5 * abs(sum(P[i][0] * P[(i + 1) % len(P)][1] - P[(i + 1) % len(P)][0] * P[i][1] for i in range(len(P))))

def pa_clip(subj, clipper):
    """Sutherland-Hodgman clip of a polygon by a convex polygon (either winding)."""
    sg = 1 if sum(clipper[i][0] * clipper[(i + 1) % len(clipper)][1] - clipper[(i + 1) % len(clipper)][0] * clipper[i][1] for i in range(len(clipper))) > 0 else -1
    out = list(subj)
    for i in range(len(clipper)):
        a, b_ = clipper[i], clipper[(i + 1) % len(clipper)]
        side = lambda q: sg * ((b_[0] - a[0]) * (q[1] - a[1]) - (b_[1] - a[1]) * (q[0] - a[0]))
        inp = out; out = []
        for j in range(len(inp)):
            q, r = inp[j], inp[(j + 1) % len(inp)]; sq, sr = side(q), side(r)
            if sq >= 0: out.append(q)
            if (sq >= 0) != (sr >= 0):
                t = sq / (sq - sr); out.append((q[0] + t * (r[0] - q[0]), q[1] + t * (r[1] - q[1])))
        if not out: break
    return out

def pa_poly_gap(A, Bp):
    """Plan gap between two polygons (0 when they touch or overlap)."""
    if len(pa_clip(A, Bp)) >= 3 and pa_poly_area(pa_clip(A, Bp)) > 1e-9: return 0.0
    d = 1e9
    for P_, Q_ in ((A, Bp), (Bp, A)):
        for q in P_:
            for i in range(len(Q_)): d = min(d, seg_dist(q[0], q[1], Q_[i], Q_[(i + 1) % len(Q_)]))
    return d

class PathLine:
    """The centre line of a path: straight from the old start kerb end to the first slab centre, a Hermite curve
    through every old slab centre with the slab's own facing as its tangent, straight on to the old end kerb end
    (plus ext). at(s) gives the point and unit tangent at arc length s (plan, x z)."""
    def __init__(self, rows, ext_start=0.0, ext_end=0.0):
        C = [Vector((r[0], r[1])) for r in rows]; T = [Vector((math.sin(math.radians(r[2])), math.cos(math.radians(r[2])))) for r in rows]
        pts = []; tans = []
        S = C[0] - T[0] * (rows[0][4] / 2 + PA_KERB_L / 2 + ext_start)
        pts += [S, C[0] - T[0] * 0.001]; tans += [T[0], T[0]]
        self.centre_idx = []
        for i in range(len(C) - 1):
            ch = (C[i + 1] - C[i]).length; m0 = T[i] * ch; m1 = T[i + 1] * ch
            for k in range(48):
                t = k / 48.0; h00 = 2 * t ** 3 - 3 * t ** 2 + 1; h10 = t ** 3 - 2 * t ** 2 + t; h01 = -2 * t ** 3 + 3 * t ** 2; h11 = t ** 3 - t ** 2
                d00 = 6 * t * t - 6 * t; d10 = 3 * t * t - 4 * t + 1; d01 = -6 * t * t + 6 * t; d11 = 3 * t * t - 2 * t
                if k == 0: self.centre_idx.append(len(pts))
                pts.append(C[i] * h00 + m0 * h10 + C[i + 1] * h01 + m1 * h11); tans.append((C[i] * d00 + m0 * d10 + C[i + 1] * d01 + m1 * d11).normalized())
        self.centre_idx.append(len(pts)); pts.append(C[-1]); tans.append(T[-1])
        E = C[-1] + T[-1] * (rows[-1][4] / 2 + PA_KERB_L / 2 + ext_end); pts.append(E); tans.append(T[-1])
        self.P = pts; self.T = tans; self.cum = [0.0]
        for i in range(1, len(pts)): self.cum.append(self.cum[-1] + (pts[i] - pts[i - 1]).length)
        self.length = self.cum[-1]; self.s_centre = [self.cum[i] for i in self.centre_idx]
    def at(self, s):
        s = max(0.0, min(self.length, s)); lo_, hi_ = 0, len(self.cum) - 1
        while hi_ - lo_ > 1:
            mid = (lo_ + hi_) // 2
            if self.cum[mid] <= s: lo_ = mid
            else: hi_ = mid
        seg = self.cum[hi_] - self.cum[lo_]; t = 0.0 if seg < 1e-12 else (s - self.cum[lo_]) / seg
        return self.P[lo_].lerp(self.P[hi_], t), self.T[lo_].lerp(self.T[hi_], t).normalized()
    def turn(self, s0, s1):
        a = self.at(s0)[1]; b_ = self.at(s1)[1]; return abs(math.degrees(math.atan2(a.x * b_.y - a.y * b_.x, a.dot(b_))))

def pa_samples(line, s0, s1):
    """Cross-section positions from s0 to s1: the ends plus one more per PA_TURN_STEP degrees of turn."""
    n = max(1, int(math.ceil(line.turn(s0, s1) / PA_TURN_STEP)))
    return [s0 + (s1 - s0) * k / n for k in range(n + 1)]

def pa_block(m, line, ss, wfn, top, drop, bottom, col_top, col_side):
    """A flat-topped block along the line between the first and last of ss: top face at top inset PA_CH on every
    side, a chamfer down to top - drop at the full outline, walls down to bottom; no bottom face. wfn(s) = width.
    Every cross-section is square to the line, so the ends are cut on the local bisector."""
    def edge(s, inset, along):
        q, t = line.at(s + along); n = Vector((t.y, -t.x)); hw = wfn(s) / 2 - inset
        return (q - n * hw, q + n * hw, q)
    outer = [edge(s, 0.0, 0.0) for s in ss]
    inner = [edge(s, PA_CH, (PA_CH if k == 0 else (-PA_CH if k == len(ss) - 1 else 0.0))) for k, s in enumerate(ss)]
    loop = lambda E: [e[0] for e in E] + [e[1] for e in reversed(E)]
    lo_out = loop(outer); lo_in = loop(inner); cen = [e[2] for e in outer] + [e[2] for e in reversed(outer)]
    n = len(lo_out)
    vin = [m.v((q.x, top, q.y)) for q in lo_in]; vo1 = [m.v((q.x, top - drop, q.y)) for q in lo_out]; vo0 = [m.v((q.x, bottom, q.y)) for q in lo_out]
    k = len(ss)
    for i in range(k - 1):
        m.f([vin[i], vin[i + 1], vin[n - 2 - i], vin[n - 1 - i]], col_top, (0, 1, 0))
    for i in range(n):
        j = (i + 1) % n; mo = (lo_out[i] + lo_out[j]) / 2; mi = (lo_in[i] + lo_in[j]) / 2; o = mo - mi
        if o.length < 1e-9: o = mo - (cen[i] + cen[j]) / 2
        o = o.normalized()
        m.f([vin[i], vin[j], vo1[j], vo1[i]], col_side, (o.x, 0.9, o.y))
        m.f([vo1[i], vo1[j], vo0[j], vo0[i]], col_side, (o.x, 0.0, o.y))
    return [(round(q.x, 3), round(q.y, 3)) for q in lo_out]

def pa_ends(name, line):
    """Plan quads of the first and last stud of the kerb ribbon."""
    rows = S14_PATHS[name]; out = {}
    for tag, s0, s1, w in (('start', 0.0, 1.0, rows[0][3] + PA_KERB_W), ('end', line.length - 1.0, line.length, rows[-1][3] + PA_KERB_W)):
        (q0, t0), (q1, t1) = line.at(s0), line.at(s1); n0 = Vector((t0.y, -t0.x)); n1 = Vector((t1.y, -t1.x))
        out[tag] = [tuple(q0 - n0 * w / 2), tuple(q1 - n1 * w / 2), tuple(q1 + n1 * w / 2), tuple(q0 + n0 * w / 2)]
    return out

def pa_court_fit(name):
    """Extension of a court end so its last stud overlaps the court kerbs by PA_MIN_OVERLAP: (ext, overlap, gap today)."""
    end = PA_COURT_ENDS.get(name)
    if not end: return 0.0, None, None, None, None
    court = pa_court_polys()
    def ov(ext):
        L = PathLine(S14_PATHS[name], ext_end=ext); q = pa_ends(name, L)[end]; mid = L.at(L.length if end == 'end' else 0.0)[0]
        pen = max(min(mid.x - a_[0], b_[0] - mid.x, mid.y - a_[1], b_[1] - mid.y) for a_, b_ in S14_COURT)
        return sum(pa_poly_area(pa_clip(q, c)) for c in court if len(pa_clip(q, c)) >= 3), min(pa_poly_gap(q, c) for c in court), pen
    a0, g0, p0 = ov(0.0); ext = 0.0; a, pen = a0, p0
    need_mid = g0 > 1e-9                                 # an end that does not reach the court today must reach it with its middle
    while (a < PA_MIN_OVERLAP or (need_mid and pen < PA_MID_IN)) and ext < 2.0: ext = round(ext + 0.01, 3); a, _, pen = ov(ext)
    return ext, a, g0, p0, pen

def slab_path(name):
    """One main path as one mesh in map axes (pivot 0, 0, 0): a continuous kerb ribbon 0.6 wider than the slabs
    (top 0.115, chamfered edges, walls to 0.075) and one slab per old slab (top 0.155, chamfered, walls to 0.075),
    each cut square to the line at mid-gap between the old slabs, 0.1 joints showing the kerb, and the end slabs
    0.1 inside the kerb ends. Ends stay where today's kerbs end; an end that meets the TreeCourt is extended until
    its last stud overlaps the court kerbs by PA_MIN_OVERLAP."""
    rows = S14_PATHS[name]; ext, ov, g0, p0, pen = pa_court_fit(name)
    line = PathLine(rows, ext_end=ext); b = Build('Path_' + name)
    sc = line.s_centre; L = [r[4] for r in rows]; W = [r[3] for r in rows]; nS = len(rows)
    joints = [((sc[i] + L[i] / 2) + (sc[i + 1] - L[i + 1] / 2)) / 2 for i in range(nS - 1)]
    def kerb_w(s):
        if s <= sc[0]: return W[0] + PA_KERB_W
        if s >= sc[-1]: return W[-1] + PA_KERB_W
        for i in range(nS - 1):
            if sc[i] <= s <= sc[i + 1]: t = (s - sc[i]) / (sc[i + 1] - sc[i]); return W[i] + (W[i + 1] - W[i]) * t + PA_KERB_W
    kp = b.piece('Kerb'); km = Mesh12(kp)
    kss = sorted(set([0.0, line.length] + joints + [x for i in range(nS) for x in pa_samples(line, (joints[i - 1] if i else 0.0), (joints[i] if i < nS - 1 else line.length))]))
    kloop = pa_block(km, line, kss, kerb_w, PA_KERB_TOP, PA_CH, PA_BOTTOM, 'StoneD', 'StoneD'); km.done(); sloops = []
    sp = b.piece('Slabs'); sm_ = Mesh12(sp); slabs = []
    for i in range(nS):
        s0 = (joints[i - 1] + PA_JOINT / 2) if i else PA_END_IN; s1 = (joints[i] - PA_JOINT / 2) if i < nS - 1 else line.length - PA_END_IN
        sloops.append(pa_block(sm_, line, pa_samples(line, s0, s1), (lambda s, w=W[i]: w), PA_SLAB_TOP, 0.025, PA_BOTTOM, 'Stone', 'Stone')); slabs.append((s0, s1))
    sm_.done()
    old_start = Vector((rows[0][0], rows[0][1])) - Vector((math.sin(math.radians(rows[0][2])), math.cos(math.radians(rows[0][2])))) * (L[0] / 2 + PA_KERB_L / 2)
    old_end = Vector((rows[-1][0], rows[-1][1])) + Vector((math.sin(math.radians(rows[-1][2])), math.cos(math.radians(rows[-1][2])))) * (L[-1] / 2 + PA_KERB_L / 2)
    new_start = line.at(0.0)[0]; new_end = line.at(line.length)[0]
    b.notes.update({'slabs': nS, 'length': round(line.length, 3), 'slab_lengths_min_max': [round(min(e - s for s, e in slabs), 3), round(max(e - s for s, e in slabs), 3)],
                    'joint': PA_JOINT, 'end_moved': {'start': round((new_start - old_start).length, 3), 'end': round((new_end - old_end).length, 3)},
                    'court_end': PA_COURT_ENDS.get(name), 'court_gap_today': None if g0 is None else round(g0, 3), 'court_extension': ext,
                    'court_overlap_new': None if ov is None else round(ov, 3), 'court_mid_inside_today': None if p0 is None else round(p0, 3),
                    'court_mid_inside_new': None if pen is None else round(pen, 3)})
    b.line = line; b.slabs = slabs; b.joints = joints; b.plan = {'kerb': kloop, 'slabs': sloops, 'old': [list(r) for r in rows]}
    return b

def pa_check(b, bm, vs):
    """Paths: the flat faces (only the kerb top 0.115 and the slab tops 0.155, the levels the old kerbs and slabs had),
    end positions against today's, and the court ends' gap and overlap."""
    lv = {}
    for f in bm.faces:
        if abs(f.normal.z) > 0.98 and f.calc_area() > 1e-7: y = round(f.calc_center_median().z, 4); lv[y] = lv.get(y, 0) + 1
    other = {y: n for y, n in lv.items() if y not in (PA_KERB_TOP, PA_SLAB_TOP)}
    em = b.notes['end_moved']; name = b.name[5:]
    out = {'flat_levels': lv, 'flat_other_levels': other, 'height': round(b.hi.z - b.lo.z, 3), 'link_rule': 'n/a (0.08 tall, not taller than 0.16)',
           'end_moved': em, 'court_end': b.notes['court_end'], 'court_gap_today': b.notes['court_gap_today'], 'court_extension': b.notes['court_extension'],
           'court_overlap_new': b.notes['court_overlap_new'], 'court_mid_inside_today': b.notes['court_mid_inside_today'], 'court_mid_inside_new': b.notes['court_mid_inside_new']}
    ok = not other and em['start'] <= 0.2 and (em['end'] <= 0.2 or b.notes['court_extension'] > 0)
    if b.notes['court_end']: ok = ok and b.notes['court_overlap_new'] >= PA_MIN_OVERLAP - 1e-6
    return out, ok

def path_shots(b):
    os.makedirs(os.path.join(OUT, 'qa14'), exist_ok=True)
    json.dump(b.plan, open(os.path.join(OUT, 'qa14', f'plan_{b.name}.json'), 'w'))
    if b.name != 'Path_P3a': return
    LT = (-0.4, -0.8, 0.45)
    render14(b, [('bend', (58, 6, -42), (50, 0, -35), 35, (1400, 900), LT), ('bend_close', (53.5, 2.2, -39.5), (49.8, 0.1, -34.8), 35, (1400, 900), LT)],
             floor=0.07, floor_size=200)

def _path(name):
    b = slab_path(name); b.kind = 'path'; b.extra_check = pa_check; b.shots = path_shots; b.map_pivot = (0.0, 0.0, 0.0)
    b.pivot_note = 'map axes; pivot (0, 0, 0), placed at the origin without a turn'
    return b

#@PROPS@

# =============================================================== checks
S14_CAP = {'ScreenW': 4000, 'ScreenE': 4000, 'LanternBody': 1200, 'LanternGlowCore': 300, 'FlowerPink': 900, 'FlowerDaisy': 900,
           'FlowerLavender': 900, 'Path_P1': 2500, 'Path_P2': 2500, 'Path_P3a': 2500, 'Path_P3b': 2500, 'Path_P4': 2500, 'Path_P6': 2500}

def s14_check(b, close_lim=0.02):
    """Set 14 checks, printed and stored in b.notes['s14'] (with 'ok'): triangles against the cap, local bounds,
    same-facing faces of different colours closer than close_lim, the nearest reserved colour (>= 70), flat faces within
    0.02 of a yard ground top (as placed), and per kind: screens the cover box (open spots, proud) and the link rule
    in map axes; flowers the link rule per placed instance against the kit 1 mesh it replaces; lantern and paths their
    own checks (b.extra_check)."""
    bm = bmesh_of(b); out = {'triangles': len(bm.faces), 'cap': S14_CAP[b.name]}; ok = len(bm.faces) <= S14_CAP[b.name]
    vs = [R3(v.co) for v in bm.verts]
    out['bounds_local'] = [[round(min(v[i] for v in vs), 3) for i in range(3)], [round(max(v[i] for v in vs), 3) for i in range(3)]]
    close = close_pairs(bm, close_lim); out['close_pairs'] = sum(e['n'] for e in close.values()); out['close'] = close; ok = ok and not close
    out['nearest_reserved'] = colour_report(b)['nearest_reserved']; ok = ok and out['nearest_reserved'][0] >= 70
    if b.kind == 'path': out['nearest_reserved'] = out['nearest_reserved']
    if b.kind == 'screen':
        pv = SC_PIVOT[b.name]
        cov, cok = cover_check(bm, *b.box); out['cover'] = cov; ok = ok and cok
        d, nm, at = link_min([(v[0] + pv[0], v[1] + pv[1], v[2] + pv[2]) for v in vs])
        out['link'] = {'min': round(d, 4), 'link': nm, 'worst_vertex_map': at, 'need': S14_NEED, 'ok': d >= S14_NEED}; ok = ok and d >= S14_NEED
        out['flat_near_ground_tops'] = flat_tops(bm); ok = ok and not out['flat_near_ground_tops']
    if getattr(b, 'extra_check', None):
        e_out, e_ok = b.extra_check(b, bm, vs); out.update(e_out); ok = ok and e_ok
    out['ok'] = bool(ok); b.notes['s14'] = out; bm.free()
    print('S14', b.name, 'triangles', out['triangles'], 'of', out['cap'], 'bounds (local)', out['bounds_local'])
    for k, v in out.items():
        if k not in ('triangles', 'cap', 'bounds_local', 'ok'): print('S14', b.name, k, ':', v)
    print('S14', b.name, 'OK' if ok else 'FAIL')
    return out

# =============================================================== renders
def render14(b, shots, extra=(), sub='qa14', floor=0.0, floor_size=120):
    """Renders of a prop (and render-only extra pieces) to <out>/<sub>/<name>_<tag>.jpg. shots = (tag, eye, look, lens,
    (w, h), light direction), Roblox axes, in the prop's own axes."""
    sc = bpy.context.scene; cam = sc.camera; sun = bpy.data.objects['sun']; mat = bpy.data.materials['vc']; fmat = bpy.data.materials['floor']; obs = []
    for p in list(b.pieces.values()) + list(extra):
        ob = p.to_object(); ob.data.materials.append(mat); ob.data.set_sharp_from_angle(angle=math.radians(46)); obs.append(ob)
    if floor is not None:
        gm = bpy.data.meshes.new('floor'); r = floor_size
        gm.from_pydata([B((-r, floor, -r)), B((r, floor, -r)), B((r, floor, r)), B((-r, floor, r))], [], [(0, 1, 2, 3)])
        fl = bpy.data.objects.new('floor', gm); sc.collection.objects.link(fl); gm.materials.append(fmat); obs.append(fl)
    os.makedirs(os.path.join(OUT, sub), exist_ok=True)
    for tag, eye, look, lens, res, light in shots:
        sc.render.resolution_x, sc.render.resolution_y = res; cam.data.type = 'PERSP'; cam.data.clip_start = 0.05
        cam.data.lens = lens; cam.location = B(eye); cam.rotation_euler = (B(look) - cam.location).to_track_quat('-Z', 'Y').to_euler()
        sun.rotation_euler = B(light).to_track_quat('-Z', 'Y').to_euler()
        sc.render.filepath = os.path.join(OUT, sub, f'{b.name}_{tag}.jpg'); bpy.ops.render.render(write_still=True)
    for o in obs:
        me = o.data; bpy.data.objects.remove(o)
        if me.users == 0: bpy.data.meshes.remove(me)

def run():
    cam = mat = fmat = None
    if RENDER or EXPORT14: cam, mat, fmat = K2.setup_render()
    items = []; manifest = {'meshes': []}; bad = False
    for fn in BUILDERS_14:
        b = fn()
        if ONLY and b.name not in ONLY: continue
        b.finish(); clip = clip_check(b); chk = s14_check(b)
        for h in clip['hits'][:12]: print('   CLIP', b.name, h)
        bad = bad or bool(clip['hits']) or not chk['ok']
        if RENDER: b.shots(b)
        if EXPORT14:
            m = merged(b); lo, hi = m.lo, m.hi
            bl = [[round(lo.x, 3), round(lo.z, 3), round(-hi.y, 3)], [round(hi.x, 3), round(hi.z, 3), round(-lo.y, 3)]]
            entry = {'name': m.name, 'triangles': m.tris, 'size': m.size, 'centre_from_origin': m.centre, 'pieces': len(b.pieces),
                     'pivot': b.pivot_note, 'bounds_local': bl, 'checks': chk, 'notes': {k: v for k, v in b.notes.items() if k != 's14'}}
            if getattr(b, 'map_pivot', None) is not None:
                pv = b.map_pivot; entry['pivot_map'] = list(pv); entry['bounds_map'] = [[round(bl[k][i] + pv[i], 3) for i in range(3)] for k in (0, 1)]
            manifest['meshes'].append(entry); items.append((m.name, m.pieces[m.name].arrays()))
            print(f'KIT2 set14 export {m.name}: {len(b.pieces)} pieces -> 1 mesh, {m.tris} tris, size {m.size}, centre {m.centre}')
    if EXPORT14:
        assert not bad, 'a set 14 check failed: nothing written'
        import glb
        path = os.path.join(OUT, 'grandmas_backyard_map_meshes_14.glb'); glb.write_glb(path, items)
        manifest['glb'] = os.path.basename(path); manifest['glb_bytes'] = os.path.getsize(path)
        manifest['total_triangles'] = sum(e['triangles'] for e in manifest['meshes'])
        manifest['placement'] = s14_placement()
        json.dump(manifest, open(os.path.join(OUT, 'manifest_14.json'), 'w'), indent=1)
        print('KIT2 set14 export total', len(items), 'meshes', manifest['total_triangles'], 'tris', manifest['glb_bytes'], 'bytes')
    print('KIT2 set14', 'PROBLEMS FOUND' if bad else 'ok')

BUILDERS_14 = [lambda: _screen('ScreenW', 1401), lambda: _screen('ScreenE', 1402), lambda: _lantern(lantern_body), lambda: _lantern(lantern_core),
               lambda: _flower('FlowerPink'), lambda: _flower('FlowerDaisy'), lambda: _flower('FlowerLavender')] + \
              [lambda n=n: _path(n) for n in ('P1', 'P2', 'P3a', 'P3b', 'P4', 'P6')]
def s14_placement():
    """How the set 14 meshes go into the map (read by whoever places them; nothing here touches the place)."""
    bb, cp, off, inst = ln_canopy(); lan = []
    for i, it in enumerate(inst):
        M, rows = ln_mat(it); hp = it['hook_point']
        lan.append({'lantern': i + 1, 'old_centre': list(S14_LANTERN_CENTRES[i]), 'position': hp,
                    'cframe': [hp[0], hp[1], hp[2]] + [round(v, 6) for r in rows for v in r]})
    fl = [{'instance': r[0], 'kind_today': r[1], 'new_mesh': FL_KIND[r[1]], 'position': [r[2], r[3], r[4]], 'R00': r[5], 'R02': r[6],
           'size': [r[7], r[8], r[9]]} for r in S14_FLOWER_INST]
    return {'screens': {k: {'pivot': list(v), 'replaces': '04_Dressing.Patio.Screen_' + k[-1] + ' (13 parts)', 'cover_box': '02_Cover.PatioScreen_' + k[-1]}
                        for k, v in SC_PIVOT.items()},
            'lanterns': {'note': 'LanternBody (SmoothPlastic, Color white) and LanternGlowCore (Neon, Color white, vertex colour D8A050) share one CFrame per lantern: '
                                 'cframe = x, y, z, R00, R01, R02, R10, R11, R12, R20, R21, R22 (the hook point on the twig tip; local +x along the twig). '
                                 'They replace the kit 1 Lantern MeshPart and its LanternGlow ball.', 'instances': lan},
            'flowers': {'note': 'each instance keeps its CFrame and Size; only the mesh changes (FlowersBerry -> FlowerPink, FlowersDaisy -> FlowerDaisy, '
                                'FlowersLavender -> FlowerLavender; FlowerClump tufts by their kind)', 'instances': fl},
            'paths': {'note': 'Path_<name> at the origin without a turn replaces the PathSlab and PathKerb parts of 04_Dressing.Routes.MainPaths.<name>; TreeCourt stays',
                      'names': ['P1', 'P2', 'P3a', 'P3b', 'P4', 'P6']}}


if __name__ == '__main__':
    run()
