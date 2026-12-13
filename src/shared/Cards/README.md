# Cards

Every card is one config file in `Definitions/`. No engine code changes to add one. The programmer owns the format (#5); world / art and feel add cards (#14, #15, #16). See HANDOFF §5.

| File | What it is |
|---|---|
| `Definitions/<Id>.luau` | One card each. `Zoomies.luau` and `ExtraCrispy.luau` are the examples to copy. |
| `CardTypes.luau` | The format: card fields, effect kinds, stat names, dodge drops, curse marks. |
| `CardValidator.luau` | Checks every card and names the card and field of each mistake. |
| `init.luau` | The catalog: `Cards.get(id)`, `Cards.has(id)`, `Cards.all()`. Loads and checks every file when first required; one broken card stops everything that loads the catalog, and the specs. |
| `src/server/Cards/` | Server only: the modifier stack and one handler per effect kind (`CardBuild`, `Curse`). |

## How to add a card

1. Copy `Definitions/Zoomies.luau` to `Definitions/<Id>.luau`. `<Id>` is the card's name in PascalCase without spaces or brackets (`VampireFangs`, `BubbleWrapArmor`) and must match the `id` field.
2. Fill in the fields (below) with the numbers from the plan's card table (vault `Ideas/Bonk Deck Merged Plan.md`, "Cards (15 at launch)").
3. Pick each effect's `kind` from the table below and fill in its fields. Most cards are one `stat` effect; a card with an upside and a drawback has two.
4. Add one spec for the card, `tests/unit/shared/Cards/Definitions/<Id>.spec.luau` (same path as the card, HANDOFF §5), that loads it with `Cards.get("<Id>")` and checks its effect through `CardBuild` (or `Curse` for a Curse). Copy the style of `tests/unit/server/Cards/CardBuild.spec.luau`.
5. Run `jest-roblox`. A mistake fails with the card id and the field, for example `Card configs are broken (1): Zoomies: effects[1]: unknown field mull`.

Anything the format can't say (a new stat, a new kind of drop, a new curse mark, a new effect kind) is a one-line request to the programmer in your PR. Don't add it to `CardTypes.luau` yourself: each one needs server code.

## Card fields

| Field | Value |
|---|---|
| `id` | PascalCase, same as the file name. This is the `CardId` in remotes and saves; never rename a shipped card. |
| `name` | What the card frame shows, up to 28 characters: `"Vampire Fangs (Plastic)"`. |
| `rarity` | `"Mid"`, `"Based"`, `"Goated"`, `"AuraFarmer"` or `"Brainrot"`. The UI turns these into the tier names (Meme Mode). |
| `type` | `"Upgrade"` (passive, all match) or `"Curse"` (hits the Leader, one round at most). |
| `target` | `"Self"` on an Upgrade, `"Leader"` on a Curse. |
| `text` | The one line a player reads, up to 80 characters: `"Heal 20% of damage dealt"`. Keep the numbers the same as the effects. |
| `effects` | A list of one or more effects. |

## Effect kinds

| `kind` | Fields | Example (plan card) |
|---|---|---|
| `stat` | `stat`, and exactly one of `add` (plus a number) or `mul` (times a number) | `{ kind = "stat", stat = "MaxHealth", add = 25 }` (Thicc Skin); `{ kind = "stat", stat = "MoveSpeed", mul = 1.2 }` (Zoomies) |
| `onHit` | `healFraction`, above 0 and at most 1 | `{ kind = "onHit", healFraction = 0.2 }` (Vampire Fangs) |
| `onDodge` | `drop` (`"BananaPeel"`), `spinSeconds` | `{ kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 }` (Banana Drop) |
| `jump` | `airJumps`, a whole number | `{ kind = "jump", airJumps = 1 }` (Triple Jump) |
| `shield` | `amount` (HP at round start) | `{ kind = "shield", amount = 30 }` (Bubble Wrap Armor) |
| `streak` | `everySeconds`, `bonus`, `maxBonus` (0.05 = 5% damage) | `{ kind = "streak", everySeconds = 3, bonus = 0.05, maxBonus = 0.3 }` (Mewing Streak) |
| `curse` (Curse cards only) | `stat` with `add` or `mul`, and/or `mark` (`"SauceTrail"`); exactly one of `seconds` (60 at most) or `uses` (needs a `stat`) | `{ kind = "curse", stat = "ReloadTime", mul = 1.5, uses = 2 }` (Butter Fingers); `{ kind = "curse", mark = "SauceTrail", seconds = 10 }` (Sauce Trail) |

Stats: `MoveSpeed`, `JumpHeight`, `Damage`, `MaxHealth`, `FireRate` (shots per second), `MagSize`, `ReloadTime` (seconds, so `mul = 0.6` is a faster reload), `ProjectileSpeed`. `+20%` is `mul = 1.2`, `-10%` is `mul = 0.9`.

## How cards stack

- A stat is `(base + every add) * every mul`, never below 0.
- The 1st and 2nd copy of the same card count in full. Every copy after that counts half: `+25` becomes `+12.5`, `x1.2` becomes `x1.1`.
- The same rule adds up heal, shield, air jumps (rounded down) and streak bonuses across copies.
- Banana Drop's spin doesn't get longer with more copies: the longest copy wins, so nobody loses control for longer.
- Curse cards don't go into the picker's build. They run on the Leader through `Curse`.
