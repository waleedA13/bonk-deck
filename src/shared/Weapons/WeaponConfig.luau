--!strict
-- Weapon config (#4): one frozen entry per weapon. Feel and world / art change stats by editing data here.
-- The server never reads these directly for a shot: it asks Combat/WeaponStats.get, the one function the card
-- modifier stack (#5) wraps, so cards change a player's stats without touching this file.
--
-- The PascalCase fields are the card stats: each is named exactly like a `CardTypes.StatName` (Damage, FireRate,
-- MagSize, ReloadTime, ProjectileSpeed), in the units cards use (FireRate is shots per second, ReloadTime seconds),
-- so the modifier stack resolves them by name with no mapping. The camelCase fields are not card stats.
--
-- PLACEHOLDER NUMBERS: the plan and GDD only say "medium-speed squawking chickens" and 100 HP. Every number
-- below is a starting guess for the first playtest, flagged `placeholder = true` for the balance pass (#26).
-- Don't present them as design.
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
		}),
	}) :: { [WeaponId]: Stats },
})
