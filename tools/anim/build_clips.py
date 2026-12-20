"""Write one KeyframeSequence .rbxmx per hand-keyed clip in clips/ (#158).

Usage: python tools/anim/build_clips.py [Slot ...]
Writes tools/anim/out/<Slot>.rbxmx. With no names it builds every clips/*.json.

Clip JSON:
    name       slot name, also the file name
    length     seconds; the last keyframe sits here and is named "End"
    loop       true or false
    priority   Idle, Movement, Action, Action2, Action3 or Action4
    joints     the parts this clip keys (Pose names). Their parents are written as Weight 0 placeholders.
    keyframes  [{time, name?, ease?, poses: {Part: {rot: [x, y, z] degrees, pos?: [x, y, z] studs}}}]
               A keyed joint missing from a keyframe is at rest there. ease is how the joints move from
               this key to the next: linear, hold, in, out or inout (the last three are CubicV2).
"""

import hashlib
import json
import os
import sys

import rig

HERE = os.path.dirname(os.path.abspath(__file__))
CLIPS_DIR = os.path.join(HERE, "clips")
OUT_DIR = os.path.join(HERE, "out")

PRIORITY_TOKENS = {"Idle": 0, "Movement": 1, "Action": 2, "Action2": 3, "Action3": 4, "Action4": 5}
# Enum.PoseEasingStyle: Linear 0, Constant 1, CubicV2 5. Enum.PoseEasingDirection: In 0, Out 1, InOut 2.
EASES = {
    "linear": (0, 0),
    "hold": (1, 0),
    "in": (5, 0),
    "out": (5, 1),
    "inout": (5, 2),
}


def validate_clip(data):
    """Return the clip with defaults filled in, or raise ValueError on anything malformed."""
    name = data.get("name")
    if not isinstance(name, str) or not name:
        raise ValueError("clip needs a name")
    if data.get("priority") not in PRIORITY_TOKENS:
        raise ValueError(f"{name}: unknown priority {data.get('priority')!r}")
    if not isinstance(data.get("loop"), bool):
        raise ValueError(f"{name}: loop must be true or false")
    joints = data.get("joints")
    if not joints or any(j not in rig.KEYABLE for j in joints):
        raise ValueError(f"{name}: joints must be R15 part names, got {joints}")
    keys = data.get("keyframes") or []
    if len(keys) < 2:
        raise ValueError(f"{name}: needs at least two keyframes")
    if keys[0]["time"] != 0:
        raise ValueError(f"{name}: first keyframe must be at time 0")
    for earlier, later in zip(keys, keys[1:]):
        if later["time"] <= earlier["time"]:
            raise ValueError(f"{name}: keyframe times must rise ({earlier['time']} then {later['time']})")
    if abs(keys[-1]["time"] - data.get("length", -1)) > 1e-9:
        raise ValueError(f"{name}: last keyframe ({keys[-1]['time']}) must sit at length ({data.get('length')})")
    for key in keys:
        if key.get("ease", "linear") not in EASES:
            raise ValueError(f"{name}: unknown ease {key.get('ease')!r} at {key['time']}")
        for part, pose in key.get("poses", {}).items():
            if part not in joints:
                raise ValueError(f"{name}: {part} is posed at {key['time']} but not in joints")
            if len(pose.get("rot", [0, 0, 0])) != 3 or len(pose.get("pos", [0, 0, 0])) != 3:
                raise ValueError(f"{name}: {part} at {key['time']} needs rot and pos as [x, y, z]")
    return data


def key_transforms(clip, key):
    """Transform of every keyed joint at one keyframe: (rotation matrix, translation)."""
    out = {}
    for part in clip["joints"]:
        pose = key.get("poses", {}).get(part, {})
        out[part] = (rig.euler_deg(pose.get("rot", [0, 0, 0])), tuple(float(v) for v in pose.get("pos", [0, 0, 0])))
    return out


def _cframe(rotation, position):
    cells = [f"<X>{position[0]:.6f}</X><Y>{position[1]:.6f}</Y><Z>{position[2]:.6f}</Z>"]
    for i in range(3):
        for j in range(3):
            cells.append(f"<R{i}{j}>{rotation[i][j]:.6f}</R{i}{j}>")
    return '<CoordinateFrame name="CFrame">' + "".join(cells) + "</CoordinateFrame>"


class _Referents:
    """RBX + 32 hex digits like Studio writes, derived from the clip name so rebuilds are identical."""

    def __init__(self, seed):
        self.seed = seed
        self.count = 0

    def next(self):
        self.count += 1
        return "RBX" + hashlib.md5(f"{self.seed}:{self.count}".encode()).hexdigest().upper()


def _pose_xml(part, needed, transforms, ease, refs):
    rotation, position = transforms.get(part, (rig.IDENTITY, rig.ZERO))
    weight = 1 if part in transforms else 0
    style, direction = EASES[ease]
    children = "".join(
        _pose_xml(child, needed, transforms, ease, refs) for child in rig.ORDER if rig.PARENTS.get(child) == part and child in needed
    )
    return (
        f'<Item class="Pose" referent="{refs.next()}"><Properties>'
        f'<string name="Name">{part}</string>{_cframe(rotation, position)}'
        f'<token name="EasingDirection">{direction}</token><token name="EasingStyle">{style}</token>'
        f'<float name="Weight">{weight}</float></Properties>{children}</Item>'
    )


def _needed_parts(joints):
    """Keyed joints plus every ancestor up to HumanoidRootPart, so the Pose tree is a valid R15 chain."""
    needed = set()
    for part in joints:
        while part:
            needed.add(part)
            part = rig.PARENTS.get(part)
    return needed


def clip_to_xml(clip):
    """KeyframeSequence XML for a validated clip. Referents are stable so rebuilds diff cleanly."""
    refs = _Referents(clip["name"])
    needed = _needed_parts(clip["joints"])
    frames = []
    last = len(clip["keyframes"]) - 1
    for index, key in enumerate(clip["keyframes"]):
        name = "End" if index == last else key.get("name", "Keyframe")
        pose = _pose_xml("HumanoidRootPart", needed, key_transforms(clip, key), key.get("ease", "linear"), refs)
        frames.append(
            f'<Item class="Keyframe" referent="{refs.next()}"><Properties>'
            f'<string name="Name">{name}</string><float name="Time">{key["time"]:.6f}</float>'
            f"</Properties>{pose}</Item>"
        )
    loop = "true" if clip["loop"] else "false"
    return (
        '<roblox xmlns:xmime="http://www.w3.org/2005/05/xmlmime" '
        'xmlns:xsi="http://www.w3.org/2001/XMLSchema-instance" '
        'xsi:noNamespaceSchemaLocation="http://www.roblox.com/roblox.xsd" version="4">'
        f'<Item class="KeyframeSequence" referent="{refs.next()}"><Properties>'
        f'<string name="Name">{clip["name"]}</string><bool name="Loop">{loop}</bool>'
        f'<token name="Priority">{PRIORITY_TOKENS[clip["priority"]]}</token></Properties>'
        + "".join(frames)
        + "</Item></roblox>\n"
    )


def load_clip(path):
    with open(path, encoding="utf-8") as handle:
        return validate_clip(json.load(handle))


def build(names=None):
    os.makedirs(OUT_DIR, exist_ok=True)
    files = sorted(f for f in os.listdir(CLIPS_DIR) if f.endswith(".json"))
    if names:
        files = [f"{n}.json" for n in names]
    written = []
    for file in files:
        clip = load_clip(os.path.join(CLIPS_DIR, file))
        if clip["name"] != file[:-5]:
            raise ValueError(f"{file}: name {clip['name']!r} must match the file name")
        target = os.path.join(OUT_DIR, f"{clip['name']}.rbxmx")
        with open(target, "w", encoding="utf-8", newline="\n") as handle:
            handle.write(clip_to_xml(clip))
        written.append(target)
    return written


if __name__ == "__main__":
    for path in build(sys.argv[1:]):
        print(f"wrote {os.path.relpath(path)}")
