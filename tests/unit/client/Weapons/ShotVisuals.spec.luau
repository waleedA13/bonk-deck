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

local function fly(weaponId: string?): BasePart
	ShotVisuals.spawn({
		origin = Vector3.new(0, 500, 0),
		velocity = Vector3.new(140, 0, 0),
		gravity = 0,
		maxRange = 130,
		startedAt = Workspace:GetServerTimeNow(),
		ignore = {},
		size = 1,
		weaponId = weaponId,
	})
	local folder = Workspace:FindFirstChild("ShotVisuals") :: Folder
	local shots = folder:GetChildren()
	return shots[#shots] :: BasePart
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
end)
