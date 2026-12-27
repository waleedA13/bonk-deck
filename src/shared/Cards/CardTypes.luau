--!strict
-- The card format (#5): the types every card file uses, and the lists the validator checks them against.
-- How to add a card: src/shared/Cards/README.md. Changing a list here changes what every card may say, so it goes
-- through the programmer (HANDOFF §5).

-- Tier ids. The words players see (and Meme Mode's plain names) belong to the UI, not to the card.
export type Rarity = "Mid" | "Based" | "Goated" | "AuraFarmer" | "Brainrot"

-- Upgrades are passive and stay for the match. Curses hit the Leader for one round at most. Gadgets: week 2.
export type CardType = "Upgrade" | "Curse"

-- Who a card affects. Fixed by its type: Upgrade -> Self, Curse -> Leader.
export type Target = "Self" | "Leader"

-- The characters that have, or will have, a card of their own (#105). Skins map to them in CharacterCards.
export type Character = "SirYapsalot" | "CapyBaraBa" | "LilRizzler"

-- The stats a `stat` effect can change. Combat (#4, #12) reads each one through the modifier stack.
export type StatName =
	"MoveSpeed" -- walk speed
	| "JumpHeight"
	| "Damage" -- per hit
	| "MaxHealth"
	| "FireRate" -- shots per second
	| "MagSize" -- shots per magazine (combat rounds down)
	| "ReloadTime" -- seconds, so a mul below 1 is a faster reload

-- What an `onDodge` effect leaves behind. A new drop needs world code first.
export type DodgeDrop = "BananaPeel"

-- A visible status a curse puts on the Leader. Clients draw it (feel). A new mark needs a visual first.
export type CurseMark = "SauceTrail"

-- One effect kind each, with one server handler each (src/server/Cards/). Exactly one of `add` and `mul`.
export type StatEffect = { kind: "stat", stat: StatName, add: number?, mul: number? }
-- Heal this fraction of the damage you deal (0 to 1).
export type OnHitEffect = { kind: "onHit", healFraction: number }
-- Each dodge leaves `drop`; an enemy who steps on it spins for `spinSeconds`.
export type OnDodgeEffect = { kind: "onDodge", drop: DodgeDrop, spinSeconds: number }
-- Extra jumps in the air (whole number).
export type JumpEffect = { kind: "jump", airJumps: number }
-- A shield of `amount` HP at round start, taken before health.
export type ShieldEffect = { kind: "shield", amount: number }
-- +`bonus` damage (0.05 = 5%) for every `everySeconds` without taking damage, up to `maxBonus`; lost when hit.
export type StreakEffect = { kind: "streak", everySeconds: number, bonus: number, maxBonus: number }
-- On the Leader: a stat change (`stat` with `add` or `mul`) and/or a `mark`, for `seconds` or for the next
-- `uses` reloads (`uses` needs stat ReloadTime, the one stat combat counts uses of). Exactly one of `seconds` and
-- `uses`. The same curse again refreshes it rather than stacking.
export type CurseEffect = {
	kind: "curse",
	stat: StatName?,
	add: number?,
	mul: number?,
	mark: CurseMark?,
	headScale: number?, -- #106: the head is this many times as big. Thrown Curses only: the draft's don't do it
	seconds: number?,
	uses: number?,
}

-- #177: puts `weapon` (a WeaponConfig id other than the starter) in the player's slot 2 and equips it with a full
-- magazine. Another weapon card replaces it; a 2nd copy of the same one adds nothing. Its numbers are the weapon's
-- own, never scaled by card levels.
export type WeaponEffect = { kind: "weapon", weapon: string }

-- #105: heals `perSecond` HP a second once `waitSeconds` have passed since the last `restartsOn`: "Moving" (Hot
-- Spring) or "Shooting" (an accepted shot; #205's Snack Break). Being hit doesn't restart it. The server heals in
-- ticks, never above max health and never outside the Storm circle.
export type HealRestart = "Moving" | "Shooting"
export type HealEffect = { kind: "heal", perSecond: number, waitSeconds: number, restartsOn: HealRestart }

-- #205, Main Character Energy: +`bonus` damage (0.35 = 35%) while exactly 2 players (bots count) are left in the round,
-- read when the shot lands.
export type LastTwoEffect = { kind: "lastTwo", bonus: number }

-- #205, Underdog Arc: +`bonus` damage and move speed for every round win behind the Leader at the start of the round,
-- up to `maxBonus`, until the round ends. Only the 1st copy counts.
export type UnderdogEffect = { kind: "underdog", bonus: number, maxBonus: number }

-- #205, Gravity Is Optional: a fall is `fallSpeedCut` slower (0.75 = 75%, so it takes 4 times as long) while jump is
-- held. Only the 1st copy counts.
export type GlideEffect = { kind: "glide", fallSpeedCut: number }

-- #310, Rocket Noodles: +`bonus` damage (0.45 = 45%) to a player more than `beyond` studs away, by the server's own
-- distance from its muzzle to the hit.
export type FarDamageEffect = { kind: "farDamage", bonus: number, beyond: number }

-- #206, Bouncy Bullets: your shots turn off `wallBounces` walls (a whole number) and keep the range they have left. Only
-- the first 2 copies count.
export type BounceEffect = { kind: "bounce", wallBounces: number }

export type Effect =
	StatEffect
	| OnHitEffect
	| OnDodgeEffect
	| JumpEffect
	| ShieldEffect
	| StreakEffect
	| CurseEffect
	| WeaponEffect
	| HealEffect
	| LastTwoEffect
	| UnderdogEffect
	| GlideEffect
	| FarDamageEffect
	| BounceEffect

export type Card = {
	id: string, -- PascalCase, the same as the file name; this is the CardId everywhere else
	name: string, -- shown on the card, at most NameMaxLength characters
	rarity: Rarity,
	type: CardType,
	target: Target,
	-- Optional hand-written flavour line, one line of at most TextMaxLength characters. The effect line players read
	-- ("+20% move speed") is generated from `effects` by CardText, so it always matches the numbers.
	flavour: string?,
	-- Optional card picture (#10): an uploaded Image as "rbxassetid://<id>". The UI decides how to draw it.
	image: string?,
	-- Set on a character card only (#105): dealt free every round to players of this character. Never in a deck, a
	-- pack, the draft or StarterCards.
	character: Character?,
	effects: { Effect },
}

return table.freeze({
	Rarities = table.freeze({ "Mid", "Based", "Goated", "AuraFarmer", "Brainrot" }),
	CardTypes = table.freeze({ "Upgrade", "Curse" }),
	Characters = table.freeze({ "SirYapsalot", "CapyBaraBa", "LilRizzler" }),
	TargetOf = table.freeze({ Upgrade = "Self", Curse = "Leader" }),
	Stats = table.freeze({
		"MoveSpeed",
		"JumpHeight",
		"Damage",
		"MaxHealth",
		"FireRate",
		"MagSize",
		"ReloadTime",
	}),
	DodgeDrops = table.freeze({ "BananaPeel" }),
	CurseMarks = table.freeze({ "SauceTrail" }),
	HealRestarts = table.freeze({ "Moving", "Shooting" }),
	CountedStats = table.freeze({ "ReloadTime" }), -- stats a `uses` curse can count
	NameMaxLength = 28,
	TextMaxLength = 80, -- flavour line and generated effect line
})
