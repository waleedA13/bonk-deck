--!strict
-- First person only (#60, owner decision 2026-12-14): real matches lock the camera in first person. Third person is
-- a testing switch for Studio and BONK DECK Test only, off by default, and BONK DECK Live ignores it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local CameraPolicy = require(ReplicatedStorage.Shared.CameraPolicy)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local TEST = Config.Experiences.TestUniverseId
local LIVE = Config.Experiences.LiveUniverseId
local LOCAL_FILE = 0 -- a place opened from a .rbxl file has no universe

describe("CameraPolicy.thirdPersonAllowed", function()
	it("is locked by default: the flag ships off", function()
		expect(Config.Camera.ThirdPersonForTesting).toBe(false)
		expect(CameraPolicy.thirdPersonAllowed(Config.Camera.ThirdPersonForTesting, TEST, true)).toBe(false)
	end)

	it("keeps Live locked whatever the flag says, even opened in Studio", function()
		expect(CameraPolicy.thirdPersonAllowed(true, LIVE, false)).toBe(false)
		expect(CameraPolicy.thirdPersonAllowed(true, LIVE, true)).toBe(false)
	end)

	it("lets testers have third person with the flag on, in Studio or a Test server", function()
		expect(CameraPolicy.thirdPersonAllowed(true, TEST, false)).toBe(true)
		expect(CameraPolicy.thirdPersonAllowed(true, TEST, true)).toBe(true)
		expect(CameraPolicy.thirdPersonAllowed(true, LOCAL_FILE, true)).toBe(true)
	end)

	it("stays locked anywhere else that is not Studio, flag or not (a copied or uploaded place)", function()
		expect(CameraPolicy.thirdPersonAllowed(true, 123456789, false)).toBe(false)
		expect(CameraPolicy.thirdPersonAllowed(true, LOCAL_FILE, false)).toBe(false)
	end)

	it("knows the two experiences by their real universe ids (HANDOFF §2)", function()
		expect(TEST).toBe(10786303950)
		expect(LIVE).toBe(10786307630)
	end)
end)

describe("CameraPolicy.settings", function()
	it("locks first person: LockFirstPerson with min and max zoom both at first person", function()
		local s = CameraPolicy.settings(false)
		expect(s.mode).toBe(Enum.CameraMode.LockFirstPerson)
		expect(s.minZoom).toBe(CameraPolicy.FIRST_PERSON_ZOOM)
		expect(s.maxZoom).toBe(CameraPolicy.FIRST_PERSON_ZOOM)
		expect(CameraPolicy.FIRST_PERSON_ZOOM).toBe(0.5) -- the engine's smallest zoom
	end)

	it("gives testers the normal camera with zoom", function()
		local s = CameraPolicy.settings(true)
		expect(s.mode).toBe(Enum.CameraMode.Classic)
		expect(s.minZoom).toBe(CameraPolicy.FIRST_PERSON_ZOOM)
		expect(s.maxZoom > s.minZoom).toBe(true)
	end)
end)
