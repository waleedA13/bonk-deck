--!strict
-- How the shop reads what Roblox sends it, and which passes it sells.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local ShopStore = require(StarterPlayer.StarterPlayerScripts.Client.ui.Shop.ShopStore)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("ShopStore", function()
	it("sells exactly the passes the shared list has for this experience", function()
		local passes = ShopStore.live().passes
		for _, item in ShopItems.List do
			expect(passes[item.id]).toBe(ShopItems.passId(item, game.GameId))
		end
	end)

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
