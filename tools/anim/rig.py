"""R15 rig numbers and the small amount of math the clip tools share (#158).

Joint pivots and the head centre are the default R15 block body at scale 1, measured read-only in
Studio from Players:CreateHumanoidModelFromDescription(HumanoidDescription.new(), R15) and recorded in
the LihFolk Asset Pack's Animations/_rig/rig_spec.json ("joints" and "parts.Head.center"). Units are
studs, Roblox axes (x right, y up, z back, so the character faces -Z), origin on the ground under the
HumanoidRootPart. Every R15 RigAttachment has an identity rotation, so a Pose CFrame equals the
Motor6D.Transform in the parent part's axes, applied at the joint pivot.

Rotations are degrees [x, y, z] in the order CFrame.Angles(math.rad(x), math.rad(y), math.rad(z)) uses
(the matrix Rx * Ry * Rz).
"""

import math

# Joint pivot of each part in ground space (rig_spec.json "joints"). The HumanoidRootPart entry is its
# centre: it is the root and never moves.
PIVOTS = {
    "HumanoidRootPart": (0.0, 3.1924, 0.0),
    "LowerTorso": (0.0, 2.1924, 0.0),
    "UpperTorso": (0.0, 2.5924, 0.0),
    "Head": (0.0, 4.2904, 0.0),
    "RightUpperArm": (0.9716, 4.0389, 0.0),
    "RightLowerArm": (1.4721, 3.265, 0.0),
    "RightHand": (1.4721, 2.4581, 0.0),
    "LeftUpperArm": (-0.9716, 4.0389, 0.0),
    "LeftLowerArm": (-1.4721, 3.265, 0.0),
    "LeftHand": (-1.4721, 2.4581, 0.0),
    "RightUpperLeg": (0.5, 2.1924, 0.0),
    "RightLowerLeg": (0.5, 1.2718, 0.0),
    "RightFoot": (0.5, 0.2619, 0.0),
    "LeftUpperLeg": (-0.5, 2.1924, 0.0),
    "LeftLowerLeg": (-0.5, 1.2718, 0.0),
    "LeftFoot": (-0.5, 0.2619, 0.0),
}

# Part centres at rest (rig_spec.json "parts.<name>.center").
CENTRES = {
    "HumanoidRootPart": (0.0, 3.1924, 0.0),
    "LowerTorso": (0.0, 2.3924, 0.0),
    "UpperTorso": (0.0, 3.4414, 0.0),
    "Head": (0.0, 4.8662, 0.0),
    "RightUpperArm": (1.4721, 3.62, 0.0),
    "RightLowerArm": (1.4721, 2.9903, 0.0),
    "RightHand": (1.4721, 2.3265, 0.0),
    "LeftUpperArm": (-1.4721, 3.62, 0.0),
    "LeftLowerArm": (-1.4721, 2.9903, 0.0),
    "LeftHand": (-1.4721, 2.3265, 0.0),
    "RightUpperLeg": (0.5, 1.721, 0.0),
    "RightLowerLeg": (0.5, 0.8584, 0.0),
    "RightFoot": (0.5, 0.1559, 0.0),
    "LeftUpperLeg": (-0.5, 1.721, 0.0),
    "LeftLowerLeg": (-0.5, 0.8584, 0.0),
    "LeftFoot": (-0.5, 0.1559, 0.0),
}
HEAD_CENTRE = CENTRES["Head"]

PARENTS = {
    "LowerTorso": "HumanoidRootPart",
    "UpperTorso": "LowerTorso",
    "Head": "UpperTorso",
    "RightUpperArm": "UpperTorso",
    "RightLowerArm": "RightUpperArm",
    "RightHand": "RightLowerArm",
    "LeftUpperArm": "UpperTorso",
    "LeftLowerArm": "LeftUpperArm",
    "LeftHand": "LeftLowerArm",
    "RightUpperLeg": "LowerTorso",
    "RightLowerLeg": "RightUpperLeg",
    "RightFoot": "RightLowerLeg",
    "LeftUpperLeg": "LowerTorso",
    "LeftLowerLeg": "LeftUpperLeg",
    "LeftFoot": "LeftLowerLeg",
}

# Pose tree order used when writing a KeyframeSequence (parents before children).
ORDER = [
    "HumanoidRootPart",
    "LowerTorso",
    "UpperTorso",
    "Head",
    "RightUpperArm",
    "RightLowerArm",
    "RightHand",
    "LeftUpperArm",
    "LeftLowerArm",
    "LeftHand",
    "RightUpperLeg",
    "RightLowerLeg",
    "RightFoot",
    "LeftUpperLeg",
    "LeftLowerLeg",
    "LeftFoot",
]
KEYABLE = frozenset(PARENTS)

IDENTITY = ((1.0, 0.0, 0.0), (0.0, 1.0, 0.0), (0.0, 0.0, 1.0))
ZERO = (0.0, 0.0, 0.0)


def matmul(a, b):
    return tuple(tuple(sum(a[i][k] * b[k][j] for k in range(3)) for j in range(3)) for i in range(3))


def apply(m, v):
    return tuple(sum(m[i][k] * v[k] for k in range(3)) for i in range(3))


def add(a, b):
    return (a[0] + b[0], a[1] + b[1], a[2] + b[2])


def sub(a, b):
    return (a[0] - b[0], a[1] - b[1], a[2] - b[2])


def length(v):
    return math.sqrt(v[0] * v[0] + v[1] * v[1] + v[2] * v[2])


def euler_deg(angles):
    """Rotation matrix of CFrame.Angles(rad(x), rad(y), rad(z)), which is Rx * Ry * Rz."""
    x, y, z = (math.radians(a) for a in angles)
    if x == 0 and y == 0 and z == 0:
        return IDENTITY
    cx, sx, cy, sy, cz, sz = math.cos(x), math.sin(x), math.cos(y), math.sin(y), math.cos(z), math.sin(z)
    rx = ((1, 0, 0), (0, cx, -sx), (0, sx, cx))
    ry = ((cy, 0, sy), (0, 1, 0), (-sy, 0, cy))
    rz = ((cz, -sz, 0), (sz, cz, 0), (0, 0, 1))
    return matmul(matmul(rx, ry), rz)


def rotation_angle_deg(m):
    """Total rotation of a matrix away from rest, in degrees (axis-angle magnitude)."""
    cosine = max(-1.0, min(1.0, (m[0][0] + m[1][1] + m[2][2] - 1) / 2))
    return math.degrees(math.acos(cosine))


def bone_frames(transforms):
    """World frame (rotation, origin) of every part's joint pivot.

    transforms maps part name -> (rotation matrix, translation), the Motor6D.Transform. A missing part is
    at rest. Child frame = parent frame * translate(child pivot - parent pivot) * Transform.
    """
    frames = {"HumanoidRootPart": (IDENTITY, PIVOTS["HumanoidRootPart"])}
    for part in ORDER[1:]:
        parent_rot, parent_origin = frames[PARENTS[part]]
        rot, offset = transforms.get(part, (IDENTITY, ZERO))
        local = add(sub(PIVOTS[part], PIVOTS[PARENTS[part]]), offset)
        frames[part] = (matmul(parent_rot, rot), add(parent_origin, apply(parent_rot, local)))
    return frames


def part_centre(transforms, part):
    rot, origin = bone_frames(transforms)[part]
    return add(origin, apply(rot, sub(CENTRES[part], PIVOTS[part])))


def head_displacement(transforms):
    """How far the Head part centre is from its rest position, in studs, with the root held still."""
    return length(sub(part_centre(transforms, "Head"), HEAD_CENTRE))


def to_quat(m):
    trace = m[0][0] + m[1][1] + m[2][2]
    if trace > 0:
        s = math.sqrt(trace + 1.0) * 2
        return ((m[2][1] - m[1][2]) / s, (m[0][2] - m[2][0]) / s, (m[1][0] - m[0][1]) / s, 0.25 * s)
    if m[0][0] > m[1][1] and m[0][0] > m[2][2]:
        s = math.sqrt(1.0 + m[0][0] - m[1][1] - m[2][2]) * 2
        return (0.25 * s, (m[0][1] + m[1][0]) / s, (m[0][2] + m[2][0]) / s, (m[2][1] - m[1][2]) / s)
    if m[1][1] > m[2][2]:
        s = math.sqrt(1.0 + m[1][1] - m[0][0] - m[2][2]) * 2
        return ((m[0][1] + m[1][0]) / s, 0.25 * s, (m[1][2] + m[2][1]) / s, (m[0][2] - m[2][0]) / s)
    s = math.sqrt(1.0 + m[2][2] - m[0][0] - m[1][1]) * 2
    return ((m[0][2] + m[2][0]) / s, (m[1][2] + m[2][1]) / s, 0.25 * s, (m[1][0] - m[0][1]) / s)


def from_quat(q):
    x, y, z, w = q
    return (
        (1 - 2 * (y * y + z * z), 2 * (x * y - z * w), 2 * (x * z + y * w)),
        (2 * (x * y + z * w), 1 - 2 * (x * x + z * z), 2 * (y * z - x * w)),
        (2 * (x * z - y * w), 2 * (y * z + x * w), 1 - 2 * (x * x + y * y)),
    )


def slerp(a, b, alpha):
    """Rotation between matrices a and b, the way CFrame:Lerp blends rotations."""
    qa, qb = to_quat(a), to_quat(b)
    dot = sum(p * q for p, q in zip(qa, qb))
    if dot < 0:
        qb, dot = tuple(-q for q in qb), -dot
    if dot > 0.9995:
        q = tuple(p + (q - p) * alpha for p, q in zip(qa, qb))
    else:
        theta = math.acos(dot)
        wa, wb = math.sin((1 - alpha) * theta) / math.sin(theta), math.sin(alpha * theta) / math.sin(theta)
        q = tuple(wa * p + wb * q for p, q in zip(qa, qb))
    n = math.sqrt(sum(c * c for c in q))
    return from_quat(tuple(c / n for c in q))


def blend(a, b, alpha):
    """Transform between a and b, both (rotation, translation)."""
    return (slerp(a[0], b[0], alpha), tuple(p + (q - p) * alpha for p, q in zip(a[1], b[1])))
