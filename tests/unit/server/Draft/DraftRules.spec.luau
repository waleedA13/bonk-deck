--!strict
-- Who gets how many offers and picks in a draft (#16): 4 offers for the first 3 knocked out, 2 picks for last place.
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local DraftRules = require(ServerScriptService.Server.Draft.DraftRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function standing(fields: { [string]: any }): DraftRules.Standing
	return {
		participants = fields.participants or { 1, 2, 3, 4, 5, 6 },
		wins = fields.wins or {},
		knockoutOrder = fields.knockoutOrder or {},
		kills = fields.kills or {},
	}
end

describe("DraftRules.starterPool (#205)", function()
	it("leaves out a card that only packs give, and keeps the catalog's order", function()
		local mag, thicc = Cards.get("BiggerMag") :: Cards.Card, Cards.get("ThiccSkin") :: Cards.Card
		local packOnly = table.clone(thicc) :: any
		packOnly.id = "PackOnly"
		local pool = DraftRules.starterPool({ mag, packOnly, thicc })
		expect(#pool).toBe(2)
		expect(pool[1]).toBe(mag)
		expect(pool[2]).toBe(thicc)
	end)
end)

describe("DraftRules.offerCount", function()
	it("gives 4 offers to the 3 knocked out first and 3 to everyone else", function()
		local s = standing({ knockoutOrder = { 4, 2, 6, 1, 5 } })
		local counts = {}
		for id = 1, 6 do
			counts[id] = DraftRules.offerCount(s, id)
		end
		expect(counts).toEqual({ 3, 4, 3, 4, 3, 4 })
	end)

	it("gives 4 only to the 2 knocked out when only 2 were", function()
		local s = standing({ knockoutOrder = { 5, 3 } })
		expect(DraftRules.offerCount(s, 5)).toBe(4)
		expect(DraftRules.offerCount(s, 3)).toBe(4)
		expect(DraftRules.offerCount(s, 1)).toBe(3)
	end)

	it("skips a leaver's id in the knockout order, so the next player moves up", function()
		local s = standing({ participants = { 1, 2, 3, 4, 5 }, knockoutOrder = { 9, 1, 2, 3, 4 } })
		expect(DraftRules.offerCount(s, 3)).toBe(4)
		expect(DraftRules.offerCount(s, 4)).toBe(3)
	end)
end)

describe("DraftRules.lastPlace", function()
	it("is the player with the fewest round wins", function()
		local s = standing({ wins = { [1] = 2, [2] = 1, [3] = 1, [4] = 1, [5] = 1, [6] = 0 } })
		expect(DraftRules.lastPlace(s, Random.new(1))).toBe(6)
	end)

	it("breaks a tie by who was knocked out earliest this round", function()
		local s = standing({ wins = { [1] = 1, [2] = 1 }, knockoutOrder = { 2, 5, 4, 1 } })
		expect(DraftRules.lastPlace(s, Random.new(1))).toBe(5)
	end)

	it("breaks a tie nobody was knocked out of by the fewest kills", function()
		local s = standing({
			wins = { [1] = 1, [2] = 1, [3] = 1 },
			knockoutOrder = { 2, 3, 1 },
			kills = { [4] = 3, [5] = 1, [6] = 2 },
		})
		expect(DraftRules.lastPlace(s, Random.new(1))).toBe(5)
	end)

	it("picks at random from a full tie: always one of the tied, the same for one seed", function()
		local s = standing({ wins = { [1] = 1, [2] = 1 }, kills = { [1] = 2, [2] = 2 } })
		local seen = {}
		for seed = 1, 200 do
			local id = DraftRules.lastPlace(s, Random.new(seed)) :: number
			expect(id >= 3 and id <= 6).toBe(true)
			expect(DraftRules.lastPlace(s, Random.new(seed))).toBe(id)
			seen[id] = true
		end
		expect(seen).toEqual({ [3] = true, [4] = true, [5] = true, [6] = true })
	end)

	it("is nobody with fewer than 2 participants", function()
		expect(DraftRules.lastPlace(standing({ participants = { 1 } }), Random.new(1))).toBe(nil)
		expect(DraftRules.lastPlace(standing({ participants = {} }), Random.new(1))).toBe(nil)
	end)

	it("can be the Leader when everyone has the same wins and the Leader went out first", function()
		local s = standing({ participants = { 1, 2 }, wins = { [1] = 1, [2] = 1 }, knockoutOrder = { 1 } })
		expect(DraftRules.lastPlace(s, Random.new(1))).toBe(1)
	end)
end)

describe("DraftRules.pickCount", function()
	it("gives last place 2 picks and everyone else 1", function()
		expect(DraftRules.pickCount(6, 6, 3)).toBe(2)
		expect(DraftRules.pickCount(1, 6, 3)).toBe(1)
		expect(DraftRules.pickCount(1, nil, 3)).toBe(1)
	end)

	it("never gives more picks than offers", function()
		expect(DraftRules.pickCount(6, 6, 1)).toBe(1)
		expect(DraftRules.pickCount(1, 6, 0)).toBe(0)
	end)
end)

return nil
