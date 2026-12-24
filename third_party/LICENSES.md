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

## Original meshes (not from the pack)

Modelled in Blender for this game from our own drawings, not from the pack or any other source (the picture references used while drawing were study only, HANDOFF rule 8). Uploaded as private Model assets, owned by the group 237084865. Flat vertex colours stored as sRGB, no textures.

| Model asset id | Mesh id | Name | Triangles | Use |
|---|---|---|---|---|
| 100255831718379 | 98376719284598 | BD_BoardPizza_B3_sRGB | 1,492 | `Murals/MenuBoard_N/PizzaB3` and its copy in `Props/SpawnScreens/MiniMenu_SpawnScreen6/TileIcon_pizza` |
| 108652124188507 | 114529709476804 | BD_BoardNoodles_B3_sRGB | 1,772 | `Murals/MenuBoard_N/NoodlesB3` and its copy in `Props/SpawnScreens/MiniMenu_SpawnScreen6/TileIcon_noodles` |

The first pizza upload (97120738442199) stored linear colours and showed too dark; it is not used and can be archived.

## Cafeteria set images (not from the pack)

Rendered in Blender for this game from our own scene (#52), not from the pack or any other source. Uploaded 2026-12-21 as private Image assets, owned by the group 237084865. Used by `src/client/ui/LunchSet.luau`.

| Asset id | Name |
|---|---|
| 96915905804208 | `BonkDeck_Lunch_Set1` |
| 97583821738556 | `BonkDeck_Lunch_Set2` |
| 122829025760471 | `BonkDeck_Lunch_Set3` |
| 73311603795891 | `BonkDeck_Lunch_Set4` |
| 135881244418389 | `BonkDeck_Lunch_Set5` |
| 135296524130891 | `BonkDeck_Lunch_Set6` |
| 81492679456127 | `BonkDeck_Lunch_Sunburst` |

## Awards screen images (not from the pack)

Drawn for this game (#25), not from the pack or any other source. Uploaded 2026-12-23 as private Image assets, owned by the group 237084865. Used by `src/client/ui/Awards/AwardsScreen.luau`.

| Asset id | Name |
|---|---|
| 101758634785703 | `BonkDeck_Awards_Tray` |
| 114695134311918 | `BonkDeck_Awards_MyTray` |
| 126972848481839 | `BonkDeck_Awards_NameSign` |
| 140267082739685 | `BonkDeck_Awards_StatSign` |
| 128402234472970 | `BonkDeck_Awards_Title` |
| 110302374228472 | `BonkDeck_Awards_Chain` |
| 131376619577289 | `BonkDeck_Awards_Belt` |
| 86150815763655 | `BonkDeck_Awards_Rail` |
| 115828882840829 | `BonkDeck_Awards_Brain` |
