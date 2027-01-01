# Third-party material

This file lists the licensed third-party material used in BONK DECK: what it is, where it is used, where it came from, and the terms (HANDOFF §1 rule 8: original or licensed assets only). This folder holds no asset files. Owner: waleedA13 (HANDOFF §5).

Cafeteria Clash (#59) uses 8 uploaded images. Six are made from the LihFolk Asset Pack. Two are original, so their terms are not third-party; they are listed under "Original images" below so that all 8 ids are in one place. It also uses 2 uploaded meshes, both original; they are listed under "Original meshes" for the same reason. The windows are clear glass with a modelled outside and the engine's default sky, so the pack sky image is no longer used.

## LihFolk Asset Pack

**What is used.** Processed textures made from pack materials:

| Variant or use | Base | Made from (pack name) | Where |
|---|---|---|---|
| `BonkPaintedBlock` | Brick | material `brick_white_004` (colour and normal maps) | the hall walls |
| `BonkTileBand` | Marble | material `tiles_jade_004` (colour and normal maps) | the wainscot |
| `BonkSteelPanel`, `BonkSteelPanelWide` | DiamondPlate | material `metal_plates_painted_010` (colour and normal maps) | the Steel skins; the wide tile on the counter front and the vending machine side skins |

The colour maps were turned into low-contrast greys and resized to 512 px or less. They are still the pack's work.

**Where.** Uploaded to Roblox as private image assets for this game only, owned by the group 237084865 (Risotto Games), with plain names starting "Cafeteria". Update the ids below if an image is replaced.

| Asset id | Image | Use |
|---|---|---|
| 71577296645524 | Painted block colour | `BonkPaintedBlock` ColorMap |
| 107833484212543 | Painted block normal | `BonkPaintedBlock` NormalMap |
| 133511781978879 | Tile band colour | `BonkTileBand` ColorMap |
| 105887909624020 | Tile band normal | `BonkTileBand` NormalMap |
| 79427654101723 | Steel panel colour | `BonkSteelPanel` and `BonkSteelPanelWide` ColorMap |
| 127481910390232 | Steel panel normal | `BonkSteelPanel` and `BonkSteelPanelWide` NormalMap |

**Terms (summary; the licence text decides).**
- Free to use and modify in our own games, including commercial and paid ones, with no royalty.
- Credit is not required but appreciated.
- Uploading the assets to Roblox as private assets for use inside our own experiences is allowed.
- We must not sell, sublicense or redistribute the assets themselves, modified or not. Never turn on Distribute for them in the Creator Store, and never put them in a kit, template, asset pack or this repo.
- We must not claim them as our own original work.

Licence: LihFolk Asset Pack licence. Full terms are at https://github.com/lihfolk-cy/v2-vault/blob/main/LICENSE.md; a local copy ships with the pack and is not in this repo.

Copyright (c) 2026 LihFolk.

## Original images (not from the pack)

Made for this game with a script, not from the pack or any other source. They are listed here so all 8 images in use have their ids in one file. Also owned by the group 237084865.

| Asset id | Image | Use | Origin |
|---|---|---|---|
| 124041156294643 | Halftone halo, 512 px | `Halftone` decals on `Murals/HalftoneHalos/Halo_Donut` and `Halo_Carton` | Original, not from the pack (dot grid drawn with a script) |
| 105878997227273 | Flat roughness, 64 px | RoughnessMap of all 4 variants | Generated, not from the pack (one flat grey value) |

## Main menu logo (not from the pack)

Our own logo: drawn for this game (#52) from our own brief (image-generated, then recoloured). References were study only (HANDOFF rule 8). Uploaded 2026-12-16 as a private Image asset, owned by the group 237084865. Used by `src/client/ui/MainMenu/MenuTitle.luau` (`LOGO`).

| Asset id | Name |
|---|---|
| 105109586476161 | `BonkDeck_Menu_Logo` |

## Main menu lunch counter images (not from the pack)

Rendered in Blender for this game from our own scene (#52), not from the pack or any other source. Uploaded 2026-12-21 as private Image assets, owned by the group 237084865. Used by `src/client/ui/MainMenu/LunchScene.luau` (`SHEETS`) and, as the pack screen's room, `src/client/ui/Packs/PacksScreen.luau`.

| Asset id | Name |
|---|---|
| 96915905804208 | `BonkDeck_Lunch_Set1` |
| 97583821738556 | `BonkDeck_Lunch_Set2` |
| 122829025760471 | `BonkDeck_Lunch_Set3` |
| 73311603795891 | `BonkDeck_Lunch_Set4` |
| 135881244418389 | `BonkDeck_Lunch_Set5` |
| 135296524130891 | `BonkDeck_Lunch_Set6` |
| 81492679456127 | `BonkDeck_Lunch_Sunburst` |
| 92033908203766 | `BonkDeck_Lunch_Trays` |
| 97123544933272 | `BonkDeck_Lunch_Glow` |
| 99432796016348 | `BonkDeck_Lunch_Food` |
| 115995966141110 | `BonkDeck_Lunch_Capy1` |
| 122734833509806 | `BonkDeck_Lunch_Capy2` |

## Shop page images (not from the pack)

Rendered in Blender for this game from our own scene (#451), not from the pack or any other source. Uploaded 2026-12-31 as private Image assets, owned by the group 237084865. Used by `src/client/ui/Shop/ShopArt.luau` (`SHEETS`).

| Image id | Name |
| --- | --- |
| 107903115245576 | `ShopRoomBack1` |
| 90266596499765 | `ShopRoomBack2` |
| 108152065221619 | `ShopRoomPieces1` |
| 129552807768894 | `ShopRoomPieces2` |

## Original meshes (not from the pack)

Modelled in Blender for this game from our own drawings, not from the pack or any other source (the picture references used while drawing were study only, HANDOFF rule 8). Uploaded as private Model assets, owned by the group 237084865. Flat vertex colours stored as sRGB, no textures.

| Model asset id | Mesh id | Name | Triangles | Use |
|---|---|---|---|---|
| 100255831718379 | 98376719284598 | BD_BoardPizza_B3_sRGB | 1,492 | `Murals/MenuBoard_N/PizzaB3` and its copy in `Props/SpawnScreens/MiniMenu_SpawnScreen6/TileIcon_pizza` |
| 108652124188507 | 114529709476804 | BD_BoardNoodles_B3_sRGB | 1,772 | `Murals/MenuBoard_N/NoodlesB3` and its copy in `Props/SpawnScreens/MiniMenu_SpawnScreen6/TileIcon_noodles` |

The first pizza upload (97120738442199) stored linear colours and showed too dark; it is not used and can be archived.

## Awards screen images (not from the pack)

Drawn (the trophies modelled in Blender) for this game (#25), not from the pack or any other source. Uploaded 2026-12-23 as private Image assets, owned by the group 237084865. Used by `src/client/ui/Awards/AwardsScreen.luau`.

| Asset id | Name |
|---|---|
| 108175905632573 | `BonkDeck_Awards_Burst` |
| 112891011710961 | `BonkDeck_Awards_Hero` |
| 94148028901448 | `BonkDeck_Awards_Card` |
| 128648051067797 | `BonkDeck_Awards_Rim` |
| 138670160186168 | `BonkDeck_Awards_MyRim` |
| 77254328273328 | `BonkDeck_Awards_Field` |
| 118587343046891 | `BonkDeck_Awards_Pill` |
| 138113935826058 | `BonkDeck_Awards_Star` |
| 115828882840829 | `BonkDeck_Awards_Brain` |
| 76433618165451 | `2-mvp` (#25, uploaded 2026-12-31): the trophy's sixteen moving pictures |
| 87142780390542 | `5-most-bonked` (#25, uploaded 2026-12-31): the trophy's sixteen moving pictures |
| 112110712950982 | `3-card-goblin` (#25, uploaded 2026-12-31): the trophy's sixteen moving pictures |
| 140668012998090 | `7-bonk-machine` (#25, uploaded 2026-12-31): the trophy's sixteen moving pictures |
| 92019222645053 | `6-storm-snack` (#25, uploaded 2026-12-31): the trophy's sixteen moving pictures |
| 118230790757295 | `4-spray-and-pray` (#25, uploaded 2026-12-31): the trophy's sixteen moving pictures |
| 100322297543657 | `8-slippery` (#25, uploaded 2026-12-31): the trophy's sixteen moving pictures |
| 115159368151136 | `bonk-deck-i25-bar-sheet` (#367, uploaded 2026-12-27, Decal 87166621389213): the bar's pack, grey pack, replay sign and tick |
| 123191270892640 | `1-big-cheese-crown` (#451, uploaded 2026-12-31, Decal 131645554480451): the shop's cheese crown, sixteen moving pictures, used by `WinCrown.luau` |

## Card backgrounds (#111, original, not from the pack)

Our own art for full cards (`UiKit.CARD_PICTURES`): drawn for this game from our own brief (image-generated, then cut out and recoloured with a script). References were study only (HANDOFF rule 8). Uploaded on 2026-12-22, private, owned by the group 237084865.

| Decal id | Image id | Image | Use |
|---|---|---|---|
| 130391356674700 | 72975115583885 | BonkDeck_Card_Mid | background of a Mid card |
| 74824384849294 | 86861387704772 | BonkDeck_Card_Based | background of a Based card |
| 91451973910750 | 109933084793235 | BonkDeck_Card_Goated | background of a Goated card |

## Pack opening screen (#111, original, not from the pack)

Our own art for `src/client/ui/Packs/`: drawn for this game as concept sheets from our own brief (image-generated, then cut and cleaned with `tools/blender/packs/`), and models made in Blender from those sheets. References were study only (HANDOFF rule 8). Private, owned by the group 237084865, names starting `BonkDeck_Packs_`. The code uses the Image and mesh ids in `PacksArt.luau`; the Decal ids below are what the upload page shows.

| Decal id | Image | Use |
|---|---|---|
| 123325751146175 | MachineCabinet | machine body texture |
| 75130556723070 | MachineDetails | sign, bulbs, button, rail, straw and glass texture |
| 81433096997912 | CardPack | card pack texture |
| 86914627533882 | Arrow | arrow on the odds panel |
| 90317533395382 | Bits | food bits and stars sheet |
| 116149356215327 | Burst | zigzag burst behind a card |
| 88873084679370 | CardBack | card back |
| 140607148505872 | Emblems | rarity emblems and the PACKS icon |
| 105607487652446 | Glow | soft glow |
| 73324454973936 | OddsPanel | odds panel |
| 72404090738504 | OddsRow | odds row strip |
| 134983749801659 | Plates | button plates |
| 123953738382901 | Rays | light rays |
| 104997851875582 | Ring | shockwave ring flipbook |
| 99039079709181 | Shine | card shine |
| 90352565549430 | Stickers | sticker plate in each rarity colour |
| 126835890373871 | Streaks | speed streaks |
| 136691049647755 | TrayLight | tray light |

Models, imported with Studio's 3D importer on 2026-12-20 (the importer names each one after its file in `tools/blender/packs/export/`):

| Mesh id | File | Use |
|---|---|---|
| 76695132284275 | Cabinet.glb | machine body |
| 121111561928464 | Sign.glb | sign |
| 136873764038003 | BulbsA.glb | bulbs, first half |
| 79743421975773 | BulbsB.glb | bulbs, second half |
| 120951745839072 | Rail.glb | pack rail |
| 120517384692936 | Shine.glb | glass shine |
| 131672434179903 | Straw.glb | straw |
| 74232197584291 | Button.glb | vend button |
| 116154823123010 | Button_Outline.glb | button outline |
| 125825961020629 | Machine_Outline.glb | machine outline |
| 102238827688832 | CardPack.glb | card pack |
| 115209604884510 | CardPack_Outline.glb | card pack outline |
| 121520472166402 | PackStrip.glb | the strip torn off the pack (imported 2026-12-22) |
| 98884379807177 | PackBody.glb | the pack after the tear (imported 2026-12-22) |

## Knockout pop-up and card (#278, original, not from the pack)

Our own art for `src/client/ui/Knockouts/Knockouts.luau`: drawn for this game as one sheet from our own brief (image-generated, then cut with a script). References were study only (HANDOFF rule 8). Uploaded on 2026-12-24, private, owned by the group 237084865.

| Decal id | Image id | Image | Use |
|---|---|---|---|
| 110543108224980 | 140415370626650 | BonkDeck_Knockout_Bonk | burst behind BONKED! |
| 124686436951512 | 134396655127264 | BonkDeck_Knockout_Head | burst behind HEAD BONK! |
| 108278577203624 | 106661361890001 | BonkDeck_Knockout_Double | burst behind DOUBLE BONK! |
| 74133285188282 | 123178137407194 | BonkDeck_Knockout_Card | burst behind the character on the "bonked by" card |
| 110778758380641 | 88286981498988 | BonkDeck_Knockout_Plate | the card's torn plate |
| 136403575570518 | 139676842023892 | BonkDeck_Knockout_Slab | plate behind the words and the gun's name |
| 81805741448156 | 119508864058952 | BonkDeck_Knockout_Tag | name tag, coloured by the code |
| 120525360352353 | 134156616049798 | BonkDeck_Knockout_Lines | speed lines |
| 86799909383185 | 91768454018180 | BonkDeck_Knockout_Slashes | gold slashes |
| 87777205089825 | 109056359453106 | BonkDeck_Knockout_Star | star |
| 105500419930061 | 82581513437123 | BonkDeck_Knockout_Sparkle | sparkle |

The streaks' four pieces (#315), drawn by a script of our own in the same look. Uploaded on 2026-12-27, private, owned by the group 237084865.

| Decal id | Image id | Image | Use |
|---|---|---|---|
| 136017999218152 | 119111074028239 | BonkDeck_Knockout_Points | gold points behind five in a row |
| 77457777106039 | 86563476270992 | BonkDeck_Knockout_Cross | crosshair behind headshots in a row |
| 85739958000209 | 128098120587909 | BonkDeck_Knockout_Speed | speed lines behind three in a row |
| 76339092956771 | 71844336954264 | BonkDeck_Knockout_Five | the kill feed's burst from five in a row |

## Marks of a thrown Curse (#109, original, not from the pack)

Our own art for `src/client/ui/CurseArt.luau`, drawn by a script of our own (`tools/art/hud/curse_marks.py`). References were study only (HANDOFF rule 8). Uploaded on 2026-12-28, private, owned by the group 237084865.

| Decal id | Image id | Image | Use |
|---|---|---|---|
| 109015527261977 | 104168319814926 | BonkDeck_CurseMarks | the marks beside the crosshair, the return arrow, and the skulls over heads |

## Practice Range room pictures (#24, original, not from the pack)

Drawn for this game with our own script (`tools/art/range/room_maps.py`: noise and the room's measurements), not from the pack or any other source. Uploaded 2026-12-28 as private Image assets, 512 px or less, owned by the group 237084865. Used in the Practice Range place.

| Asset id | Name | Use |
|---|---|---|
| 76801210089834 | `BonkDeck_Range_BrickColour` | `BonkRangeBrick` ColorMap |
| 115882158985098 | `BonkDeck_Range_BrickNormal` | `BonkRangeBrick` NormalMap |
| 92106562630758 | `BonkDeck_Range_BrickRoughness` | `BonkRangeBrick` RoughnessMap |
| 93525761502487 | `BonkDeck_Range_FloorColour` | `BonkRangeFloor` ColorMap |
| 110472143849539 | `BonkDeck_Range_FloorNormal` | `BonkRangeFloor` NormalMap |
| 90182439636468 | `BonkDeck_Range_FloorRoughness` | `BonkRangeFloor` RoughnessMap |
| 76493084762807 | `BonkDeck_Range_PanelColour` | `BonkRangePanel` ColorMap |
| 81463213592865 | `BonkDeck_Range_PanelNormal` | `BonkRangePanel` NormalMap |
| 99847663000387 | `BonkDeck_Range_PanelRoughness` | `BonkRangePanel` RoughnessMap |
| 76329402540153 | `BonkDeck_Range_SteelColour` | `BonkRangeSteel` ColorMap |
| 124415791113411 | `BonkDeck_Range_SteelNormal` | `BonkRangeSteel` NormalMap |
| 96965355299860 | `BonkDeck_Range_SteelRoughness` | `BonkRangeSteel` RoughnessMap |
| 89668360400691 | `BonkDeck_Range_FloorLight` | the floor's baked light and contact shadows |
| 130338783783189 | `BonkDeck_Range_WallShade` | dark edges of the walls and the ceiling |
| 125828770889634 | `BonkDeck_Range_WindowSky` | the sky outside the windows |
| 71911825518977 | `BonkDeck_Range_SoftGlow` | the floor's mirrored lights (`src/client/Range/RangeLook.luau`) |

## Banana peel, sauce splats and butter icon (#28, #23, original, not from the pack)

Modelled and drawn for this game, not from the pack or any other source: the peel, its picture and the star with our own script (`tools/art/cards/banana_peel.py`, files in `tools/art/cards/export/`), the splats and the butter icon from our own brief (image-generated, the splats then given a heavier edge with a script; vault `Assets/refs/bonk-deck/bonk-deck-i23-textures/`). Uploaded 2026-12-30 as private assets, owned by the group 237084865.

| Asset id | Mesh id | Name | Use |
|---|---|---|---|
| 123218545076453 | 79879266734764 | `BananaPeel` (model) | Banana Drop's peel (`src/client/vfx/BananaPeelFx.luau`) |
| 88656918145340 | 79625832632587 | `DizzyStar` (model) | the stars round the head of whoever slipped |
| 124610073909683 | | `BananaPeel` (picture) | the colours of both, 512 px |
| 104316575143990 | | `sauce_splat_sheet_bold` | Sauce Trail's puddles and drips (`src/client/vfx/CurseFx.luau`), 512 px |
| 105685552327788 | | `butter_slow_icon` | Butter Fingers' card over its target and by your ammo, 256 px |

## Snack Break's biscuit (#207)

Five small shapes of our own, built for this game with our own script (`tools/art/cards/snack_break.py`, files in `tools/art/cards/export/`), colours in their corners, no pictures. Uploaded 2026-12-31 as one private asset, owned by the group 237084865.

| Asset id | Mesh id | Name | Use |
|---|---|---|---|
| 112413758481765 | 81580481896115 | `Biscuit` (model) | the whole biscuit (`src/client/vfx/SnackBreakFx.luau`) |
| 112413758481765 | 103419955444499 | `Bitten` (model) | the same one after the bite (`src/client/vfx/SnackBreakFx.luau`) |
| 112413758481765 | 115473779096664 | `Heart` (model) | the heart that pops out of the bite (`src/client/vfx/SnackBreakFx.luau`) |
| 112413758481765 | 113254291516952 | `Glint` (model) | the bite's spark (`src/client/vfx/SnackBreakFx.luau`) |
| 112413758481765 | 101221292282447 | `Crumb` (model) | its crumbs, tinted in the game (`src/client/vfx/SnackBreakFx.luau`) |
