--!strict
-- Which way a shot leaves the chest on the client (#221), also with the aimed point right in front of the player.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShotAim = require(StarterPlayer.StarterPlayerScripts.Client.Weapons.ShotAim)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local CHEST = Vector3.new(10, 5, 10)
local LOOK = Vector3.new(0, 0, -1)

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
