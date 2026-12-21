# Map meshes (#85)

Turns the Cafeteria Clash art unions into MeshParts with the same geometry and colours, so their
data downloads from the asset CDN (in parallel, cached on the device) instead of through the join's
replication stream. Measured before: the unions were 7.37 MB of the 7.84 MB a client received to join.

Nothing here is game code. The tools read a saved copy of the place, write GLB files, and swap the
parts in Studio. The original unions stay in `ServerStorage.I85UnionBackup` until the owner removes them.

Every tool works on one map, named by its Model (default `CafeteriaClash`), found at
`ServerStorage.Maps.<name>` first and `Workspace.<name>` otherwise. The Python tools take `--map <name>`;
the Luau scripts have a `MAP_NAME` line at the top to set before running. Names stay Cafeteria Clash's
for that map (`cafeteria_map_meshes_NN.glb`, meshes `Cafe<Name>`); any other map gets its own
(`grandmas_backyard_map_meshes_NN.glb`, meshes `GrandmasBackyard<Name>`), so two maps' uploads never share a
mesh name. The unions that stay unions (`KEEP_AS_UNION` in `build_glbs.py`, `ALLOWED_UNIONS` in
`check_map.luau`) are listed per map: Cafeteria Clash keeps its 3 wall faces, other maps none until listed.

After a map moves into `ServerStorage.Maps`, `check_map.luau` reads the master copy there in Edit. Check
once in a Play server session that the MeshParts of the clone in `Workspace.<name>` are still on Box
collision, and measure the round load size, because that clone is what replicates now.

## Steps

1. Save a copy of the Test place to a local `.rbxl` (Studio's auto-recovery copy works: it lives in
   `~/Library/Application Support/Roblox/RobloxStudio/AutoSaves/`). Check it matches the live place:
   path, triangle count and size of every union (the PR shows the check).
2. `python3 build_glbs.py <place.rbxl> <out dir> [--map <name>]`: one GLB per 40 meshes, plus `manifest.json`.
   Identical unions share one mesh. The three shell wall faces stay unions: their brick texture needs
   UVs and they are about 13 KB together.
3. `blender -b --factory-startup --python check_glb.py -- <out dir>`: every mesh present, triangle
   counts equal, colours kept.
4. Upload each GLB as a Model asset owned by the group (Open Cloud `POST /assets/v1/assets`). The out
   dir must be an approved upload folder in Studio's Assistant Settings, MCP Permissions.
5. `python3 make_plan.py <out dir>/manifest.json [--map <name>]` (plan paths are relative to the map, so a
   plan made before the map moved into `ServerStorage.Maps` still works), then in Studio run `swap_unions.luau`'s
   `swap(planJson, modelIds)`. `undo()` puts the unions back. Each is one Studio undo step. The swap
   refuses unions that use their part colour or that collide, query or touch, and reports them.
6. Run `check_map.luau` in Studio (`MAP_NAME` set to the map): it returns `ok`, or lists art unions and dressing MeshParts not
   on Box collision. Run it again after any later map art change.

## Format notes

`solidmesh.py` documents the union render mesh layout (the `SolidMeshHolder` shared string). Colours are
stored as the sRGB numbers of the part colours and are written to the GLB unchanged, because Studio
shows vertex colours as stored (the lesson from the weapon meshes).

Specs (decoder, GLB writer, map paths): `python3 -m unittest discover -s tools/map-meshes -p "test_*.py"`.

## What was done (2026-12-15)

- 231 meshes for 251 unions, 294,614 triangles, uploaded to Risotto Games as 7 Models (all moderation
  Approved): `81051583165121`, `105083893097838`, `72196640350742`, `79113988430538`,
  `123962834138653`, `93422665709319`, `128376907869026`.
- Read back in Studio before the swap: same triangle counts, positions within 0.000005 studs, colours
  within 1/255, normals within 0.8 degrees.
- Swapped in `BONK DECK Test`, saved as place versions 187 and 189 (not published).
- Join size after: 0.504 to 0.508 MB in 5 Studio trials (was 7.84 to 7.86 MB).

## Gotchas

- Roblox's GLB import turns every mesh half a turn round Y (x and z negated) and recentres it on its
  bounding box. `glb.py` writes positions and normals already turned, so they land the right way.
- Imported MeshParts arrive as Plastic with a grey colour; the swap sets the union's material and a
  white colour (part colour multiplies the vertex colours).
- Set `CollisionFidelity` after the MeshPart is parented. Set on an unparented clone, it goes back to
  Default, which builds a collision hull that replicates with the join (about 0.3 MB here).
- Several sibling models share a name (more than one `Bin` under `LowProps`), so a plan path is
  followed through every same-named child and must end at exactly one union.
