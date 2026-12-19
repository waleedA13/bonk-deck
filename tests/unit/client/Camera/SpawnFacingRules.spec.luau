--!strict
-- The first-person view at a spawn (#136): level, along the spawn pad's facing, wherever the camera pointed before.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SpawnFacingRules = require(StarterPlayer.StarterPlayerScripts.Client.Camera.SpawnFacingRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local EYE = Vector3.new(-63.5, 4.1, -30)

local function near(a: Vector3, b: Vector3): boolean
	return (a - b).Magnitude < 1e-4
end

describe("SpawnFacingRules.view", function()
	it("looks along the pad's facing from the eye", function()
		local facing = Vector3.new(0.4, 0, -0.9).Unit
		local view = SpawnFacingRules.view(EYE, facing) :: CFrame
		expect(near(view.Position, EYE)).toBe(true)
		expect(near(view.LookVector, facing)).toBe(true)
	end)

	it("is level even when the facing tilts (a tipped pad never points the view at the sky or floor)", function()
		local view = SpawnFacingRules.view(EYE, Vector3.new(0, 0.9, -0.1)) :: CFrame
		expect(math.abs(view.LookVector.Y) < 1e-4).toBe(true)
		expect(near(view.LookVector, Vector3.new(0, 0, -1))).toBe(true)
	end)

	it("gives nil for a facing with no direction on the floor plane", function()
		expect(SpawnFacingRules.view(EYE, Vector3.yAxis)).toBe(nil)
		expect(SpawnFacingRules.view(EYE, Vector3.zero)).toBe(nil)
		expect(SpawnFacingRules.view(EYE, Vector3.new(0 / 0, 0, 1))).toBe(nil)
	end)
end)

describe("SpawnFacingRules.stillOnSpawn", function()
	local SPOT = Vector3.new(63.5, 2.4, 30)

	it("is true while the body hasn't left its spawn spot (a menu opened right after a spawn)", function()
		expect(SpawnFacingRules.stillOnSpawn(SPOT, SPOT)).toBe(true)
		expect(SpawnFacingRules.stillOnSpawn(SPOT, SPOT + Vector3.new(1, 0, 1))).toBe(true)
	end)

	it("is false once the body has walked off it", function()
		expect(SpawnFacingRules.stillOnSpawn(SPOT, SPOT + Vector3.new(5, 0, 0))).toBe(false)
	end)

	it("measures on the floor plane, so a jump in place still counts as on the spot", function()
		expect(SpawnFacingRules.stillOnSpawn(SPOT, SPOT + Vector3.new(0, 6, 0))).toBe(true)
	end)
end)
