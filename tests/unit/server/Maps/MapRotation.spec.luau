--!strict
-- MapRotation (#98): which map the next match plays, pure. Each map once before any repeats, never the same map
-- twice in a row, and the list of maps can change between matches.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local MapRotation = require(ServerScriptService.Server.Maps.MapRotation)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function draws(state: MapRotation.State, maps: { string }, n: number, seed: number): { string }
	local rng = Random.new(seed)
	local out = {}
	for _ = 1, n do
		table.insert(out, MapRotation.next(state, maps, rng) :: string)
	end
	return out
end

describe("MapRotation.next", function()
	it("returns nil when there is no map", function()
		expect(MapRotation.next(MapRotation.new(), {}, Random.new(1))).toBeNil()
	end)

	it("keeps playing the only map", function()
		local picks = draws(MapRotation.new(), { "CafeteriaClash" }, 3, 1)
		expect(picks).toEqual({ "CafeteriaClash", "CafeteriaClash", "CafeteriaClash" })
	end)

	it("alternates two maps", function()
		for seed = 1, 20 do
			local picks = draws(MapRotation.new(), { "A", "B" }, 6, seed)
			for i = 2, #picks do
				expect(picks[i]).never.toBe(picks[i - 1])
			end
		end
	end)

	it("plays every map once before any repeats, and never one twice in a row", function()
		local maps = { "A", "B", "C", "D" }
		for seed = 1, 30 do
			local picks = draws(MapRotation.new(), maps, 12, seed)
			for start = 1, 9, 4 do
				local seen: { [string]: boolean } = {}
				for i = start, start + 3 do
					expect(seen[picks[i]]).toBeNil()
					seen[picks[i]] = true
				end
			end
			for i = 2, #picks do
				expect(picks[i]).never.toBe(picks[i - 1])
			end
		end
	end)

	it("skips a map that went away and brings in a new one at the next shuffle", function()
		local state = MapRotation.new()
		local rng = Random.new(7)
		local first = MapRotation.next(state, { "A", "B", "C" }, rng) :: string
		local left = if first == "A" then "B" else "A" -- a map still waiting in this shuffle
		local without: { string } = {}
		for _, name in { "A", "B", "C" } do
			if name ~= left then
				table.insert(without, name)
			end
		end
		for _ = 1, 6 do
			expect(MapRotation.next(state, without, rng)).never.toBe(left)
		end
		local seenNew = false
		for _ = 1, 8 do
			if MapRotation.next(state, { "A", "B", "C", "New" }, rng) == "New" then
				seenNew = true
			end
		end
		expect(seenNew).toBe(true)
	end)
end)
