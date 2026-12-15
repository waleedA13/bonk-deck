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

	it("never draws a card whose rarity has a zero or missing weight", function()
		for seed = 1, 200 do
			for _, id in generate({ weights = { Mid = 60, Based = 0 }, count = 4 }, seed) do
				expect(table.find(MID, id) ~= nil).toBe(true)
			end
		end
	end)

	it("draws by weight: a single offer is Mid about as often as the weights say", function()
		local rng = Random.new(7)
		local mid, draws = 0, 20000
		for _ = 1, draws do
			local params = { pool = POOL, owned = {}, count = 1, allowCurses = true, weights = WEIGHTS, maxCurses = 1 }
			local id = Offers.generate(params, rng)[1]
			mid += if table.find(MID, id) then 1 else 0
		end
		-- 4 Mid at 60 against 4 Based at 25: 240 / 340.
		expect(math.abs(mid / draws - 240 / 340) < 0.02).toBe(true)
	end)
end)

return nil
