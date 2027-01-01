--!strict
-- The winner's crown (#451): whose own crown it is, and when its pictures move.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local Awards = StarterPlayer.StarterPlayerScripts.Client.ui.Awards
local AwardsMotion = require(Awards.AwardsMotion)
local ShopModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.Shop.ShopModel)
local WinCrown = require(Awards.WinCrown)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("WinCrown.of", function()
	local real = WinCrown.Images.BigCheese
	local player: Folder

	it("is not for sale while it has no picture: its buyer would see the free crown", function()
		expect(real ~= "" or ShopModel.WAITS.BigCheese).toBe(true)
	end)

	beforeEach(function()
		player = Instance.new("Folder")
		WinCrown.Images.BigCheese = "rbxassetid://1"
	end)

	afterEach(function()
		player:Destroy()
		WinCrown.Images.BigCheese = real
	end)

	it("is the crown the player equipped", function()
		player:SetAttribute(ShopItems.attribute("WinCrown"), "BigCheese")
		expect(WinCrown.of(player)).toBe("rbxassetid://1")
	end)

	it("is nothing for a player without one, a bot, or somebody who left", function()
		expect(WinCrown.of(player)).toBeNil()
		expect(WinCrown.of(nil)).toBeNil()
	end)

	it("is nothing while that crown has no picture yet", function()
		WinCrown.Images.BigCheese = ""
		player:SetAttribute(ShopItems.attribute("WinCrown"), "BigCheese")
		expect(WinCrown.of(player)).toBeNil()
	end)
end)

describe("WinCrown.Images", function()
	it("has an uploaded sheet for every crown the shop sells", function()
		for _, item in ShopItems.List do
			if item.slot == "WinCrown" then
				expect(WinCrown.Images[item.id]).toMatch("^rbxassetid://%d+$")
			end
		end
	end)
end)

describe("WinCrown.frame", function()
	it("shows only two eyes in the dark until the crown has landed", function()
		for t = 0, AwardsMotion.HIT, 0.01 do
			expect(WinCrown.frame(t)).toBe(1)
		end
	end)

	it("never shows the mouse out before it jumps out", function()
		local last = 1
		for t = 0, AwardsMotion.HIT + 0.3, 0.01 do
			local frame = WinCrown.frame(t)
			expect(frame).toBeGreaterThanOrEqual(last)
			last = frame
		end
	end)

	it("has the mouse furthest out a fifth of a second after the landing", function()
		expect(WinCrown.frame(AwardsMotion.HIT + 0.12)).toBe(3)
		expect(WinCrown.frame(AwardsMotion.HIT + 0.2)).toBe(4)
		expect(WinCrown.frame(AwardsMotion.HIT + 0.29)).toBe(5)
	end)

	it("plays once more with the winner's cheer, then rests before the first award's turn", function()
		expect(WinCrown.frame(AwardsMotion.CHEER - 0.01)).toBe(0)
		expect(WinCrown.frame(AwardsMotion.CHEER + AwardsMotion.PLAY / 2 + 0.01)).toBe(8)
		for t = AwardsMotion.TROPHIES, 10, 0.1 do
			expect(WinCrown.frame(t)).toBe(0)
		end
		expect(WinCrown.frame(math.huge)).toBe(0) -- Reduced Motion
	end)
end)
