--!strict
-- A player's card build (#5): folds the Upgrade cards a player owns into numbers that combat, movement and the round
-- loop read. One server handler per effect kind (HANDLERS below, plus the query function under it). Curse cards are
-- skipped here: they hit the Leader through Curse.luau.
-- Stacking: every copy of a card adds its numbers, copies after the 2nd count half (ModifierStack.copyWeight). The
-- exceptions are the onDodge spin, which takes the longest copy so more copies never mean longer control loss, and the
-- underdog bonus and the slow fall (#205), which count the 1st copy only, and wall bounces (#206), which count the first 2.
-- Card levels (#107): each card counts at the player's level for it (shared/Cards/CardLevels: +2% of the card's own
-- effect per level past 1). Bots and leavers' slots pass no levels, so their cards count as written.
-- Pure: no services, no state outside the build. Callers pass a list of cards from the catalog (Cards.get).
-- Spec: tests/unit/server/Cards/CardBuild.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardLevels = require(ReplicatedStorage.Shared.Cards.CardLevels)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local ModifierStack = require(script.Parent.ModifierStack)

type Card = CardTypes.Card

-- A player's card levels by card id (#107); a card not in it is level 1.
export type Levels = { [string]: number }

export type DodgeDrop = { drop: CardTypes.DodgeDrop, spinSeconds: number }

type Heal = { perSecond: number, waitSeconds: number, restartsOn: CardTypes.HealRestart } -- weighted by copy

type Underdog = { bonus: number, maxBonus: number }

type FarDamage = { bonus: number, beyond: number }

type Streak = { everySeconds: number, bonus: number, maxBonus: number, weight: number }

export type Build = {
	stats: { [CardTypes.StatName]: { ModifierStack.Modifier } },
	healFraction: number,
	airJumps: number,
	shield: number,
	streaks: { Streak },
	heals: { Heal },
	lastTwo: number, -- #205: the damage bonus while exactly 2 players are left, over every copy
	underdogs: { Underdog }, -- #205: per round win behind the Leader; one per card, whatever its copies
	farDamages: { FarDamage }, -- #310: weighted by copy
	fallSpeedCut: number, -- #205: how much slower a fall is while jump is held; the 1st copy only
	wallBounces: number, -- #206: how many walls a shot turns off; the first 2 copies only
	drops: { [CardTypes.DodgeDrop]: number }, -- longest spin per drop
	weapon: string?, -- #177: the slot 2 weapon from the latest weapon card; nil: the starter only
}

-- A usable number for damage and times, or 0 for anything negative, NaN or infinite.
local function sane(value: number): number
	return if value == value and value > 0 and value ~= math.huge then value else 0
end

-- One handler per Upgrade effect kind: adds one effect of the `copy`th copy of its card to the build.
-- Each casts the effect to its own kind's type, so strict mode checks the fields it reads.
local HANDLERS: { [string]: (build: Build, effect: CardTypes.Effect, copy: number) -> () } = {
	stat = function(build, effect, copy)
		local stat = effect :: CardTypes.StatEffect
		local list = build.stats[stat.stat] or {}
		table.insert(list, { add = stat.add, mul = stat.mul, copy = copy })
		build.stats[stat.stat] = list
	end,
	onHit = function(build, effect, copy)
		build.healFraction += (effect :: CardTypes.OnHitEffect).healFraction * ModifierStack.copyWeight(copy)
	end,
	onDodge = function(build, effect, _copy)
		local dodge = effect :: CardTypes.OnDodgeEffect
		build.drops[dodge.drop] = math.max(build.drops[dodge.drop] or 0, dodge.spinSeconds)
	end,
	jump = function(build, effect, copy)
		build.airJumps += (effect :: CardTypes.JumpEffect).airJumps * ModifierStack.copyWeight(copy)
	end,
	shield = function(build, effect, copy)
		build.shield += (effect :: CardTypes.ShieldEffect).amount * ModifierStack.copyWeight(copy)
	end,
	-- #177: the later weapon card replaces slot 2 (cards come in the order they were picked or played).
	weapon = function(build, effect, _copy)
		build.weapon = (effect :: CardTypes.WeaponEffect).weapon
	end,
	streak = function(build, effect, copy)
		local streak = effect :: CardTypes.StreakEffect
		table.insert(build.streaks, {
			everySeconds = streak.everySeconds,
			bonus = streak.bonus,
			maxBonus = streak.maxBonus,
			weight = ModifierStack.copyWeight(copy),
		})
	end,
	heal = function(build, effect, copy)
		local heal = effect :: CardTypes.HealEffect
		table.insert(build.heals, {
			perSecond = heal.perSecond * ModifierStack.copyWeight(copy),
			waitSeconds = heal.waitSeconds,
			restartsOn = heal.restartsOn,
		})
	end,
	lastTwo = function(build, effect, copy)
		build.lastTwo += (effect :: CardTypes.LastTwoEffect).bonus * ModifierStack.copyWeight(copy)
	end,
	underdog = function(build, effect, copy)
		if copy == 1 then
			local underdog = effect :: CardTypes.UnderdogEffect
			table.insert(build.underdogs, { bonus = underdog.bonus, maxBonus = underdog.maxBonus })
		end
	end,
	farDamage = function(build, effect, copy)
		local far = effect :: CardTypes.FarDamageEffect
		table.insert(build.farDamages, { bonus = far.bonus * ModifierStack.copyWeight(copy), beyond = far.beyond })
	end,
	glide = function(build, effect, copy)
		if copy == 1 then
			build.fallSpeedCut = math.max(build.fallSpeedCut, (effect :: CardTypes.GlideEffect).fallSpeedCut)
		end
	end,
	bounce = function(build, effect, copy)
		if ModifierStack.copyWeight(copy) == 1 then
			build.wallBounces += (effect :: CardTypes.BounceEffect).wallBounces
		end
	end,
}

local CardBuild = {}

function CardBuild.new(cards: { Card }, levels: Levels?): Build
	local build: Build = {
		stats = {},
		healFraction = 0,
		airJumps = 0,
		shield = 0,
		streaks = {},
		heals = {},
		lastTwo = 0,
		underdogs = {},
		farDamages = {},
		fallSpeedCut = 0,
		wallBounces = 0,
		drops = {},
	}
	local copiesSeen: { [string]: number } = {}
	for _, card in cards do
		if card.type ~= "Upgrade" then
			continue
		end
		local copy = (copiesSeen[card.id] or 0) + 1
		copiesSeen[card.id] = copy
		local level = if levels then levels[card.id] or 1 else 1
		for _, effect in card.effects do
			local handler = HANDLERS[effect.kind]
			assert(handler, `{card.id}: no handler for effect kind {effect.kind}`)
			handler(build, CardLevels.effect(effect, level), copy)
		end
	end
	return build
end

-- stat: the stat after the modifier stack.
function CardBuild.stat(build: Build, stat: CardTypes.StatName, base: number): number
	return ModifierStack.resolve(base, build.stats[stat] or {})
end

-- onHit: health to give back after dealing `damage`: the `dealt` from `absorb`, so damage into a shield counts.
-- Never more than the damage.
function CardBuild.healOnHit(build: Build, damage: number): number
	return sane(damage) * math.min(build.healFraction, 1)
end

-- onDodge: what one dodge leaves behind (world code spawns it).
function CardBuild.dodgeDrops(build: Build): { DodgeDrop }
	local drops: { DodgeDrop } = {}
	for drop, spinSeconds in build.drops do
		table.insert(drops, { drop = drop :: CardTypes.DodgeDrop, spinSeconds = spinSeconds })
	end
	return drops
end

-- weapon (#177): the card weapon in slot 2, or nil when the player holds only the starter. Combat checks it before it
-- lets a player hold or pick that weapon.
function CardBuild.weapon(build: Build): string?
	return build.weapon
end

-- jump: extra jumps allowed in the air.
function CardBuild.airJumps(build: Build): number
	return math.floor(build.airJumps)
end

-- shield: shield HP at round start.
function CardBuild.roundStartShield(build: Build): number
	return build.shield
end

-- shield: splits incoming damage between the shield and health. Returns (damage to health, shield left, damage
-- dealt). A hit the shield takes, in part or whole, is still a hit (person's decision): the attacker's
-- `healOnHit` gets `dealt`, shield part included, and any hit with `dealt > 0` restarts the victim's streak.
function CardBuild.absorb(shield: number, damage: number): (number, number, number)
	local hit = sane(damage)
	local blocked = math.min(sane(shield), hit)
	return hit - blocked, sane(shield) - blocked, hit
end

-- streak: the damage multiplier after `secondsSinceHit` (since the last hit taken, a fully shielded one included,
-- or round start). Combat multiplies it onto the Damage stat.
function CardBuild.streakMultiplier(build: Build, secondsSinceHit: number): number
	local seconds = sane(secondsSinceHit)
	local bonus = 0
	for _, streak in build.streaks do
		local steps = math.floor(seconds / streak.everySeconds)
		bonus += math.min(steps * streak.bonus, streak.maxBonus) * streak.weight
	end
	return 1 + bonus
end

-- lastTwo (#205): the damage multiplier with `playersLeft` still in the round. Combat multiplies it on like a streak.
function CardBuild.lastTwoMultiplier(build: Build, playersLeft: number): number
	return if playersLeft == 2 then 1 + build.lastTwo else 1
end

-- underdog (#205): the damage and move speed bonus (0.15 = 15%) for a player `winsBehind` round wins behind the Leader.
function CardBuild.underdogBonus(build: Build, winsBehind: number): number
	local bonus = 0
	for _, underdog in build.underdogs do
		bonus += math.min(sane(winsBehind) * underdog.bonus, underdog.maxBonus)
	end
	return bonus
end

-- farDamage (#310): the damage multiplier on a player `distance` studs away.
function CardBuild.farDamageMultiplier(build: Build, distance: number): number
	local bonus = 0
	for _, far in build.farDamages do
		if distance > far.beyond then
			bonus += far.bonus
		end
	end
	return 1 + bonus
end

-- glide (#205): how much slower a fall is while jump is held (0.75 = 75%).
function CardBuild.fallSpeedCut(build: Build): number
	return build.fallSpeedCut
end

-- bounce (#206): how many walls each of this player's shots turns off.
function CardBuild.wallBounces(build: Build): number
	return build.wallBounces
end

-- heal (#105): the HP one tick of `tickSeconds` gives back, from the seconds since the body last moved and last shot:
-- each healing card counts the part of the tick after its own wait. 0 for bad times.
function CardBuild.healTick(build: Build, sinceMoved: number, sinceShot: number, tickSeconds: number): number
	local total = 0
	for _, heal in build.heals do
		local since = sane(if heal.restartsOn == "Moving" then sinceMoved else sinceShot)
		total += heal.perSecond * math.clamp(since - heal.waitSeconds, 0, sane(tickSeconds))
	end
	return total
end

return table.freeze(CardBuild)
