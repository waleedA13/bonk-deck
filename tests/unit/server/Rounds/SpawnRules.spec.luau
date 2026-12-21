--!strict
-- Spawn choice (#136): an Intermission respawn goes to the pad with the most room, never on top of a body already
-- standing on a pad (two bodies on one pad push each other up and off it).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SpawnRules = require(ServerScriptService.Server.Rounds.SpawnRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- The six Cafeteria Clash pads (BONK DECK Test, version 197), on the floor plane.
local PADS = {
	Vector3.new(-63.5, 0, -30),
	Vector3.new(-63.5, 0, 30),
	Vector3.new(63.5, 0, -30),
	Vector3.new(63.5, 0, 30),
	Vector3.new(-8, 0, -46),
	Vector3.new(8, 0, 51),
}

describe("SpawnRules.roomiest", function()
	it("gives nil with no pads", function()
		expect(SpawnRules.roomiest({}, { Vector3.zero }, Random.new(1))).toBe(nil)
	end)

	it("never picks a pad someone stands on while another pad is empty", function()
		-- five bodies on five pads: only pad 6 is free, whatever the seed
		local bodies = { PADS[1], PADS[2], PADS[3], PADS[4], PADS[5] + Vector3.new(0, 3, 0) }
		for seed = 1, 50 do
			expect(SpawnRules.roomiest(PADS, bodies, Random.new(seed))).toBe(6)
		end
	end)

	it("picks the pad whose nearest body is farthest away", function()
		-- one body standing next to pad 1: the pad across the hall (pad 4) has the most room
		expect(SpawnRules.roomiest(PADS, { Vector3.new(-60, 3, -28) }, Random.new(7))).toBe(4)
	end)

	it("measures room on the floor plane, so a body high above a pad still counts as on it", function()
		local bodies = { PADS[1], PADS[2], PADS[3], PADS[4], PADS[6], PADS[5] + Vector3.new(0, 40, 0) }
		local counts = {}
		for seed = 1, 200 do
			local i = SpawnRules.roomiest(PADS, bodies, Random.new(seed)) :: number
			counts[i] = (counts[i] or 0) + 1
		end
		-- every pad is taken, so it's a tie at zero room: any pad, spread across them
		local used = 0
		for _ in counts do
			used += 1
		end
		expect(used).toBe(6)
	end)

	it("spreads over every pad when nobody is standing (a tie)", function()
		local counts = {}
		for seed = 1, 300 do
			local i = SpawnRules.roomiest(PADS, {}, Random.new(seed)) :: number
			counts[i] = (counts[i] or 0) + 1
		end
		for i = 1, #PADS do
			expect(counts[i] ~= nil and counts[i] > 10).toBe(true)
		end
	end)
end)

-- #136: at a round start a player's new body loads (LoadCharacterAsync yields) while last round's body is still
-- theirs. A death of that old body must not take them out of the round they are about to spawn into.
describe("SpawnRules.deathCounts", function()
	local body = Instance.new("Model")
	local other = Instance.new("Model")

	it("counts the death of the body they play in", function()
		expect(SpawnRules.deathCounts(body, body, false)).toBe(true)
	end)

	it("ignores a body that is no longer theirs", function()
		expect(SpawnRules.deathCounts(other, body, false)).toBe(false)
		expect(SpawnRules.deathCounts(nil, body, false)).toBe(false)
	end)

	it("ignores last round's body dying while the new one loads", function()
		expect(SpawnRules.deathCounts(body, body, true)).toBe(false)
	end)
end)
