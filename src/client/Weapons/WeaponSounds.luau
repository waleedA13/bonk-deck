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

local function play(name: string?)
	if name then
		Sfx.play(name)
	end
end

function WeaponSounds.start()
	local player = Players.LocalPlayer
	local before = player:GetAttribute("Weapon")
	player:GetAttributeChangedSignal("Weapon"):Connect(function()
		local after = player:GetAttribute("Weapon")
		play(WeaponSounds.forSwap(before, after))
		before = after
	end)
	player:GetAttributeChangedSignal("ReloadEndsAt"):Connect(function()
		local endsAt = player:GetAttribute("ReloadEndsAt")
		play(WeaponSounds.forReload(player:GetAttribute("Weapon"), endsAt, Workspace:GetServerTimeNow()))
	end)
end

return WeaponSounds
