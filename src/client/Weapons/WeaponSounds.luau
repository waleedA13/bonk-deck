--!strict
-- The weapon swap and pistol reload sounds (#178), from the server's `Weapon` and `ReloadEndsAt` attributes, so a
-- refused swap stays silent. The pistol's shot plays its own sound in FxController.shotFired. Everything here also
-- shows on screen (WeaponBar, the ammo count, the viewmodel's reload), so the game reads with sound off.
-- Spec: tests/unit/client/Weapons/WeaponSounds.spec.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local Viewmodel = require(script.Parent.Parent.vfx.Viewmodel.Viewmodel)

local WeaponSounds = {}

local RELOAD: { [string]: string } = { StarterPistol = "PistolReload" }

-- The sound for the held weapon going from `before` to `after`; the first weapon to arrive isn't a swap.
function WeaponSounds.forSwap(before: any, after: any): string?
	return if before ~= nil and after ~= nil and before ~= after then "WeaponSwap" else nil
end

-- The sound for `ReloadEndsAt` becoming `endsAt` (0 when a reload is over).
function WeaponSounds.forReload(weaponId: any, endsAt: any, now: number): string?
	if typeof(endsAt) ~= "number" or endsAt <= now then
		return nil
	end
	return RELOAD[if typeof(weaponId) == "string" then weaponId else WeaponConfig.DefaultWeaponId]
end

-- Plays them for `player`'s attributes. `gunShows`: a weapon also changes with no gun on screen (a new match, a card
-- granted before the spawn, a pick while knocked out), and those stay silent.
function WeaponSounds.watch(
	player: Instance,
	play: (name: string) -> (),
	gunShows: () -> boolean
): { RBXScriptConnection }
	local before = player:GetAttribute("Weapon")
	local heard: any = nil -- the end of the reload last played: it comes back when you swap away and back during it
	return {
		player:GetAttributeChangedSignal("Weapon"):Connect(function()
			local after = player:GetAttribute("Weapon")
			local name = WeaponSounds.forSwap(before, after)
			before = after
			if name and gunShows() then
				play(name)
			end
		end),
		player:GetAttributeChangedSignal("ReloadEndsAt"):Connect(function()
			local endsAt = player:GetAttribute("ReloadEndsAt")
			local name = WeaponSounds.forReload(player:GetAttribute("Weapon"), endsAt, Workspace:GetServerTimeNow())
			if name and endsAt ~= heard then
				heard = endsAt
				play(name)
			end
		end),
	}
end

function WeaponSounds.start()
	WeaponSounds.watch(Players.LocalPlayer, function(name: string)
		Sfx.play(name)
	end, Viewmodel.isShown)
end

return WeaponSounds
