--!strict
-- How much a card helps in a straight fight (#26): a seeded duel simulation on the real weapon stats, card stacking
-- and hit multipliers. Two fighters face each other and fire as fast as their weapon allows; each shot hits with
-- `hitChance`, a hit is a headshot with `headChance`. Magazines, reloads, the 2x last noodle, the hit caps,
-- health, shields, heal on hit, streaks, Butter Fingers, Main Character Energy (a duel is the last two players, so it
-- always counts: too much for a round of several fights) and Underdog Arc's damage (#205) are all counted. `fight`
-- plays one fight and hands back what each fighter has left (shield, cursed reloads spent, time unhit, ammo), so a
-- round of several fights doesn't refill them.
--
-- What it can't see: movement (Zoomies, Moon Shoes, Triple Jump, Gravity Is Optional, Underdog Arc's speed), dodge drops (Banana Drop), marks (Sauce Trail), ambushes (Mewing Streak: in a straight trade the
-- bonus is gone at the first hit taken), healing over time (Hot Spring: a duel doesn't know who stands still; Snack
-- Break: nobody here stops shooting), walls (Bouncy Bullets), cover, the storm and more than two players.
-- The two stand `Options.distance` studs apart the whole fight (#310: weapons get weaker far away, and Rocket Noodles
-- only counts there). Both hit as often at any distance, which real players don't.
-- `cardValue` says nil for a card that only does those things. Use it to rank cards against each other and to catch
-- outliers, not as a promise of real win rates.
--
-- Pure. Spec: tests/unit/shared/Cards/CardPower.spec.luau; the rarity bands: CardBalance.spec.luau.
local Cards = require(script.Parent)
local CardTypes = require(script.Parent.CardTypes)
local Stacking = require(script.Parent.Stacking)
local WeaponConfig = require(script.Parent.Parent.Weapons.WeaponConfig)

local CardPower = {}

export type Fighter = {
	weapon: string, -- a WeaponConfig weapon id; a weapon card in `cards` swaps it, the latest one winning (#177)
	cards: { string }, -- Upgrade card ids held, one entry per copy
	curses: { string }?, -- Curse card ids on this fighter (they are the Leader)
	hitChance: number?, -- this fighter's aim, in place of Options.hitChance (a better or worse player)
	carry: Carry?, -- what an earlier fight this round left them; nil: a fresh spawn
	winsBehind: number?, -- round wins behind the Leader (Underdog Arc, #205); nil: 0
}

-- What a fighter has left after a fight, for their next fight in the same round. Health isn't kept: the plan's FFA
-- has players heal between fights only through cards, and the winner of a fight here starts the next one full.
export type Carry = {
	shield: number, -- shield points left (Bubble Wrap Armor is given once per spawn)
	reloads: number, -- reloads done this round (Butter Fingers slows the first `uses` of them)
	sinceHit: number, -- seconds since this fighter was last hit
	ammo: number, -- shots left in the magazine
}

export type Options = {
	hitChance: number, -- share of shots that hit
	headChance: number, -- share of hits that are headshots
	streakSeconds: number, -- seconds each fighter has gone unhit when the duel starts (Mewing Streak)
	maxSeconds: number, -- a duel still going after this long is a draw
	distance: number?, -- studs between the fighters (#310); nil: close up, full damage
	winsBehind: number?, -- cardValue only: how far behind the Leader it prices a card; nil: MEASURED_WINS_BEHIND
}

-- A fighter's numbers once their cards are counted. The PascalCase fields are the card stats.
export type Stats = {
	Damage: number,
	FireRate: number,
	MagSize: number,
	ReloadTime: number,
	falloff: WeaponConfig.Falloff?, -- #310
	lastShotMultiplier: number,
	headshotMultiplier: number,
	maxHealth: number,
	shield: number,
	healFraction: number,
	airJumps: number,
	streaks: { { everySeconds: number, bonus: number, maxBonus: number, weight: number } },
	damageBonus: number, -- Main Character Energy and Underdog Arc (#205): multiplies every hit, like a streak
	farDamages: { { bonus: number, beyond: number } }, -- Rocket Noodles (#310), weighted by copy
	reloadCurses: { { mul: number, uses: number } }, -- Butter Fingers style: the next `uses` reloads take x`mul`
}

local BASE_HEALTH = 100 -- GDD
local MAX_HIT_MULTIPLIER = 2.5 -- CombatConfig.MaxHitMultiplier (server); the spec checks they match
local MAX_HIT_DAMAGE = 99 -- CombatConfig.MaxHitDamage (server, #205), checked the same way

local MEASURED_WINS_BEHIND = 2 -- where Underdog Arc reaches its max, so its rarity limit holds at its strongest

CardPower.MaxHitMultiplier = MAX_HIT_MULTIPLIER
CardPower.MaxHitDamage = MAX_HIT_DAMAGE

CardPower.Defaults = table.freeze({
	hitChance = 0.5, -- a moving target at mid range; both fighters the same, so it shifts values only a little
	headChance = 0.15,
	streakSeconds = 6, -- a fight starts a few seconds after the last one ended
	maxSeconds = 30,
} :: Options)

local STAT_NAMES: { CardTypes.StatName } = { "Damage", "FireRate", "MagSize", "ReloadTime" }

-- The same rule as the server's ModifierStack.resolve: (base + sum(add)) * product(mul), weighted by copy.
local function resolve(base: number, modifiers: { { add: number?, mul: number?, copy: number } }): number
	local added, multiplier = 0, 1
	for _, modifier in modifiers do
		local weight = Stacking.copyWeight(modifier.copy)
		if modifier.add then
			added += modifier.add * weight
		end
		if modifier.mul then
			multiplier *= 1 + (modifier.mul - 1) * weight
		end
	end
	return math.max(0, (base + added) * multiplier)
end

-- The weapon a fighter fires: the latest weapon card's (#177, as CardBuild.weapon), else their own.
function CardPower.weaponOf(fighter: Fighter): string
	local weaponId = fighter.weapon
	for _, id in fighter.cards do
		local card = Cards.get(id)
		if card then
			for _, effect in card.effects do
				if effect.kind == "weapon" then
					weaponId = (effect :: CardTypes.WeaponEffect).weapon
				end
			end
		end
	end
	return weaponId
end

function CardPower.stats(fighter: Fighter): Stats
	local weaponId = CardPower.weaponOf(fighter)
	local weapon = WeaponConfig.Weapons[weaponId]
	assert(weapon, `CardPower: unknown weapon {weaponId}`)
	local modifiers: { [string]: { { add: number?, mul: number?, copy: number } } } = {}
	local copies: { [string]: number } = {}
	local healthAdds: { { add: number?, mul: number?, copy: number } } = {}
	local stats = {
		lastShotMultiplier = weapon.lastShotMultiplier,
		headshotMultiplier = weapon.headshotMultiplier,
		shield = 0,
		healFraction = 0,
		airJumps = 0,
		streaks = {},
		damageBonus = 1,
		falloff = weapon.falloff,
		farDamages = {},
		reloadCurses = {},
	}
	local lastTwo, behind = 0, 0
	for _, id in fighter.cards do
		local card = Cards.get(id)
		assert(card, `CardPower: unknown card {id}`)
		copies[id] = (copies[id] or 0) + 1
		local copy = copies[id]
		local weight = Stacking.copyWeight(copy)
		for _, effect in card.effects do
			if effect.kind == "stat" then
				local stat = effect :: CardTypes.StatEffect
				local list = if stat.stat == "MaxHealth" then healthAdds else (modifiers[stat.stat] or {})
				table.insert(list, { add = stat.add, mul = stat.mul, copy = copy })
				if stat.stat ~= "MaxHealth" then
					modifiers[stat.stat] = list
				end
			elseif effect.kind == "shield" then
				stats.shield += (effect :: CardTypes.ShieldEffect).amount * weight
			elseif effect.kind == "onHit" then
				stats.healFraction += (effect :: CardTypes.OnHitEffect).healFraction * weight
			elseif effect.kind == "jump" then
				stats.airJumps += (effect :: CardTypes.JumpEffect).airJumps * weight
			elseif effect.kind == "streak" then
				local streak = effect :: CardTypes.StreakEffect
				table.insert(stats.streaks, {
					everySeconds = streak.everySeconds,
					bonus = streak.bonus,
					maxBonus = streak.maxBonus,
					weight = weight,
				})
			elseif effect.kind == "lastTwo" then
				lastTwo += (effect :: CardTypes.LastTwoEffect).bonus * weight -- a duel is the last two
			elseif effect.kind == "farDamage" then
				local far = effect :: CardTypes.FarDamageEffect
				table.insert(stats.farDamages, { bonus = far.bonus * weight, beyond = far.beyond })
			elseif effect.kind == "underdog" and copy == 1 then
				local underdog = effect :: CardTypes.UnderdogEffect
				behind += math.min((fighter.winsBehind or 0) * underdog.bonus, underdog.maxBonus)
			end
		end
	end
	stats.damageBonus = (1 + lastTwo) * (1 + behind)
	local curses: { string } = fighter.curses or {}
	local seen: { [string]: boolean } = {}
	for _, id in curses do
		if seen[id] then
			continue -- a repeated Curse refreshes on the server (Curse.apply), it doesn't stack
		end
		seen[id] = true
		local card = Cards.get(id)
		assert(card, `CardPower: unknown card {id}`)
		for _, effect in card.effects do
			local curse = effect :: CardTypes.CurseEffect
			if curse.kind == "curse" and curse.stat == "ReloadTime" and curse.mul then
				table.insert(stats.reloadCurses, { mul = curse.mul, uses = curse.uses or math.huge })
			elseif curse.kind == "curse" and curse.stat then
				modifiers[curse.stat] = modifiers[curse.stat] or {}
				table.insert(modifiers[curse.stat], { add = curse.add, mul = curse.mul, copy = 1 })
			end
		end
	end
	for _, name in STAT_NAMES do
		(stats :: any)[name] = resolve((weapon :: any)[name], modifiers[name] or {})
	end
	local result = stats :: any
	result.MagSize = math.max(1, math.floor(result.MagSize))
	result.maxHealth = resolve(BASE_HEALTH, healthAdds)
	result.healFraction = math.min(result.healFraction, 1)
	return result :: Stats
end

type Live = {
	stats: Stats,
	hitChance: number,
	health: number,
	shield: number,
	ammo: number,
	nextShot: number,
	lastHitAt: number,
	reloads: number,
}

local function live(stats: Stats, fighter: Fighter, startAt: number, options: Options): Live
	local carry = fighter.carry
	return {
		stats = stats,
		hitChance = fighter.hitChance or options.hitChance,
		health = stats.maxHealth,
		shield = if carry then math.min(carry.shield, stats.shield) else stats.shield,
		ammo = if carry then math.clamp(carry.ammo, 1, stats.MagSize) else stats.MagSize,
		nextShot = startAt,
		lastHitAt = -(if carry then carry.sinceHit else options.streakSeconds),
		reloads = if carry then carry.reloads else 0,
	}
end

local function leftOf(fighter: Live, now: number): Carry
	return {
		shield = fighter.shield,
		reloads = fighter.reloads,
		sinceHit = math.max(0, now - fighter.lastHitAt),
		ammo = fighter.ammo,
	}
end

local function streakMultiplier(stats: Stats, secondsSinceHit: number): number
	local bonus = 0
	for _, streak in stats.streaks do
		local steps = math.floor(math.max(0, secondsSinceHit) / streak.everySeconds)
		bonus += math.min(steps * streak.bonus, streak.maxBonus) * streak.weight
	end
	return 1 + bonus
end

-- The damage of one hit `distance` studs away, as the server's WeaponStats.damageAt (the spec checks they match). Only
-- for cards that multiply damage, which is all of them today: a card with flat damage would also need the server's order.
function CardPower.damageAt(stats: Stats, distance: number): number
	local bonus = 0
	for _, far in stats.farDamages do
		if distance > far.beyond then
			bonus += far.bonus
		end
	end
	return WeaponConfig.damageAt(stats, distance) * (1 + bonus)
end

local function reloadTime(shooter: Live): number
	local seconds = shooter.stats.ReloadTime
	for _, curse in shooter.stats.reloadCurses do
		if shooter.reloads < curse.uses then
			seconds *= curse.mul
		end
	end
	shooter.reloads += 1
	return seconds
end

-- One shot from `shooter` at `target` at time `t`.
local function shoot(shooter: Live, target: Live, t: number, rng: Random, options: Options)
	local stats = shooter.stats
	shooter.ammo -= 1
	local boosted = shooter.ammo == 0 and stats.lastShotMultiplier > 1
	if shooter.ammo == 0 then
		shooter.ammo = stats.MagSize
		shooter.nextShot = t + math.max(1 / stats.FireRate, reloadTime(shooter))
	else
		shooter.nextShot = t + 1 / stats.FireRate
	end
	if rng:NextNumber() >= shooter.hitChance then
		return
	end
	local head = rng:NextNumber() < options.headChance
	local multiplier = (if boosted then stats.lastShotMultiplier else 1)
		* (if head then stats.headshotMultiplier else 1)
	local uncapped = CardPower.damageAt(stats, options.distance or 0)
		* math.min(multiplier, MAX_HIT_MULTIPLIER)
		* streakMultiplier(stats, t - shooter.lastHitAt)
		* stats.damageBonus
	local damage = math.min(uncapped, MAX_HIT_DAMAGE)
	local blocked = math.min(target.shield, damage)
	target.shield -= blocked
	target.health -= damage - blocked
	target.lastHitAt = t
	shooter.health = math.min(stats.maxHealth, shooter.health + damage * stats.healFraction)
end

-- One fight: 1 if `a` wins, 0 if `b` wins, 0.5 for a draw (both down at once, or nobody down by `maxSeconds`), and
-- what each has left at the end.
local function play(a: Stats, fa: Fighter, b: Stats, fb: Fighter, rng: Random, options: Options): (number, Carry, Carry)
	local reaction = 0.25 -- who sees whom first: a random head start of up to this many seconds
	local x = live(a, fa, rng:NextNumber() * reaction, options)
	local y = live(b, fb, rng:NextNumber() * reaction, options)
	while true do
		local t = math.min(x.nextShot, y.nextShot)
		local result: number? = nil
		if t > options.maxSeconds then
			result = 0.5
		else
			if x.nextShot == t then
				shoot(x, y, t, rng, options)
			end
			if y.nextShot == t and y.health > 0 then
				shoot(y, x, t, rng, options)
			end
			if x.health <= 0 and y.health <= 0 then
				result = 0.5
			elseif y.health <= 0 then
				result = 1
			elseif x.health <= 0 then
				result = 0
			end
		end
		if result then
			local now = math.min(t, options.maxSeconds)
			return result, leftOf(x, now), leftOf(y, now)
		end
	end
end

-- One fight between `a` and `b`, each starting from their `carry` (nil: fresh). Returns `a`'s result (1, 0.5 or 0)
-- and what `a` and `b` have left, to pass as their `carry` into their next fight this round.
function CardPower.fight(a: Fighter, b: Fighter, rng: Random, options: Options?): (number, Carry, Carry)
	return play(CardPower.stats(a), a, CardPower.stats(b), b, rng, options or CardPower.Defaults)
end

-- `a`'s share of `trials` fights against `b`, every one starting from the fighters' `carry`.
function CardPower.duel(a: Fighter, b: Fighter, rng: Random, trials: number, options: Options?): number
	local opts = options or CardPower.Defaults
	local sa, sb = CardPower.stats(a), CardPower.stats(b)
	local won = 0
	for _ = 1, trials do
		won += (play(sa, a, sb, b, rng, opts))
	end
	return won / trials
end

-- How much better `a` does against `them` than `b` does: a's share of fights minus b's. Each trial plays both fights on
-- one seed, so they roll the same dice and the difference is the fighters, not the luck. Identical fighters give
-- exactly 0.
function CardPower.edge(a: Fighter, b: Fighter, them: Fighter, rng: Random, trials: number, options: Options?): number
	local opts = options or CardPower.Defaults
	local sa, sb, st = CardPower.stats(a), CardPower.stats(b), CardPower.stats(them)
	local total = 0
	for _ = 1, trials do
		local seed = rng:NextInteger(0, 2 ^ 31 - 1)
		total += play(sa, a, st, them, Random.new(seed), opts) - play(sb, b, st, them, Random.new(seed), opts)
	end
	return total / trials
end

-- Can the duel see what this card does?
-- `distance`: how far apart the two stand, if anyone says; a card that only works far away has no price without it (#310).
function CardPower.measurable(card: CardTypes.Card, distance: number?): boolean
	for _, effect in card.effects do
		if effect.kind == "stat" then
			local stat = (effect :: CardTypes.StatEffect).stat
			if stat ~= "MoveSpeed" and stat ~= "JumpHeight" then
				return true
			end
		elseif effect.kind == "shield" or effect.kind == "onHit" then
			return true
		elseif effect.kind == "curse" and (effect :: CardTypes.CurseEffect).stat ~= nil then
			return true
		elseif effect.kind == "lastTwo" or effect.kind == "underdog" then
			return true -- #205: the damage; the duel can't see Underdog Arc's move speed
		elseif effect.kind == "farDamage" then
			if distance then
				return true
			end
		elseif effect.kind == "weapon" then
			return true -- #177: the duel fires the card's weapon instead of the starter
		end
	end
	return false
end

-- The share of duels a card adds (an Upgrade, on its holder) or takes away (a Curse, on its target), against the same
-- build without it, averaged over every weapon pairing (WeaponConfig.Order: the starter and both card weapons, #177).
-- A weapon card (#177) is measured from the starter only: the same fighter with the starter against with the card's
-- weapon, against every weapon. 0.1 means 50% becomes 60%. nil: the duel can't see it.
-- Underdog Arc (#205) is priced 2 wins behind, its most, unless `options.winsBehind` says otherwise.
-- `holding` is what the fighter already has (one copy each by default: none).
function CardPower.cardValue(id: string, rng: Random, trials: number, holding: { string }?, options: Options?): number?
	local card = Cards.get(id)
	if not card or not CardPower.measurable(card, options and options.distance) then
		return nil
	end
	local isWeapon = card.effects[1] ~= nil and card.effects[1].kind == "weapon"
	local mineList: { string } = if isWeapon then { WeaponConfig.DefaultWeaponId } else WeaponConfig.Order
	local winsBehind = (options and options.winsBehind) or MEASURED_WINS_BEHIND
	local total, pairs = 0, 0
	for _, mine in mineList do
		for _, theirs in WeaponConfig.Order do
			local base: Fighter = { weapon = mine, cards = table.clone(holding or {}), winsBehind = winsBehind }
			local with: Fighter = { weapon = mine, cards = table.clone(holding or {}), winsBehind = winsBehind }
			if card.type == "Curse" then
				with.curses = { id }
			else
				table.insert(with.cards, id)
			end
			local them: Fighter = { weapon = theirs, cards = {} }
			total += CardPower.edge(with, base, them, rng, trials, options)
			pairs += 1
		end
	end
	return total / pairs
end

return table.freeze(CardPower)
