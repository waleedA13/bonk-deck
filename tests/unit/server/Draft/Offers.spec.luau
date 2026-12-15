--!strict
-- Offer generation (#16): a weighted draw without replacement from fixture cards (not the live catalog).
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Offers = require(ServerScriptService.Server.Draft.Offers)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function card(id: string, rarity: string, cardType: string?, effect: any?): any
	return {
		id = id,
		name = id,
		rarity = rarity,
		type = cardType or "Upgrade",
		target = if cardType == "Curse" then "Leader" else "Self",
		effects = { effect or { kind = "stat", stat = "Damage", mul = 1.1 } },
	}
end

local PEEL = card("Peel", "Mid", "Upgrade", { kind = "onDodge", drop = "BananaPeel", spinSeconds = 1 })
local HOP = card("Hop", "Based", "Upgrade", { kind = "jump", airJumps = 1 })
local SLOW = card("Slow", "Based", "Curse", { kind = "curse", stat = "ReloadTime", mul = 1.5, uses = 2 })
local TRAIL = card("Trail", "Based", "Curse", { kind = "curse", mark = "SauceTrail", seconds = 10 })
local POOL = {
	card("A", "Mid"),
	card("B", "Mid"),
	card("C", "Mid"),
	card("D", "Based"),
	PEEL,
	HOP,
	SLOW,
	TRAIL,
}
local MID = { "A", "B", "C", "Peel" }
local WEIGHTS = { Mid = 60, Based = 25, Goated = 11 } -- Goated has weight and no cards

local function generate(fields: { [string]: any }, seed: number?): { string }
	return Offers.generate({
		pool = fields.pool or POOL,
		owned = fields.owned or {},
		count = fields.count or 3,
		allowCurses = if fields.allowCurses == nil then true else fields.allowCurses,
		weights = fields.weights or WEIGHTS,
		maxCurses = fields.maxCurses or 1,
	}, Random.new(seed or 1))
end

local function isCurse(id: string): boolean
	return id == "Slow" or id == "Trail"
end

describe("Offers.generate", function()
	it("returns count distinct ids from the pool", function()
		for seed = 1, 200 do
			local offers = generate({ count = 4 }, seed)
			expect(#offers).toBe(4)
			local seen = {}
			for _, id in offers do
				expect(seen[id]).toBe(nil)
				seen[id] = true
			end
		end
	end)

	it("never repeats an id, even if the pool lists a card twice", function()
		local offers = generate({ pool = { card("A", "Mid"), card("A", "Mid"), card("B", "Mid") }, count = 3 })
		table.sort(offers)
		expect(offers).toEqual({ "A", "B" })
	end)

	it("never offers a copy that would add nothing", function()
		for seed = 1, 200 do
			for _, id in generate({ owned = { Peel = 1, Hop = 2 }, count = 6 }, seed) do
				expect(id ~= "Peel" and id ~= "Hop").toBe(true)
			end
		end
		-- The 4th Hop adds a jump again (air jumps round down: 1, 1, 0, 1), so it is back in the pool.
		local all = generate({ owned = { Hop = 3 }, count = 8 })
		expect(table.find(all, "Hop") ~= nil).toBe(true)
	end)

	it("offers no Curse when Curses are not allowed", function()
		for seed = 1, 200 do
			for _, id in generate({ allowCurses = false, count = 6 }, seed) do
				expect(isCurse(id)).toBe(false)
			end
		end
	end)

	it("offers at most one Curse per set", function()
		local sawOne = false
		for seed = 1, 500 do
			local curses = 0
			for _, id in generate({ count = 4 }, seed) do
				curses += if isCurse(id) then 1 else 0
			end
			expect(curses <= 1).toBe(true)
			sawOne = sawOne or curses == 1
		end
		expect(sawOne).toBe(true)
	end)

	it("returns the whole pool when it is smaller than count", function()
		local offers = generate({ pool = { card("A", "Mid"), card("D", "Based") }, count = 3 })
		table.sort(offers)
		expect(offers).toEqual({ "A", "D" })
		expect(generate({ pool = {}, count = 3 })).toEqual({})
	end)

	it("gives the same list for the same seed", function()
		for seed = 1, 50 do
			expect(generate({ count = 4 }, seed)).toEqual(generate({ count = 4 }, seed))
		end
	end)

	it("never draws a card whose rarity weight is missing, zero, negative, NaN or infinite", function()
		for _, based in { 0, -25, 0 / 0, math.huge } do
			for seed = 1, 100 do
				for _, id in generate({ weights = { Mid = 60, Based = based }, count = 4 }, seed) do
					expect(`{based}: {id} Mid={table.find(MID, id) ~= nil}`).toBe(`{based}: {id} Mid=true`)
				end
			end
		end
		expect(generate({ weights = { Based = 25 }, pool = { card("A", "Mid") } })).toEqual({})
	end)

	it("offers no Curse when the Curse cap is 0", function()
		for seed = 1, 200 do
			for _, id in generate({ maxCurses = 0, count = 6 }, seed) do
				expect(isCurse(id)).toBe(false)
			end
		end
	end)

	-- Share of `count`-card draws whose `slot`th card satisfies `test`.
	local function share(params: { [string]: any }, slot: number, test: (string) -> boolean, draws: number): number
		local rng, hits = Random.new(7), 0
		for _ = 1, draws do
			hits += if test(Offers.generate(params :: any, rng)[slot]) then 1 else 0
		end
		return hits / draws
	end

	it("gives each tier its odds whatever its size (the GDD's per-tier pack odds)", function()
		-- The launch pool's shape: 7 Mid, 4 Based Upgrades, 2 Goated, 2 Based Curses.
		local pool = {}
		for i = 1, 7 do
			table.insert(pool, card(`M{i}`, "Mid"))
		end
		for i = 1, 4 do
			table.insert(pool, card(`B{i}`, "Based"))
		end
		table.insert(pool, card("G1", "Goated"))
		table.insert(pool, card("G2", "Goated"))
		table.insert(pool, SLOW)
		table.insert(pool, TRAIL)
		local function tier(prefix: string): (string) -> boolean
			return function(id)
				return string.sub(id, 1, 1) == prefix
			end
		end
		for _, allowCurses in { true, false } do
			local params =
				{ pool = pool, owned = {}, count = 1, allowCurses = allowCurses, weights = WEIGHTS, maxCurses = 1 }
			-- Mid 60 / 96 = 62.5%, Goated 11 / 96 = 11.5%; the Curses share Based's 25.
			expect(math.abs(share(params, 1, tier("M"), 20000) - 60 / 96) < 0.02).toBe(true)
			expect(math.abs(share(params, 1, tier("G"), 20000) - 11 / 96) < 0.01).toBe(true)
		end
	end)

	it("keeps the odds right on the second draw, after the first card left the pool", function()
		-- One card per tier at 3, 1, 1: the heavy card is first 3/5 of the time and second 2 x 1/5 x 3/4 = 3/10.
		local params = {
			pool = { card("A", "Mid"), card("B", "Based"), card("C", "Goated") },
			owned = {},
			count = 2,
			allowCurses = true,
			weights = { Mid = 3, Based = 1, Goated = 1 },
			maxCurses = 1,
		}
		local function isA(id: string): boolean
			return id == "A"
		end
		expect(math.abs(share(params, 1, isA, 60000) - 0.6) < 0.01).toBe(true)
		expect(math.abs(share(params, 2, isA, 60000) - 0.3) < 0.01).toBe(true)
	end)

	it("recounts a tier after each draw, so its remaining cards share its whole weight", function()
		-- M1, M2 (Mid) and B1 (Based) at 1, 1. A Mid first leaves M vs B at 1 : 1; a Based first leaves only Mid.
		-- Second is Mid 1/2 x 1/2 + 1/2 = 0.75 (0.667 if the drawn card stayed in its tier's count).
		local params = {
			pool = { card("M1", "Mid"), card("M2", "Mid"), card("B1", "Based") },
			owned = {},
			count = 2,
			allowCurses = true,
			weights = { Mid = 1, Based = 1 },
			maxCurses = 1,
		}
		local function isMid(id: string): boolean
			return string.sub(id, 1, 1) == "M"
		end
		expect(math.abs(share(params, 2, isMid, 60000) - 0.75) < 0.01).toBe(true)
	end)

	it("recounts a tier when the leftover Curses leave the pool", function()
		-- M1 (Mid) against B1 and two Curses (Based) at 1, 1, cap 1. After a Curse, B1 is Based's only card, so M1 is
		-- second 1/6 x 1/2 + 1/3 x 1/2 = 0.25 (more if the removed Curse still counted in Based).
		local params = {
			pool = { card("M1", "Mid"), card("B1", "Based"), SLOW, TRAIL },
			owned = {},
			count = 2,
			allowCurses = true,
			weights = { Mid = 1, Based = 1 },
			maxCurses = 1,
		}
		local function isM1(id: string): boolean
			return id == "M1"
		end
		expect(math.abs(share(params, 2, isM1, 60000) - 0.25) < 0.01).toBe(true)
	end)
end)

return nil
