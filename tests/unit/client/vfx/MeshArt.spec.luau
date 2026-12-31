--!strict
-- Loading our own models for an effect (#451).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MeshArt = require(StarterPlayer.StarterPlayerScripts.Client.vfx.MeshArt)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local ARTS = { Corn = { mesh = "a", picture = "b" }, Star = { mesh = "c", picture = "b" } }
local retry = MeshArt.RETRY
MeshArt.RETRY = 0

afterAll(function()
	MeshArt.RETRY = retry
end)

describe("MeshArt.load", function()
	it("tries again after a failed load, and draws every model once before it gives them out", function()
		local calls, drawn = 0, 0
		local models = MeshArt.load(ARTS, function()
			calls += 1
			if calls == 1 then
				error("no network")
			end
			return Instance.new("Part")
		end, function(parts)
			drawn += #parts
		end) :: any
		expect(drawn).toBe(2)
		expect(models.Corn.Name).toBe("Corn")
		expect(models.Star.CanCollide or models.Star.CanTouch or models.Star.CanQuery).toBe(false)
	end)

	it("gives up in the end", function()
		local calls = 0
		expect(MeshArt.load(ARTS, function()
			calls += 1
			return error("gone")
		end, function() end)).toBeNil()
		expect(calls).toBe(MeshArt.TRIES)
	end)
end)
