--!strict
-- The card catalog (#5): every file in src/shared/Cards/Definitions/ loads, validates and is read-only.
-- #14 and #15 add one spec per card on top of this one.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CardValidator = require(ReplicatedStorage.Shared.Cards.CardValidator)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("Cards", function()
	it("has Zoomies as the plan states it: Mid Upgrade, +20% move speed", function()
		local card = Cards.get("Zoomies")
		assert(card, "Zoomies is missing")
		expect(card.rarity).toBe("Mid")
		expect(card.type).toBe("Upgrade")
		expect(card.target).toBe("Self")
		expect(card.effects).toEqual({ { kind = "stat", stat = "MoveSpeed", mul = 1.2 } })
	end)

	it("has Extra Crispy as the plan states it: Mid Upgrade, +15% damage", function()
		local card = Cards.get("ExtraCrispy")
		assert(card, "ExtraCrispy is missing")
		expect(card.name).toBe("Extra Crispy")
		expect(card.rarity).toBe("Mid")
		expect(card.effects).toEqual({ { kind = "stat", stat = "Damage", mul = 1.15 } })
	end)

	it("returns nil for an id that isn't a card", function()
		expect(Cards.get("NotACard")).toBeNil()
		expect(Cards.has("NotACard")).toBe(false)
		expect(Cards.has("Zoomies")).toBe(true)
	end)

	it("lists every card once, sorted by id, and every one is valid", function()
		local all = Cards.all()
		expect(#all >= 2).toBe(true)
		local entries = {}
		for index, card in all do
			if index > 1 then
				expect(all[index - 1].id < card.id).toBe(true)
			end
			table.insert(entries, { fileName = card.id, card = card })
		end
		expect(CardValidator.validateAll(entries)).toEqual({})
	end)

	it("gives each launch card its own uploaded picture (#10), never shared with another card", function()
		-- BubbleWrapArmor and MewingStreak join this list once #15 adds their card files.
		local launchCards = {
			"BananaDrop",
			"BiggerMag",
			"ButterFingers",
			"ExtraCrispy",
			"FastHands",
			"MoonShoes",
			"RocketNoodles",
			"SauceTrail",
			"SpamClicker",
			"ThiccSkin",
			"TripleJump",
			"VampireFangs",
			"Zoomies",
		}
		for _, id in launchCards do
			local card = Cards.get(id)
			assert(card, `{id} is missing`)
			assert(card.image, `{id} has no image: upload its icon and add the Image id`)
		end
		local seen: { [string]: string } = {}
		for _, card in Cards.all() do
			local image = card.image
			if image then
				assert(seen[image] == nil, `{card.id} and {seen[image]} share the image {image}`)
				seen[image] = card.id
			end
		end
	end)

	it("is read-only all the way down, so no code changes a card at runtime", function()
		local card = Cards.get("Zoomies")
		assert(card, "Zoomies is missing")
		expect(table.isfrozen(card)).toBe(true)
		expect(table.isfrozen(card.effects)).toBe(true)
		expect(table.isfrozen(card.effects[1])).toBe(true)
		expect(table.isfrozen(Cards.all())).toBe(true)
	end)
end)

return nil
