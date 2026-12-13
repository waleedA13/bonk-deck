--!strict
-- Weapon config (#4): one frozen entry per weapon. Feel and world / art change stats by editing data here.
-- The server never reads these directly for a shot: it asks Combat/WeaponStats.get, the one function the card
-- modifier stack (#5) wraps, so cards change a player's stats without touching this file.
--
-- PLACEHOLDER NUMBERS: the plan and GDD only say "medium-speed squawking chickens" and 100 HP. Every number
-- below is a starting guess for the first playtest, flagged `placeholder = true` for the balance pass (#26).
-- Don't present them as design.
-- Spec: tests/unit/shared/Weapons/WeaponConfig.spec.luau

export type WeaponId = string

export type Stats = {
	displayName: string,
	placeholder: boolean, -- true while the numbers are guesses waiting for the balance pass (#26)
	damage: number, -- per hit; characters have 100 HP (GDD)
	fireInterval: number, -- seconds between shots
	projectileSpeed: number, -- studs per second
	projectileGravity: number, -- studs per second squared, pulling down; 0 flies straight
	projectileRadius: number, -- studs, added to the target hitbox
	maxRange: number, -- studs a projectile flies before it's gone
	magSize: number, -- shots per magazine
	reloadSeconds: number, -- an empty magazine reloads by itself (no reload button at launch)
}

local function weapon(stats: Stats): Stats
	return table.freeze(stats)
end

return table.freeze({
	DefaultWeaponId = "ChickenBlaster" :: WeaponId,

	Weapons = table.freeze({
		-- All-rounder: medium-speed squawking chickens (plan, "Weapons"). Alt fire comes in an update.
		ChickenBlaster = weapon({
			displayName = "Rubber Chicken Blaster",
			placeholder = true,
			damage = 20, -- PLACEHOLDER: 5 hits to knock out
			fireInterval = 0.25, -- PLACEHOLDER: 4 shots per second
			projectileSpeed = 120, -- PLACEHOLDER: crosses the 141-stud longest sightline in about 1.2 s
			projectileGravity = 0, -- PLACEHOLDER: flies straight
			projectileRadius = 0.75, -- PLACEHOLDER: a chunky chicken
			maxRange = 160, -- PLACEHOLDER: reaches the longest sightline in Cafeteria Clash
			magSize = 12, -- PLACEHOLDER
			reloadSeconds = 1.6, -- PLACEHOLDER
		}),
	}) :: { [WeaponId]: Stats },
})
