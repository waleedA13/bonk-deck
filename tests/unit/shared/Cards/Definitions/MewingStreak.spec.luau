--!strict
-- Mewing Streak (#15, plan card 13): Goated Upgrade, +5% damage per 3 s without taking damage, max 30%, lost when hit.
-- Checks the catalog's config against the engine's streak handler (CardBuild) and generated line (CardText).
-- Any hit restarts the streak, even one Bubble Wrap Armor takes whole (HANDOFF §7, shield hits).
local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardBuild = require(ServerScriptService.Server.Cards.CardBuild)
local CardText = require(ReplicatedStorage.Shared.Cards.CardText)
local Cards = require(ReplicatedStorage.Shared.Cards)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function get(id: string): Cards.Card
	local found = Cards.get(id)
	assert(found, `{id} is not in the catalog`)
	return found
end

local function card(): Cards.Card
	return get("MewingStreak")
end

describe("Mewing Streak config", function()
	it("loads from the catalog as the plan's card", function()
		local streak = card()
		expect(streak.name).toBe("Mewing Streak")
		expect(streak.rarity).toBe("Goated")
		expect(streak.type).toBe("Upgrade")
		expect(streak.target).toBe("Self")
		expect(streak.effects).toEqual({ { kind = "streak", everySeconds = 3, bonus = 0.05, maxBonus = 0.3 } })
	end)

	it("shows the generated line, full for copy 1 and half from copy 3", function()
		expect(CardText.effectLine(card(), 1)).toBe("+5% damage per 3 s without being hit, max +30%")
		expect(CardText.effectLine(card(), 2)).toBe("+5% damage per 3 s without being hit, max +30%")
		expect(CardText.effectLine(card(), 3)).toBe("+2.5% damage per 3 s without being hit, max +15%")
		expect(CardText.isHalfValue(card(), 3)).toBe(true)
	end)
end)

describe("Mewing Streak through the streak handler", function()
	it("adds 5% for every full 3 s without being hit", function()
		local build = CardBuild.new({ card() })
		expect(CardBuild.streakMultiplier(build, 0)).toBe(1)
		expect(CardBuild.streakMultiplier(build, 2.99)).toBe(1)
		expect(CardBuild.streakMultiplier(build, 3)).toBeCloseTo(1.05, 6)
		expect(CardBuild.streakMultiplier(build, 5.9)).toBeCloseTo(1.05, 6)
		expect(CardBuild.streakMultiplier(build, 6)).toBeCloseTo(1.1, 6)
		expect(CardBuild.streakMultiplier(build, 15)).toBeCloseTo(1.25, 6)
	end)

	it("caps at +30%, reached after 18 s", function()
		local build = CardBuild.new({ card() })
		expect(CardBuild.streakMultiplier(build, 18)).toBeCloseTo(1.3, 6)
		expect(CardBuild.streakMultiplier(build, 21)).toBeCloseTo(1.3, 6)
		expect(CardBuild.streakMultiplier(build, 60)).toBeCloseTo(1.3, 6)
	end)

	it("stacks a 3rd copy at half value: max +75% with 3 copies", function()
		expect(CardBuild.streakMultiplier(CardBuild.new({ card(), card(), card() }), 60)).toBeCloseTo(1.75, 6)
	end)

	it("restarts from nothing after a hit", function()
		local build = CardBuild.new({ card() })
		expect(CardBuild.streakMultiplier(build, 18)).toBeCloseTo(1.3, 6)
		local _, _, dealt = CardBuild.absorb(0, 10)
		expect(dealt > 0).toBe(true)
		expect(CardBuild.streakMultiplier(build, 0)).toBe(1)
	end)

	it("restarts on a hit Bubble Wrap Armor takes whole: the hit still counts as dealt", function()
		local build = CardBuild.new({ card(), get("BubbleWrapArmor") })
		expect(CardBuild.streakMultiplier(build, 18)).toBeCloseTo(1.3, 6)
		local toHealth, shieldLeft, dealt = CardBuild.absorb(CardBuild.roundStartShield(build), 10)
		expect(toHealth).toBe(0)
		expect(shieldLeft).toBe(20)
		expect(dealt).toBe(10)
		expect(CardBuild.streakMultiplier(build, 0)).toBe(1)
	end)
end)

return nil
