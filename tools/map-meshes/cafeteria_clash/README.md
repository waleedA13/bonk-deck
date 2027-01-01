# Food launcher model for Cafeteria Clash (#156)

`launcher.py` models the launcher (look C, "spring popper", picked by the owner 2026-12-31) in headless Blender.
`place_launchers.luau` puts it on the map. The game code is #84 (server) and #157 (effects); nothing here is game code.

## Build

```
blender -b --factory-startup --python-exit-code 1 --python tools/map-meshes/cafeteria_clash/launcher.py -- <out dir>
```

Writes `cafeteria_map_launcher.glb` with five meshes, 4,022 triangles together (8,044 on the map):

| Mesh | Part on the map | Triangles | Size |
|---|---|---|---|
| `CafeLauncherBase` | `Base` | 1,608 | 2.84 x 3.0 x 2.8 |
| `CafeLauncherArm` | `Arm` | 1,308 | 7.38 x 4.88 x 2.93 |
| `CafeLauncherPlate` | `Plate` | 222 | 6.0 x 0.5 x 6.0 |
| `CafeLauncherPlateTrim` | `PlateTrim` | 512 | 7.64 x 0.18 x 7.64 |
| `CafeLauncherTargetMark` | `Target` | 372 | 4.96 x 0.14 x 4.96 |

The script stops with an error if a colour is off the map's palette, the base or the levers pass 2,000 triangles, the
dish is not 3 studs high, or a lever would touch the jelly while it is pressed down.

## Place

1. Upload the GLB as one Model asset of the group (`../README.md` step 4; every upload is the owner's decision) and put
   its id in `ASSET_ID`. The uploaded one is `84319131959703`.
2. Run `place_launchers.luau` in Studio (Edit). Running it again replaces the old pieces. It is one undo step.
   If it fails half way it puts the map back; run through Studio's MCP server it can't, and tells you to undo once.
3. Run `../check_map.luau`, and `BotLinkCheck.run(map)` with the map in Workspace. `check_map.luau` looks at
   the collision of `04_Dressing` only, so the placing script checks its own pieces.

## Good to know

- All pieces are children of the launcher part, where the game code looks for `Plate`, `Target` and `Arm`. The launcher
  part stays the solid 2 x 3 x 2 box, now invisible and turned to face its landing spot.
- Each launcher part sits in a Model of its own name with `ModelStreamingMode` Atomic. The client looks for `Plate` and
  `Arm` once, the moment the launcher part arrives. With streaming on (as in `BONK DECK Test`), loose children came a
  moment later every time: a stand-in plate showed and the levers never moved. In the Model all arrive together.
- There is no `Jelly` child on purpose: the client then puts the game's own jelly on top of the box, at 3 studs.
- `Plate` is 0.5 thick and sunk into the floor: it rises 0.3 when it is ready, and a flat one would show a gap. Its mesh
  is white with a black rim, so the part's pink shows and the game can darken it. The ring has the plate's own 32
  corners, so they fit.
- The outlines are made like the jelly's: the same shape a bit bigger, black and inside out. Black that is lit from above
  shines brown on this map, so `launcher.py` gives every black face a normal that points down.
- The top of the lamps' light pools lies 0.036 above the floor (the stage spot's 0.19): what is lower gets their tint.
- Both landing spots are on the checkered rug, whose top is 0.07 above the floor, so the mark lies at that height.
- Studio's MCP capture leaves out the landing ring (`AlwaysOnTop`). Switch that off on the client for pictures only.
