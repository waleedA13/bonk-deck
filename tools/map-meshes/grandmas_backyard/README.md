# Grandma's Backyard mesh kit (#99)

`kit.py` models the curved props of Grandma's Backyard (blossom canopy and trunk, lantern, hedge,
flowers, pots, quilt, bloomers, parasol, tea set and more) in headless Blender and writes them as one
vertex-colour GLB through `../glb.py`, the same writer the #85 map meshes use. Nothing here is game
code and no generated file is committed.

## Rebuild

```
blender -b --factory-startup --python tools/map-meshes/grandmas_backyard/kit.py -- <out dir> --render
```

- `<out dir>` gets `grandmas_backyard_map_meshes_01.glb` and `manifest.json`. With `--render` it also
  gets `qa/<mesh>_front.png` and `qa/<mesh>_back.png`: read them before any upload.
- Add mesh names after the flags to rebuild only those for a look (no GLB is written then), for
  example `... -- <out dir> --render Canopy Hedge`.
- Tested with Blender 5.3. The build has no random numbers, so the same script gives the same meshes.

## Rules the kit follows

- Roblox axes in every call (x east, y up, z south, studs). One merged mesh per prop, 1-segment
  bevels, flat colours only, named `GrandmasBackyard<Name>`.
- Colours are the owner's ramps from #99 (`PAL`), stored as sRGB numbers. The MeshPart gets a white
  `Color`, SmoothPlastic, `CollisionFidelity` Box set after it is parented, and collide, query and
  touch off (`../check_map.luau` checks this).
- Budgets: a prop under 12,000 triangles, the canopy (hero) under 30,000.
- The importer recentres each mesh on its bounding box. `manifest.json` keeps `centre_from_origin`
  (box centre minus the modelling origin) and `size`, so a placer can put the origin where it wants:
  bottom centre for most props, the hang point for the lantern, the back face for the rose and the
  log wall. The canopy entry also lists `lantern_hang_points`, the ten twig tips, in canopy space.

## Upload

As in `../README.md` step 4: one Model asset owned by the group, from an out dir that is an approved
upload folder in Studio's Assistant Settings, MCP Permissions. Every upload is the owner's decision.

Uploaded 2026-12-17 as Model `GrandmasBackyardMapMeshes01`, asset id `138133350477234` (Risotto Games group, moderation Approved). A changed kit needs a new upload and a new id.
