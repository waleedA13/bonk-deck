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

describe("MapRotation.offer", function()
	it("offers nothing with fewer than two maps", function()
		local state = MapRotation.new()
		expect(MapRotation.offer(state, {}, Random.new(1))).toBeNil()
		expect(MapRotation.offer(state, { "A" }, Random.new(1))).toBeNil()
	end)

	it("offers both maps when there are two, and the rotation's pick is the fallback", function()
		local state = MapRotation.new()
		MapRotation.next(state, { "A", "B" }, Random.new(3)) -- the first match, by rotation
		local played = state.last
		local offer = MapRotation.offer(state, { "B", "A" }, Random.new(4))
		assert(offer, "expected an offer")
		expect(offer.choices).toEqual({ "A", "B" }) -- sorted, so the order doesn't give the fallback away
		expect(offer.fallback).never.toBe(played) -- the rotation's own pick still never repeats a map
	end)

	it("offers the rotation's pick and one other map when there are more", function()
		for seed = 1, 20 do
			local state = MapRotation.new()
			local offer = MapRotation.offer(state, { "A", "B", "C", "D" }, Random.new(seed))
			assert(offer, "expected an offer")
			expect(#offer.choices).toBe(2)
			expect(table.find(offer.choices, offer.fallback)).never.toBeNil()
			expect(offer.choices[1]).never.toBe(offer.choices[2])
		end
	end)
end)

describe("MapRotation.offer and chose over many matches", function()
	it("never offers the map that just played when there are three or more", function()
		for seed = 1, 20 do
			local state = MapRotation.new()
			local rng = Random.new(seed)
			MapRotation.next(state, { "A", "B", "C" }, rng)
			for _ = 1, 10 do
				local played = state.last
				local offer = MapRotation.offer(state, { "A", "B", "C" }, rng)
				assert(offer, "expected an offer")
				expect(table.find(offer.choices, played :: string)).toBeNil()
				MapRotation.chose(state, offer.fallback, offer.choices[rng:NextInteger(1, 2)])
			end
		end
	end)

	it("keeps the bag clean whatever wins: no map twice in it, and none twice in a row", function()
		local maps = { "A", "B", "C", "D" }
		for seed = 1, 20 do
			local state = MapRotation.new()
			local rng = Random.new(seed)
			MapRotation.next(state, maps, rng)
			for _ = 1, 30 do
				local played = state.last
				local offer = MapRotation.offer(state, maps, rng)
				assert(offer, "expected an offer")
				local winner = offer.choices[rng:NextInteger(1, 2)]
				MapRotation.chose(state, offer.fallback, winner)
				expect(state.last).never.toBe(played)
				local seen: { [string]: boolean } = {}
				for _, id in state.bag do
					expect(seen[id]).toBeNil()
					seen[id] = true
				end
			end
		end
	end)
end)

describe("MapRotation.chose", function()
	it("plays the voted map and gives the skipped pick the next turn", function()
		local state = MapRotation.new()
		local rng = Random.new(5)
		local offer = MapRotation.offer(state, { "A", "B", "C" }, rng)
		assert(offer, "expected an offer")
		local other = if offer.choices[1] == offer.fallback then offer.choices[2] else offer.choices[1]
		MapRotation.chose(state, offer.fallback, other)
		expect(state.last).toBe(other)
		expect(MapRotation.next(state, { "A", "B", "C" }, rng)).toBe(offer.fallback)
	end)

	it("changes nothing when the rotation's pick won", function()
		local state = MapRotation.new()
		local offer = MapRotation.offer(state, { "A", "B", "C" }, Random.new(6))
		assert(offer, "expected an offer")
		local bag = table.clone(state.bag)
		MapRotation.chose(state, offer.fallback, offer.fallback)
		expect(state.last).toBe(offer.fallback)
		expect(state.bag).toEqual(bag)
	end)
end)

return nil
