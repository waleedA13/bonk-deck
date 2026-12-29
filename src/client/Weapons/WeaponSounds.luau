--!strict
-- The weapon swap (#178) and reload sounds, from the server's `Weapon` and `ReloadEndsAt` attributes, so a refused swap
-- stays silent. The pistol's shot plays its own sound in FxController.shotFired. Everything here also
-- shows on screen (WeaponBar, the ammo count, the viewmodel's reload), so the game reads with sound off.
-- Spec: tests/unit/client/Weapons/WeaponSounds.spec.luau

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local Viewmodel = require(script.Parent.Parent.vfx.Viewmodel.Viewmodel)
local ViewmodelMath = require(script.Parent.Parent.vfx.Viewmodel.ViewmodelMath)

local WeaponSounds = {}

export type Part = { at: number, name: string }

-- Each gun's reload, part by part: `at` is a share of the whole reload, so the parts stay on the gun's own motion when a
-- card makes it longer (Butter Fingers).
local RELOAD: { [string]: { Part } } = {
	StarterPistol = { { at = 0, name = "PistolReload" } },
	ChickenBlaster = {
		{ at = 0, name = "ChickenReloadGrab" },
		{ at = 0.41, name = "ChickenReloadSqueak" },
		{ at = 0.59, name = "ChickenReloadSeat" },
		{ at = 0.91, name = "ChickenReloadReady" },
	},
	NoodleSniper = {
		{ at = 0, name = "NoodleReloadGrab" },
		{ at = 0.31, name = "NoodleReloadPop" },
		{ at = 0.65, name = "NoodleReloadSeat" },
		{ at = 0.94, name = "NoodleReloadReady" },
	},
}

-- The sound for the held weapon going from `before` to `after`; the first weapon to arrive isn't a swap.
function WeaponSounds.forSwap(before: any, after: any): string?
	return if before ~= nil and after ~= nil and before ~= after then "WeaponSwap" else nil
end

-- The sounds for `ReloadEndsAt` becoming `endsAt` (0 when a reload is over).
function WeaponSounds.forReload(weaponId: any, endsAt: any, now: number): { Part }
	if typeof(endsAt) ~= "number" or endsAt <= now then
		return {}
	end
	return RELOAD[if typeof(weaponId) == "string" then weaponId else WeaponConfig.DefaultWeaponId] or {}
end

-- Plays them for `player`'s attributes. `gunShows`: a weapon also changes with no gun on screen (a new match, a card
-- granted before the spawn, a pick while knocked out), and those stay silent. So does the rest of a reload after a
-- knockout or the match end: the server lets it run on, but the gun is gone.
function WeaponSounds.watch(
	player: Instance,
	play: (name: string) -> (),
	gunShows: () -> boolean
): { RBXScriptConnection }
	local before = player:GetAttribute("Weapon")
	local starts: { [number]: number } = {} -- when the reload ending then started, as the gun's motion keeps it
	local run = 0
	local function part(mine: number, name: string)
		if mine == run and gunShows() then
			play(name)
		end
	end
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
			run += 1 -- over, or another gun's: what this one still had to play is dropped
			local endsAt, now = player:GetAttribute("ReloadEndsAt"), Workspace:GetServerTimeNow()
			local parts = WeaponSounds.forReload(player:GetAttribute("Weapon"), endsAt, now)
			if #parts == 0 then
				return
			end
			-- Swapping away and back during it sends the same end again: only what is still to come is played.
			local start = ViewmodelMath.reloadStart(starts, endsAt :: number, now)
			for _, each in parts do
				local left = start + each.at * (endsAt :: number - start) - now
				if left > 0 then
					task.delay(left, part, run, each.name)
				elseif start == now then
					part(run, each.name)
				end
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
