--!strict
-- What a shot looks like in flight: the pistol's dart (#178), a ball for the other weapons (#4).
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local client = StarterPlayer.StarterPlayerScripts.Client
local ShotVisuals = require(client.Weapons.ShotVisuals)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

local ORIGIN = Vector3.new(0, 500, 0)

local function shots(): { Instance }
	local folder = Workspace:FindFirstChild("ShotVisuals")
	return if folder then folder:GetChildren() else {}
end

local function fly(weaponId: string?, studs: number?): BasePart
	ShotVisuals.spawn({
		origin = ORIGIN,
		endPosition = ORIGIN + Vector3.new(studs or 130, 0, 0),
		size = 1,
		weaponId = weaponId,
	})
	local drawn = shots()
	return drawn[#drawn] :: BasePart
end

describe("ShotVisuals.spawn", function()
	afterEach(function()
		local folder = Workspace:FindFirstChild("ShotVisuals")
		if folder then
			folder:Destroy()
		end
	end)

	it("flies the pistol's dart nose first", function()
		local dart = fly("StarterPistol")
		expect(dart.Name).toBe("Dart")
		expect(dart.CFrame.LookVector:Dot(Vector3.xAxis) > 0.999).toBe(true)
	end)

	it("flies the ball for every other weapon", function()
		expect(fly("ChickenBlaster").Name).toBe("Shot")
		expect(fly(nil).Name).toBe("Shot")
	end)

	-- Your own shot: from the first-person gun's muzzle, so the dart's back end doesn't cover the target (#178). Not
	-- the ball: 1.5 studs wide and that near the camera, it would fill half the screen for a frame.
	it("starts the pistol's dart at the drawn gun's muzzle, and a ball at the shot's origin", function()
		local muzzle = ORIGIN + Vector3.new(0, -1, 1)
		local starts: { [string]: Vector3 } = { StarterPistol = muzzle, ChickenBlaster = ORIGIN }
		for weaponId, from in starts do
			local to = ORIGIN + Vector3.new(130, 0, 0)
			ShotVisuals.spawn({ origin = ORIGIN, muzzle = muzzle, endPosition = to, size = 1, weaponId = weaponId })
			local drawn = shots()
			local part = drawn[#drawn] :: BasePart
			expect((part.Position - from).Magnitude < 1e-2).toBe(true)
			ShotVisuals.update(ShotVisuals.FLIGHT_SECONDS / 2)
			expect((part.Position - from:Lerp(to, 0.5)).Magnitude < 1e-2).toBe(true)
			ShotVisuals.update(ShotVisuals.FLIGHT_SECONDS)
		end
	end)

	-- #309: the shot has landed already, so the drawing only shows where it went.
	it("gets to the end in at most 0.1 s, near or far, and is gone after it", function()
		expect(ShotVisuals.FLIGHT_SECONDS <= 0.1).toBe(true)
		for _, studs in { 5, 200 } do
			local ball = fly("ChickenBlaster", studs)
			local before = #shots()
			ShotVisuals.update(ShotVisuals.FLIGHT_SECONDS / 2)
			expect((ball.Position - ORIGIN - Vector3.new(studs / 2, 0, 0)).Magnitude < 1e-2).toBe(true)
			ShotVisuals.update(ShotVisuals.FLIGHT_SECONDS)
			expect(ball.Parent).toBe(nil)
			expect(#shots()).toBe(before - 1)
		end
	end)

	it("draws nothing for a shot that ended where it started", function()
		ShotVisuals.spawn({ origin = ORIGIN, endPosition = ORIGIN, size = 1 })
		expect(#shots()).toBe(0)
	end)
end)
