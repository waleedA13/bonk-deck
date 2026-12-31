--!strict
-- The shop page wired to a pretend store: what each button says, and what a press asks for.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
local MainMenu = require(Client.ui.MainMenu.MainMenu)
local MenuModel = require(Client.ui.MainMenu.MenuModel)
local MenuMotion = require(Client.ui.MainMenu.MenuMotion)
local ShopController = require(Client.ui.Shop.ShopController)
local ShopModel = require(Client.ui.Shop.ShopModel)
local ShopPage = require(Client.ui.Shop.ShopPage)
local ShopStore = require(Client.ui.Shop.ShopStore)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

describe("ShopController", function()
	local parent: Folder
	local menu: MainMenu.Menu
	local shop: ShopController.Shop
	local products: { [number]: ShopModel.Product }
	local mine: ShopStore.Mine?
	local prompted: { number }
	local worn: { string }
	local opens: boolean
	local changed: () -> ()
	local closed: (passId: number, bought: boolean) -> ()
	local packs: (count: number?) -> ()
	local asked: { string }

	local store: ShopStore.Store = {
		product = function(passId)
			return products[passId]
		end,
		prompt = function(passId)
			table.insert(prompted, passId)
			return opens
		end,
		mine = function()
			return mine
		end,
		wear = function(id, on)
			table.insert(worn, `{id} {on}`)
		end,
		follow = function(onChanged, onClosed)
			changed, closed = onChanged, onClosed
			return function() end
		end,
	}

	local function start(passes: { [string]: number })
		shop = ShopController.start(menu.shopBody :: Frame, menu.parts, store, passes, {
			openPacks = function()
				table.insert(asked, "packs")
			end,
			play = function()
				table.insert(asked, "play")
			end,
			followPacks = function(set)
				packs = set
				set(nil)
			end,
		})
		ShopPage.fit(shop.page, Vector2.new(940, 373), MenuModel.layout(true), 0.75)
		ShopController.opened(shop)
	end

	local function says(id: string): string
		return shop.page.lockers[id].word.Text
	end

	beforeEach(function()
		MenuMotion.reduced = true
		products = { [11] = { name = "Pop Quiz", price = 49 } }
		mine = { owned = {}, worn = {} }
		prompted, worn, asked, opens = {}, {}, {}, true
		parent = Instance.new("Folder")
		menu = MainMenu.new(parent, MenuModel.openModes(MenuModel.MODES, {}), {
			play = function() end,
			skins = function() end,
			settings = function() end,
		}, false, true)
	end)

	afterEach(function()
		ShopController.stop(shop)
		MainMenu.destroy(menu)
		parent:Destroy()
		MenuMotion.reduced = false
	end)

	it("shows SOON on every item while there are no passes, and no such button can be pressed", function()
		start({})
		for _, item in ShopModel.ITEMS do
			expect(says(item.id)).toBe("SOON")
			expect(shop.page.lockers[item.id].buy.button.Interactable).toBe(false)
			ShopController.press(shop, item.id)
		end
		expect(prompted).toEqual({})
	end)

	it("sells at Roblox's own name and price, and asks for nothing but Roblox's window", function()
		products[11] = { name = "Popcorn Party", price = 75 }
		start({ PopQuiz = 11 })
		local locker = shop.page.lockers.PopQuiz
		expect(says("PopQuiz")).toBe("BUY")
		expect(locker.price.Text).toBe(`{utf8.char(0xE002)}75`)
		expect(locker.name.Text).toBe("POPCORN PARTY")
		ShopController.press(shop, "PopQuiz")
		expect(prompted).toEqual({ 11 })
		expect(says("PopQuiz")).toBe("LOADING")
		ShopController.press(shop, "PopQuiz") -- a double tap opens one window
		expect(prompted).toEqual({ 11 })
		expect(worn).toEqual({})
	end)

	it("gives nothing by itself: a bought item waits for the server's word", function()
		start({ PopQuiz = 11 })
		ShopController.press(shop, "PopQuiz")
		closed(11, true)
		expect(says("PopQuiz")).toBe("UNLOCKING")
		ShopController.press(shop, "PopQuiz") -- paid: never a second window
		expect(prompted).toEqual({ 11 })
		mine = { owned = { PopQuiz = true }, worn = {} }
		changed()
		expect(says("PopQuiz")).toBe("EQUIP")
		ShopController.press(shop, "PopQuiz")
		expect(worn).toEqual({ "PopQuiz true" })
		expect(says("PopQuiz")).toBe("EQUIP") -- until the server agrees
		mine = { owned = { PopQuiz = true }, worn = { PopQuiz = true } }
		changed()
		expect(says("PopQuiz")).toBe("EQUIPPED")
		expect(shop.page.lockers.PopQuiz.tick.Visible).toBe(true)
		ShopController.press(shop, "PopQuiz")
		expect(worn).toEqual({ "PopQuiz true", "PopQuiz false" })
	end)

	it("says CANCELLED when the window closes without a purchase, and can be bought again", function()
		start({ PopQuiz = 11 })
		ShopController.press(shop, "PopQuiz")
		closed(11, false)
		expect(says("PopQuiz")).toBe("CANCELLED")
		ShopController.press(shop, "PopQuiz")
		expect(prompted).toEqual({ 11, 11 })
	end)

	it("offers TRY AGAIN when Roblox has no answer, and BUY once it has", function()
		products = {}
		start({ PopQuiz = 11 })
		expect(says("PopQuiz")).toBe("TRY AGAIN")
		products = { [11] = { name = "Pop Quiz", price = 49 } }
		ShopController.press(shop, "PopQuiz")
		expect(says("PopQuiz")).toBe("BUY")
		opens = false
		ShopController.press(shop, "PopQuiz")
		expect(says("PopQuiz")).toBe("TRY AGAIN")
	end)

	it("never sells before the server has said what is owned", function()
		mine = nil
		start({ PopQuiz = 11 })
		expect(says("PopQuiz")).toBe("LOADING")
		ShopController.press(shop, "PopQuiz")
		expect(prompted).toEqual({})
	end)

	it("ignores another shop's window, and forgets a window that never answered when the page opens again", function()
		start({ PopQuiz = 11 })
		closed(99, true)
		expect(says("PopQuiz")).toBe("BUY")
		ShopController.press(shop, "PopQuiz")
		ShopController.opened(shop)
		expect(says("PopQuiz")).toBe("BUY")
	end)

	it("opens earned packs, or sends a player without any to a match", function()
		start({})
		local box = shop.page.packs
		expect(box.line.Text).toBe("EARNED")
		expect(box.open.button.Interactable).toBe(false) -- the server hasn't said how many
		packs(3)
		expect({ box.word.Text, box.count.Text }).toEqual({ "OPEN", "3" })
		ShopController.pressPacks(shop)
		packs(0)
		expect(box.word.Text).toBe("PLAY A MATCH")
		expect(box.badge.Visible).toBe(false)
		ShopController.pressPacks(shop)
		expect(asked).toEqual({ "packs", "play" })
	end)

	it("starts a gamepad on the first button that does something", function()
		start({ Toasted = 11 })
		expect(ShopPage.firstButton(shop.page)).toBe(shop.page.lockers.Toasted.buy.button)
	end)

	it("writes every word in the game's one font", function()
		start({ PopQuiz = 11 })
		for _, object in (menu.shopBody :: Frame):GetDescendants() do
			if (object:IsA("TextLabel") or object:IsA("TextButton")) and object.Text ~= "" then
				expect((object :: any).FontFace.Family).toBe(UiStyle.Font.Family)
			end
		end
	end)
end)
