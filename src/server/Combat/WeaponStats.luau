--!strict
-- The ONE place the server reads a combatant's weapon and its stats (#4). The card modifier stack (#5) wraps
-- `get` so cards (Spam Clicker, Bigger Mag, Fast Hands, Rocket Noodles...) change a player's numbers without any
-- combat code changing. Until then it returns the config's base stats.
-- Wiring cards in (#12, #16, not done here): for each name in WeaponConfig.CardStats, return
-- `CardBuild.stat(build, name, base[name])` (then `Curse.value` on the Leader), round MagSize down, and leave the
-- camelCase fields as they are. Combat reads only the fields below, so nothing else changes.
-- Spec: tests/unit/server/Combat/WeaponStats.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

local WeaponStats = {}

-- The weapon a combatant fires. Everyone has the Chicken Blaster at launch; #12 adds the Noodle Sniper and the
-- per-match pick. Never taken from the client.
function WeaponStats.equipped(_combatantId: number): WeaponConfig.WeaponId
	return WeaponConfig.DefaultWeaponId
end

-- A combatant's current stats for a weapon, or nil for an unknown weapon id.
function WeaponStats.get(_combatantId: number, weaponId: WeaponConfig.WeaponId): WeaponConfig.Stats?
	return WeaponConfig.Weapons[weaponId]
end

return WeaponStats
