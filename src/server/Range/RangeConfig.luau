--!strict
-- The Practice Range's settings (#24). Server only: clients never see the place ids.
--   Places         per experience (game.GameId), its start place (the main menu and matches) and its range place.
--                  0 means "not made yet": the range card is refused (NotReady) until the owner creates the range
--                  place in Creator Hub and its id is set here. Set Access Control for Places to "Secure within
--                  universe only" so the range can only be reached by the server's teleport.
--   SpawnWeapon    the weapon a player holds when they arrive (the default weapon, so #177's starter pistol takes
--                  over by itself).
--   RackWeapons    what the rack (`RangeRack`) hands out, one per use, in order.
-- Spec: tests/unit/server/Range/RangeConfig.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)

export type Places = { Start: number, Range: number }

return table.freeze({
	Places = table.freeze({
		[Config.Experiences.TestUniverseId] = table.freeze({ Start = 101870048148986, Range = 73280510484346 }),
		[Config.Experiences.LiveUniverseId] = table.freeze({ Start = 73151685891485, Range = 0 }),
	}) :: { [number]: Places },

	SpawnWeapon = WeaponConfig.DefaultWeaponId,
	-- shortcut: the two launch weapons. With #177 they are the weapon cards and the range holds every weapon
	-- (CombatService.setAllHeld), so the rack keeps handing out exactly these.
	RackWeapons = table.freeze({ "ChickenBlaster", "NoodleSniper" }) :: { WeaponConfig.WeaponId },

	RackReach = 12, -- studs from the rack's centre to the player's root (the prompt shows at 10)
	RackCooldownSeconds = 0.5, -- one weapon per half second from the rack
	RespawnSeconds = 2, -- a fall off the room respawns the player after this long

	-- Studio only: a Workspace attribute that makes a local test session run as the range (RangeRules.isRange).
	StudioFlag = "PracticeRange",
})
