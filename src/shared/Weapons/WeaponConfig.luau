--!strict
-- Weapon config (#4): one frozen entry per weapon. Feel and world / art change stats by editing data here.
-- The server never reads these directly for a shot: it asks Combat/WeaponStats.get, the one function the card
-- modifier stack (#5) wraps, so cards change a player's stats without touching this file.
--
-- The PascalCase fields are the card stats: each is named exactly like a `CardTypes.StatName` (Damage, FireRate,
-- MagSize, ReloadTime, ProjectileSpeed), in the units cards use (FireRate is shots per second, ReloadTime seconds),
-- so the modifier stack resolves them by name with no mapping. The camelCase fields are not card stats.
--
-- PLACEHOLDER NUMBERS: the plan and GDD only say "medium-speed squawking chickens", "slow, high-damage noodle",
-- "scope zoom; last noodle in mag does 2x" and 100 HP. Every other number below is a starting guess for the first
-- playtest, flagged `placeholder = true` for the balance pass (#26). Don't present them as design.
-- Spec: tests/unit/shared/Weapons/WeaponConfig.spec.luau

local CardTypes = require(script.Parent.Parent.Cards.CardTypes)

export type WeaponId = string

export type Stats = {
	displayName: string,
	placeholder: boolean, -- true while the numbers are guesses waiting for the balance pass (#26)
	-- Card stats (CardTypes.StatName)
	Damage: number, -- per hit; characters have 100 HP (GDD)
	FireRate: number, -- shots per second
	ProjectileSpeed: number, -- studs per second
	MagSize: number, -- shots per magazine (combat rounds a modified value down)
	ReloadTime: number, -- seconds; an empty magazine reloads by itself (no reload button at launch)
	-- Not card stats
	projectileGravity: number, -- studs per second squared, pulling down; 0 flies straight
	projectileRadius: number, -- studs: the chicken's size, used for wall casts and added to the target hitbox
	maxRange: number, -- studs a projectile flies before it's gone
	lastShotMultiplier: number, -- damage multiplier on the shot that empties the magazine (1: nothing extra)
	-- #114: damage multiplier on a headshot, judged by the server. With lastShotMultiplier it is capped at
	-- CombatConfig.MaxHitMultiplier. Shown here so the number is written on the weapon, not hidden.
	headshotMultiplier: number,
	scopeFieldOfView: number?, -- camera field of view while scoped (client only, the server never reads it); nil: no scope
}

local function weapon(stats: Stats): Stats
	return table.freeze(stats)
end

local CARD_STATS: { CardTypes.StatName } = { "Damage", "FireRate", "ProjectileSpeed", "MagSize", "ReloadTime" }

return table.freeze({
	DefaultWeaponId = "ChickenBlaster" :: WeaponId,

	-- The weapon stats a card can change, by their card engine names. #12 resolves each through
	-- `CardBuild.stat(build, name, base[name])` inside WeaponStats.get.
	CardStats = table.freeze(CARD_STATS),

	-- The weapons a player can pick (#12), in the order the pick keys use (1, 2). Each one keeps its own magazine.
	PickOrder = table.freeze({ "ChickenBlaster", "NoodleSniper" } :: { WeaponId }),
	-- PLACEHOLDER (#26): after a pick, the new weapon can't fire for this long (no instant swap out of a reload).
	SwapSeconds = 0.5,

	Weapons = table.freeze({
		-- All-rounder: medium-speed squawking chickens (plan, "Weapons"). Alt fire comes in an update.
		ChickenBlaster = weapon({
			displayName = "Rubber Chicken Blaster",
			placeholder = true,
			Damage = 20, -- PLACEHOLDER: 5 hits to knock out
			FireRate = 4, -- PLACEHOLDER: one shot every 0.25 s
			ProjectileSpeed = 120, -- PLACEHOLDER: crosses the 141-stud longest sightline in about 1.2 s
			MagSize = 12, -- PLACEHOLDER
			ReloadTime = 1.6, -- PLACEHOLDER
			projectileGravity = 0, -- PLACEHOLDER: flies straight
			projectileRadius = 0.75, -- PLACEHOLDER: a chunky chicken
			maxRange = 160, -- PLACEHOLDER: reaches the longest sightline in Cafeteria Clash
			lastShotMultiplier = 1,
			headshotMultiplier = 1.5, -- PLACEHOLDER for #26 (#114)
		}),
		-- Long range: slow, high-damage noodles; scope zoom; the last noodle in the magazine does 2x (plan,
		-- "Weapons"). The 2x needs a visible cue (Vee, Lucas): the server marks that shot `boosted` in ShotFired and
		-- HitLanded, and clients know it is coming from the `Ammo` attribute (1 left) and this entry.
		NoodleSniper = weapon({
			displayName = "Pool Noodle Sniper",
			placeholder = true,
			Damage = 35, -- PLACEHOLDER: 3 noodles knock out, or 2 when one is the 2x last noodle
			FireRate = 0.8, -- PLACEHOLDER: one noodle every 1.25 s
			ProjectileSpeed = 90, -- PLACEHOLDER: "slow" noodle (plan), slower than the chicken; Rocket Noodles x1.5
			MagSize = 4, -- PLACEHOLDER: the 4th noodle is the 2x one
			ReloadTime = 2.2, -- PLACEHOLDER
			projectileGravity = 0, -- PLACEHOLDER: flies straight
			projectileRadius = 0.5, -- PLACEHOLDER: a thinner noodle than the chicken
			maxRange = 220, -- PLACEHOLDER: past the longest sightline in Cafeteria Clash (141 studs)
			lastShotMultiplier = 2, -- the plan
			headshotMultiplier = 1.5, -- PLACEHOLDER for #26 (#114); with the 2x last noodle, capped at 2.5x
			scopeFieldOfView = 35, -- PLACEHOLDER: scope zoom (the default camera is 70)
		}),
	}) :: { [WeaponId]: Stats },
})
