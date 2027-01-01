--!strict
-- The shop page wired to a pretend store: what each button says, and what a press asks for.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
local MainMenu = require(Client.ui.MainMenu.MainMenu)
local MenuModel = require(Client.ui.MainMenu.MenuModel)
local MenuMotion = require(Client.ui.MainMenu.MenuMotion)
local ShopController = require(Client.ui.Shop.ShopController)
local ShopModel = require(Client.ui.Shop.ShopModel)
local ShopPage = require(Client.ui.Shop.ShopPage)
local ShopScene = require(Client.ui.Shop.ShopScene)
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
	local prompted: { number }
	local worn: { string }
	local opens: boolean
	local told: (state: Types.ShopStatePayload) -> ()
	local closed: (passId: number, bought: boolean) -> ()

	local store: ShopStore.Store = {
		passes = {},
		product = function(passId)
			return products[passId]
		end,
		prompt = function(passId)
			table.insert(prompted, passId)
			return opens
		end,
		equip = function(id, on)
			table.insert(worn, `{id} {on}`)
		end,
		follow = function(onState, onClosed)
			told, closed = onState, onClosed
			return function() end
		end,
	}

	-- What the server says: Pop Quiz as given, the other two not owned.
	local function serverSays(popQuiz: Types.ShopOwnership, equipped: { [Types.ShopSlot]: Types.ShopItemId }?)
		told({
			ownership = { PopQuiz = popQuiz, BigCheese = "NotOwned", Toasted = "NotOwned" },
			equipped = equipped or {},
		})
	end

	local function start(passes: { [string]: number }, silent: boolean?)
		store.passes = passes
		shop = ShopController.start(menu.shopBody :: Frame, menu.parts, store)
		ShopPage.fit(shop.page, Vector2.new(940, 373), MenuModel.layout(true), 0.75, 0)
		ShopController.opened(shop)
		if not silent then
			serverSays("NotOwned")
		end
	end

	local function says(id: string): string
		return shop.page.lockers[id].word.Text
	end

	beforeEach(function()
		MenuMotion.reduced = true
		products = { [11] = { name = "Pop Quiz", price = 49 } }
		prompted, worn, opens = {}, {}, true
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

	it("shows SOON on every item while there are no passes; pressing one only puts it on the board", function()
		start({})
		for _, item in ShopModel.ITEMS do
			expect(says(item.id)).toBe("SOON")
			expect(shop.page.lockers[item.id].buy.button.Interactable).toBe(true) -- a gamepad rests on it to read about it
			ShopController.press(shop, item.id)
			expect(shop.page.picked).toBe(item.id)
		end
		expect(prompted).toEqual({})
	end)

	it("moves a locker's tag on a press, never the unseen button under the pointer (#28)", function()
		start({})
		for _, item in ShopModel.ITEMS do
			local locker = shop.page.lockers[item.id]
			expect(locker.view:FindFirstChildOfClass("UIScale")).toBeNil()
			expect(locker.tag:FindFirstChildOfClass("UIScale")).never.toBeNil()
			expect(locker.tag.AnchorPoint).toEqual(Vector2.new(0.5, 0.5)) -- it pops from its middle
		end
	end)

	it("shows SOON on every item whose pass isn't for sale: no price, and a press opens no window", function()
		local passes: { [string]: number } = {}
		for i, item in ShopModel.ITEMS do
			passes[item.id] = 10 + i
			-- What Roblox answers for a pass with a price that is off sale.
			products[10 + i] = ShopStore.read({ Name = item.name, PriceInRobux = 39, IsForSale = false }) :: any
		end
		start(passes)
		for _, item in ShopModel.ITEMS do
			expect(says(item.id)).toBe("SOON")
			expect(shop.page.lockers[item.id].price.Text).toBe("")
			ShopController.press(shop, item.id)
			expect(says(item.id)).toBe("SOON")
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

	it("asks for one window at a time, and gets over one that Roblox never said was closed", function()
		products[12] = { name = "Big Cheese", price = 39 }
		start({ PopQuiz = 11, BigCheese = 12 })
		ShopController.press(shop, "PopQuiz")
		ShopController.press(shop, "BigCheese") -- before the first window is up
		expect(prompted).toEqual({ 11 })
		expect(says("BigCheese")).toBe("BUY")
		shop.facts.PopQuiz.asking = os.clock() - 60
		ShopController.press(shop, "BigCheese") -- a press only gets here when no window is up
		expect(prompted).toEqual({ 11, 12 })
		expect(says("PopQuiz")).toBe("BUY")
		expect(says("BigCheese")).toBe("LOADING")
		closed(11, false) -- it was only slow: Roblox dropped the second request, so nothing is open now
		expect(ShopController.asking(shop)).toBe(false)
		expect(says("BigCheese")).toBe("BUY")
	end)

	it("gives nothing by itself: a bought item waits for the server's word", function()
		start({ PopQuiz = 11 })
		ShopController.press(shop, "PopQuiz")
		closed(11, true)
		expect(says("PopQuiz")).toBe("UNLOCKING")
		ShopController.press(shop, "PopQuiz") -- paid: never a second window
		expect(prompted).toEqual({ 11 })
		serverSays("Unknown") -- it is asking Roblox
		expect(says("PopQuiz")).toBe("UNLOCKING")
		serverSays("Owned")
		expect(says("PopQuiz")).toBe("EQUIP")
		ShopController.press(shop, "PopQuiz")
		expect(worn).toEqual({ "PopQuiz true" })
		expect(says("PopQuiz")).toBe("EQUIP") -- until the server agrees
		serverSays("Owned", { KnockoutEffect = "PopQuiz" })
		expect(says("PopQuiz")).toBe("EQUIPPED")
		expect(shop.page.lockers.PopQuiz.tick.Visible).toBe(true)
		ShopController.press(shop, "PopQuiz")
		expect(worn).toEqual({ "PopQuiz true", "PopQuiz false" })
	end)

	it(
		"celebrates a purchase once: when the server says it is theirs, in whichever order the two answers come",
		function()
			start({ PopQuiz = 11 })
			local scene = shop.page.scene
			ShopPage.idle(shop.page, true)
			ShopController.press(shop, "PopQuiz")
			closed(11, true)
			serverSays("Unknown")
			expect(scene.bought).toBeNil() -- the window closing proves nothing
			serverSays("Owned")
			expect(scene.bought).toBe("PopQuiz")
			ShopScene.hush(scene)
			serverSays("Owned", { KnockoutEffect = "PopQuiz" })
			closed(11, true)
			expect(scene.bought).toBeNil()

			ShopController.press(shop, "PopQuiz") -- a second player's shop, where the server is faster
			shop.facts.PopQuiz = { passId = 11, product = products[11], owned = "NotOwned" }
			ShopController.press(shop, "PopQuiz")
			serverSays("Owned")
			expect(scene.bought).toBeNil()
			closed(11, true)
			expect(scene.bought).toBe("PopQuiz")
			expect(says("PopQuiz")).toBe("EQUIP") -- nothing waits for the show
		end
	)

	it("celebrates nothing for a cancelled window, for what they already had, or behind a closed page", function()
		start({ PopQuiz = 11 }, true)
		local scene = shop.page.scene
		ShopPage.idle(shop.page, true)
		serverSays("Owned") -- as they join
		expect(scene.bought).toBeNil()
		serverSays("NotOwned")
		ShopController.press(shop, "PopQuiz")
		closed(11, false)
		serverSays("Owned") -- bought outside the game a moment later
		expect(scene.bought).toBeNil()
		serverSays("NotOwned")
		ShopController.press(shop, "PopQuiz")
		closed(11, true)
		ShopPage.idle(shop.page, false)
		serverSays("Owned")
		ShopPage.idle(shop.page, true)
		ShopController.opened(shop)
		serverSays("Owned")
		expect(scene.bought).toBeNil()
	end)

	it("ends the show at a press on any button, which still does its job", function()
		start({ PopQuiz = 11 })
		ShopPage.idle(shop.page, true)
		ShopController.press(shop, "PopQuiz")
		closed(11, true)
		serverSays("Owned")
		ShopController.press(shop, "PopQuiz")
		expect(shop.page.scene.bought).toBeNil()
		expect(worn).toEqual({ "PopQuiz true" })
	end)

	it("stays calm when Roblox never confirms a purchase: no show, no second sale, and what to do", function()
		start({ PopQuiz = 11 })
		ShopPage.idle(shop.page, true)
		ShopController.press(shop, "PopQuiz")
		closed(11, true)
		serverSays("Unknown")
		serverSays("NotOwned") -- the server has given up asking
		expect(says("PopQuiz")).toBe("PAID")
		expect(shop.page.line.Text).toBe(ShopModel.LATE)
		expect(shop.page.scene.bought).toBeNil()
		ShopController.press(shop, "PopQuiz")
		expect(prompted).toEqual({ 11 })
		ShopPage.pick(shop.page, "Toasted")
		expect(shop.page.line.Text).toBe(ShopModel.ITEMS[3].line)
		ShopPage.pick(shop.page, "PopQuiz")
		expect(shop.page.line.Text).toBe(ShopModel.LATE)
		serverSays("Owned") -- late, but there
		expect(says("PopQuiz")).toBe("EQUIP")
		expect(shop.page.line.Text).toBe(ShopModel.ITEMS[1].line)
		expect(shop.page.scene.bought).toBe("PopQuiz")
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

	it("keeps a price it has when a second question, asked meanwhile, finds no answer", function()
		local ask = store.product
		local price = { name = "Pop Quiz", price = 49 }
		store.product = function()
			shop.facts.PopQuiz.product = price -- the first answer comes in while this one still waits
			return nil
		end
		start({ PopQuiz = 11 })
		store.product = ask
		expect(shop.facts.PopQuiz.product).toBe(price)
		expect(says("PopQuiz")).toBe("BUY")
	end)

	it("knows while Roblox's window is up, so B closes that and not the page", function()
		start({ PopQuiz = 11 })
		expect(ShopController.asking(shop)).toBe(false)
		ShopController.press(shop, "PopQuiz")
		expect(ShopController.asking(shop)).toBe(true)
		closed(11, false)
		expect(ShopController.asking(shop)).toBe(false)
	end)

	it("never sells before the server has said what is owned", function()
		start({ PopQuiz = 11 }, true)
		expect(says("PopQuiz")).toBe("LOADING")
		ShopController.press(shop, "PopQuiz")
		serverSays("Unknown") -- it has no answer from Roblox yet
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

	it("tells on the board what the picked item does, and a tap on a locker never asks for a purchase", function()
		products[12] = { name = "Toasted", price = 19 }
		start({ PopQuiz = 11, Toasted = 12 })
		expect(shop.page.picked).toBe("PopQuiz")
		expect(shop.page.title.Text).toBe("POP QUIZ")
		ShopPage.pick(shop.page, "Toasted")
		expect(shop.page.title.Text).toBe("TOASTED")
		expect(shop.page.line.Text).toBe(ShopModel.ITEMS[3].line)
		expect(prompted).toEqual({})
	end)

	it("can be bought from the first frame: no button waits for the opening or grows into place", function()
		start({ PopQuiz = 11 })
		ShopPage.idle(shop.page, true)
		local locker = shop.page.lockers.PopQuiz
		expect(locker.holder:FindFirstChildOfClass("UIScale")).toBeNil() -- what the menu pops other pages in with
		expect(locker.buy.button.Interactable).toBe(true)
		ShopController.press(shop, "PopQuiz")
		expect(prompted).toEqual({ 11 })
	end)

	it("puts the item on the board before Roblox's window opens", function()
		products[12] = { name = "Toasted", price = 19 }
		start({ PopQuiz = 11, Toasted = 12 })
		ShopController.press(shop, "Toasted")
		expect(shop.page.picked).toBe("Toasted")
		expect(shop.page.scene.picked).toBe("Toasted")
		expect(prompted).toEqual({ 12 })
	end)

	it("starts a gamepad on the first button that does something", function()
		start({ Toasted = 11 })
		expect(ShopPage.firstButton(shop.page)).toBe(shop.page.lockers.Toasted.buy.button)
	end)

	it("letters the three names alike, whatever Roblox calls an item", function()
		products[12] = { name = "Toasted To Perfection", price = 19 }
		start({ PopQuiz = 11, Toasted = 12 })
		local function size(id: string): number
			local limit = shop.page.lockers[id].name:FindFirstChildOfClass("UITextSizeConstraint")
			return (limit :: UITextSizeConstraint).MaxTextSize
		end
		expect(shop.page.lockers.Toasted.name.Text).toBe("TOASTED TO PERFECTION")
		expect(size("PopQuiz")).toBe(size("Toasted"))
		expect(size("BigCheese")).toBe(size("Toasted"))
	end)

	it("gives both rows of what an item does their height on the smallest phone: its name there makes room", function()
		start({ PopQuiz = 11 })
		local page = shop.page
		expect(page.title.Visible).toBe(true) -- Galaxy A06
		ShopPage.fit(page, Vector2.new(568, 240) / 0.75, MenuModel.layout(true), 0.75, 0)
		expect(page.title.Visible).toBe(false)
		expect(page.line.Size.Y.Offset * 0.75).toBeGreaterThanOrEqual(2 * 1.2 * UiStyle.MinText)
		ShopPage.fit(page, Vector2.new(940, 373), MenuModel.layout(true), 0.75, 0)
		expect(page.title.Visible).toBe(true)
	end)

	it("says what kind of thing all three are before anything is picked, in one size, under the show", function()
		start({ PopQuiz = 11 })
		local page = shop.page
		local function kinds(): { string }
			local words = {}
			for i, item in ShopModel.ITEMS do
				local locker = page.lockers[item.id]
				expect(locker.kind.TextSize).toBe(page.lockers.PopQuiz.kind.TextSize)
				expect(locker.tag.Parent).toBe(page.scene.stage)
				expect(locker.tag.ZIndex).toBeLessThan(2) -- the show's layers start there
				expect(locker.tag.Interactable).toBe(false) -- a tap goes through to the locker
				words[i] = locker.kind.Text
			end
			return words
		end
		expect(kinds()).toEqual({ "KO ANIMATION", "WIN CROWN", "KO SCREEN" }) -- Galaxy A06
		ShopPage.fit(page, Vector2.new(1477, 786), MenuModel.layout(false), 1.3, 0)
		expect(kinds()).toEqual({ "KNOCKOUT ANIMATION", "WINNER CROWN", "KNOCKOUT SCREEN" })
	end)

	it("tells the whole story of an item where the board has room for it", function()
		start({ PopQuiz = 11 })
		local page = shop.page
		expect(page.line.Text).toBe(ShopModel.ITEMS[1].line) -- Galaxy A06
		ShopPage.fit(page, Vector2.new(1477, 786), MenuModel.layout(false), 1.3, 0)
		expect(page.line.Text).toBe(ShopModel.ITEMS[1].long)
		ShopPage.pick(page, "Toasted")
		expect(page.line.Text).toBe(ShopModel.ITEMS[3].long)
		local limit = page.line:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint
		local three = limit.MaxTextSize
		ShopPage.setItem(page, "Toasted", "Late")
		expect(page.line.Text).toBe(ShopModel.LATE)
		expect(limit.MaxTextSize).toBeGreaterThan(three) -- two rows: bigger letters
		ShopPage.setItem(page, "Toasted", "Soon")
		ShopPage.fit(page, Vector2.new(568, 240) / 0.75, MenuModel.layout(true), 0.75, 0)
		expect(page.line.Text).toBe(ShopModel.ITEMS[3].line)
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
