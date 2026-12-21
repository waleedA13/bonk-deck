--!strict
-- The ONE place the server reads a combatant's weapon, card build and stats (#4, #12). Cards (Spam Clicker, Bigger
-- Mag, Fast Hands, Rocket Noodles, Thicc Skin...) change a combatant's numbers here, through the card engine's
-- `CardBuild.stat`, so no combat code reads a card.
-- Builds: #16 calls `setBuild` when a player's cards change (between rounds); combat reads the build when a
-- character starts (max health, shield) and on every shot and hit. No build means no cards.
-- Leader Curses (#16) go on top of the cards in `get`: Butter Fingers makes the cursed Leader's ReloadTime 2x.
-- Spec: tests/unit/server/Combat/WeaponStats.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardBuild = require(script.Parent.Parent.Cards.CardBuild)
local LeaderCurses = require(script.Parent.Parent.Cards.LeaderCurses)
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

-- Drops a combatant's cards, and its pick unless `keepPick` (MENU mid-match keeps it, #162).
function WeaponStats.forget(combatantId: number, keepPick: boolean?)
	if not keepPick then
		picks[combatantId] = nil
	end
	builds[combatantId] = nil
end

-- A combatant's current stats for a weapon at `now` (server time, default the clock), or nil for an unknown weapon
-- id. Each card stat goes through the build, then the Leader's curses; the other fields are the config's. When
-- nothing changes a stat it is the frozen config entry itself.
function WeaponStats.get(combatantId: number, weaponId: WeaponConfig.WeaponId, now: number?): WeaponConfig.Stats?
	local base = WeaponConfig.Weapons[weaponId]
	if not base then
		return nil
	end
	local build = builds[combatantId]
	local t = now or workspace:GetServerTimeNow()
	local stats: any = nil
	for _, name in WeaponConfig.CardStats do
		local stat: CardTypes.StatName = name :: any
		local value = (base :: any)[name]
		local changed =
			LeaderCurses.value(combatantId, stat, if build then CardBuild.stat(build, stat, value) else value, t)
		if changed ~= value then
			stats = stats or table.clone(base)
			stats[name] = changed
		end
	end
	return stats or base
end

-- A combatant's max health with cards (Thicc Skin).
function WeaponStats.maxHealth(combatantId: number): number
	return CardBuild.stat(WeaponStats.buildOf(combatantId), "MaxHealth", WeaponStats.BaseMaxHealth)
end

return WeaponStats
