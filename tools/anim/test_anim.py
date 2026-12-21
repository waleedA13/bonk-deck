"""Specs for the clip generator and the clip checker (#158).

Run: python -m unittest discover -s tools/anim -p "test_*.py"
"""

import math
import os
import unittest

import build_clips
import check_clips
import rig


def clip(**overrides):
    """A small valid FlinchFront-shaped clip that each spec bends one way."""
    base = {
        "name": "FlinchFront",
        "length": 0.28,
        "loop": False,
        "priority": "Action4",
        "joints": ["UpperTorso", "Head"],
        "keyframes": [
            {"time": 0.0, "ease": "linear", "poses": {}},
            {"time": 0.05, "ease": "out", "poses": {"UpperTorso": {"rot": [6, 0, 0]}, "Head": {"rot": [-10, 0, 0]}}},
            {"time": 0.28, "poses": {}},
        ],
    }
    base.update(overrides)
    return base


def checked(data, slot="FlinchFront"):
    xml = build_clips.clip_to_xml(build_clips.validate_clip(data))
    return check_clips.check_sequence(check_clips.parse_sequence(xml), slot)


class RigMath(unittest.TestCase):
    def test_zero_euler_is_identity(self):
        self.assertEqual(rig.euler_deg([0, 0, 0]), rig.IDENTITY)

    def test_positive_x_on_a_hip_swings_the_foot_forward(self):
        centre = rig.part_centre({"RightUpperLeg": (rig.euler_deg([30, 0, 0]), (0, 0, 0))}, "RightFoot")
        self.assertLess(centre[2], -0.5)  # forward is -Z

    def test_rotation_angle_reads_back_the_euler_angle(self):
        self.assertAlmostEqual(rig.rotation_angle_deg(rig.euler_deg([0, 35, 0])), 35, places=6)

    def test_rest_pose_keeps_the_head_still(self):
        self.assertAlmostEqual(rig.head_displacement({}), 0, places=9)

    def test_waist_twist_does_not_move_the_head_centre(self):
        moved = rig.head_displacement({"UpperTorso": (rig.euler_deg([0, 40, 0]), (0, 0, 0))})
        self.assertAlmostEqual(moved, 0, places=6)

    def test_waist_pitch_moves_the_head_by_its_arc(self):
        moved = rig.head_displacement({"UpperTorso": (rig.euler_deg([9, 0, 0]), (0, 0, 0))})
        reach = rig.HEAD_CENTRE[1] - rig.PIVOTS["UpperTorso"][1]
        self.assertAlmostEqual(moved, 2 * reach * math.sin(math.radians(4.5)), places=6)


class Generator(unittest.TestCase):
    def test_sequence_carries_priority_loop_and_end(self):
        seq = check_clips.parse_sequence(build_clips.clip_to_xml(build_clips.validate_clip(clip())))
        self.assertEqual(seq["priority"], "Action4")
        self.assertFalse(seq["loop"])
        self.assertEqual(seq["keyframes"][-1]["name"], "End")
        self.assertAlmostEqual(seq["keyframes"][-1]["time"], 0.28, places=6)

    def test_unkeyed_parents_are_weight_zero_placeholders(self):
        seq = check_clips.parse_sequence(build_clips.clip_to_xml(build_clips.validate_clip(clip())))
        poses = seq["keyframes"][1]["poses"]
        self.assertEqual(poses["HumanoidRootPart"]["weight"], 0)
        self.assertEqual(poses["LowerTorso"]["weight"], 0)
        self.assertEqual(poses["UpperTorso"]["weight"], 1)
        self.assertEqual(poses["Head"]["parent"], "UpperTorso")
        self.assertEqual(poses["UpperTorso"]["parent"], "LowerTorso")
        self.assertNotIn("RightUpperArm", poses)

    def test_rotation_round_trips_through_the_xml(self):
        seq = check_clips.parse_sequence(build_clips.clip_to_xml(build_clips.validate_clip(clip())))
        rotation = seq["keyframes"][1]["poses"]["UpperTorso"]["rotation"]
        self.assertAlmostEqual(rig.rotation_angle_deg(rotation), 6, delta=0.01)

    def test_easing_is_written_as_cubic_v2(self):
        seq = check_clips.parse_sequence(build_clips.clip_to_xml(build_clips.validate_clip(clip())))
        pose = seq["keyframes"][1]["poses"]["UpperTorso"]
        self.assertEqual((pose["style"], pose["direction"]), ("CubicV2", "Out"))

    def test_rejects_a_pose_on_a_joint_the_clip_does_not_key(self):
        bad = clip()
        bad["keyframes"][1]["poses"]["RightUpperArm"] = {"rot": [10, 0, 0]}
        with self.assertRaises(ValueError):
            build_clips.validate_clip(bad)

    def test_rejects_keyframes_out_of_order(self):
        bad = clip()
        bad["keyframes"][1]["time"] = 0.5
        with self.assertRaises(ValueError):
            build_clips.validate_clip(bad)

    def test_rejects_a_last_key_that_is_not_the_length(self):
        with self.assertRaises(ValueError):
            build_clips.validate_clip(clip(length=0.3))


class Checker(unittest.TestCase):
    def test_a_clip_inside_every_rule_passes(self):
        errors, stats = checked(clip())
        self.assertEqual(errors, [])
        self.assertLess(stats["max_head"], 0.2)

    def test_fails_when_the_head_leaves_the_zone(self):
        bad = clip()
        bad["keyframes"][1]["poses"] = {"UpperTorso": {"rot": [10, 0, 0]}}
        errors, _ = checked(bad)
        self.assertTrue(any("head" in e for e in errors), errors)

    def test_fails_on_a_rotation_past_100_degrees(self):
        bad = clip()
        bad["keyframes"][1]["poses"]["Head"] = {"rot": [0, 105, 0]}
        errors, _ = checked(bad)
        self.assertTrue(any("105" in e for e in errors), errors)

    def test_caps_hip_rotation_at_80_degrees(self):
        legs = ["RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot"]
        land = {
            "name": "Land",
            "length": 0.22,
            "loop": False,
            "priority": "Action",
            "joints": legs,
            "keyframes": [
                {"time": 0.0, "poses": {"RightUpperLeg": {"rot": [85, 0, 0]}}},
                {"time": 0.22, "poses": {}},
            ],
        }
        errors, _ = checked(land, "Land")
        self.assertTrue(any("RightUpperLeg" in e and "80" in e for e in errors), errors)

    def test_fails_when_the_slot_table_disagrees(self):
        errors, _ = checked(clip(priority="Action2"))
        self.assertTrue(any("priority" in e for e in errors), errors)
        errors, _ = checked(clip(), "FireBlaster")
        self.assertTrue(any("length" in e for e in errors), errors)
        self.assertTrue(any("joints" in e for e in errors), errors)

    def test_fails_when_a_loop_does_not_end_on_its_first_pose(self):
        fall = {
            "name": "Fall",
            "length": 0.5,
            "loop": True,
            "priority": "Movement",
            "joints": sorted(rig.KEYABLE),
            "keyframes": [
                {"time": 0.0, "poses": {"RightUpperArm": {"rot": [0, 0, 60]}}},
                {"time": 0.5, "poses": {}},
            ],
        }
        errors, _ = checked(fall, "Fall")
        self.assertTrue(any("loop" in e for e in errors), errors)

    def test_a_loop_that_ends_on_its_first_pose_passes(self):
        flap = {"RightUpperArm": {"rot": [15, 0, 88]}, "LeftUpperLeg": {"rot": [-8, 0, 0]}}
        fall = {
            "name": "Fall",
            "length": 0.5,
            "loop": True,
            "priority": "Movement",
            "joints": sorted(rig.KEYABLE),
            "keyframes": [
                {"time": 0.0, "ease": "inout", "poses": flap},
                {"time": 0.25, "ease": "inout", "poses": {"RightUpperArm": {"rot": [-10, 0, 70]}}},
                {"time": 0.5, "poses": flap},
            ],
        }
        errors, _ = checked(fall, "Fall")
        self.assertEqual(errors, [])

    def test_checks_in_betweens_not_only_keys(self):
        # Both keys keep the head inside 0.2 studs, but the neck holds (Constant) while the waist moves,
        # so just before the second key the waist has turned and the neck has not caught up yet.
        seq = check_clips.parse_sequence(build_clips.clip_to_xml(build_clips.validate_clip(clip())))
        first, second = seq["keyframes"][0]["poses"], seq["keyframes"][1]["poses"]
        first["Head"]["style"] = "Constant"
        second["UpperTorso"]["rotation"] = rig.euler_deg([10, 0, 0])
        second["Head"]["rotation"] = rig.euler_deg([-25, 0, 0])
        self.assertLess(rig.head_displacement({p: (v["rotation"], v["position"]) for p, v in second.items() if v["weight"]}), 0.2)
        errors, stats = check_clips.check_sequence(seq, "FlinchFront")
        self.assertGreater(stats["max_head"], 0.2)
        self.assertTrue(any("head" in e for e in errors), errors)


LEGS = ["RightUpperLeg", "RightLowerLeg", "RightFoot", "LeftUpperLeg", "LeftLowerLeg", "LeftFoot"]


def land(squash):
    """A Land clip whose middle key is the given right-leg pose (hip, knee and ankle degrees)."""
    return {
        "name": "Land",
        "length": 0.22,
        "loop": False,
        "priority": "Action",
        "joints": LEGS,
        "keyframes": [
            {"time": 0.0, "ease": "out", "poses": {}},
            {"time": 0.06, "ease": "inout", "poses": squash},
            {"time": 0.22, "poses": {}},
        ],
    }


class FootCheck(unittest.TestCase):
    def test_fails_when_a_grounded_clip_lifts_a_foot_off_the_floor(self):
        # Hips held at HipHeight while the knees fold deep: the foot comes up about 0.24 studs.
        deep = {"RightUpperLeg": {"rot": [30, 0, 0]}, "RightLowerLeg": {"rot": [-56, 0, 0]}, "RightFoot": {"rot": [26, 0, 0]}}
        errors, stats = checked(land(deep), "Land")
        self.assertGreater(stats["max_foot"], 0.06)
        self.assertTrue(any("RightFoot" in e and "foot" in e for e in errors), errors)

    def test_a_shallow_squash_keeps_the_feet_down(self):
        shallow = {"RightUpperLeg": {"rot": [8, 0, 0]}, "RightLowerLeg": {"rot": [-16, 0, 0]}, "RightFoot": {"rot": [8, 0, 0]}}
        errors, stats = checked(land(shallow), "Land")
        self.assertEqual(errors, [])
        self.assertLess(stats["max_foot"], 0.06)

    def test_a_foot_moving_down_is_not_a_hover(self):
        # Splaying a leg out and rolling the foot flat dips nothing up; only upward movement counts.
        errors, stats = checked(land({"RightUpperLeg": {"pos": [0, -0.1, 0]}}), "Land")
        self.assertEqual(errors, [])
        self.assertAlmostEqual(stats["max_foot"], 0, places=6)

    def test_fails_when_a_planted_foot_slides_sideways(self):
        # Thigh rolled out 10 degrees at the hip: the foot swings out about 0.3 studs and would skate.
        errors, stats = checked(land({"RightUpperLeg": {"rot": [0, 0, 10]}}), "Land")
        self.assertGreater(stats["max_slide"], check_clips.FOOT_SLIDE_LIMIT)
        self.assertTrue(any("RightFoot" in e and "sideways" in e for e in errors), errors)

    def test_the_shipped_land_clip_keeps_its_feet_planted(self):
        path = os.path.join(build_clips.CLIPS_DIR, "Land.json")
        xml = build_clips.clip_to_xml(build_clips.load_clip(path))
        errors, stats = check_clips.check_sequence(check_clips.parse_sequence(xml), "Land")
        self.assertEqual(errors, [])
        self.assertLessEqual(stats["max_foot"], 0.05)
        self.assertLessEqual(stats["max_slide"], check_clips.FOOT_SLIDE_LIMIT)

    def test_upper_body_clips_skip_the_foot_check(self):
        _, stats = checked(clip())
        self.assertIsNone(stats["max_foot"])

    def test_the_airborne_fall_may_tuck_its_legs(self):
        tuck = {"RightUpperLeg": {"rot": [40, 0, 0]}, "RightLowerLeg": {"rot": [-70, 0, 0]}}
        fall = {
            "name": "Fall",
            "length": 0.5,
            "loop": True,
            "priority": "Movement",
            "joints": sorted(rig.KEYABLE),
            "keyframes": [
                {"time": 0.0, "ease": "inout", "poses": tuck},
                {"time": 0.25, "ease": "inout", "poses": {}},
                {"time": 0.5, "poses": tuck},
            ],
        }
        errors, stats = checked(fall, "Fall")
        self.assertEqual(errors, [])
        self.assertIsNone(stats["max_foot"])


if __name__ == "__main__":
    unittest.main()
