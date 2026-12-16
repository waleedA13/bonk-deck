"""Print the swap plan for swap_unions.luau from manifest.json: compact JSON, paths under CafeteriaClash.

Usage: python3 make_plan.py <out dir>/manifest.json > plan.json
"""

import json
import sys

PREFIX = "Workspace.CafeteriaClash."


def plan(manifest):
    out = []
    for m in manifest:
        out.append({
            "name": m["name"],
            "centre": [round(c, 6) for c in m["centre"]],
            "paths": [p[len(PREFIX):] for p in m["paths"]],
        })
    return out


if __name__ == "__main__":
    with open(sys.argv[1]) as f:
        print(json.dumps(plan(json.load(f)), separators=(",", ":")))
