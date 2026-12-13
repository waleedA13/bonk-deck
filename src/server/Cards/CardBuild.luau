--!strict
-- A player's card build (#5): folds the Upgrade cards a player owns into numbers that combat, movement and the round
-- loop read. One server handler per effect kind (HANDLERS below, plus the query function under it). Curse cards are
-- skipped here: they hit the Leader through Curse.luau.
-- Stacking: every copy of a card adds its numbers, copies after the 2nd count half (ModifierStack.copyWeight). The
-- one exception is the onDodge spin, which takes the longest copy so more copies never mean longer control loss.
-- Pure: no services, no state outside the build. Callers pass a list of cards from the catalog (Cards.get).
-- Spec: tests/unit/server/Cards/CardBuild.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local ModifierStack = require(script.Parent.ModifierStack)

type Card = CardTypes.Card

export type DodgeDrop = { drop: CardTypes.DodgeDrop, spinSeconds: number }

type Streak = { everySeconds: number, bonus: number, maxBonus: number, weight: number }

export type Build = {
	stats: { [CardTypes.StatName]: { ModifierStack.Modifier } },
	healFraction: number,
	airJumps: number,
	shield: number,
	streaks: { Streak },
	drops: { [CardTypes.DodgeDrop]: number }, -- longest spin per drop
}

-- A usable number for damage and times, or 0 for anything negative, NaN or infinite.
local function sane(value: number): number
	return if value == value and value > 0 and value ~= math.huge then value else 0
end

-- One handler per Upgrade effect kind: adds one effect of the `copy`th copy of its card to the build.
local HANDLERS: { [string]: (build: Build, effect: any, copy: number) -> () } = {
	stat = function(build, effect, copy)
		local list = build.stats[effect.stat] or {}
		table.insert(list, { add = effect.add, mul = effect.mul, copy = copy })
		build.stats[effect.stat] = list
	end,
	onHit = function(build, effect, copy)
		build.healFraction += effect.healFraction * ModifierStack.copyWeight(copy)
	end,
	onDodge = function(build, effect, _copy)
		build.drops[effect.drop] = math.max(build.drops[effect.drop] or 0, effect.spinSeconds)
	end,
	jump = function(build, effect, copy)
		build.airJumps += effect.airJumps * ModifierStack.copyWeight(copy)
	end,
	shield = function(build, effect, copy)
		build.shield += effect.amount * ModifierStack.copyWeight(copy)
	end,
	streak = function(build, effect, copy)
		table.insert(build.streaks, {
			everySeconds = effect.everySeconds,
			bonus = effect.bonus,
			maxBonus = effect.maxBonus,
			weight = ModifierStack.copyWeight(copy),
		})
	end,
}

local CardBuild = {}

function CardBuild.new(cards: { Card }): Build
	local build: Build = { stats = {}, healFraction = 0, airJumps = 0, shield = 0, streaks = {}, drops = {} }
	local copiesSeen: { [string]: number } = {}
	for _, card in cards do
		if card.type ~= "Upgrade" then
			continue
		end
		local copy = (copiesSeen[card.id] or 0) + 1
		copiesSeen[card.id] = copy
		for _, effect in card.effects do
			local handler = HANDLERS[effect.kind]
			assert(handler, `{card.id}: no handler for effect kind {effect.kind}`)
			handler(build, effect, copy)
		end
	end
	return build
end

-- stat: the stat after the modifier stack.
function CardBuild.stat(build: Build, stat: CardTypes.StatName, base: number): number
	return ModifierStack.resolve(base, build.stats[stat] or {})
end

-- onHit: health to give back after dealing `damage`. Never more than the damage.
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

-- jump: extra jumps allowed in the air.
function CardBuild.airJumps(build: Build): number
	return math.floor(build.airJumps)
end

-- shield: shield HP at round start.
function CardBuild.roundStartShield(build: Build): number
	return build.shield
end

-- shield: splits incoming damage between the shield and health. Returns (damage to health, shield left).
function CardBuild.absorb(shield: number, damage: number): (number, number)
	local hit = sane(damage)
	local blocked = math.min(sane(shield), hit)
	return hit - blocked, sane(shield) - blocked
end

-- streak: the damage multiplier after `secondsWithoutDamage` (since the last hit taken, or round start).
-- Combat multiplies it onto the Damage stat.
function CardBuild.streakMultiplier(build: Build, secondsWithoutDamage: number): number
	local seconds = sane(secondsWithoutDamage)
	local bonus = 0
	for _, streak in build.streaks do
		local steps = math.floor(seconds / streak.everySeconds)
		bonus += math.min(steps * streak.bonus, streak.maxBonus) * streak.weight
	end
	return 1 + bonus
end

return table.freeze(CardBuild)
