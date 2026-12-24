--!strict
-- Where the player aims, on screens with and without a notch, and which way a shot leaves the chest on the client
-- (#221), also with the aimed point right in front of the player.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShotAim = require(StarterPlayer.StarterPlayerScripts.Client.Weapons.ShotAim)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local CHEST = Vector3.new(10, 5, 10)
local LOOK = Vector3.new(0, 0, -1)

-- A camera on a `screen` whose `safe` area (inside the notch and system bars) starts at `at`. Like the engine, it draws
-- on the whole screen, while ViewportSize and ViewportPointToRay count the safe area only.
local function cameraOn(screen: Vector2, safe: Vector2, at: Vector2): any
	local cframe = CFrame.new(10, 5, 10) * CFrame.Angles(math.rad(10), math.rad(25), 0)
	local focal = screen.Y / 2 / math.tan(math.rad(70 / 2))
	return {
		CFrame = cframe,
		ViewportSize = safe,
		ViewportPointToRay = function(_self, x: number, y: number): Ray
			local fromCentre = Vector2.new(x, y) + at - screen / 2
			local direction = Vector3.new(fromCentre.X, -fromCentre.Y, -focal)
			return Ray.new(cframe.Position, cframe:VectorToWorldSpace(direction).Unit)
		end,
	}
end

-- Screen, safe area and its corner, read in Studio's device emulator (the first is a PC window).
local SCREENS: { [string]: { Vector2 } } = {
	PC = { Vector2.new(1041, 679), Vector2.new(1041, 679), Vector2.zero },
	GalaxyA06 = { Vector2.new(799, 359), Vector2.new(705, 338), Vector2.new(47, 0) },
	iPhone17Pro = { Vector2.new(874, 401), Vector2.new(750, 381), Vector2.new(62, 20) },
}

describe("ShotAim.ray", function()
	for name, s in SCREENS do
		it(`aims where the camera looks, as auto-fire does, on a {name} screen`, function()
			local camera = cameraOn(s[1], s[2], s[3])
			local origin, direction = ShotAim.ray(camera, nil)
			expect(origin).toEqual(camera.CFrame.Position)
			local degreesOff = math.deg(direction:Angle(camera.CFrame.LookVector))
			expect(degreesOff).toBeLessThan(0.05)
		end)
	end

	it("aims through a free mouse", function()
		local s = SCREENS.PC
		local camera = cameraOn(s[1], s[2], s[3])
		local _, direction = ShotAim.ray(camera, Vector2.new(900, 100))
		expect(direction).toEqual(camera:ViewportPointToRay(900, 100).Direction)
	end)
end)

describe("ShotAim.forward", function()
	it("points from the chest to the aimed point", function()
		expect(ShotAim.forward(CHEST, CHEST + Vector3.new(30, 0, 0), LOOK)).toEqual(Vector3.new(1, 0, 0))
	end)

	it("still gives a direction, the camera's, when an enemy's body is closer than 1 stud", function()
		for _, distance in { 0, 0.02, 0.5, 0.99 } do
			local aim = CHEST + Vector3.new(distance, 0, 0)
			expect(ShotAim.forward(CHEST, aim, LOOK)).toEqual(LOOK)
		end
	end)
end)

describe("ShotAim.direction", function()
	it("points from the muzzle to the aimed point", function()
		expect(ShotAim.direction(CHEST, CHEST + Vector3.new(3, 0, -4), LOOK)).toEqual(Vector3.new(0.6, 0, -0.8))
	end)

	it("never fires back at the player when the aimed point is nearer than the muzzle", function()
		local muzzle = CHEST + LOOK * 2
		for _, ahead in { -0.4, 0, 0.5, 0.9, 1.5, 2.5 } do
			expect(ShotAim.direction(muzzle, CHEST + LOOK * ahead, LOOK)).toEqual(LOOK)
		end
	end)
end)
