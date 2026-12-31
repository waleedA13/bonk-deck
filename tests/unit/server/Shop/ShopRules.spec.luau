--!strict
-- ShopRules (#450): parsing an EquipShopItem request, who may equip what, and which saved picks still show.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local ShopRules = require(ServerScriptService.Server.Shop.ShopRules)
local Types = require(ReplicatedStorage.Shared.Types)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

type Ownership = { [Types.ShopItemId]: Types.ShopOwnership }

describe("ShopRules.parse", function()
	it("reads which item, and whether to put it on or take it off", function()
		local item, equip = ShopRules.parse({ itemId = "PopQuiz", equip = true })
		expect(item).toBe(ShopItems.get("PopQuiz"))
		expect(equip).toBe(true)
		local other, off = ShopRules.parse({ itemId = "Toasted", equip = false })
		expect(other).toBe(ShopItems.get("Toasted"))
		expect(off).toBe(false)
	end)

	it("refuses anything that isn't exactly { itemId, equip } with a known item", function()
		local bad = {
			"PopQuiz" :: any,
			5,
			true,
			{},
			{ itemId = "PopQuiz" },
			{ equip = true },
			{ itemId = "PopQuiz", equip = 1 },
			{ itemId = "PopQuiz", equip = "true" },
			{ itemId = 5, equip = true },
			{ itemId = { "PopQuiz" }, equip = true },
			{ itemId = "popquiz", equip = true },
			{ itemId = "", equip = true },
			{ itemId = string.rep("a", 100000), equip = true },
			{ itemId = "PopQuiz", equip = true, slot = "WinCrown" },
			{ "PopQuiz" :: any, true },
			setmetatable({ itemId = "PopQuiz", equip = true }, {}),
		}
		for i, payload in bad do
			local item, equip = ShopRules.parse(payload)
			expect(`{i}: {item == nil} {equip}`).toBe(`{i}: true nil`)
		end
		local none = ShopRules.parse(nil)
		expect(none).toBe(nil)
	end)
end)

describe("ShopRules.refusal", function()
	local popQuiz = ShopItems.get("PopQuiz") :: ShopItems.Item

	it("lets a player equip only an item the server knows they own", function()
		expect(ShopRules.refusal(popQuiz, true, { PopQuiz = "Owned" } :: Ownership)).toBe(nil)
		expect(ShopRules.refusal(popQuiz, true, { PopQuiz = "NotOwned" } :: Ownership)).toBe("NotOwned")
		expect(ShopRules.refusal(popQuiz, true, { BigCheese = "Owned" } :: Ownership)).toBe("NotOwned")
	end)

	it("doesn't call an item not owned while Roblox hasn't answered, and doesn't equip it either", function()
		expect(ShopRules.refusal(popQuiz, true, { PopQuiz = "Unknown" } :: Ownership)).toBe("NotKnownYet")
	end)

	it("lets a player take an item off whatever Roblox says", function()
		for _, state in { "Owned", "NotOwned", "Unknown" } :: { Types.ShopOwnership } do
			expect(ShopRules.refusal(popQuiz, false, { PopQuiz = state } :: Ownership)).toBe(nil)
		end
	end)
end)

describe("ShopRules.showing", function()
	it("shows every saved pick the player owns, each in its slot", function()
		local saved = { KnockoutEffect = "PopQuiz", WinCrown = "BigCheese" }
		expect(ShopRules.showing(saved, { PopQuiz = "Owned", BigCheese = "Owned" } :: Ownership)).toEqual(saved)
		expect(ShopRules.showing({}, { PopQuiz = "Owned" } :: Ownership)).toEqual({})
	end)

	it("keeps showing a saved pick while its check hasn't answered: a slow check takes nothing away", function()
		local saved = { KnockoutEffect = "PopQuiz" }
		expect(ShopRules.showing(saved, { PopQuiz = "Unknown" } :: Ownership)).toEqual(saved)
	end)

	it("drops a pick Roblox says the player doesn't own (refunded), without touching the save", function()
		local saved = { KnockoutEffect = "PopQuiz", WinCrown = "BigCheese" }
		local ownership: Ownership = { PopQuiz = "NotOwned", BigCheese = "Owned" }
		expect(ShopRules.showing(saved, ownership)).toEqual({ WinCrown = "BigCheese" })
		expect(saved).toEqual({ KnockoutEffect = "PopQuiz", WinCrown = "BigCheese" })
	end)

	it("drops an item or a slot this version doesn't know, and an item saved in the wrong slot", function()
		local saved = { KnockoutEffect = "GoneItem", WinCrown = "PopQuiz", OldSlot = "BigCheese" }
		local ownership: Ownership = { PopQuiz = "Owned", BigCheese = "Owned", GoneItem = "Owned" }
		expect(ShopRules.showing(saved, ownership)).toEqual({})
	end)
end)

describe("ShopRules.retryDelay", function()
	it("waits longer after each try, up to half a minute, so an outage isn't hammered and a hiccup is short", function()
		local delays = {}
		for try = 1, 8 do
			delays[try] = ShopRules.retryDelay(try)
		end
		expect(delays).toEqual({ 1, 2, 4, 8, 16, 30, 30, 30 })
		expect(ShopRules.retryDelay(5000)).toBe(30)
	end)
end)
