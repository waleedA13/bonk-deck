--!strict
-- Round timing and draft rules (#2), as the plan states them (vault Ideas/Bonk Deck Merged Plan.md, "Match format").
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Config = require(ReplicatedStorage.Shared.Config)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("Config", function()
	it("has the plan's round timing", function()
		expect(Config.Round.RoundSeconds).toBe(60)
		expect(Config.Round.StormStartSeconds).toBe(35)
		expect(Config.Round.StormStartSeconds < Config.Round.RoundSeconds).toBe(true)
	end)

	it("has the plan's match rules", function()
		expect(Config.Match.MaxPlayers).toBe(6)
		expect(Config.Match.WinsNeeded).toBe(3)
		expect(Config.Match.MaxRounds).toBe(7)
	end)

	it("has the plan's draft rules", function()
		expect(Config.Draft.Seconds).toBe(12)
		expect(Config.Draft.Offers).toBe(3)
		expect(Config.Draft.Picks).toBe(1)
		expect(Config.Draft.FirstKnockedOutCount).toBe(3)
		expect(Config.Draft.FirstKnockedOutOffers).toBe(4)
		expect(Config.Draft.LastPlacePicks).toBe(2)
	end)

	it("has a positive finite draw weight for every rarity, and the draft limits (#16, placeholders for #26)", function()
		for _, rarity in CardTypes.Rarities do
			local weight = (Config.Draft.RarityWeights :: any)[rarity]
			local ok = type(weight) == "number" and weight > 0 and weight < math.huge
			expect(`{rarity} ok={ok}`).toBe(`{rarity} ok=true`)
		end
		expect(Config.Draft.RarityWeights.Mid).toBe(60)
		expect(Config.Draft.RarityWeights.Based).toBe(25)
		expect(Config.Draft.RarityWeights.Goated).toBe(11)
		expect(table.isfrozen(Config.Draft.RarityWeights :: any)).toBe(true)
		expect(Config.Draft.MaxCursesPerOffer).toBe(1)
		expect(Config.Draft.PickRequestsPerSecond).toBe(4)
	end)

	it("is frozen all the way down, so no code changes the rules at runtime", function()
		expect(table.isfrozen(Config :: any)).toBe(true)
		for name, section in Config :: any do
			if type(section) == "table" then
				expect(`{name} frozen={table.isfrozen(section)}`).toBe(`{name} frozen=true`)
			end
		end
	end)
end)

return nil
