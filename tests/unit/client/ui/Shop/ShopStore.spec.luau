--!strict
-- How the shop reads what the server and Roblox send it.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShopStore = require(StarterPlayer.StarterPlayerScripts.Client.ui.Shop.ShopStore)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("ShopStore", function()
	it("reads the server's list of ids, and tells an empty list from no word yet", function()
		expect(ShopStore.ids("PopQuiz,Toasted")).toEqual({ PopQuiz = true, Toasted = true })
		expect(ShopStore.ids("")).toEqual({})
		expect(ShopStore.ids(nil)).toBeNil()
		expect(ShopStore.ids(5)).toBeNil()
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
