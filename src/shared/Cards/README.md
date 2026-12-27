# Cards

Every card is one config file in `Definitions/`. No engine code changes to add one. The programmer owns the format (#5); world / art and feel add cards (#14, #15, #16). See HANDOFF §5.

| File | What it is |
|---|---|
| `Definitions/<Id>.luau` | One card each. `Zoomies.luau` (no flavour) and `ExtraCrispy.luau` (with flavour) are the examples to copy. |
| `CardTypes.luau` | The format: card fields, effect kinds, stat names, dodge drops, curse marks. |
| `CardValidator.luau` | Checks every card and names the card and field of each mistake. |
| `CardText.luau` | Generates the effect line every card shows from its data (`CardText.effectLine(card, copy)`). |
| `Stacking.luau` | How copies stack, and `Stacking.wouldAddNothing(card, ownedCopies)` for the draft. |
| `CharacterCards.luau` | Which character card an equipped skin gives (`CharacterCards.forSkin(skinId)`, #105). A new skin gets a line here. |
| `init.luau` | The catalog: `Cards.get(id)`, `Cards.has(id)`, `Cards.all()`. Loads and checks every file when first required; one broken card stops everything that loads the catalog, and the specs. |
| `src/server/Cards/` | Server only: the modifier stack and one handler per effect kind (`CardBuild`, `Curse`). |

## How to add a card

1. Copy `Definitions/Zoomies.luau` to `Definitions/<Id>.luau`. `<Id>` is the card's name in PascalCase without spaces or brackets (`VampireFangs`, `BubbleWrapArmor`) and must match the `id` field.
2. Fill in the fields (below) with the numbers from the plan's card table (vault `Ideas/Bonk Deck Merged Plan.md`, "Cards (15 at launch)").
3. Pick each effect's `kind` from the table below and fill in its fields. Most cards are one `stat` effect; a card with an upside and a drawback has two.
4. Don't write the effect text: the game generates it from the effects ("+20% move speed"), so it always matches the numbers and Roblox can translate it. You may add one optional `flavour` line.
5. Add one spec for the card, `tests/unit/shared/Cards/Definitions/<Id>.spec.luau` (same path as the card, HANDOFF §5). Load it with `Cards.get("<Id>")`, check its effect through `CardBuild` (or `Curse` for a Curse) and its line through `CardText.effectLine`. Copy the style of `tests/unit/server/Cards/CardBuild.spec.luau` and `tests/unit/shared/Cards/CardText.spec.luau`.
6. Decide who gets it. A card everyone owns from the start goes in `Config.Deck.StarterCards`, and only those are offered in the draft (#205). Any other card comes from packs, except a character card (`character`, below).
7. Run `jest-roblox`. A mistake fails with the card id and the field, for example `Card configs are broken (1): Zoomies: effects[1]: unknown field mull`.

Anything the format can't say (a new stat, a new kind of drop, a new curse mark, a new effect kind) is a one-line request to the programmer in your PR. Don't add it to `CardTypes.luau` yourself: each one needs server code, and new words need a line in `CardText.luau`.

## Card fields

| Field | Value |
|---|---|
| `id` | PascalCase, same as the file name. This is the `CardId` in remotes and saves; never rename a shipped card. |
| `name` | What the card frame shows, one line of up to 28 characters: `"Vampire Fangs (Plastic)"`. |
| `rarity` | `"Mid"`, `"Based"`, `"Goated"`, `"AuraFarmer"` or `"Brainrot"`. The UI turns these into the tier names (Meme Mode). |
| `type` | `"Upgrade"` (passive, all match) or `"Curse"` (hits the Leader, one round at most). |
| `target` | `"Self"` on an Upgrade, `"Leader"` on a Curse. |
| `flavour` | Optional. One hand-written line of up to 80 characters, no line breaks: `"Fresh out of the fryer."`. Leave it out if the effect line says enough. |
| `image` | Optional. The card's picture, an Image uploaded to the group, written as `"rbxassetid://<id>"` (the Image id, not the Decal id): `"rbxassetid://123456789"`. Upload it at 256 or 512 px, not 1024: each card's picture is its own texture, drawn at about 28 to 105 px. The validator checks the shape only: a Decal id passes but fails to load in game and leaves the plain window, and the id of #17's whole sheet (`CardArt.SHEET`) is ignored: the card keeps its sheet cell if it has one, else the plain window. Check each new id in Studio with the `DraftPreview` attribute on Workspace (draft cards and head icons). Leave it out until the picture is uploaded. |
| `character` | Only on a character card (#105): `"SirYapsalot"`, `"CapyBaraBa"` or `"LilRizzler"`, one card each. The card is dealt free every round to players of that character. It can't go in a deck, never drops from a pack and is never offered by the draft; don't add it to `Config.Deck.StarterCards`. |
| `effects` | A list of one or more effects. |

## Effect kinds

| `kind` | Fields | Example (plan card), and the line the game shows |
|---|---|---|
| `stat` | `stat`, and exactly one of `add` (plus a number) or `mul` (times a number, not 1) | `{ kind = "stat", stat = "MaxHealth", add = 15 }` (Thicc Skin): "+15 max HP"; `{ kind = "stat", stat = "MoveSpeed", mul = 1.2 }` (Zoomies): "+20% move speed" |
| `onHit` | `healFraction`, above 0 and at most 1 | `{ kind = "onHit", healFraction = 0.2 }` (Vampire Fangs): "20% of the damage you deal heals you" |
| `onDodge` | `drop` (`"BananaPeel"`), `spinSeconds` | `{ kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 }` (Banana Drop): "1 s spin for enemies who step on your dodge's banana peel" |
| `jump` | `airJumps`, a whole number | `{ kind = "jump", airJumps = 1 }` (Triple Jump): "+1 air jump" |
| `shield` | `amount` (HP at round start) | `{ kind = "shield", amount = 30 }` (Bubble Wrap Armor): "+30 shield HP at round start" |
| `streak` | `everySeconds`, `bonus`, `maxBonus` (0.05 = 5% damage) | `{ kind = "streak", everySeconds = 3, bonus = 0.05, maxBonus = 0.3 }` (Mewing Streak): "+5% damage per 3 s without being hit, max +30%" |
| `heal` | `perSecond` (HP), `waitSeconds` (under 60), `restartsOn`: `"Moving"` or `"Shooting"` | `{ kind = "heal", perSecond = 5, waitSeconds = 1, restartsOn = "Moving" }` (Hot Spring): "+5 HP per second after 1 s standing still". Being hit doesn't restart the wait. It pauses outside the Storm circle and stops at max health. |
| `lastTwo` | `bonus` (0.35 = 35% damage) | `{ kind = "lastTwo", bonus = 0.35 }` (Main Character Energy): "+35% damage while only 2 players are left". Bots count as players. The server counts when the shot lands. |
| `underdog` | `bonus` and `maxBonus` (0.15 = 15% damage and move speed) | `{ kind = "underdog", bonus = 0.15, maxBonus = 0.3 }` (Underdog Arc): "+15% damage and move speed per round behind, max +30%". Round wins behind the Leader at the start of the round; it stays the same until the round ends. |
| `glide` | `fallSpeedCut`, above 0 and under 1 | `{ kind = "glide", fallSpeedCut = 0.75 }` (Gravity Is Optional): "-75% fall speed while you hold jump". A quarter of the speed, so a fall takes 4 times as long. Never slower than `GlideRules.Config.MaxCut` (0.9), levels included. Players only: it runs on their own client, and bots have none. |
| `farDamage` | `bonus` (0.45 = 45% damage) and `beyond` (studs) | `{ kind = "farDamage", bonus = 0.45, beyond = 70 }` (Rocket Noodles): "+45% damage to players more than 70 studs away". The server measures the distance, from its own muzzle to the hit. |
| `bounce` | `wallBounces`, a whole number | `{ kind = "bounce", wallBounces = 1 }` (Bouncy Bullets): "+1 wall bounce for your shots". The shot turns off a wall, floor or anything else solid and keeps the range it has left. The server works out the whole path. |
| `curse` (Curse cards only) | `stat` with `add` or `mul`, `mark` (`"SauceTrail"`) and/or `headScale` (above 1, at most 2: how many times as big the head gets, only on a thrown Curse, #106); exactly one of `seconds` (60 at most) or `uses` (needs `stat = "ReloadTime"`: it counts reloads) | `{ kind = "curse", stat = "ReloadTime", mul = 2, uses = 2 }` (Butter Fingers): "+100% reload time on the Leader's next 2 reloads"; `{ kind = "curse", mark = "SauceTrail", seconds = 10 }` (Sauce Trail): "10 s: the Leader leaves a sauce trail"; `{ kind = "curse", headScale = 2, seconds = 8 }` (Melon Head): "8 s: the Leader's head is 2x as big". With hands on, these lines say "the target" instead of "the Leader" |

Stats: `MoveSpeed`, `JumpHeight`, `Damage`, `MaxHealth`, `FireRate` (shots per second), `MagSize` (shown as "ammo"), `ReloadTime` (seconds).

**Percent convention:** `+20%` is `mul = 1.2`, `-10%` is `mul = 0.9`. For a time stat (`ReloadTime`), "X% faster" means the time is X% shorter and "X% slower" means X% longer: Fast Hands "reload 50% faster" is `mul = 0.5` and shows "-50% reload time"; Spam Clicker's "reload 15% slower" is `mul = 1.15` and shows "+15% reload time" (person's decision, 2026-12-13; the values are from the balance pass, #26).

## How cards stack

- A stat is `(base + every add) * every mul`, never below 0.
- The 1st and 2nd copy of the same card count in full. Every copy after that counts half: `+25` becomes `+12.5`, `x1.2` becomes `x1.1`.
- The same rule adds up heal, shield, air jumps (rounded down), streak, `lastTwo` and `farDamage` bonuses across copies.
- Only the 1st copy of an `underdog` or `glide` card counts, and only the first 2 copies of a `bounce` card.
- Banana Drop's spin doesn't get longer with more copies: the longest copy wins, so nobody loses control for longer.
- `CardText.effectLine(card, copy)` shows what that copy adds, halved numbers included ("+10% move speed" for a 3rd Zoomies), and `CardText.isHalfValue(card, copy)` tells the UI to mark it.
- The draft never offers a copy that adds nothing (a 2nd Banana Drop, a 3rd Triple Jump): `Stacking.wouldAddNothing(card, ownedCopies)`. With hands (#105) such a card can't be played either: it stays in the hand. There `ownedCopies` is the copies played this round, and the weapon held now goes in as the third argument, since a weapon card can be played again after the other one.
- **A new effect kind needs its own rule in `Stacking.gain`.** Without one it throws, in the draft's offers and, with hands, inside the server's `PlayCard` handler.
- Curse cards don't go into the picker's build. They run on the Leader through `Curse`. The same Curse again refreshes its timer or uses at the strength of one copy; it never stacks.
