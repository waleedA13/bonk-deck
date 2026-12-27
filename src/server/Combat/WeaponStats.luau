--!strict
-- The ONE place the server reads a combatant's weapon, card build and stats (#4, #12). Cards (Spam Clicker, Bigger
-- Mag, Fast Hands, Thicc Skin...) change a combatant's numbers here, through the card engine's
-- `CardBuild.stat`, so no combat code reads a card.
-- Builds: #16 calls `setBuild` when a player's cards change (between rounds); combat reads the build when a
-- character starts (max health, shield) and on every shot and hit. No build means no cards.
-- Weapons (#177): everyone holds the starter pistol; a weapon card in the build adds its weapon in slot 2. `choose`
-- refuses any other weapon, so a client can never fire a weapon it holds no card for. MENU mid-match keeps the card
-- weapon for the rest of that match (`forget` with `keep`, hatimthegoat-ui 2026-12-21); `clearKept` at a new match.
-- Leader Curses (#16) go on top of the cards in `get`: Butter Fingers makes the cursed Leader's ReloadTime 2x.
-- Curses thrown from the hand (#106, AimedCurses) go on top the same way.
-- Spec: tests/unit/server/Combat/WeaponStats.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardBuild = require(script.Parent.Parent.Cards.CardBuild)
local LeaderCurses = require(script.Parent.Parent.Cards.LeaderCurses)
local AimedCurses = require(script.Parent.AimedCurses)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local WeaponSlots = require(ReplicatedStorage.Shared.Weapons.WeaponSlots)

local WeaponStats = {}

-- Every character starts with this much health before cards (GDD: 100 HP, no regeneration).
WeaponStats.BaseMaxHealth = 100

local EMPTY_BUILD = CardBuild.new({})

-- Keyed by CombatantId. Cleared by `forget` when a player leaves.
local picks: { [number]: WeaponConfig.WeaponId } = {}
local builds: { [number]: CardBuild.Build } = {}
-- #162, #177: the card weapon a player kept through MENU (their cards went to the takeover bot). Cleared at a new
-- match (`clearKept`) and when they leave the server (`forget` without `keep`).
local kept: { [number]: WeaponConfig.WeaponId? } = {}
-- The Practice Range (#24, #177): every combatant holds every weapon. Off in matches.
local allHeld = false

-- The card weapon in a combatant's slot 2 (#177): the latest weapon card in their build, else the one they kept
-- through MENU this match, else nil (the starter only). Only the server grants one; nothing the client sends does.
function WeaponStats.cardWeapon(combatantId: number): WeaponConfig.WeaponId?
	local build = builds[combatantId]
	return WeaponSlots.cardWeapon(if build then CardBuild.weapon(build) else nil) or kept[combatantId]
end

-- True when the combatant may hold `weaponId` (#177): the starter always, a card weapon only from a weapon card in
-- their build, every weapon while `setAllHeld` is on.
function WeaponStats.holds(combatantId: number, weaponId: string): boolean
	if not WeaponConfig.Weapons[weaponId] then
		return false
	end
	return allHeld or weaponId == WeaponConfig.DefaultWeaponId or weaponId == WeaponStats.cardWeapon(combatantId)
end

-- The weapon a combatant fires: its last pick while it still holds it, else the starter pistol. Never taken from the
-- client unchecked.
function WeaponStats.equipped(combatantId: number): WeaponConfig.WeaponId
	local pick = picks[combatantId]
	return if pick and WeaponStats.holds(combatantId, pick) then pick else WeaponConfig.DefaultWeaponId
end

-- Equips a weapon for a combatant. Returns false (and changes nothing) for a weapon it doesn't hold (#177) or an id
-- that isn't in the config.
function WeaponStats.choose(combatantId: number, weaponId: WeaponConfig.WeaponId): boolean
	if not WeaponStats.holds(combatantId, weaponId) then
		return false
	end
	picks[combatantId] = weaponId
	return true
end

-- The Practice Range turns this on (#177): every weapon on keys 1 to 3, no card needed. CombatService.setAllHeld
-- calls it and tells clients.
function WeaponStats.setAllHeld(on: boolean)
	allHeld = on
end

function WeaponStats.setBuild(combatantId: number, build: CardBuild.Build)
	builds[combatantId] = build
end

function WeaponStats.buildOf(combatantId: number): CardBuild.Build
	return builds[combatantId] or EMPTY_BUILD
end

-- Drops a combatant's cards. `keep` (MENU mid-match, #162, #177): the weapon its weapon card gave stays held, and
-- equipped if it was, for the rest of the match (decided by hatimthegoat-ui on 2026-12-21). Without `keep` (leaving
-- the server) the pick and any kept weapon go too.
function WeaponStats.forget(combatantId: number, keep: boolean?)
	if keep then
		kept[combatantId] = WeaponStats.cardWeapon(combatantId)
	else
		picks[combatantId] = nil
		kept[combatantId] = nil
	end
	builds[combatantId] = nil
end

-- A new match (#177): nobody keeps a card weapon from the last one, cards or not.
function WeaponStats.clearKept()
	table.clear(kept)
end

-- One card stat of a combatant from its `base`: the cards in their build, then the Curses on them.
local function resolved(combatantId: number, stat: CardTypes.StatName, base: number, t: number): number
	local build = builds[combatantId]
	local value = LeaderCurses.value(combatantId, stat, if build then CardBuild.stat(build, stat, base) else base, t)
	return AimedCurses.value(combatantId, stat, value, t)
end

-- A combatant's current stats for a weapon at `now` (server time, default the clock), or nil for an unknown weapon
-- id. Each card stat goes through the build, then the Curses on them; the other fields are the config's. When
-- nothing changes a stat it is the frozen config entry itself.
function WeaponStats.get(combatantId: number, weaponId: WeaponConfig.WeaponId, now: number?): WeaponConfig.Stats?
	local base = WeaponConfig.Weapons[weaponId]
	if not base then
		return nil
	end
	local t = now or workspace:GetServerTimeNow()
	local stats: any = nil
	for _, name in WeaponConfig.CardStats do
		local stat: CardTypes.StatName = name :: any
		local value = (base :: any)[name]
		local changed = resolved(combatantId, stat, value, t)
		if changed ~= value then
			stats = stats or table.clone(base)
			stats[name] = changed
		end
	end
	return stats or base
end

-- The damage of one hit on someone `distance` studs away (#310): the gun's own at that distance, then the combatant's
-- cards and Curses, then Rocket Noodles. The last-shot, headshot and bonus multipliers and the cap are the caller's.
function WeaponStats.damageAt(
	combatantId: number,
	weaponId: WeaponConfig.WeaponId,
	distance: number,
	now: number?
): number
	local weapon = WeaponConfig.Weapons[weaponId]
	assert(weapon, `WeaponStats.damageAt: unknown weapon {weaponId}`)
	local base = WeaponConfig.damageAt(weapon, distance)
	return resolved(combatantId, "Damage", base, now or workspace:GetServerTimeNow())
		* CardBuild.farDamageMultiplier(WeaponStats.buildOf(combatantId), distance)
end

-- A combatant's max health with cards (Thicc Skin).
function WeaponStats.maxHealth(combatantId: number): number
	return CardBuild.stat(WeaponStats.buildOf(combatantId), "MaxHealth", WeaponStats.BaseMaxHealth)
end

return WeaponStats
