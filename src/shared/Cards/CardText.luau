--!strict
-- The effect line every card shows (#5), generated from its data so it always matches what the card does. Number
-- first ("+20% move speed") so a player can read it at a glance and Roblox can translate the words around it. The
-- card's optional `flavour` line is separate and written by hand.
-- Pass the copy a player would get (owned + 1) to see what that copy adds: from the 3rd copy the halved numbers show.
-- All player-facing words are in WORDS below, in one place for translation.
-- Spec: tests/unit/shared/Cards/CardText.spec.luau

local CardTypes = require(script.Parent.CardTypes)
local Config = require(script.Parent.Parent.Config)
local Stacking = require(script.Parent.Stacking)
local WeaponConfig = require(script.Parent.Parent.Weapons.WeaponConfig)

local WORDS = table.freeze({
	stats = table.freeze({
		MoveSpeed = "move speed",
		JumpHeight = "jump height",
		Damage = "damage",
		MaxHealth = "max HP",
		FireRate = "fire rate",
		MagSize = "ammo",
		ReloadTime = "reload time",
	}),
	drops = table.freeze({ BananaPeel = "banana peel" }),
	marks = table.freeze({ SauceTrail = "leaves a sauce trail" }),
	leader = "the Leader",
	target = "the target",
	nothing = "No extra effect from another copy",
	-- #177: "Weapon: 20 damage, 4 shots/s, 12 ammo". No name: it is the card's title, and repeating it didn't fit the box.
	weapon = "Weapon",
	weaponDamage = "damage",
	weaponRate = "shots/s",
	weaponAmmo = "ammo",
	weaponLastShot = "last shot",
	weaponFar = "damage past", -- #310: "40% damage past 90 studs"
	studs = "studs",
	healWaits = table.freeze({ Moving = "standing still", Shooting = "without shooting" }),
})

-- A number for display: whole numbers without decimals, others to 2 places without trailing zeros.
local function number(value: number): string
	local rounded = math.round(value * 100) / 100
	if rounded % 1 == 0 then
		return string.format("%d", rounded)
	end
	return (string.gsub(string.format("%.2f", rounded), "0+$", ""))
end

local function signed(value: number): string
	return if value >= 0 then `+{number(value)}` else number(value)
end

local function percent(fraction: number): string
	return `{number(fraction * 100)}%`
end

-- "+20% move speed" from a change of 0.2 on a mul, or "+25 max HP" from an add.
local function statPhrase(stat: CardTypes.StatName, isMul: boolean, change: number): string
	local amount = if isMul then `{signed(change * 100)}%` else signed(change)
	return `{amount} {WORDS.stats[stat]}`
end

local CardText = {}

-- Who a Curse is on: a picked one is on the Leader, one thrown from the hand on any player (#106).
function CardText.cursed(handsOn: boolean): string
	return if handsOn then WORDS.target else WORDS.leader
end

local function curseLine(effect: CardTypes.CurseEffect): string
	local who = CardText.cursed(Config.Hands.Enabled)
	local looks: { string } = {}
	if effect.mark then
		table.insert(looks, `{who} {WORDS.marks[effect.mark]}`)
	end
	if effect.headScale then
		table.insert(looks, `{who}'s head is {number(effect.headScale)}x as big`)
	end
	local statPart: string? = nil
	if effect.stat then
		local isMul = effect.mul ~= nil
		local change = if isMul then (effect.mul :: number) - 1 else effect.add :: number
		local phrase = statPhrase(effect.stat, isMul, change)
		if effect.uses then
			local reloads = if effect.uses == 1 then "reload" else `{number(effect.uses)} reloads`
			statPart = `{phrase} on {who}'s next {reloads}`
		else
			statPart = `{phrase} on {who} for {number(effect.seconds :: number)} s`
		end
	end
	local look = table.concat(looks, " and ")
	if statPart then
		return if look == "" then statPart else `{statPart}, and {look}`
	end
	return `{number(effect.seconds :: number)} s: {look}`
end

-- "40% damage past 90 studs" (#310): how weak a weapon gets far away, and from where; nil for one that never does. On the
-- weapon's card, and in the Practice Range, since the starter pistol has no card.
function CardText.farLine(weaponId: string): string?
	local stats = WeaponConfig.Weapons[weaponId]
	local falloff = stats and stats.falloff
	if not falloff then
		return nil
	end
	return `{percent(falloff.share)} {WORDS.weaponFar} {number(falloff.far)} {WORDS.studs}`
end

-- "Weapon: 35 damage, 0.8 shots/s, 4 ammo, last shot x2": the weapon's own base numbers (Vee),
-- before any card or curse changes them.
local function weaponLine(effect: CardTypes.WeaponEffect): string
	local stats = WeaponConfig.Weapons[effect.weapon]
	if not stats then
		return `{WORDS.weapon}: {effect.weapon}`
	end
	local parts = {
		`{number(stats.Damage)} {WORDS.weaponDamage}`,
		`{number(stats.FireRate)} {WORDS.weaponRate}`,
		`{number(stats.MagSize)} {WORDS.weaponAmmo}`,
	}
	if stats.lastShotMultiplier > 1 then
		table.insert(parts, `{WORDS.weaponLastShot} x{number(stats.lastShotMultiplier)}`)
	end
	local far = CardText.farLine(effect.weapon)
	if far then
		table.insert(parts, far)
	end
	return `{WORDS.weapon}: {table.concat(parts, ", ")}`
end

-- One effect's words for the `copy`th copy, or nil when that copy adds nothing through it.
local function effectPhrase(effect: CardTypes.Effect, copy: number): string?
	if effect.kind == "curse" then
		return curseLine(effect)
	end
	local gain = Stacking.gain(effect, copy)
	if gain == 0 then
		return nil
	elseif effect.kind == "stat" then
		return statPhrase(effect.stat, effect.mul ~= nil, gain)
	elseif effect.kind == "onHit" then
		return `{percent(gain)} of the damage you deal heals you`
	elseif effect.kind == "onDodge" then
		return `{number(gain)} s spin for enemies who step on your dodge's {WORDS.drops[effect.drop]}`
	elseif effect.kind == "jump" then
		return `+{number(gain)} air jump{if gain == 1 then "" else "s"}`
	elseif effect.kind == "shield" then
		return `+{number(gain)} shield HP at round start`
	elseif effect.kind == "streak" then
		local max = effect.maxBonus * Stacking.copyWeight(copy)
		return `+{percent(gain)} damage per {number(effect.everySeconds)} s without being hit, max +{percent(max)}`
	elseif effect.kind == "weapon" then
		return weaponLine(effect)
	elseif effect.kind == "heal" then
		local wait = WORDS.healWaits[effect.restartsOn]
		return `+{number(gain)} HP per second after {number(effect.waitSeconds)} s {wait}`
	elseif effect.kind == "lastTwo" then
		return `+{percent(gain)} damage while only 2 players are left`
	elseif effect.kind == "underdog" then
		return `+{percent(gain)} damage and move speed per round behind, max +{percent(effect.maxBonus)}`
	elseif effect.kind == "glide" then
		return `-{percent(gain)} fall speed while you hold jump`
	elseif effect.kind == "farDamage" then
		return `+{percent(gain)} damage to players more than {number(effect.beyond)} {WORDS.studs} away`
	elseif effect.kind == "bounce" then
		return `+{number(gain)} wall bounce{if gain == 1 then "" else "s"} for your shots`
	end
	return nil
end

-- The card's effect line for its `copy`th copy (default 1, the line on the card).
function CardText.effectLine(card: CardTypes.Card, copy: number?): string
	local parts = {}
	for _, effect in card.effects do
		local phrase = effectPhrase(effect, copy or 1)
		if phrase then
			table.insert(parts, phrase)
		end
	end
	return if #parts > 0 then table.concat(parts, ", ") else WORDS.nothing
end

-- True when the `copy`th copy counts at half value, so the UI can mark it (the line already shows the half numbers).
function CardText.isHalfValue(card: CardTypes.Card, copy: number): boolean
	if card.type ~= "Upgrade" or Stacking.copyWeight(copy) == 1 then
		return false
	end
	for _, effect in card.effects do
		if
			effect.kind == "stat"
			or effect.kind == "onHit"
			or effect.kind == "shield"
			or effect.kind == "streak"
			or effect.kind == "heal"
			or effect.kind == "lastTwo"
			or effect.kind == "farDamage"
		then
			return true
		end
	end
	return false
end

return table.freeze(CardText)
