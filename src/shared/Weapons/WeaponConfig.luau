--!strict
-- Weapon config (#4): one frozen entry per weapon. Feel and world / art change stats by editing data here.
-- The server never reads these directly for a shot: it asks Combat/WeaponStats.get, the one function the card
-- modifier stack (#5) wraps, so cards change a player's stats without touching this file.
--
-- The PascalCase fields are the card stats: each is named exactly like a `CardTypes.StatName` (Damage, FireRate,
-- MagSize, ReloadTime), in the units cards use (FireRate is shots per second, ReloadTime seconds),
-- so the modifier stack resolves them by name with no mapping. The camelCase fields are not card stats.
--
-- PLACEHOLDER NUMBERS: the plan and GDD only say "medium-speed squawking chickens", "slow, high-damage noodle",
-- "scope zoom; last noodle in mag does 2x" and 100 HP. Every other number below is a starting guess for the first
-- playtest, flagged `placeholder = true` for the balance pass (#26). Don't present them as design.
-- Spec: tests/unit/shared/Weapons/WeaponConfig.spec.luau

local CardTypes = require(script.Parent.Parent.Cards.CardTypes)

export type WeaponId = string

-- #310: a gun that gets weaker far away. Full damage up to `full` studs, then evenly down to `share` of it (0.4 = 40%) at
-- `far` studs, and `share` from there on.
export type Falloff = { full: number, far: number, share: number }

export type Stats = {
	displayName: string,
	placeholder: boolean, -- true while the numbers are guesses waiting for the balance pass (#26)
	-- Card stats (CardTypes.StatName)
	Damage: number, -- per hit, close up (`falloff`); characters have 100 HP (GDD)
	FireRate: number, -- shots per second
	MagSize: number, -- shots per magazine (combat rounds a modified value down)
	ReloadTime: number, -- seconds; an empty magazine reloads by itself, R or gamepad X reloads earlier (#351)
	-- Not card stats
	projectileRadius: number, -- studs: the chicken's size, used for wall casts and added to the target hitbox
	maxRange: number, -- studs a shot reaches
	falloff: Falloff?, -- #310; nil: full damage at any distance
	lastShotMultiplier: number, -- damage multiplier on the shot that empties the magazine (1: nothing extra)
	-- #114: damage multiplier on a headshot, judged by the server. With lastShotMultiplier it is capped at
	-- CombatConfig.MaxHitMultiplier. Shown here so the number is written on the weapon, not hidden.
	headshotMultiplier: number,
	scopeFieldOfView: number?, -- camera field of view while scoped (client only, the server never reads it); nil: no scope
	-- #177: one shot per press on keyboard, mouse and gamepad (holding fire repeats on touch only, so phone players
	-- aren't asked to tap-spam). Read by the client's fire input; the server paces every weapon by FireRate alike.
	-- nil: holding fire repeats everywhere.
	semiAuto: boolean?,
}

local function weapon(stats: Stats): Stats
	if stats.falloff then
		table.freeze(stats.falloff)
	end
	return table.freeze(stats)
end

-- The damage `gun` does to someone `distance` studs away (#310), before cards, last shot and headshot. The server
-- measures the distance itself, from its muzzle to the hit.
local function damageAt(gun: { Damage: number, falloff: Falloff? }, distance: number): number
	local falloff = gun.falloff
	if not falloff or distance <= falloff.full then
		return gun.Damage
	end
	local way = math.min((distance - falloff.full) / (falloff.far - falloff.full), 1)
	return gun.Damage * (1 - way * (1 - falloff.share))
end

local CARD_STATS: { CardTypes.StatName } = { "Damage", "FireRate", "MagSize", "ReloadTime" }

return table.freeze({
	-- #177 (owner decision 2026-12-20): everyone spawns with the starter pistol, every round. The Chicken Blaster and
	-- the Noodle Sniper come only from their weapon cards (`{ kind = "weapon" }` effects), never from a pick.
	DefaultWeaponId = "StarterPistol" :: WeaponId,

	damageAt = damageAt,

	-- The weapon stats a card can change, by their card engine names. #12 resolves each through
	-- `CardBuild.stat(build, name, base[name])` inside WeaponStats.get.
	CardStats = table.freeze(CARD_STATS),

	-- Every weapon once, the starter first (#177). In a match a player holds the starter (key 1) and at most one card
	-- weapon (key 2, shared/Weapons/WeaponSlots); the Practice Range holds all of them on keys 1 to 3 in this order.
	-- Each weapon keeps its own magazine.
	Order = table.freeze({ "StarterPistol", "ChickenBlaster", "NoodleSniper" } :: { WeaponId }),
	-- PLACEHOLDER (#26): after a swap, the new weapon can't fire for this long (no instant swap out of a reload).
	SwapSeconds = 0.5,

	Weapons = table.freeze({
		-- The starter (#177, working name "Foam Popper", the owner names it): a chunky toy pistol firing foam darts,
		-- semi-automatic, the smallest weapon in the kit. Weaker than both card weapons, still able to win a fight.
		-- Every number is the issue's placeholder for the balance pass (#26).
		StarterPistol = weapon({
			displayName = "Foam Popper",
			placeholder = true,
			Damage = 15, -- PLACEHOLDER: 7 darts to knock out
			FireRate = 3, -- PLACEHOLDER: one dart per press, at most 3 a second
			MagSize = 8, -- PLACEHOLDER
			ReloadTime = 1.3, -- PLACEHOLDER
			projectileRadius = 0.5, -- PLACEHOLDER: a foam dart, as thin as the noodle (the Melon Head reach check needs 0.5)
			maxRange = 130, -- PLACEHOLDER
			falloff = { full = 35, far = 80, share = 0.4 }, -- waleedA13, #310: starting numbers for a playtest
			lastShotMultiplier = 1,
			headshotMultiplier = 1.5, -- PLACEHOLDER for #26
			semiAuto = true,
		}),
		-- Wins close up (#310): squawking chickens (plan, "Weapons"). Alt fire comes in an update.
		ChickenBlaster = weapon({
			displayName = "Rubber Chicken Blaster",
			placeholder = true,
			Damage = 20, -- PLACEHOLDER: 5 hits to knock out
			FireRate = 4, -- PLACEHOLDER: one shot every 0.25 s
			MagSize = 12, -- PLACEHOLDER
			ReloadTime = 1.6, -- PLACEHOLDER
			projectileRadius = 0.75, -- PLACEHOLDER: a chunky chicken
			maxRange = 160, -- PLACEHOLDER: reaches the longest sightline in Cafeteria Clash
			falloff = { full = 40, far = 90, share = 0.4 }, -- waleedA13, #310: starting numbers for a playtest
			lastShotMultiplier = 1,
			headshotMultiplier = 1.5, -- PLACEHOLDER for #26 (#114)
		}),
		-- Wins far away: as strong at any distance (#310), slow to fire; scope zoom; the last noodle does 2x (plan,
		-- "Weapons"). The 2x needs a visible cue (Vee, Lucas): the server marks that shot `boosted` in ShotFired and
		-- HitLanded, and clients know it is coming from this entry and the attributes: `Ammo` 1, `ReloadEndsAt` 0.
		NoodleSniper = weapon({
			displayName = "Pool Noodle Sniper",
			placeholder = true,
			Damage = 35, -- PLACEHOLDER: 3 noodles knock out, or 2 when one is the 2x last noodle
			FireRate = 0.8, -- PLACEHOLDER: one noodle every 1.25 s
			MagSize = 4, -- PLACEHOLDER: the 4th noodle is the 2x one
			ReloadTime = 2.2, -- PLACEHOLDER
			projectileRadius = 0.5, -- PLACEHOLDER: a thinner noodle than the chicken
			maxRange = 220, -- PLACEHOLDER: past the longest sightline in Cafeteria Clash (141 studs)
			lastShotMultiplier = 2, -- the plan
			headshotMultiplier = 1.5, -- PLACEHOLDER for #26 (#114); with the 2x last noodle, capped at 2.5x
			scopeFieldOfView = 35, -- PLACEHOLDER: scope zoom (the default camera is 70)
		}),
	}) :: { [WeaponId]: Stats },
})
