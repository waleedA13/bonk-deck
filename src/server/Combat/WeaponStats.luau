--!strict
-- The ONE place the server reads a combatant's weapon, card build and stats (#4, #12). Cards (Spam Clicker, Bigger
-- Mag, Fast Hands, Rocket Noodles, Thicc Skin...) change a combatant's numbers here, through the card engine's
-- `CardBuild.stat`, so no combat code reads a card.
-- Builds: #16 calls `setBuild` when a player's cards change (between rounds); combat reads the build when a
-- character starts (max health, shield) and on every shot and hit. No build means no cards.
-- Still to wire (#16): Curse.value on the Leader goes on top of each stat in `get`.
-- Spec: tests/unit/server/Combat/WeaponStats.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardBuild = require(script.Parent.Parent.Cards.CardBuild)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local WeaponStats = {}

-- Every character starts with this much health before cards (GDD: 100 HP, no regeneration).
WeaponStats.BaseMaxHealth = 100

local EMPTY_BUILD = CardBuild.new({})

-- Keyed by CombatantId. Cleared by `forget` when a player leaves.
local picks: { [number]: WeaponConfig.WeaponId } = {}
local builds: { [number]: CardBuild.Build } = {}

-- The weapon a combatant fires: its last pick, or the Chicken Blaster. Never taken from the client unchecked.
function WeaponStats.equipped(combatantId: number): WeaponConfig.WeaponId
	return picks[combatantId] or WeaponConfig.DefaultWeaponId
end

-- Picks a weapon for a combatant. Returns false for an id that isn't in the config.
function WeaponStats.choose(combatantId: number, weaponId: WeaponConfig.WeaponId): boolean
	if not WeaponConfig.Weapons[weaponId] then
		return false
	end
	picks[combatantId] = weaponId
	return true
end

function WeaponStats.setBuild(combatantId: number, build: CardBuild.Build)
	builds[combatantId] = build
end

function WeaponStats.buildOf(combatantId: number): CardBuild.Build
	return builds[combatantId] or EMPTY_BUILD
end

function WeaponStats.forget(combatantId: number)
	picks[combatantId] = nil
	builds[combatantId] = nil
end

-- A combatant's current stats for a weapon, or nil for an unknown weapon id. Each card stat goes through the
-- build; the other fields are the config's. With no cards it is the frozen config entry itself.
function WeaponStats.get(combatantId: number, weaponId: WeaponConfig.WeaponId): WeaponConfig.Stats?
	local base = WeaponConfig.Weapons[weaponId]
	local build = builds[combatantId]
	if not base or not build then
		return base
	end
	local stats = table.clone(base) :: any
	for _, name in WeaponConfig.CardStats do
		stats[name] = CardBuild.stat(build, name :: CardTypes.StatName, (base :: any)[name])
	end
	return stats
end

-- A combatant's max health with cards (Thicc Skin).
function WeaponStats.maxHealth(combatantId: number): number
	return CardBuild.stat(WeaponStats.buildOf(combatantId), "MaxHealth", WeaponStats.BaseMaxHealth)
end

return WeaponStats
