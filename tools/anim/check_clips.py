"""Check the built clips in out/ against the #158 slot table and the hit-zone rules.

Usage: python tools/anim/check_clips.py   (run build_clips.py first)
Exit code 1 if any clip fails.

For every clip it reads the .rbxmx back (so it checks what would be uploaded, not the JSON) and checks:
- priority, loop, length and which joints are keyed match the slot table;
- the last keyframe is named "End", times rise from 0, and a looping clip ends on its first pose;
- the Pose tree is the R15 chain (HumanoidRootPart > LowerTorso > UpperTorso > Head and arms, LowerTorso >
  legs);
- no keyed joint turns more than 100 degrees from rest, and no hip more than 80 (Capy's belly mesh tears
  past about 90 degrees of thigh raise);
- forward kinematics on every keyframe and at nine in-betweens of every segment: the Head part centre
  stays within 0.2 studs of rest (server head zone: sphere of radius 0.6 centred 1.65 above the
  HumanoidRootPart, src/server/Combat/CombatConfig.luau);
- on a grounded clip that keys the legs (Land), neither foot centre rises more than 0.06 studs above rest on
  any keyframe or in-between: the hips stay at HipHeight, so a knee bend that lifts the feet makes the
  character hover; nor slides more than 0.02 studs sideways (a planted foot would skate). Upper-body clips leave the legs to the walk and idle tracks and skip it, and Fall plays
  in the air, so its pedalling legs may lift.
"""

import math
import os
import sys
import xml.etree.ElementTree as ET

import rig

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_DIR = os.path.join(HERE, "out")
CLIPS_DIR = os.path.join(HERE, "clips")

HEAD_LIMIT = 0.2
ROTATION_LIMIT = 100.0
HIP_LIMIT = 80.0
HIPS = {"RightUpperLeg", "LeftUpperLeg"}
FOOT_LIMIT = 0.06
# Sideways (x, z) foot centre slide on a grounded clip, the animation rubric's foot-slide gate.
FOOT_SLIDE_LIMIT = 0.02
FEET = ["RightFoot", "LeftFoot"]
# Slots played while airborne: their feet are off the floor anyway, so the foot check skips them.
AIRBORNE = {"Fall"}

UPPER = ["UpperTorso", "Head", "RightUpperArm", "RightLowerArm", "RightHand", "LeftUpperArm", "LeftLowerArm", "LeftHand"]
WAIST_NECK = ["UpperTorso", "Head"]
LEGS = ["RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot"]
FULL = sorted(rig.KEYABLE)

# Our hand-keyed slots from the #158 slot table: (length s, loop, priority, keyed joints).
# Idle, Walk, Run and Jump come from the LihFolk pack and are not built here.
SLOT_TABLE = {
    "Fall": (0.5, True, "Movement", FULL),
    "Land": (0.22, False, "Action", LEGS),
    "FireBlaster": (0.36, False, "Action2", UPPER),
    "FireSniper": (0.35, False, "Action2", UPPER),
    "ReloadBlaster": (1.6, False, "Action3", UPPER),
    "ReloadSniper": (2.2, False, "Action3", UPPER),
    "FlinchFront": (0.28, False, "Action4", WAIST_NECK),
    "FlinchBack": (0.28, False, "Action4", WAIST_NECK),
    "FlinchLeft": (0.28, False, "Action4", WAIST_NECK),
    "FlinchRight": (0.28, False, "Action4", WAIST_NECK),
    "CardPlay": (0.55, False, "Action4", UPPER),
}

PRIORITY_NAMES = {0: "Idle", 1: "Movement", 2: "Action", 3: "Action2", 4: "Action3", 5: "Action4", 1000: "Core"}
STYLE_NAMES = {0: "Linear", 1: "Constant", 2: "Elastic", 3: "Cubic", 4: "Bounce", 5: "CubicV2"}
DIRECTION_NAMES = {0: "In", 1: "Out", 2: "InOut"}
IN_BETWEENS = [i / 10 for i in range(1, 10)]


def _props(item):
    return {child.get("name"): child for child in item.find("Properties")}


def _parse_pose(item, parent, poses):
    props = _props(item)
    cf = props["CFrame"]
    value = {c.tag: float(c.text) for c in cf}
    name = props["Name"].text
    poses[name] = {
        "parent": parent,
        "rotation": tuple(tuple(value[f"R{i}{j}"] for j in range(3)) for i in range(3)),
        "position": (value["X"], value["Y"], value["Z"]),
        "weight": float(props["Weight"].text),
        "style": STYLE_NAMES.get(int(props["EasingStyle"].text), "?"),
        "direction": DIRECTION_NAMES.get(int(props["EasingDirection"].text), "?"),
    }
    for child in item.findall("Item"):
        if child.get("class") == "Pose":
            _parse_pose(child, name, poses)


def parse_sequence(xml_text):
    """Read a KeyframeSequence .rbxmx into plain data."""
    root = ET.fromstring(xml_text)
    seq_item = root.find("Item")
    if seq_item is None or seq_item.get("class") != "KeyframeSequence":
        raise ValueError("not a KeyframeSequence file")
    props = _props(seq_item)
    keyframes = []
    for item in seq_item.findall("Item"):
        if item.get("class") != "Keyframe":
            continue
        kprops = _props(item)
        poses = {}
        for pose in item.findall("Item"):
            if pose.get("class") == "Pose":
                _parse_pose(pose, None, poses)
        keyframes.append({"time": float(kprops["Time"].text), "name": kprops["Name"].text, "poses": poses})
    return {
        "name": props["Name"].text,
        "loop": props["Loop"].text == "true",
        "priority": PRIORITY_NAMES.get(int(props["Priority"].text), "?"),
        "keyframes": keyframes,
    }


def _transforms(key):
    return {p: (v["rotation"], v["position"]) for p, v in key["poses"].items() if v["weight"] > 0}


def _same_pose(a, b):
    for part in set(a) | set(b):
        ra, ta = a.get(part, (rig.IDENTITY, rig.ZERO))
        rb, tb = b.get(part, (rig.IDENTITY, rig.ZERO))
        # Compare matrix cells: the file keeps 6 decimals, and acos near 1 would turn that rounding into
        # a few hundredths of a degree.
        if max(abs(ra[i][j] - rb[i][j]) for i in range(3) for j in range(3)) > 1e-5 or rig.length(rig.sub(ta, tb)) > 1e-4:
            return False
    return True


def check_sequence(seq, slot):
    """Return (errors, stats) for one parsed sequence checked as the given slot."""
    errors = []
    stats = {"max_head": 0.0, "max_head_at": 0.0, "max_foot": None, "joints": [], "max_rotation": {}}
    if slot not in SLOT_TABLE:
        return [f"{slot}: not in the slot table"], stats
    length, loop, priority, joints = SLOT_TABLE[slot]
    keys = seq["keyframes"]
    if not keys:
        return [f"{slot}: no keyframes"], stats

    if seq["priority"] != priority:
        errors.append(f"{slot}: priority {seq['priority']}, slot table says {priority}")
    if seq["loop"] != loop:
        errors.append(f"{slot}: loop {seq['loop']}, slot table says {loop}")
    if abs(keys[-1]["time"] - length) > 1e-4:
        errors.append(f"{slot}: length {keys[-1]['time']:.3f} s, slot table says {length} s")
    if keys[-1]["name"] != "End":
        errors.append(f"{slot}: last keyframe is named {keys[-1]['name']!r}, not 'End'")
    if abs(keys[0]["time"]) > 1e-6:
        errors.append(f"{slot}: first keyframe at {keys[0]['time']} s, not 0")
    for earlier, later in zip(keys, keys[1:]):
        if later["time"] <= earlier["time"]:
            errors.append(f"{slot}: keyframe times do not rise at {later['time']} s")

    keyed = sorted({p for k in keys for p, v in k["poses"].items() if v["weight"] > 0})
    stats["joints"] = keyed
    if keyed != sorted(joints):
        errors.append(f"{slot}: keyed joints {keyed}, slot table says {sorted(joints)}")
    for key in keys:
        here = sorted(p for p, v in key["poses"].items() if v["weight"] > 0)
        if here != keyed:
            errors.append(f"{slot}: keyframe at {key['time']} s keys {here}, others key {keyed}")
        for part, pose in key["poses"].items():
            if part == "HumanoidRootPart":
                if pose["parent"] is not None or pose["weight"] > 0:
                    errors.append(f"{slot}: HumanoidRootPart must be the unkeyed root Pose")
            elif rig.PARENTS.get(part) != pose["parent"]:
                errors.append(f"{slot}: Pose {part} sits under {pose['parent']}, R15 puts it under {rig.PARENTS.get(part)}")
            if pose["weight"] > 0 and pose["style"] not in ("Linear", "Constant", "CubicV2"):
                errors.append(f"{slot}: {part} at {key['time']} s uses {pose['style']} easing (overshoots)")
            if pose["weight"] > 0:
                angle = rig.rotation_angle_deg(pose["rotation"])
                stats["max_rotation"][part] = max(stats["max_rotation"].get(part, 0.0), angle)
                cap = HIP_LIMIT if part in HIPS else ROTATION_LIMIT
                if angle > cap:
                    errors.append(f"{slot}: {part} turns {angle:.0f} degrees at {key['time']} s (cap {cap:.0f})")

    if loop and not _same_pose(_transforms(keys[0]), _transforms(keys[-1])):
        errors.append(f"{slot}: loop clip must end on its first pose (Roblox does not blend last to first)")

    samples = []
    for index, key in enumerate(keys):
        samples.append((key["time"], _transforms(key)))
        if index + 1 < len(keys):
            nxt = keys[index + 1]
            a, b = _transforms(key), _transforms(nxt)
            for alpha in IN_BETWEENS:
                blended = {}
                for part in set(a) | set(b):
                    pa = a.get(part, (rig.IDENTITY, rig.ZERO))
                    pb = b.get(part, (rig.IDENTITY, rig.ZERO))
                    hold = key["poses"].get(part, {}).get("style") == "Constant"
                    blended[part] = pa if hold else rig.blend(pa, pb, alpha)
                samples.append((key["time"] + (nxt["time"] - key["time"]) * alpha, blended))
    for time, transforms in samples:
        moved = rig.head_displacement(transforms)
        if moved > stats["max_head"]:
            stats["max_head"], stats["max_head_at"] = moved, time
    grounded = slot not in AIRBORNE and any(part in LEGS for part in keyed)
    if grounded:
        stats["max_foot"] = 0.0
        stats["max_slide"] = 0.0
        worst = None
        worst_slide = None
        for time, transforms in samples:
            for foot in FEET:
                centre = rig.part_centre(transforms, foot)
                rest = rig.CENTRES[foot]
                rise = centre[1] - rest[1]
                if rise > stats["max_foot"]:
                    stats["max_foot"], worst = rise, (foot, time)
                slide = math.hypot(centre[0] - rest[0], centre[2] - rest[2])
                if slide > stats["max_slide"]:
                    stats["max_slide"], worst_slide = slide, (foot, time)
        if stats["max_slide"] > FOOT_SLIDE_LIMIT:
            errors.append(
                f"{slot}: {worst_slide[0]} centre slides {stats['max_slide']:.3f} studs sideways at {worst_slide[1]:.3f} s "
                f"(slide limit {FOOT_SLIDE_LIMIT}): a planted foot would skate"
            )
        if stats["max_foot"] > FOOT_LIMIT:
            errors.append(
                f"{slot}: {worst[0]} centre rises {stats['max_foot']:.3f} studs at {worst[1]:.3f} s (foot limit {FOOT_LIMIT}): "
                "the hips stay at HipHeight, so the character would hover"
            )
    if stats["max_head"] > HEAD_LIMIT:
        errors.append(
            f"{slot}: head centre moves {stats['max_head']:.3f} studs at {stats['max_head_at']:.3f} s (limit {HEAD_LIMIT})"
        )
    return errors, stats


def main():
    failed = False
    print(f"{'clip':<14} {'length':>6} {'priority':<9} {'loop':<5} {'head':>6} {'foot':>6}  keyed joints")
    for slot in SLOT_TABLE:
        path = os.path.join(OUT_DIR, f"{slot}.rbxmx")
        source = os.path.join(CLIPS_DIR, f"{slot}.json")
        if not os.path.exists(path):
            print(f"{slot}: missing {os.path.relpath(path)} (run build_clips.py)")
            failed = True
            continue
        if os.path.exists(source) and os.path.getmtime(source) > os.path.getmtime(path):
            print(f"{slot}: {os.path.relpath(path)} is older than its JSON (run build_clips.py)")
            failed = True
            continue
        with open(path, encoding="utf-8") as handle:
            seq = parse_sequence(handle.read())
        errors, stats = check_sequence(seq, slot)
        length, loop, priority, _ = SLOT_TABLE[slot]
        foot = "-" if stats["max_foot"] is None else f"{stats['max_foot']:.3f}"
        print(f"{slot:<14} {length:>6.2f} {priority:<9} {str(loop):<5} {stats['max_head']:>6.3f} {foot:>6}  {', '.join(stats['joints'])}")
        for error in errors:
            print(f"  FAIL {error}")
        failed = failed or bool(errors)
    print("FAILED" if failed else "all clips pass")
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
