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

## Kit 2 (`kit2.py`, #99 owner playtest fixes)

`kit2.py` imports `kit.py` and builds the log store, woodpile, three hedges, paddling pool, beach ball, splash
puddle and the small yard props as many named pieces per prop, so each piece can be checked before anything is merged.

```
blender -b --factory-startup --python tools/map-meshes/grandmas_backyard/kit2.py -- <out dir> [--render] [name ...]
```

- Writes `kit2_report.json` (pieces, triangles, size, `centre_from_origin`, clip check) and, with `--render`,
  `qa2/<prop>_front.jpg`, `_back.jpg` and for some `_detail.jpg`. A plain run writes no GLB.
- `kit2.py -- <upload dir> --export [--render]` merges each prop in `APPROVED` (the ones the owner accepted as
  pieces) into one mesh and writes `grandmas_backyard_map_meshes_02.glb` and `manifest_02.json`, plus
  `qa02/<prop>_<view>.jpg` with `--render`. Compare `qa02/` with `qa2/` after a merge: on 2026-12-18 no pixel of the
  29 pairs differed by more than 7 of 255. The three hedges (accepted after redo 6) are a separate set: `--export03` writes
  `grandmas_backyard_map_meshes_03.glb`, `manifest_03.json` and `qa03/` from `APPROVED_03`.
- Clip check: a BVH overlap test between every pair listed with `forbid()` (each log against the frame, the roof,
  the tarp and every other log). The last line is `KIT2 ok` or `KIT2 PROBLEMS FOUND` (a clip hit, a prop over
  12,000 triangles, or a colour nearer than 70 to a reserved colour).
- Logs sit in bays between posts, at least 0.05 behind the frame face. Hedges have one mesh per cover box size and
  stay within 0.3 of the cover faces and top.
- Hedges are one bevelled body with big leaves laid on it like roof tiles: closed teardrop lobes, two greens either
  side of a raised fold. Wall leaves are drawn on the four upright faces unrolled into one strip, three rows high,
  so a leaf can run round a corner: within 0.8 of a corner the strip is mapped onto the mitre of the two faces'
  planes and the leaf is cut on the corner line, so it bends round the edge. The short ends have their own smaller
  leaves in the same three rows plus a fill row, and a long-face leaf may bend at most 0.55 onto an end. The crown
  is a row of blunt lumps along each long lip (full width almost to the end, a short round cap), evenly spaced and
  overlapping on two levels, plus two lumps over each end lip; every point then drops by an amount that depends
  only on where it is (45 degrees over the lip, then steeply down the face), so the lumps fold over the lip onto
  the top wall row as a scallop. Lump undersides are mid green and kept only on the overhang. Leaves lie in
  parallel planes and a leaf is kept only if every leaf it overlaps is at least 0.095 away in level, so no two
  leaves cross; `leaf_intersections` in the report must be 0 (bent corner leaves included). Nothing is clamped (a
  leaf that would pass the cover box + 0.3 is drawn smaller or left out). Hedge renders add `_top` (from above at
  45 degrees), `_end` (end-on) and `_eye4`, `_eye15`.
  Leaf greens `LeafL` `#ABDC7B`, `LeafM` `#75BE74`, `LeafS` `#4E995E` are added to the palette in `kit2.py`.
- Bean rows and the rose row (`RunnerBeanRow` 22 long, `BeanTrellis` 18, `ClimbingRoseRow` 12; all 2 thick, 9 tall):
  `leaf_body()` is the hedge body with the core and tile leaves set 0.25 deeper and a short crown overhang, on a
  honey wood kicker with a soil strip. They are built long along z like the hedges, so they are turned 90 degrees
  to sit on their covers (which run along x). In front of the tile leaves every kind of part has its own depth
  zone out from the cover face (stems 0.052; canes, lattice and frame from 0.06; front leaves, pods, blossoms and
  roses 0.185 to 0.295), and front parts that share a zone are kept apart in the face plane (`Front`), so nothing
  cuts anything: `leaf_intersections` (all pieces but the core, kicker and soil) must be 0. Both long faces are
  dressed. Bean leaves are hearts, rose leaflets pointed ovals in fives, a rose is 36 triangles. New colours:
  `Pod`, `PodS`, `Bamboo`, `BambooS`, `BambooD`; frame, blossoms and roses use existing palette entries (the advised bamboo, pod and coral
  colours were under 70 from a reserved colour). Accepted after pass 2: `--export04` writes them as set 04.
  Pass 2: the top is a crown of pointed leaves from the middle line out over each lip (`crown_style='leaves'`)
  plus a standing `fringe()` along every lip in its own depth band (0.062 to 0.142), so the top edge reads as
  leaf tips. Canes are 0.22 wide in `Bamboo` #CFA55F with `BambooS` and `BambooD` ring bands; pods use `Pod`
  #D6E29A with a `PodS` shade side; roses are three stepped round cups round a dark bud; `EndWall` puts front
  leaves on the short ends.

Kit 2 upload 2026-12-18: Model `GrandmasBackyardMapMeshes02`, asset id `135333688756297` (Risotto Games group,
moderation Approved), 13 meshes, 28,458 triangles, from `bonk-deck-uploads/i99-map-meshes/`. Placed in
`04_Dressing.Meshes.Kit2` (22 MeshParts).
- Veg beds and the picnic table (`VegBedCabbage`, `VegBedCarrot`, `VegBedLettuce` on 12 x 3 x 5 covers,
  `PicnicTable` on 8 x 3 x 5): built long along x, so they need no turn. Nothing reaches more than 0.1 outside
  the cover box, because a VegBed_1 corner is only 1.39 from a bot link. Beds: three bevelled planks a side in
  three honey tones, corner posts with caps and square pegs, soil with clods, a seed packet on a stake at a
  back corner with a crop picture made of flat shapes. Crops are leaves only: a cabbage is five open leaves on
  bowl levels (`bowl_leaf`) round seven leaves on nested shells of the head (`ball_leaf`); a lettuce is seven
  scalloped leaves and four upright ones on bowl levels; a carrot is an orange shoulder and five one-sheet
  fronds. Undersides go to `Crop_Backs` as exact mirrors and are left out of `leaf_intersections`, which must
  be 0 for `Crop`. The table has five top planks, two benches, splayed legs with flat feet, a gingham cloth
  bent over both long edges and a tea set. New colours: `BambooM`, `LeafP`, `Carrot`, `CarrotS`, `Blush`,
  `Rose`, `TeaBlue`, `TeaBlueS`.
  Pass 2 (budget 6,000 a bed): 12 cabbages, 14 carrots or 12 lettuces in two staggered rows; cabbages and
  lettuces are stretched across the bed (`PLANT_SC`, 1.76 x 2.16) so six fit along it; carrot tops are six
  fronds of blunt leaflets; the packet is a 1.1 x 1.4 card over the back corner post; each plank row is one
  tone with a dark `Shadow` board behind the 0.05 gaps. One more colour, `LeafW`.
  Accepted after pass 2: `--export05` writes the three beds and the table as set 05.

Hedge upload 2026-12-18: Model `GrandmasBackyardMapMeshes03`, asset id `95763381437290` (Risotto Games group,
moderation Approved), 3 meshes, 12,924 triangles. Placed in `04_Dressing.Meshes.Kit2.Hedges` as four MeshParts
(`Hedge_CourtW_Leaves` 4x22, `Hedge_CourtE_Leaves` 3x23, `Hedge_SW_Leaves` and `Hedge_SE_Leaves` 3x16) at the cover
boxes' CFrames, bottoms on the ground; CourtE and SW are turned 180 degrees. The four hedge cover boxes are
Transparency 1 (size, CFrame, collision, tags unchanged). The first kit's four hedge meshes are kept in
`ServerStorage.I99Kit2Backup.Meshes_Hedges_Kit1`. Saved as place version 246, not published.

Bean row upload 2026-12-18: Model `GrandmasBackyardMapMeshes04`, asset id `77703851740137` (Risotto Games group,
moderation Approved), from `grandmas_backyard_map_meshes_04.glb` (1,329,860 bytes, md5
e0a571e65068bc3b77e5328bce63af32, 13,233 triangles). Mesh ids: RunnerBeanRow `83355650063889`, BeanTrellis
`111415488907081`, ClimbingRoseRow `140367222593501`. Placed in `04_Dressing.Meshes.Kit2.BeanRows` as
`BeanRow_S_Leaves` (runner beans), `BeanTrellis_W_Leaves` and `BeanRow_N_Leaves` (roses), each at its cover box,
turned 90 degrees, bottom on the ground; the three cover boxes are hidden (Transparency 1) and the old
`Veg.BeanRow_S`, `Veg.BeanRow_N` and `Veg.BeanTrellis_W` folders sit in `ServerStorage.I99Kit2Backup` as `Veg_<name>`.
Two MeshParts are resized in Studio to keep 1.2 studs from bot links: `BeanRow_S_Leaves` to 2.34 x 9.285 x 22.04
(link 27-74 passes its south-west corner) and `BeanRow_N_Leaves` to 2.50 thick (link 26-79 along its north face).
Saved as place version 248, not published.

Veg bed upload 2026-12-18: Model `GrandmasBackyardMapMeshes05`, asset id `89734214200370` (Risotto Games group,
moderation Approved), from `grandmas_backyard_map_meshes_05.glb` (1,752,820 bytes, md5
2838b18a3ec6cf874ded5a87f7a5a0b0, 17,722 triangles). Mesh ids: VegBedCabbage `117537325757047`, VegBedCarrot
`129514825311050`, VegBedLettuce `113866732333649`, PicnicTable `131593511120973`. Placed in
`04_Dressing.Meshes.Kit2.VegBeds` as `VegBed_1_Cabbage`, `VegBed_2_Carrot`, `VegBed_3_Lettuce` (each turned 180
degrees, so the seed packet stands at the west end, away from the middle of the yard) and `PicnicTable_Mesh`
(no turn), at their cover boxes' x and z with the bottom on the ground, full size. The old `Veg.VegBed_1/2/3` and
`Veg.PicnicTable` folders (as `Veg_<name>`) and the 15 kit 1 cabbages (as `Meshes_Veg_Cabbage`) sit in
`ServerStorage.I99Kit2Backup`; `Meshes.Veg` is left empty. Saved as place version 252, not published.

Detail pass, set 06 (2026-12-18): `--export06` writes eight meshes
(`APPROVED_06`), 13,286 triangles. `WallPlanter` 770, `HungSpade` 612, `HungRake` 616 and `ClimbingVine` 996 are wall
props (the fence face is the mesh +Z side, nothing but the planter stands more than 0.35 proud); `Gnome` 1,850 on a
1.8 wide plinth; `PatioTableTop` 2,440 (gingham cloth, plate, biscuits, a short tin; built as placed, top y 3.40);
`BlossomTrunk` 3,234 (built in map coordinates: it rises from a soil bed inside the tree bench opening, and every
branch tip is at least 0.6 inside the kit 1 canopy on every side, tested against the real canopy shells);
`PicnicTableTea` 2,768 (the set 05 picnic table with the detailed tea set from `bench_tea_set` on the gingham, top
y 3.30; it replaces the set 05 PicnicTable, and the tree bench gets no tea set).
Sets 02 to 05 still export byte-identical GLBs. Helpers added for this set: `loft`, `lathe2`, `sweep`, `sheet`,
`LeafSet` (a leaf is kept only when it touches no earlier leaf), `FenceFace`, `fence_stage`, `canopy_clear` and the
`stage` render hook (shows a prop on its fence or under the canopy in the QA renders only).

Detail upload 2026-12-18: Model `GrandmasBackyardMapMeshes06`, asset id `115140493350610` (Risotto Games group,
moderation Approved), from `grandmas_backyard_map_meshes_06.glb` (1,222,512 bytes, md5
2e14c53d52cc6689555b863343de11be, 13,286 triangles). Mesh ids: WallPlanter `117380213208695`, HungSpade
`122295680798932`, HungRake `82312829672551`, ClimbingVine `123451871878205`, Gnome `85744442456212`,
PatioTableTop `105336112645407`, BlossomTrunk `126682806729804`, PicnicTableTea `137998923810593`. Placed in
`04_Dressing.Meshes.Kit2.Detail` (25 MeshParts): `WallPlanter_1..6`, `HungSpade_1..3`, `HungRake_1..2` and
`ClimbingVine_1..8`, each at its old copy's spot with its back 0.05 off the fence or house wall face (the mesh
-Z looks out of the wall); planters keep the old bottom height, tools hang from the old top height, vines are
scaled evenly to the old height (0.90 to 1.19) and the two tall house wall vines are two stacked copies
(`_Lower`, `_Upper`). `Gnome` at (10.0, -0.3), 1.26 from link 4-70. `PatioTableTop` at (21, -39) under the
parasol pole, `BlossomTrunk` at the map origin under the kit 1 canopy, `PicnicTableTea` at (-36, 24.5). The 19
`FenceDecor` items, `Focal.Gnome`, 14 `Patio.Table` cloth and crockery parts, the kit 1 `Tree.Trunk`, the set 05
`PicnicTable_Mesh` and the kit 1 `Story.TeaSet` sit in `ServerStorage.I99Kit2Backup` with `I99OrigParent`.
Saved as place version 254, not published.

Set 07 (detail pass 2): `--export07` merges `ShedSpade` (504 triangles), `ShedFork` (492),
`ShedWateringCan` (702), `Wheelbarrow` (2,057), `BirdBath` (1,540), `LaundryBasket` (1,960) and `PottingBench` (2,718),
9,973 in all. The spade and the fork are modelled upright with their backs to +Z, so each is leant on the shed at its
own angle when placed. The wheelbarrow has its wheel at the -X end and tops out at 3.37; the potting bench has its back
rail on the +Z side (turn it half round where the back board faces -Z) and tops out at 3.35. The bird bath bowl is 2.9
across, not the 3.3 of the design guide, because a bot link passes 2.88 from its centre and a hedge stands to the east.
Colours near HUD yellow or Danger in the guide were swapped for kit colours (Bamboo, HoneyL, HoneyM, Terra, TerraL).

Detail 2 upload 2026-12-18: set 07 is Model `GrandmasBackyardMapMeshes07`, asset id `101352697391954`, group 237084865,
moderation Approved (GLB md5 `8aab3cc419637793cc7c095b0d122ee9`). Mesh ids: ShedSpade `120420544665796`, ShedFork `99138647840764`, ShedWateringCan `139269820609649`, Wheelbarrow `109514244853481`, BirdBath `82026829366024`, LaundryBasket `104711750733905`, PottingBench `101754580469676`.
Placed 2026-12-18 in `04_Dressing.Meshes.Kit2.Detail2` (place version 257, saved, not published): ShedSpade and
ShedFork lean on the shed's blue north wall (spade tip (62.0, -8.71) pitched 7 degrees, fork tip (63.75, -8.86)
pitched 9 degrees, between the plank seams), ShedWateringCan at (59.6, -10.6) turned 25 degrees, Wheelbarrow on its
cover box at (43, -18) with the wheel at -X, BirdBath at (15.2, -5.5), LaundryBasket at (2.85, 20.8) turned -20
degrees with the cloth and peg pocket facing the lawn, PottingBench at (48, 18) turned 180 degrees so the back rail
is on the z 16.25 side. The replaced Parts and meshes (the Edges spade and fork Parts, ShedTools WateringCan2, the
ShedYard Wheelbarrow and PottingBench, Focal BirdBath, Laundry Basket) are in `ServerStorage.I99Kit2Backup` with
`I99OrigParent`. Nearest bot link by box: BirdBath 1.30, LaundryBasket 1.27, Wheelbarrow 2.28, PottingBench 2.32,
the shed tools 4.99 or more. Low cover tops: Wheelbarrow 3.35, PottingBench 3.35.

Set 08 (2026-12-18, uploaded and placed): `--export08` writes two meshes to
`grandmas_backyard_map_meshes_08.glb` (md5 `b7e8f3f902cd976bdb7a5fc3c20cd4aa`, 6,168 triangles): Shed 3,464 and
WishingWell 2,704 (steep roof, ridge top at 13.0, four shingle courses a slope, diamond vent in the south gable). Both are built in map axes around their cover box (pivot = the box's bottom centre: shed
(56, 0, 0), well (-1, 0, 26)), so they are placed without rotation and cover every visible box face once the cover
box goes invisible. The door lamp and well lantern glows stay map parts; only their housings are modelled. Wall boards
are cut out behind doors and windows, so no two parallel faces in different colours are closer than 0.035.
Uploaded as Model `GrandmasBackyardMapMeshes08`, asset id 125828566309855, group 237084865. Revision 2 widens the
well siding 0.07 into each corner post (a slit showed beside the post chamfer in Studio); the shed bytes are the same
in every revision. Revision 3 trims the well plinth and curb lips from 0.25 to 0.10 (footprint 8.2 x 6.2) to clear bot
link 82-88. Mesh ids: Shed 132562792062219, WishingWell 79067131765597. Placed in
`04_Dressing.Meshes.Kit2.Detail3` at centres (55.255, 7.225, 0.213) and (-0.925, 6.5, 26.315). The block shed (96
parts) and block well (50 parts) are in `ServerStorage.I99Kit2Backup` with `I99OrigParent`; the lamp glow, perch
lantern, rake and well lantern glow stay as map parts. `02_Cover.Shed` and `02_Cover.WishingWell` are invisible and
otherwise unchanged. The set 07 spade and fork moved 0.148 and 0.152 north to rest on the new board face at z -8.10,
and the rake moved 0.15 west. Saved as place version 263. Link distances by mesh vertices: Shed 3.23 below y 7;
WishingWell plinth and curb 1.25 and post foot collars 1.22 from link 82-88 (cover box 1.39). The well roof eave at
y 9.5 overhangs that link to 0.14 in plan, above the 7 stud band.

Set 09 (2026-12-18, uploaded and placed): `--export09` writes four meshes to
`grandmas_backyard_map_meshes_09.glb` (md5 `0869ba2366ac978dfa39a6536911b77d`, 5,024 triangles): SwingSeat 2,240,
BinStore 916, PatioBench 708 and TreeBench 1,160. Each is built in map axes around its cover box with the pivot at
the box's bottom centre: SwingSeat (-30, 0, -23), BinStore (36, 0, -26.5), PatioBench (40, 0, -42.5), TreeBench
(0, 0, 0). `s9_check` prints, per prop, how far the mesh stands proud of every visible cover box face, any pair of
same-facing faces in different colours closer than 0.03, and the bounds (whole, and per height band for the swing).
Uploaded as Model `GrandmasBackyardMapMeshes09`, asset id 138947100661628, group 237084865, moderation Approved. Mesh
ids: SwingSeat 81708687737058, BinStore 99921917260853, PatioBench 91158950021938, TreeBench 116031922976260. Placed
in `04_Dressing.Meshes.Kit2.Detail4` without rotation at centres (-30, 4.747, -23.375), (36, 4.74, -26.45),
(40, 1.72, -42.475) and (0, 1.575, 0). The 65 replaced parts (`Veg.SwingSeat` 22, `ShedYard.BinStore` 16,
`Patio.Bench` 8, `TreeCourt.Bench` 19) are in `ServerStorage.I99Kit2Backup` with `I99OrigParent` (300 items now).
`02_Cover.SwingSeat`, `BinStore`, `PatioBench` and `TreeBench_Ring` are invisible and otherwise unchanged. Three kept
props were moved off the new meshes (old position in the `I99Set09Moved` attribute): the flower pot at the swing's
west front corner went to (-26.4, -27.7), beside its east end, unrotated (a bot link runs along the swing's front and
west side, so that is the one clear spot, 1.32 from the link); the flower pot by the patio bench went 0.65 west to
x 34.25; the knitting basket went 0.2 east to x 45.1. Link distances by mesh bounds below y 7 (a lower bound for the
vertices): SwingSeat 1.40, BinStore 1.32, PatioBench 2.70, TreeBench 1.22; the swing canopy above y 8 overhangs a
link to 0.90 in plan. Saved as place version 267.

Set 10 (2026-12-18, uploaded and placed): `--export10` writes one mesh to
`grandmas_backyard_map_meshes_10.glb` (md5 `bf874d1866894973b93638b35d3091a7`, 394,520 bytes, 5,076 triangles):
BBQ, the brick BBQ fireplace (GLB node `GrandmasBackyardBBQ`, size 9.14 x 14.95 x 5.4). It is built in map axes
around the cover box `02_Cover.BrickBBQ` with the pivot at the box's bottom centre (9, 0, -30), so it is placed
without rotation. The bricks are raised faces with cut edges (10 triangles each, corner bricks mitred round the
corner) on one closed mortar shell 0.04 proud of the box, so no joint shows the box. `s10_check` prints the
triangle count (also per piece), the bounds, for each visible box face the first outward surface from inside (shell)
and the surface seen from outside (outer) with any open sample spot, same-facing faces of different colours closer
than 0.02, the nearest reserved colour, and for every vertex below y 7 the plan distance to the seven bot links
round the BBQ with the minimum and the worst vertex in map coordinates. Results: 0 open spots of 7,185 samples, shell
0.04 on every face, outer up to 1.1 on the front (the firebox breast, mantel and keystone) and 0.83 on the west end
(hook and tongs); no coplanar pairs; nearest reserved colour 74.2 (D47B61 from Danger); link minimum 1.259 from link
45-76 at the back east plinth corner (13.02, 0.42, -32.16). The plinth, belt and the back east quoins have a 0.14 cut
corner there, and the mantel shelf has 0.10 cut front corners, to keep 1.25 from links 45-76 and 7-41.
Uploaded as Model `GrandmasBackyardMapMeshes10`, asset id 132950444354235, group 237084865, moderation Approved
(mesh id 74125352255406). Placed as `04_Dressing.Meshes.Kit2.Detail5.BBQ`, without rotation, centre
(8.731, 7.475, -29.6) (the manifest's centre_from_origin added to the pivot). The 74 old parts of `Patio.BBQ`, the
old hearth pad included, are in `ServerStorage.I99Kit2Backup` with `I99OrigParent` (374 items now).
`02_Cover.BrickBBQ` is invisible and otherwise unchanged. No kept prop overlaps the new mesh. Saved as place
version 270.

Set 11 (2026-12-19, uploaded and placed): `--export11` writes eleven module meshes to
`grandmas_backyard_map_meshes_11.glb` (md5 `f56fc39aeabc6263b9639b2ef8e40e10`, 473,716 bytes, 5,287 triangles):
FenceBayA 366, FenceBayB 366 (A mirrored in x), FenceBayC 344 (no knot, other boards darker), FencePost 98,
FenceCornerPost 86, HouseSiding 544 (two drainpipes included), HouseWindow 654, WindowFlowerBoxA, B and C 780 each,
BackDoor 489 (lamp housing included). These are skins on the gameplay shell, built in local axes: x along the wall,
y up, +z out of the wall toward the garden, wall face z = 0. Each GLB node is the module name with no prefix and its
origin is the local pivot: on the wall face at ground level, at the module middle in x. FenceCornerPost has its pivot
at the inner corner, with the wall faces x = 0 and z = 0. HouseSiding sits at map (0, 0, -50) and BackDoor at map
(-3, 0, -50); HouseWindow goes at map x -54, -38, -20, 14, 34 and 54, and the boxes A, B and C under the windows at
-54, -20 and 54, all at z -50 with no rotation. The fence modules are placed with rotation and an x scale of 0.97 to
1.0. `manifest_11.json` adds per module the local pivot, the local bounds and the check results, and an `assembly`
block. `s11_check` prints per module the triangles, the local bounds, the deepest z below and above y 7 against the
limits (1.7; above y 7 the hood 3.1 and the lamp housing 1.8), any geometry behind the wall face (z < -0.02) with the
allowed post caps listed apart, same-facing faces of different colours closer than 0.02, and the nearest reserved
colour. It also prints the board x range for the bays and the B8906F distances, the drainpipe x ranges and shoe
front for the siding, the window x range, the box z max, head heights and leaf counts, and for BackDoor the gap from
the lamp housing to the kept glow block and the east hood bracket to housing distance. The whole wall and the fence
runs are then put together (also squeezed to 0.97) and checked for overlaps and for close faces across modules.
Results: all eleven pass; FencePost and FenceCornerPost reach back to z -1.0 with the band and cap only (allowed);
deepest below y 7 is 1.628 (box C leaves); hood 3.07 and lamp housing 1.8 above y 7; no coplanar pairs in any module
or across modules; nearest reserved colour 86.1 (the leaf green from the curse green); lamp gap 0.05 with no housing
face in the glow block; east bracket 0.82 from the housing; window x -7.85..7.85; drainpipes x -63.095..-62.305 and
45.305..46.095, shoe front z 1.454; clip check 0 hits. Renders of the modules placed together are in `qa11/`.
Refined (2026-12-19): fuller flower boxes and a chunkier porch hood; the other seven meshes export the same data.
GLB md5 `cdb7e88b7029f69d6b15f7419881082f`, 690,480 bytes, 7,448 triangles: WindowFlowerBoxA and B 1,440, C 1,497
(15 cupped flowers in two staggered rows, 32 bed leaves, 10 lower leaves, three or four trailing stems with four or
five leaves to y 3.6..3.9, a 0.30 deep lip and a scalloped board under the box), BackDoor 613 (0.40 slab, three
courses of slate tiles stepped 0.075, 0.55 deep fascia, frieze beam, curved brackets 0.48 wide and 2.6 tall with
braces). The box check now tests the flower head centres against y 6.0..7.25 and prints the petal extent.
Hood rework (2026-12-19): only BackDoor changed (the other ten meshes export the same data). GLB md5
`89f9262a456abafc92aca41dfdb482c0`, 700,920 bytes, 7,580 triangles; BackDoor 745. The hood is now a 40 degree
lean-to from y 14.70 at the wall to 12.15 at the fascia (top of the tiles 15.07, front 3.08): three courses of slate
tiles with 0.11 lips in #6F7DAA and 0.05 to 0.10 overhangs, seams staggered, cream rake boards at both ends, a 0.65
fascia with a #ECE8DF drip, a header beam over the casing, and cream brackets (x 3.65..4.15 each side, 0.55 deep)
hanging to y 9.55 with a curved knee and a brace up to the fascia. East bracket to lamp housing 0.394.
Uploaded as Model `GrandmasBackyard Kit2 Set11`, asset id 113874089403602, group 237084865, moderation Approved.
Placed in `04_Dressing.Meshes.Kit2.Detail6`: `Fence` holds 40 bays, 37 posts and 4 corner posts (south run at z 50
rotated 180, west run at x -65 rotated 90, east run at x 65 rotated -90; corner posts at the four inner corners).
Posts are spaced evenly between the corner posts (pitch 8.031 on the south run, 8.208 on the side runs) and each bay
is scaled along x to fill the gap between post faces (0.961 to 0.994). Bay variants follow a seeded irregular order
(seed 1119, no variant twice in a row). `House` holds the siding at (0, 0, -50), six windows, three boxes and the
door, all without rotation. Each part's CFrame is the pivot, then the rotation, then the manifest's
centre_from_origin (x scaled with the bay). The 175 old fence parts, the six old window models and 25 old house
and door parts are in `ServerStorage.I99Kit2Backup` with `I99OrigParent` (580 items now); the lamp glow parts and
the mat stay. 21 vines, hung tools and wall planters moved toward the garden (0.15 on the fence for vines, 0.2 for
tools and planters, 0.12 for the house vines) and carry `I99Set11Moved`. Saved as place version 274.

Set 12 (2026-12-19, uploaded and placed; one refine round on the trellis and the canopy): `--export12`
writes four meshes to `grandmas_backyard_map_meshes_12.glb` (md5 `819e908cb1d1aecfb407478ba632fa44`, 2,333,740
bytes, 26,366 triangles): LaundryS 5,790 (cap 6,000), LaundryE 4,844 (cap 5,000), RoseTrellis 8,574 (cap 10,000)
and CanopyBlossoms 7,158 (cap 12,000). All four are built in map axes and placed without rotation, white part
colour. The laundry lines and the trellis have their pivot at their cover box's bottom centre: LaundryS (10.25, 0,
24), LaundryE (16.25, 0, 9), RoseTrellis (-10, 0, -23.5). CanopyBlossoms is an add-on for the kit 1 canopy (not
changed) with its pivot at the map origin. `manifest_12.json` adds per mesh the map pivot, centre_from_origin, local
and map bounds, the build notes and the check results. The refine round left both laundry meshes byte-identical.
Laundry: posts, feet, cross arms and caps keep today's sizes. A 0.12 dark line sags from 10.3 at the arms to 9.45
(underside 9.39). Each sheet hangs folded over the line: a front cloth on +x and a back cloth on -x, joined by a
rounded roll. The top edge droops 0.12 to 0.22 between pegs, the hem waves between y 0.35 and 0.6, and soft folds
(3 to 5 per sheet) are deepest at the hem. Neighbouring sheets overlap 0.1 with a 0.03 step. The outermost sheets
close the box ends with a side panel 0.03 outside the box. There are two wooden pegs per sheet. South line,
north to south: gingham, cream with two sky stripes, pink #F4B6C8, sky blue with a cream hem band. East line:
gingham, striped, pink. The LaundryS north foot has a 0.3 cut corner.
Trellis: today's posts, caps, cap rail, bottom rail and kick board, all cream (the kick board is no longer dark
green). The south post has a 0.24 cut south-west corner. Each face has a sage core board 0.05 behind the face, and
the two faces carry 519 pointed leaf tiles in three levels (0.05, 0.12, 0.19 out, each tile on a different level from its six
neighbours), in #5E8E5B, #76A872, #8FBF8A and the bean row highlight greens. In front of the leaves are diagonal
cream slats (diamond pitch 2.9 as today, 0.25 to 0.33 out) inside a cream batten. Each face has 8 open roses 2.0 to
2.6 across, scattered over the whole face and some over the slats: a backing disc, a cupped outer ring of 6
petals, two inner rings of 5 and 4 petals and a tight centre, in the #E37BA0 family, closed at the back by a green
cone. The east face also has 5 buds and the west face 4 (about 0.9 across: the two inner rings and the centre). Each
rose gets 2 or 3 leaves and each bud 2, where they fit between the flowers. Every rose and bud below y 7 is tested against the link rule before it is
placed; a rose that fails is turned into a bud (none needed it in this layout). Over the cap rail sit 6 irregular
clumps of 8 to 11 leaves (54 leaves). Each leaf is bent once: from the rail top it rises at 30 to 70 degrees from
vertical, then the tip droops down past the rail edge. Sizes are mixed (1.0 to 1.9 long), and every leaf stays
above the rail top and at most 0.59 over it. Each end post carries 4 small drooping leaves under its cap.
Canopy: the kit 1 canopy, rebuilt from `kit.py`, matches the placed MeshPart exactly: size 41.965 x 27.454 x 39.53,
bounds centre (-0.017, 30.527, 2.735). On it sit 40 clusters: 27 in a ring along the lower rim band of the balls
(the band seen from the ground, walked round each ball so neighbours nearly touch), 4 on the flat undersides and 9
on upper faces. Each cluster is about 6 to 9 studs wide: 4 to 6 five-petal faceted blossoms (#F7B8CF, #EC8FB2,
#D96A97 with a hex cream centre), a lifted middle one 3.0 to 3.6 across with the others 2.4 to 3.0 across tucked
under its edge, plus 3 leaf tufts 1.6 to 2.1 long coming out between them (183 blossoms and 95 tufts in all). Every
part is sunk 0.05 and faces out along the surface. Parts never reach into a neighbouring ball or overlap another
cluster. Each part stays 0.6 clear of the lanterns, and cluster centres stay 3.0 away, which leaves a gap round
every lantern in the rim band.
`s12_check` prints the triangles against the cap and the bounds. For each visible box face it takes rays from
outside on a 0.25 grid, skipping faces turned away; a spot is open if the first face is more than 0.3 inside or
missing. On the laundry the side faces are sampled from y 0.6 up, and the band under the hem is reported apart
(the spec leaves it empty). It also prints same-facing faces of different colours closer than 0.02, the nearest
reserved colour and the link clearance below y 7. For the canopy it adds the cluster and part counts, the height
over the canopy surface (at most 1.2) and the clearance from the lantern boxes, glow balls and twigs.
Results, all four OK:
- Open spots: LaundryS 0 of 7,512, LaundryE 0 of 5,736, RoseTrellis 0 of 6,656. The laundry under-hem band is open
  as built: 170 of 192 per long face on S, 123 of 144 on E, 0 on the end panels.
- Proud: laundry sides 0.035 to 0.216, ends 0.03, top 0.246 to 1.92 (pegs, posts, arms); trellis sides -0.05 (core
  board through the lattice) to 0.82 (roses, all passing the link rule), ends -0.05 (post ends), top 0.4 to 1.0.
- Coplanar pairs: none.
- Nearest reserved colour: 87.3 on the laundry (WoodL from HUD yellow), 71.4 on the trellis and canopy (LeafM from
  curse green).
- Link minimum: LaundryS 1.2881 (link 5-75 at (9.465, 2.05, 11.97)), LaundryE 1.3031 (70-85 at (16.95, 0.0,
  -0.25)), RoseTrellis 1.2806 (3-79 at (-11.25, 0.0, -14.29)).
- Canopy: 40 clusters, height over the surface -0.05 to 1.079, lantern boxes 0.685, glow balls 0.716, twigs 1.142,
  lowest point y 16.56.
`--export10` and `--export11` still write byte-identical GLBs (`bf874d1866894973b93638b35d3091a7`,
`89f9262a456abafc92aca41dfdb482c0`). The renders are in `qa12/`, including the canopy with the lanterns from spawn 1
(wide and tight), from under the canopy, and a close view of the trellis top rail.

Set 12 placement (2026-12-19, place version 280): uploaded through Open Cloud as one Model asset
(`120461475351204`, Risotto Games group, moderation Approved). Mesh ids: LaundryS `111555071726160`, LaundryE
`108088582162863`, RoseTrellis `102880478436975`, CanopyBlossoms `99444934743253`. The four MeshParts sit in
`04_Dressing.Meshes.Kit2.Detail7`, each with its CFrame at pivot plus centre_from_origin and no rotation (the
inserted asset's own positions are ignored), anchored, no collide, query or touch, CastShadow on, SmoothPlastic,
white, CollisionFidelity Box. The replaced parts went to `ServerStorage.I99Kit2Backup` as four folders
(`Set12_LaundryLine_S`, `Set12_LaundryLine_E`, `Set12_RoseTrellis`, `Set12_Roses`) plus the kit 1 quilt and bloomers
meshes that hung on the south line (`Set12_MeshesLaundry`); each carries `I99OrigParent`. The cover boxes
`LaundryLine_S`, `LaundryLine_E` and `RoseTrellis_N` are now `Transparency` 1 (their old value is in
`I99OrigTransparency`); size, position and collision are unchanged.

Set 13 (2026-12-19, uploaded and placed): the backdrop outside the fence. `kit2_set13.py` loads kit2.py
(which it does not change) and `--export13` writes 17 meshes to `grandmas_backyard_map_meshes_13.glb` (md5
`fc04794d4b80703f2153cb79008480ac`, 2,160,352 bytes, 23,875 triangles) with `manifest_13.json` (map pivot,
centre_from_origin, local and map bounds, notes and check results per mesh). All meshes are built in map axes and
placed without rotation, white part colour, SmoothPlastic, flat vertex colours.
Houses (cap 3,500): House1 2,239, House2 2,017, House3 2,313, House4 1,817, House5 2,331, House6 2,395, House7 2,275,
pivot at the old body centre on the ground: (-108, 0, -18), (-112, 0, 44), (106, 0, -34), (112, 0, 36), (-42, 0, 98),
(22, 0, 104), (80, 0, 96). Footprint, wall height and ridge direction are today's; the ridge sits 0.02 above the old
one and the eaves overhang 1.08. The yard side is the front. Each house has a stone plinth, lapped siding as 0.85
courses with a darker lip (lighter courses in the gables), a frieze board, L-shaped corner boards, a shingle-course
slate-blue roof with soffit, fascia, rake boards and a ridge cap, a brick chimney with a band, a cap and two pots, a
front door with four raised panels and a glass light under a small gabled porch on two posts with a landing and a
step, and windows with casings, muntins, sills and heads (lavender louvred shutters on the front). Walls keep their
colour family: lilac (House1, House6) and blue (House4) with cream trim, cream (House3, House5) with slate trim,
stone (House2, House7) with white trim.
Trees (cap 1,500): Tree1 580, Tree2 568, Tree3 575, Tree4 566, Tree5 574, Tree6 568, Tree7 573, pivot at the trunk on
the ground. A short trunk with five root flares forks into three branches under four or five faceted lobes
(icosphere, squashed and jittered, faces inside other lobes removed), two greens per tree with lighter tops. Bounds
stay within 1.073 of today's.
Treeline (cap 6,000): TreelineS 1,627 (pivot (0, 0, 152)), TreelineW 1,422 ((-163, 0, 10)), TreelineE 1,435 ((163, 0,
10)). Each of the 34 TreelineCrown balls becomes one faceted lobe of the same colour (size within 5.6 percent,
centre within 1.9 percent of the diameter) plus one or two smaller lobes in the other green; the three treeline
blocks stay as they are. No treeline vertex is below y 7.
Checks: no same-facing faces of different colours closer than 0.02 (0 pairs in every mesh), no flat face near the
ground tops, no floating parts, nearest reserved colour 72.0 (the chimney band TerraS from #FF5532), 93.5 for the
trees (Wood from #FFDC5A) and 117.6 for the treelines. `--export12` still writes md5
`819e908cb1d1aecfb407478ba632fa44`. Compare sheets: `bonk-deck-i99-kit2-compare-set13-houses.jpg` and
`bonk-deck-i99-kit2-compare-set13-trees.jpg` in the vault's `Assets/refs/bonk-deck/`.

Set 14 (2026-12-19, uploaded and placed): the garden props inside the fence. `kit2_set14.py` loads kit2.py
(which it does not change) and `--export14` writes 13 meshes to `grandmas_backyard_map_meshes_14.glb` (md5
`75cd21804a25f141a318afb385f76604`, 846,564 bytes, 10,010 triangles) with `manifest_14.json` (pivot,
centre_from_origin, bounds, notes, check results per mesh, and a placement block). White part colour, SmoothPlastic,
flat vertex colours; only LanternGlowCore is Neon.
Patio screens (cap 4,000): ScreenW 1,242 and ScreenE 1,242, map axes, pivot (-30, 0, -41) and (30, 0, -41). Today's
three posts, chamfered, with foot collars, a band and a cap with a low hip top, a chamfered top rail, a dark kick
board and, between the posts, 8 vertical planks a bay on each face (0.906 wide, 0.05 recessed gaps over a dark core)
in the two fence tones. Bounds within 0.07 of today's. Cover boxes `PatioScreen_W` and `_E`: 0 open spots, sides
proud 0.06 to 0.29. Link minimum 1.447 (ScreenW, link 29-69) and 1.689 (ScreenE, link 11-73).
Tree lanterns: LanternBody 1,142 (cap 1,200), a round ribbed paper body (10 sides, 8 raised peach ribs, cream paper
bands that stop 0.06 short of each rib so the core shows as a glow line), dark wood cap and base, an eye ring and an S
hook whose top bend wraps the twig tip; LanternGlowCore 136 (cap 300), Neon #D8A050, 0.07 inside the paper. Both
use local axes with the pivot at the hook point (today's lantern top, the twig tip) and +x along the twig, one
CFrame per lantern (listed in the manifest); they replace the kit 1 Lantern and its LanternGlow ball. Size 2.29 x
4.70 x 2.18 (today 2.3 x 4.56 x 2.19). Body to canopy at least 0.343, to CanopyBlossoms at least 0.995, no crossings.
Flowers (cap 900): FlowerPink 840, FlowerDaisy 840, FlowerLavender 786 replace FlowersBerry, FlowersDaisy and
FlowersLavender in all 48 places (Flowers, Edges, Tufts) with each instance's CFrame and Size kept. Native size
1.880 x 1.533 x 2.007, the same as kit 1, pivot at the bounds centre. Three five-petal cupped heads (pink #F08CB4
family, daisy #FFF7EC, butter centres) or three lavender spikes of faceted buds, thin stems and a keeled leaf
rosette. Four leaf tips end on kit 1's outermost points and the rest stays 0.02 inside kit 1's plan hull, so no
placed instance comes closer to a bot link than today (link minimum 1.465, 1.554 and 1.520 against 1.441, 1.554 and
1.514 today).
Paths (cap 2,500): Path_P1 788, Path_P2 886, Path_P3a 350, Path_P3b 246, Path_P4 1,116, Path_P6 396, map axes, pivot
(0, 0, 0). A Hermite line through the old slab centres carries a continuous kerb ribbon 4.6 wide (top 0.115,
chamfered, walls to 0.075) and one slab per old slab (4 wide, 3.5 on P4's tail, top 0.155, chamfered, walls to 0.075),
cut square to the line with 0.1 joints. Starts keep today's position. Court ends: P1 and P4 overlap the court kerbs
as today (3.47 and 0.85 square studs); P6 moves 0.18 to overlap 0.21; P2 (gap 0.328 today) moves 0.43 and P3b (gap
0.389 today, its middle 0.98 short) moves 1.13, past the 0.2 limit, so their ends reach the court. TreeCourt stays.
Checks: 0 same-facing pairs closer than 0.02 in every mesh, no flat face near the ground tops (paths only at their
own 0.115 and 0.155), nearest reserved colour 72.3 (the glow core from #FFDC5A). `--export12` still writes md5
`819e908cb1d1aecfb407478ba632fa44`. Compare sheets: `bonk-deck-i99-kit2-compare-set14-screens.jpg`, `-lanterns.jpg`,
`-flowers.jpg` and `-paths.jpg` in the vault's `Assets/refs/bonk-deck/`.

Sets 13 and 14 placement (2026-12-19, place versions 285 and 286): each set uploaded through Open Cloud as one Model
asset (set 13 `90455483081706`, set 14 `86891944258323`, Risotto Games group, moderation Approved). Every MeshPart is
anchored, no collide, query or touch, SmoothPlastic, white, CollisionFidelity Box (set after parenting), tags removed;
CastShadow on except the paths and the glow cores.
Set 13 sits in `04_Dressing.Meshes.Kit2.Detail8` (17 meshes plus `TreelineN`), each at pivot plus centre_from_origin
with no rotation. `TreelineN` is a second copy of the TreelineS mesh turned 180 degrees about Y at
(1.859, 24.54, -147.23), so the row behind the house matches the other three; it replaces the 13 `NorthCrown` balls
in `Outside.Hills`. The `FarCrown` balls on the far hills stay. Mesh ids: House1 `101078395064736`, House2
`109732214635996`, House3 `131255238995111`, House4 `109619707503051`, House5 `102283462297938`, House6
`117084759931929`, House7 `74255775071072`, Tree1 `80124994964207`, Tree2 `126461693047905`, Tree3 `115130366497215`,
Tree4 `112706240557972`, Tree5 `105074279487249`, Tree6 `130896385332662`, Tree7 `123371093684825`, TreelineS
`84522949429915`, TreelineW `112230333178114`, TreelineE `123771474985146`.
Set 14 sits in `Detail9`: ScreenW and ScreenE at (-30, 4.95, -41) and (30, 4.95, -41); the six paths at their
centre_from_origin; `Detail9.Lanterns` holds LanternBody_1..10 and LanternGlowCore_1..10 at each manifest CFrame
times (0, -2.039, 0) and (0, -2.92, 0). The shed roof perch lantern uses the same pair, standing on
`PerchLanternBase` (hook point at the base top plus 4.389). The 48 flowers are swapped in place (same parent, name,
CFrame and Size). Mesh ids: ScreenW `139961574965184`, ScreenE `85477568596443`, LanternBody `119848612396720`,
LanternGlowCore `121674093029679`, FlowerPink `92940572900862`, FlowerDaisy `126150744638914`, FlowerLavender
`70971278623881`, Path_P1 `93655509378656`, Path_P2 `70635044139580`, Path_P3a `111251995853562`, Path_P3b
`101297262460865`, Path_P4 `91863472988148`, Path_P6 `123387907109819`.
Backups in `ServerStorage.I99Kit2Backup` (each with `I99OrigParent`): `Set13_House_1..7`, `Set13_Tree_1..7`,
`Set13_TreelineCrowns` (34 balls), `Set13_NorthCrowns` (13), `Set14_Screen_W`, `Set14_Screen_E`, `Set14_Path_P1..P6`
(the MainPaths slab and kerb folders), `Set14_Lanterns`, `Set14_LanternGlows`, `Set14_PerchLantern`,
`Set14_PerchLanternGlow` and `Set14_Flowers` (48 kit 1 clumps). Checks after placement: tags, cover hash 6558.25,
0 of 1,500 spawn pairs open, 88 nodes and 191 links with 0 one-way and 0 blocked, 0 problems.

Set 15 (2026-12-19, built for review; variant B uploaded and placed, see below): the hero blossom canopy as faceted low-poly lobes, in two colour
variants. `kit2_set15.py` loads kit2_set14.py as a module (and kit2.py with it; neither is changed) and
`--export15 A` writes `grandmas_backyard_map_meshes_15a.glb` (md5 `ac174568bc4d313ea674cf22a07cdcd3`, 858,884 bytes,
7,964 triangles) with `manifest_15a.json`; `--export15 B` writes `grandmas_backyard_map_meshes_15b.glb` (md5
`b170a6fbbd63f99d0fc15c9dba8e0d62`, 858,884 bytes, 7,964 triangles) with `manifest_15b.json`. Each GLB holds
`CanopyFacet<v>` (1,352 triangles, cap 18,000) and `CanopyBlossoms<v>` (6,612, cap 12,000), both in map axes with the
pivot at the map origin, placed without rotation at centre_from_origin, white part colour, SmoothPlastic, flat vertex
colours, flat shading everywhere. The manifests add bounds, the build notes, the check results and a placement note.
Canopy: each of the nine `CANOPY_PUFFS` becomes one lobe, an icosphere of level 2 (level 3 on the big centre lobe),
turned at random, every vertex jittered 2 to 5 percent of the radius (seeded), then fitted so its vertices span the
puff's centre and radii plus 3 percent (the facets sag inside the old smooth surface, so the silhouette stays today's).
The lobes are joined by an exact boolean union (no hidden faces), cut flat at y 16.8 (one dark underside cap) and
toned by facet normal: up (y over 0.45) light, sides mid, down (y under -0.25) shade, cap underside; 7 percent of the
faces go one step lighter or darker. Two lobes are pulled in near the lanterns (centre lobe up to 0.36, the south lobe
up to 0.57) until every lantern body is 0.36 clear. The kit 1 pale tufts are gone. The ten lantern twigs are kit 1's
limbs (same points and radii, six sides) with flat shading, so their tips are today's to 0.000.
Variant A Berry: #FFC9E0 (one step lighter), #FFB3D3 light, #FF7EB6 mid, #E85F9C shade, #C24680 underside, blossoms
#F7B8CF, #EC8FB2, #D96A97 (inner #C24680) as set 12. Variant B Cherry: #FDDDE6, #FAC6D5, #F3A5BE, #E087A9, #BC6A8E
(the spec start values warmed a little so the shaded side stays pink, not mauve), blossoms 60 percent white #FFF7EC
(inner #F7E2EA) and 40 percent rose #E0709E or #EA8BB2 (inner #C95B8A); both keep the cream centres #FFF7EC and
#EFE3CE and the set 12 leaf greens.
Blossoms: the set 12 rules on the new facets: 40 clusters (23 in the rim ring, 6 on the underside, 11 on upper faces,
6 of them 15 percent bigger), 170 blossoms and 82 leaf tufts. Each blossom snaps to the facet under it and faces along
that facet's normal, sunk 0.05. New rules for the facets: a part may stand at most 0.5 further off the surface than
off its own facet (no petals sticking out past a facet edge), the faces that touch the sunk base rise at least 13
degrees off the facet, the underside bunches are spread so they do not overlap, and no part face may lie within 0.02
of a facet facing the same way. Clearance from the lanterns uses the placed set 14 LanternBody meshes (with the hook)
and the twigs.
Checks (both variants, all OK): lobe centres within 0.29 percent of the radius of `CANOPY_PUFFS`, radii within 3.0
percent; shell closed (0 non-manifold edges); bounds 42.28 x 27.41 x 40.025 against 41.965 x 27.454 x 39.53 today
(+0.315, -0.044, +0.495), centre within 0.16. BlossomTrunk (built from kit2.py, bounds centre (-0.524, 10.035,
-0.214) as placed): 31 tips 0.80 to 0.86 inside the new surface, 0 of 223 trunk vertices above y 16.8 outside the
canopy. Lanterns (LanternBody at the ten Studio CFrames in `Kit2.Detail9.Lanterns`): body to canopy at least 0.365
(0.321 with the hook), body to blossoms at least 0.752, no crossings; cluster centres at least 3.3 from them. Twig tip
error 0.000 for all ten. Blossom height over the surface -0.091 to 1.071, lowest point y 16.56. Coplanar pairs closer
than 0.02: 0 in the canopy, 0 in the blossoms and 0 with both meshes together. Nearest reserved colour: canopy 100.1
(A, #C24680 from #FF5532) and 114.8 (B, #F3A5BE from #FFDC5A), blossoms 71.4 (the set 12 leaf green from #8BE33B).
`--export12` still writes md5 `819e908cb1d1aecfb407478ba632fa44`. Compare sheets: `bonk-deck-i99-kit2-compare-set15-canopy.jpg`,
`-under.jpg`, `-spawn.jpg` (A, B and today from spawn 1) and `-facets.jpg` in the vault's `Assets/refs/bonk-deck/`.

Set 15 placement (2026-12-19, place version 290): the owner picked variant B Cherry. The B GLB was uploaded through Open
Cloud as Model asset 118663519085188 (canopy mesh 108350126032674, blossoms mesh 93621789320646). Variant A was also
uploaded (asset 105855760268395) before the owner switched to B; it is not used. In
`04_Dressing.Meshes.Kit2.Detail10`: `Canopy` at (-0.174, 30.505, 2.743) and `CanopyBlossoms` at (-0.244, 30.727,
2.77), no rotation, MeshPart settings as the other kit 2 meshes (CastShadow on, like the kit 1 canopy). The kit 1
`Canopy` (from `Meshes.Tree`) and the set 12 `CanopyBlossoms` (from `Kit2.Detail7`) went to `I99Kit2Backup` as
`Set15_Canopy` and `Set15_CanopyBlossoms` with `I99OrigParent` (616 backups now). In the same round the 10 tree
`LanternBody` meshes and `PerchLanternBody` became Neon `#D8A050` so the paper reads lit in daylight (old colour and
material kept as `I99R9OrigColor` and `I99R9OrigMaterial`), and `Look.Atmosphere` went to Density 0.35 and Haze 1.6
(old values in `I99R9OrigAtmDensity` and `I99R9OrigAtmHaze`). Checks after placement: tags 6/88/3/1, cover 32 with
hash 6558.25 and 0 bad flags, spawn pairs 0 of 1,500 open, 88 nodes and 191 links with 0 one-way and 0 blocked,
check_map problems 0, 0 unions, 0 lights, 25 Neon parts, 1,310 parts in the map (289 MeshParts).

Set 16 (2026-12-19, built for review; uploaded and placed, see below): the garden shed recoloured pastel periwinkle, the woodpile tarp
recoloured lilac and cream, and the three box hedges rebuilt as faceted 3D foliage. `kit2_set16.py` loads
kit2_set14.py as a module (and kit2.py with it; none of the earlier modules change, and `kit2.py --export12` still
gives md5 `819e908cb1d1aecfb407478ba632fa44`). `--export16` writes `grandmas_backyard_map_meshes_16.glb` (md5
`cf57c0bacad2f7a24a4e692c35f55f77`, 3,865,496 bytes, after the hedge refine pass below; the first pass was md5
`868c51a232bc3f232f3eda862865e84b`, 4,498,908 bytes) with `manifest_16.json`. It holds `Shed16` (3,464 triangles, as
today), `Woodpile16` (9,360, as today), `Hedge4x22F` (9,792), `Hedge3x23F` (9,588) and `Hedge3x16F` (6,764; serves
both Hedge_SW and Hedge_SE), all one merged mesh each, white part colour, SmoothPlastic, flat vertex colours, flat
shading. Shed16 and Woodpile16 keep today's geometry, pivot and placement (bounds equal to today's to 0.000 and to
Studio to 0.001); the hedges keep today's pivots and local axes, with outer bounds within 0.22 of today's.
Shed: wall planks #A6B4F0 and #9DACEA, plank seams #C3CDF4 on the lit edge and #8E9DDE on the shade edge, kick board
#7E8CC4, door leaves #8391D0 with #6C7AB6 seams, door casings and window frames #7381BE (shade #6774AE) so the doors
read against the wall; cream trim, roof, panes, hardware and lamp are unchanged. The one face that sat on another
(a tiny berry petal 0.009 over a leaf in the north planter, there today too) takes the leaf colour.
The "log store awning" the scorers named is the woodpile tarp (`Kit2.ShedYard.Woodpile`); the log store itself has
a slate and steel roof that is already in the periwinkle family and is unchanged. The tarp is lilac #B49AE6 with
cream #FFF7EC flaps and folds, as the swing canopy. A periwinkle and cream option was rendered too, but the woodpile
stands in front of the shed in the spawn views and periwinkle melted into the shed wall; lilac sits next to it,
matches the swing canopy and the house shutters, and still reads as one family. So no faces sit on each other, the
tarp top is 0.06 narrower (its sides now sit inside the flaps), the straps are 0.015 thinner, and 27 small faces that
were coplanar with a larger face of another colour take that face's colour (13 stake ends, 13 buckle edges, one flap
edge); the coplanar count goes from 55 today to 0 and the bounds do not change.
Hedges (refined once after review: the first pass had small, numerous, shard-like leaves that read as crumpled
confetti close up and as noise at 30 studs). Each hedge is a dark body (the cover box 0.04 out, every edge but the
ground ring rounded with radius 0.19 in three segments, cut into about 2 stud cells with small jitter; #3E8452 and
#367449, #4E995E on top) under fewer, bigger leaves. Each leaf is a pointed oval 1.95 to 2.35 studs long and 0.58 to
0.68 of that wide (ten points: stem, tip, three rim points a side and two on a midrib raised 0.06, so the halves
fold), the tip standing up to 0.05 further out than the stem, two-sided (backs #3E8452). Leaves sit on a triangular
lattice (spacing 1.3) on every face, each lattice point on one of three depth levels (0.10, 0.22 and 0.34 over the
surface) that differs from its six neighbours, the way the rose trellis tiles are laid, so leaves overlap like scales
and never cut each other (a leaf that would cut one kept before it is turned, then shrunk). Every leaf points away
from its nearest clump centre (a hex grid 2.6 by 2.3), bent toward straight down on the walls and out toward the
nearer long side on the top, so the leaves read as clumps of five to nine. Leaves past an edge bend round a radius
0.25 surface, which rounds the corners and the top edge; the top leaves ride a small wave (up to 0.06) for a soft,
uneven top. A last pass shoots rays at every face on a 0.45 grid and puts a smaller leaf (1.4 to 1.8) wherever a ray
reaches the body without meeting a leaf, until the triangle target. Fronts use #75BE74 mostly, #ABDC7B and #4E995E
less, lighter on the top and toward the top of the walls, darker low down; the far half of each leaf and the back
level one step darker, so the body shows only in small dark gaps. Counts: 458, 446 and 312 leaves (156, 165 and 105
from the fill pass).
Checks: cover from outside on a 0.25 grid, 0 open spots on every hedge (8,896, 8,592 and 6,240 samples); proud range
0.030 to 0.456, 0.028 to 0.449 and 0.029 to 0.450 (body 0.030 to 0.053, 0.026 to 0.053, 0.029 to 0.052); coplanar
pairs 0 on all five meshes; nearest reserved colour 86.1 (shed), 87.3 (woodpile) and 71.4 (hedges, #75BE74 from
curse green, as today); bot link minimum shed 3.228 and woodpile 1.852 (unchanged), hedges today vs new 2.659 vs
2.469, 2.220 vs 2.071 and 3.320 vs 3.116, all over 1.2. The shed and woodpile meshes in the refined GLB are
byte-identical to the first pass. Compare sheets are in the vault as `bonk-deck-i99-kit2-compare-set16-shed.jpg`,
`bonk-deck-i99-kit2-compare-set16-hedges.jpg` (first pass) and `bonk-deck-i99-kit2-compare-set16-hedges-r2.jpg`
(today, first pass and refined side by side).

Set 16 placement (2026-12-19, place version 292): the refined GLB (md5 cf57c0bacad2f7a24a4e692c35f55f77) is
asset 133283654845440 (Model `GrandmasBackyardMapMeshes16`, group upload). `Kit2.Detail3.Shed`,
`Kit2.ShedYard.Woodpile` and `Kit2.Hedges.Hedge_CourtW_Leaves`, `Hedge_CourtE_Leaves`, `Hedge_SW_Leaves` and
`Hedge_SE_Leaves` keep their names and parents with the new meshes (`Hedge3x16F` serves both SW and SE). The shed and
woodpile sit at today's CFrames; each hedge sits at its cover box bottom centre with today's turn plus the manifest's
centre offset, so it moved about 0.09 (the new mesh is 0.18 taller). The six old MeshParts are in `I99Kit2Backup` with
a `Set16_` prefix and `I99OrigParent` (622 entries now). The full map check after placement gives the same numbers as
version 290: tags Spawn 6, BotNode 88, StormCenter 3, KillFloor 1; 32 cover, hash 6558.25; spawn pairs open 0 of
1,500; 88 nodes, 191 links, 0 one-way, 0 blocked; 1,155 dressing parts, 289 MeshParts, none colliding; 0 unions,
0 lights, 25 Neon; check_map problems 0. The kit triangle estimate rises by about 23k to about 373k (old hedges
16,684 for the four copies, new 39,672).

Set 17 (2026-12-26, uploaded, not placed): the four playable pieces of #101 (models: #368). `kit2_set17.py`
loads kit2_set16.py as a module and changes no earlier module. `--export17` writes
`grandmas_backyard_map_meshes_17.glb` (md5 `b21f95bbff5fab2203c5d0cdde728688`, 373,560 bytes) with
`manifest_17.json`: `TrampolineFrame` (1,666 triangles), `TrampolineMat` (338), `SprinklerWhale` (1,204),
`GnomeTurretBase` (124), `GnomeTurretBody` (2,186) and `GnomeTurretPlateTrim` (208), 5,726 together, 7,730 on the map
with the second trampoline. Looks picked by the owner: classic trampoline, pot whale, flowerpot gnome.
The split follows the pieces' scripts: the mat is its own mesh, the highest point (1.04) and has 0.5 studs free under
it; the whale's box is centred on its blowhole, because the ring is drawn round the box middle; the gnome's body turns
about its box middle, so that is the pot's axis, with the cannon's mouth on -Z. The gnome stands 2.35 west of its spot
and the plate 1.5 east of it, so both stay inside the 8-stud circle while the body turns. The plate is a plain pink
part (radius 2.3, top 0.11), because its colour pulses; the trim is only its stone rim and footprints. The script
fails if a size, a colour distance or one of these centres is off.
Uploaded 2026-12-26 as Model `GrandmasBackyardMapMeshes17`, asset id `78934811042630` (Risotto Games group, moderation
Approved, revision 1). Mesh ids: TrampolineFrame `71482259291523`, TrampolineMat `120109503942830`, SprinklerWhale
`97217163446589`, GnomeTurretBase `110700808156322`, GnomeTurretBody `75702538643029`, GnomeTurretPlateTrim
`136197698567174`. Sizes read back in Studio match `manifest_17.json`, with no rotation and no pivot offset.
`place_set17.luau` places them (run in Studio, Edit): it builds the four pieces in `03_Hooks/Interactives` with their
tags, `Kind`, invisible colliders and Box collision, and replaces that folder when run again. If anything is missing it
stops before it touches the old folder. The trampoline frame stands 0.03 up, so the dark disc under it keeps 0.035 from
the mown stripes. Two things to know:
`CollisionFidelity` is lost on a MeshPart whose Model is not in the place yet, so the script sets it last; and the
frame and the plate trim get a grey part colour, because plain white glows in this map's sun.
