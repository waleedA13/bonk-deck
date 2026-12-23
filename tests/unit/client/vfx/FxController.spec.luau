--!strict
-- Your own shot is heard (#181): FxController.shotFired plays the sound of the gun that fired, once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local CombatFx = require(Client.vfx.CombatFx)
local FxController = require(Client.vfx.FxController)
local Sfx = require(Client.sfx.Sfx)
local Viewmodel = require(Client.vfx.Viewmodel.Viewmodel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local SHOT = { shotId = 1, origin = Vector3.zero, direction = Vector3.zAxis, firedAt = 0 }

-- The sound is all that is under test: no camera, gun or puff is needed, and nothing is really played.
local stubbed: { [any]: { [string]: any } } = {
	[Sfx] = {},
	[CombatFx] = { playShot = function() end },
	[Viewmodel] = {
		boostedNow = function()
			return false
		end,
		shot = function() end,
	},
}
local played: { string } = {}
stubbed[Sfx].play = function(name: string)
	table.insert(played, name)
end

local function swap()
	for module, stubs in stubbed do
		for name, stub in stubs do
			stubs[name], module[name] = module[name], stub
		end
	end
end

describe("FxController.shotFired", function()
	beforeEach(function()
		table.clear(played)
		swap()
	end)
	afterEach(swap)

	it("plays the sound of the gun that fired, once", function()
		FxController.shotFired(SHOT, "ChickenBlaster")
		expect(played).toEqual({ "ChickenFire" })
		FxController.shotFired(SHOT, "NoodleSniper")
		expect(played).toEqual({ "ChickenFire", "NoodleFire" })
	end)

	it("stays silent for a gun with no shot sound, and for a preview shot with no gun", function()
		FxController.shotFired(SHOT, "StarterPistol")
		FxController.shotFired(SHOT)
		expect(played).toEqual({})
	end)
end)
