--!strict
-- Your own shot is heard (#181): FxController.shotFired plays the sound of the gun that fired, once.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local CombatFx = require(Client.vfx.CombatFx)
local FxController = require(Client.vfx.FxController)
local PistolFx = require(Client.vfx.PistolFx)
local Sfx = require(Client.sfx.Sfx)
local Viewmodel = require(Client.vfx.Viewmodel.Viewmodel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local SHOT = { shotId = 1, origin = Vector3.zero, direction = Vector3.zAxis, firedAt = 0 }

-- Only what a shot sets off is under test: no camera or gun is needed, and nothing is really played or drawn.
local stubbed: { [any]: { [string]: any } } = {
	[Sfx] = {},
	[CombatFx] = {},
	[PistolFx] = {},
	[Viewmodel] = {
		boostedNow = function()
			return false
		end,
		shot = function() end,
		muzzle = function() end,
	},
}
local played: { string } = {}
stubbed[Sfx].play = function(name: string)
	table.insert(played, name)
end
local shown: { string } = {}
stubbed[CombatFx].playShot = function()
	table.insert(shown, "puff")
end
stubbed[PistolFx].muzzle = function()
	table.insert(shown, "pistol pop")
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
		table.clear(shown)
		swap()
	end)
	afterEach(swap)

	it("plays the sound of the gun that fired, once", function()
		FxController.shotFired(SHOT, "ChickenBlaster")
		expect(played).toEqual({ "ChickenFire" })
		FxController.shotFired(SHOT, "NoodleSniper")
		expect(played).toEqual({ "ChickenFire", "NoodleFire" })
		expect(shown).toEqual({ "puff", "puff" })
	end)

	it("gives the starter pistol its own pop and sound, once and with no food gun puff", function()
		FxController.shotFired(SHOT, "StarterPistol")
		expect(played).toEqual({ "PistolFire" })
		expect(shown).toEqual({ "pistol pop" })
	end)

	it("treats a shot that names no gun as the starter pistol's, until the server says what you hold", function()
		FxController.shotFired(SHOT)
		expect(played).toEqual({ "PistolFire" })
		expect(shown).toEqual({ "pistol pop" })
	end)

	it("stays silent for a gun with no shot sound", function()
		FxController.shotFired(SHOT, "Banana")
		expect(played).toEqual({})
	end)
end)
