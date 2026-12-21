"""Print the swap plan for swap_unions.luau from manifest.json: compact JSON, paths relative to the map.

Usage: python3 make_plan.py <out dir>/manifest.json [--map NAME] > plan.json

NAME is the map Model's name (default CafeteriaClash, no dots). Manifest paths may start at
ServerStorage.Maps.NAME or Workspace.NAME; the plan drops either, so swap_unions.luau finds the
unions wherever the map is when it runs.
"""

import argparse
import json


def relative(path, name):
    for root in ("ServerStorage.Maps.%s." % name, "Workspace.%s." % name):
        if path.startswith(root):
            return path[len(root):]
    raise SystemExit("%s is not under ServerStorage.Maps.%s or Workspace.%s" % (path, name, name))


def plan(manifest, map_name="CafeteriaClash"):
    out = []
    for m in manifest:
        out.append({
            "name": m["name"],
            "centre": [round(c, 6) for c in m["centre"]],
            "paths": [relative(p, map_name) for p in m["paths"]],
        })
    return out


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Print the swap plan for swap_unions.luau.")
    parser.add_argument("manifest", help="manifest.json written by build_glbs.py")
    parser.add_argument("--map", default="CafeteriaClash", help="map Model name (default CafeteriaClash)")
    args = parser.parse_args()
    if "." in args.map:
        parser.error("--map takes the map Model's name, which has no dots: %s" % args.map)
    with open(args.manifest) as f:
        print(json.dumps(plan(json.load(f), args.map), separators=(",", ":")))
