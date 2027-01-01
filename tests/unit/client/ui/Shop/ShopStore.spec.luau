--!strict
-- How the shop reads what Roblox sends it, and which passes it sells.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local Client = StarterPlayer.StarterPlayerScripts.Client
local PopQuizFx = require(Client.vfx.PopQuizFx)
local Shop = Client.ui.Shop
local ShopModel = require(Shop.ShopModel)
local ShopStore = require(Shop.ShopStore)

local TEST = Config.Experiences.TestUniverseId

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("ShopStore.passes", function()
	it("sells nothing that does nothing yet: an item waits until its effect is in the game", function()
		for _, item in ShopItems.List do
			local pass = if ShopModel.WAITS[item.id] then nil else ShopItems.passId(item, TEST)
			expect(ShopStore.passes(TEST)[item.id]).toBe(pass)
		end
		expect(ShopStore.live().passes).toEqual(ShopStore.passes(game.GameId))
	end)

	it("keeps Pop Quiz at SOON until its models are uploaded", function()
		local popcorn = true
		for _, art in PopQuizFx.Art do
			popcorn = popcorn and art.mesh ~= "" and art.picture ~= ""
		end
		local passes = ShopStore.passes(TEST)
		if not popcorn then
			expect(passes.PopQuiz).toBeNil()
			expect(ShopModel.state({ passId = passes.PopQuiz } :: any)).toBe("Soon")
		end
		-- Toasted's card is in the game: its pass decides, and without a price it is SOON too.
		expect(passes.Toasted).never.toBeNil()
		expect(ShopModel.state({
			passId = passes.Toasted,
			product = { name = "Toasted" },
			owned = "NotOwned",
		})).toBe("Soon")
	end)

	it("knows no pass in an experience that has none", function()
		expect(ShopStore.passes(1)).toEqual({})
	end)
end)

describe("ShopStore", function()
	it("takes a price only from a pass that is for sale", function()
		expect(ShopStore.read({ Name = "Pop Quiz", PriceInRobux = 49, IsForSale = true })).toEqual({
			name = "Pop Quiz",
			price = 49,
		})
		expect(ShopStore.read({ Name = "Pop Quiz", PriceInRobux = 49, IsForSale = false })).toEqual({
			name = "Pop Quiz",
		})
		expect(ShopStore.read({ Name = "Pop Quiz", IsForSale = true })).toEqual({ name = "Pop Quiz" })
		expect(ShopStore.read(nil)).toBeNil()
		expect(ShopStore.read({ PriceInRobux = 49, IsForSale = true })).toBeNil()
	end)
end)
