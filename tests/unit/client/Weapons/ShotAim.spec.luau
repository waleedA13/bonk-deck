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
