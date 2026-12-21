"""Specs for finding a map by name: ServerStorage.Maps first, Workspace as the fallback.

Run: python3 -m unittest discover -s tools/map-meshes -p "test_*.py"
"""

import unittest
from unittest import mock

from build_glbs import collect, map_root, names
from make_plan import plan


class StubPlace:
    """Stands in for rbxl.Place: one Model per map path, one union under each."""

    def __init__(self, maps, unions):
        self.paths = {}
        for p in maps:
            self.paths[len(self.paths)] = (p, "Model")
        for p in unions:
            self.paths[len(self.paths)] = (p, "UnionOperation")
        self.class_of = {ref: cname for ref, (_, cname) in self.paths.items()}

    def path(self, ref):
        return self.paths[ref][0]

    def shared_string(self, ref, prop):
        return ("mesh of " + self.paths[ref][0]).encode()


class MapRootTest(unittest.TestCase):
    def test_finds_the_map_in_workspace(self):
        paths = {"Workspace", "Workspace.CafeteriaClash", "Workspace.CafeteriaClash.04_Dressing"}
        self.assertEqual(map_root(paths, "CafeteriaClash"), "Workspace.CafeteriaClash.")

    def test_prefers_server_storage_maps(self):
        paths = {"Workspace.GrandmasBackyard", "ServerStorage.Maps.GrandmasBackyard"}
        self.assertEqual(map_root(paths, "GrandmasBackyard"), "ServerStorage.Maps.GrandmasBackyard.")

    def test_names_both_places_when_missing(self):
        with self.assertRaises(SystemExit) as caught:
            map_root({"Workspace.CafeteriaClash"}, "GrandmasBackyard")
        message = str(caught.exception)
        self.assertIn("ServerStorage.Maps.GrandmasBackyard", message)
        self.assertIn("Workspace.GrandmasBackyard", message)

    def test_a_longer_name_is_not_the_map(self):
        with self.assertRaises(SystemExit):
            map_root({"Workspace.CafeteriaClashOld"}, "CafeteriaClash")


class CollectTest(unittest.TestCase):
    def collected(self, maps, unions, name):
        with mock.patch("build_glbs.rbxl.Place", return_value=StubPlace(maps, unions)):
            return sorted(p for paths in collect("stub.rbxl", name).values() for p in paths)

    def test_takes_only_the_unions_of_the_map_found(self):
        maps = ["ServerStorage.Maps.X", "ServerStorage.Maps.XOld", "Workspace.X", "Workspace.XOld"]
        unions = [m + ".04_Dressing.Bin" for m in maps]
        self.assertEqual(self.collected(maps, unions, "X"), ["ServerStorage.Maps.X.04_Dressing.Bin"])

    def test_workspace_map_does_not_take_a_longer_name(self):
        maps = ["Workspace.X", "Workspace.XOld"]
        unions = [m + ".Bin" for m in maps]
        self.assertEqual(self.collected(maps, unions, "X"), ["Workspace.X.Bin"])

    def test_wall_faces_stay_unions_on_cafeteria_clash_only(self):
        unions = ["Workspace.%s.01_Shell.WallFace_E" % m for m in ("CafeteriaClash", "X")]
        maps = ["Workspace.CafeteriaClash", "Workspace.X"]
        self.assertEqual(self.collected(maps, unions, "CafeteriaClash"), [])
        self.assertEqual(self.collected(maps, unions, "X"), ["Workspace.X.01_Shell.WallFace_E"])


class NamesTest(unittest.TestCase):
    def test_cafeteria_clash_keeps_its_names(self):
        self.assertEqual(names("CafeteriaClash"), ("Cafe", "cafeteria_map_meshes"))

    def test_other_maps_are_named_after_the_map(self):
        self.assertEqual(names("GrandmasBackyard"), ("GrandmasBackyard", "grandmas_backyard_map_meshes"))


class PlanTest(unittest.TestCase):
    def entry(self, *paths):
        return {"name": "CafeBin", "centre": [0.1234567, 0, 0], "paths": list(paths)}

    def test_paths_are_relative_to_the_map_wherever_it_is(self):
        manifest = [self.entry("Workspace.CafeteriaClash.04_Dressing.Bin", "ServerStorage.Maps.CafeteriaClash.Cover.Bin")]
        self.assertEqual(plan(manifest, "CafeteriaClash")[0]["paths"], ["04_Dressing.Bin", "Cover.Bin"])

    def test_rounds_the_centre(self):
        manifest = [self.entry("Workspace.CafeteriaClash.Bin")]
        self.assertEqual(plan(manifest, "CafeteriaClash")[0]["centre"], [0.123457, 0, 0])

    def test_a_path_outside_the_map_is_an_error(self):
        with self.assertRaises(SystemExit) as caught:
            plan([self.entry("Workspace.CafeteriaClash.Bin")], "GrandmasBackyard")
        self.assertIn("Workspace.CafeteriaClash.Bin", str(caught.exception))


if __name__ == "__main__":
    unittest.main()
