# Microwave Kitchen: plan, graybox and mesh kit (#100)

`plan/` holds the approved layout and its checks, `make_graybox.py` turns it into `graybox.luau`, and
`check_studio.luau` is the gate in Studio. The `kit_*.py` files model the final art in headless Blender and
write it as vertex-colour GLBs through `../glb.py`, the writer the #85 map meshes use. Nothing here is game
code and no generated file is committed. The design and the numbers are in the vault note
"Bonk Deck Microwave Kitchen (I-100)", section "Final art (task 4)".

## Rebuild

```
blender -b --factory-startup --python tools/map-meshes/microwave_kitchen/build.py -- check
blender -b --factory-startup --python tools/map-meshes/microwave_kitchen/build.py -- render <folder> [views] [--noshadow] [--w 1280]
blender -b --factory-startup --python tools/map-meshes/microwave_kitchen/build.py -- export <out dir>
blender -b --factory-startup --python tools/map-meshes/check_glb.py -- <out dir>
```

- `check` runs every rule and prints PASS or FAIL with the measured number (about two minutes).
- `render` draws the whole map from `plan/layout.py`. With no view named it draws the six pads,
  `spawn-1` to `spawn-6`. An unknown name stops with an error. Others: `storm-main`, `storm-main-w`,
  `storm-main-n`, `storm-e`, `storm-e-s`, `storm-e-n`, `storm-sw`, `storm-sw-n`, `tray`,
  `tray-n`, `inside-n`, `inside-s`, `overview`, `overview-n`. `--noshadow` adds each pad as a phone on
  low quality shows it. The light copies the map's `Look`, fitted to Studio captures of the graybox with file 03 on it
  (`LOOK_FIT`; about 4 of 255 off, in the sun and in shade). It is a preview, not Studio: the warmer air, the stronger bloom, the
  room's tint and `glow.luau` (place version 355 on) came after the fit and are not in it. Judge lamps in Studio only.
- `export` runs the checks, then writes `microwave_kitchen_map_meshes_01.glb` to `_04.glb`, `manifest.json`
  (what `check_glb.py` and the upload read) and `placements.json` (mesh, folder, colour, shadow, position,
  rotation and size of every MeshPart, for the Studio placer). Do not upload when it exits with an error.
- Every random number has a fixed seed, so the same script gives the same meshes.

## Files

| File | What |
|---|---|
| `kit_lib.py` | mesh tools: rounded boxes, lathes, flat pictures cut into one plane |
| `kit_pics.py` | the colour ramps and the wordless pictures |
| `kit_bake.py` | painted shade, the colour guard, the light copy, the renderer |
| `kit_cover.py`, `kit_microwave.py`, `kit_room.py`, `kit_ground.py` | the pieces |
| `kit.py` | the list of pieces and where they stand; `SCALE` sets a cover mesh larger than it was modelled, `TWIN` puts one cover mesh in two places |
| `check_kit.py` | every rule |
| `check_shots.py` | the rules about players and bullets, called by `check_kit.py`: air beside cover from 36 sides, shots stopped by air (standing and jumping), bodies behind art that has no collision, two faces in one plane, paint that ran out of its shape |
| `build.py` | the command above |
| `glow.luau` | what the lamps and windows light, as 37 see-through Neon Parts in `04_Dressing/Glow`; run it in Studio (Edit) after the meshes are placed |

## Rules the kit follows

- Roblox axes in every call (x east, y up, z south, studs). One surface style: smooth curves, every edge a
  flat one-step chamfer in the ramp's lighter tone, a darker foot, one trim band.
- Art fits the cover box of `plan/layout.py`. It never moves a cover part, a hook or a tag.
- A `Full` piece fills its box to the corners: at the height of a body at most 0.8 studs of air on any side, and
  fewer than 2 in 100 shots at a player beside it stopped by air, on the floor and anywhere in a jump. Round shapes get square shoulders, not a smaller body.
- Art on a wall without collision reaches at most 0.35 into the room (0.5 with paper taped on it), or it starts over head
  height (y 7).
- No sheet is exactly flat: `Mesh.thicken` gives floors, lines and glow panes a rim of 0.04.
- Colours are the ramps from the note, stored as sRGB numbers. Soft shade in the corners is painted into the
  vertex colours, so the frames keep their depth on phones that draw no shadows.
- The colour guard moves any painted corner that comes nearer than 70 to Curse green, HUD yellow, Danger or
  Raspberry, as stored and as lit.
- The MeshPart gets a white `Color` (Neon pieces get the colour in `placements.json`), SmoothPlastic,
  `CollisionFidelity` Box set after it is parented, and collide, query and touch off. The cover part under a
  mesh becomes `Transparency` 1 and keeps the collision and the `CoverType`.
- `MicrowaveKitchenPlate` is one mesh centred on the plate's axis. It replaces the `PlateRing_` and
  `PlateMark_` parts, so #244 turns this mesh only: the disc under it stays still.
- A lamp reads as lit when three things are there: its Neon goes past white (stored colours look dull, see `NEON`), only light that strong
  gets a halo (bloom `Threshold` 2.2; at 1.3 the crumbs glowed too), and the surface next to it is lit (`glow.luau`). The last one is all a
  phone without bloom shows, so never leave it out.
- Lamp light is painted: `glow` on the cavity walls, `lamp` on the cavity floor, `soft` on the worktop. A lit plank turns warmer, but
  `bake` puts a soft ceiling on every plank at a luminance of 0.168 (`lit` in `kit.py`), so a Danger mark keeps a contrast of 1.5 on it. The
  cold zone's floor gets neither light nor frost: only the frozen state (#102, #244) may look frozen.
- The toaster's glow, the lamp's light at the tunnel mouths and the soot have no edge: they are set per corner and fade to nothing.
- Paint only grounds what touches: contact shade ends 5.4 studs from the next surface (`REACH`) and the sun's shade is not painted. The
  engine's own shade is dark, and paint under it turned walnut nearly black in the first upload.
- Every pad has one trail of pale popcorn crumbs to the nearer tunnel mouth (`TRAILS`). The crumbs stay over a luminance of 0.935
  and take no painted shade, so Curse green reads on them too.
- The snowflake is the fridge's sign: it is on the fridge and on one small button of the control panel, nowhere else.
- Raspberry only on the plate's rim, the toaster tray and the cold line. No words, digits or logos. No
  `Light` objects. No unions.

## Upload

As in `../README.md` step 4 once the owner agrees: one Model asset per GLB, owned by the group.
The importer recentres each mesh on its bounding box; `placements.json` already gives the centres.

## Uploads

Every upload is the owner's decision. A changed kit needs a new upload and a new id.

- 2026-12-25, the map vote picture, 1536 x 896 (Risotto Games group, moderation Approved): Image `136471189789046`, md5
  `f96b199184960ebf3dea6b4d92cf6276`, set as the Model's `Icon`.

- 2026-12-24, all four files after the two detail rounds (Risotto Games group, moderation Approved), placed as 184 MeshParts in
  `ServerStorage._WIP_MicrowaveKitchen.MicrowaveKitchen`, not published (place version 372): 90 meshes, 344,224 triangles.

  | File | Asset id | md5 |
  |---|---|---|
  | 01 | `81206342088438` | `4c7facc7ea7580c4c7892ec3acc97aa8` |
  | 02 | `91905552529309` | `f4e00c726b4d34c251f3eb85d22a56c4` |
  | 03 | `79982362048225` | `88fadea8d28e13226ce7f5c6576be00c` |
  | 04 | `122676980325634` | `8320a0be6939788a293089318a931fa9` |

  Set `CollisionFidelity` to Box after the MeshParts are in the DataModel: on a detached Model it is lost without an
  error. Glow colours (`NEON` in `kit.py`), the room's tint (`TINT`) and everything in `glow.luau` are Part properties, so changing one
  needs no upload.

  File 02 is the second upload of that day. The first, `78550286242527`, is no longer used: the cereal box's glue flap hung up to 0.27
  studs off the slanted corner, found in Studio. A new export changes every file's md5, because the painted shade comes out up to
  5 of 255 different (`ToasterTray` 28, on a few corners). The shapes in 01, 03 and 04 are the same, so those stayed as they were.
- 2026-12-23, the first full set, replaced by the row above: 01 `125848208181498`, 02 `90147949000898`, 03 `80185993733287`,
  04 `87983426648977`. Placed in version 346, changed in 350 (the jam jar took the pasta jar's spot) and 355 (glow, no upload).
- 2026-12-23, test of file 03, replaced since: Model `MicrowaveKitchenMapMeshes03`, asset id `89318075964893` (Risotto Games group,
  moderation Approved), 23 meshes, 64,806 triangles, md5 `1863f536a24f3b1f3e28681331b861e0`. Placed from
  `placements.json` as 50 MeshParts in `ServerStorage._WIP_MicrowaveKitchen.Set03_Placed`, place version 340, not
  published. Use the row's position, rotation and size as they are: the GLB is written pre-turned.
