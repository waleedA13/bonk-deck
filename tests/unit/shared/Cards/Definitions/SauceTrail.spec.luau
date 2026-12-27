--!strict
-- Sauce Trail (#16, plan card 14): Based Curse on the Leader, a sauce trail for 10 s. The server records the mark;
-- clients draw the trail (#23).
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Curse = require(ServerScriptService.Server.Cards.Curse)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local Cards = require(ReplicatedStorage.Shared.Cards)
local Config = require(ReplicatedStorage.Shared.Config)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local WHO = if Config.Hands.Enabled then "the target" else "the Leader"

local function card(): Cards.Card
	local found = Cards.get("SauceTrail")
	assert(found, "SauceTrail is missing from the catalog")
	return found
end

describe("Sauce Trail", function()
	it("is in the catalog with the plan's values", function()
		expect(card()).toEqual({
			id = "SauceTrail",
			name = "Sauce Trail",
			rarity = "Based",
			type = "Curse",
			target = "Leader",
			image = "rbxassetid://125574828348657",
			effects = { { kind = "curse", mark = "SauceTrail", seconds = 10 } },
		})
	end)

	it("shows its effect line, the same on every copy", function()
		expect(CardText.effectLine(card())).toBe(`10 s: {WHO} leaves a sauce trail`)
		expect(CardText.effectLine(card(), 3)).toBe(`10 s: {WHO} leaves a sauce trail`)
	end)

	it("marks the Leader for 10 s from the round start, never past the round's end", function()
		local curses = {}
		Curse.apply(curses, card(), 100, 160)
		expect(Curse.marks(curses, 109.9)).toEqual({ "SauceTrail" })
		expect(Curse.marks(curses, 110)).toEqual({})

		local late = {}
		Curse.apply(late, card(), 155, 160)
		expect(Curse.marks(late, 159.9)).toEqual({ "SauceTrail" })
		expect(Curse.marks(late, 160)).toEqual({})
	end)
end)

return nil
