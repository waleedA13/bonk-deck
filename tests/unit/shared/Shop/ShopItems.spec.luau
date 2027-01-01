--!strict
-- The shop's item list (#450): ids, slots, the pass id per experience, and reading what a player has equipped.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local TEST = Config.Experiences.TestUniverseId
local LIVE = Config.Experiences.LiveUniverseId

local function item(passIds: { [number]: number }): ShopItems.Item
	return { id = "Sample", slot = "WinCrown", passIds = passIds }
end

describe("ShopItems.List", function()
	it("sells the three first items, each in its own slot", function()
		local slots = {}
		for _, entry in ShopItems.List do
			table.insert(slots, `{entry.id}={entry.slot}`)
		end
		expect(slots).toEqual({ "PopQuiz=KnockoutEffect", "BigCheese=WinCrown", "Toasted=KnockoutCard" })
	end)

	it("has a pass id for Test and for Live on every item (0: not made yet)", function()
		for _, entry in ShopItems.List do
			for _, universeId in { TEST, LIVE } do
				local id = entry.passIds[universeId]
				expect(`{entry.id}: {type(id)}`).toBe(`{entry.id}: number`)
				expect(id >= 0 and id == math.floor(id)).toBe(true)
			end
		end
	end)

	it("has Test's passes for the three first items (#452), so the shop can be tried there and in Studio", function()
		for _, id in { "PopQuiz", "BigCheese", "Toasted" } do
			local entry = ShopItems.get(id) :: ShopItems.Item
			for _, universeId in { TEST, 0 } do
				expect(`{id}: {type(ShopItems.passId(entry, universeId))}`).toBe(`{id}: number`)
			end
		end
	end)

	it("uses no pass id twice, so a purchase always means one item", function()
		local seen = {}
		for _, entry in ShopItems.List do
			for _, id in entry.passIds do
				if id ~= 0 then
					expect(seen[id]).toBe(nil)
					seen[id] = entry.id
				end
			end
		end
	end)

	it("is frozen, so no code can change what is for sale", function()
		expect(table.isfrozen(ShopItems)).toBe(true)
		expect(table.isfrozen(ShopItems.List)).toBe(true)
		for _, entry in ShopItems.List do
			expect(table.isfrozen(entry)).toBe(true)
			expect(table.isfrozen(entry.passIds)).toBe(true)
		end
	end)
end)

describe("ShopItems.get", function()
	it("finds an item by its id", function()
		local found = ShopItems.get("BigCheese")
		expect(found and found.slot).toBe("WinCrown")
	end)

	it("answers nil for an unknown id and for anything that isn't one", function()
		for _, id in { "bigcheese", "", 1, true, {} } :: { any } do
			expect(ShopItems.get(id)).toBe(nil)
		end
		expect(ShopItems.get(nil)).toBe(nil)
	end)
end)

describe("ShopItems.passId", function()
	it("gives each experience its own pass", function()
		local sample = item({ [TEST] = 11, [LIVE] = 22 })
		expect(ShopItems.passId(sample, TEST)).toBe(11)
		expect(ShopItems.passId(sample, LIVE)).toBe(22)
	end)

	it("answers nil where the pass isn't made yet or the experience is another one: not for sale", function()
		local sample = item({ [TEST] = 0, [LIVE] = 22 })
		expect(ShopItems.passId(sample, TEST)).toBe(nil)
		expect(ShopItems.passId(sample, 123)).toBe(nil)
	end)

	it("uses Test's pass in a place file that was never published (universe 0, only in Studio)", function()
		expect(ShopItems.passId(item({ [TEST] = 11, [LIVE] = 22 }), 0)).toBe(11)
	end)
end)

describe("ShopItems.equippedBy", function()
	it("reads the player's item in a slot from the attribute the server sets", function()
		local player = Instance.new("Folder")
		player:SetAttribute(ShopItems.attribute("KnockoutEffect"), "PopQuiz")
		expect(ShopItems.equippedBy(player, "KnockoutEffect")).toBe("PopQuiz")
		expect(ShopItems.equippedBy(player, "WinCrown")).toBe(nil)
		player:Destroy()
	end)

	it("keeps the slots apart: one item in each, all at the same time", function()
		expect(ShopItems.attribute("KnockoutEffect")).toBe("ShopKnockoutEffect")
		expect(ShopItems.attribute("WinCrown")).toBe("ShopWinCrown")
		expect(ShopItems.attribute("KnockoutCard")).toBe("ShopKnockoutCard")
		local player = Instance.new("Folder")
		for _, entry in ShopItems.List do
			player:SetAttribute(ShopItems.attribute(entry.slot), entry.id)
		end
		for _, entry in ShopItems.List do
			expect(ShopItems.equippedBy(player, entry.slot)).toBe(entry.id)
		end
		player:Destroy()
	end)

	it("answers nil for an item this version doesn't know or that belongs in another slot", function()
		local player = Instance.new("Folder")
		player:SetAttribute(ShopItems.attribute("WinCrown"), "PopQuiz")
		player:SetAttribute(ShopItems.attribute("KnockoutCard"), "FromTheFuture")
		expect(ShopItems.equippedBy(player, "WinCrown")).toBe(nil)
		expect(ShopItems.equippedBy(player, "KnockoutCard")).toBe(nil)
		player:Destroy()
	end)

	it("answers nil when there is no player (a bot, or somebody who left)", function()
		expect(ShopItems.equippedBy(nil, "KnockoutEffect")).toBe(nil)
	end)
end)
