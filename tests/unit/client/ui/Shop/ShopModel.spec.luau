--!strict
-- The shop's rules and sizes: what an item's button says, and where everything goes on every screen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
local HudModel = require(Client.ui.HudModel)
local MenuModel = require(Client.ui.MainMenu.MenuModel)
local ShopModel = require(Client.ui.Shop.ShopModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("ShopModel.state", function()
	local product = { name = "Pop Quiz", price = 49 }
	local function state(facts: { [string]: any }): string
		return ShopModel.state(facts :: any)
	end

	it("is SOON without a pass, or while the pass is not for sale", function()
		expect(state({ owned = false })).toBe("Soon")
		expect(state({ passId = 1, owned = false, product = { name = "Pop Quiz" } })).toBe("Soon")
	end)

	it("sells only when both Roblox has named the price and the server has said it isn't owned", function()
		expect(state({ passId = 1 })).toBe("Loading")
		expect(state({ passId = 1, owned = false })).toBe("Loading")
		expect(state({ passId = 1, product = product })).toBe("Loading") -- the server hasn't said: never sell it twice
		expect(state({ passId = 1, product = product, owned = false })).toBe("Buy")
	end)

	it("shows what is owned whatever Roblox says about the price", function()
		expect(state({ passId = 1, owned = true, failed = true })).toBe("Equip")
		expect(state({ passId = 1, owned = true, worn = true, asking = true })).toBe("Equipped")
		expect(state({ owned = true })).toBe("Equip") -- a pass taken off the list later stays usable
	end)

	it("waits while Roblox's own window is open, and says how it went", function()
		local facts = { passId = 1, product = product, owned = false }
		local function with(more: { [string]: any }): string
			local all: { [string]: any } = table.clone(facts) :: any
			for key, value in more do
				all[key] = value
			end
			return state(all)
		end
		expect(with({ asking = true })).toBe("Loading")
		expect(with({ cancelled = true })).toBe("Cancelled")
		expect(with({ bought = true })).toBe("Bought") -- paid: never BUY again, even before the server knows
		expect(with({ bought = true, failed = true })).toBe("Bought")
		expect(with({ failed = true })).toBe("Failed")
	end)
end)

describe("ShopModel.ITEMS", function()
	it("has the three items James named, each in a colour the menu has, and no pass id made up", function()
		local names = {}
		for i, item in ShopModel.ITEMS do
			names[i] = item.name
			expect(UiStyle.Menu.Paint[item.color]).never.toBeNil()
		end
		expect(names).toEqual({ "POP QUIZ", "BIG CHEESE", "TOASTED" })
		expect(ShopModel.PASSES).toEqual({})
	end)

	it("leaves PACKS on the home screen until the switch is turned", function()
		expect(ShopModel.ON_HOME).toBe(false)
	end)
end)

describe("ShopModel.layout", function()
	-- Safe areas under Roblox's top bar: the smallest phone, Galaxy A06, two iPhones, iPad, laptop, monitor.
	local SCREENS = {
		Vector2.new(568, 240),
		Vector2.new(568, 262),
		Vector2.new(705, 280),
		Vector2.new(750, 323),
		Vector2.new(844, 390),
		Vector2.new(1024, 710),
		Vector2.new(1257, 741),
		Vector2.new(1920, 1022),
		Vector2.new(3440, 1382),
	}
	local function each(check: (at: ShopModel.Layout, scale: number, page: Vector2, top: number) -> ())
		for _, screen in SCREENS do
			local s = HudModel.scale(screen)
			local menu = MenuModel.layout(MenuModel.compact(screen))
			check(ShopModel.layout(screen / s, menu), s, screen / s, menu.tabsY + menu.tab)
		end
	end
	local function inside(inner: MenuModel.Rect, size: Vector2)
		expect(inner.position.X).toBeGreaterThanOrEqual(-0.01)
		expect(inner.position.Y).toBeGreaterThanOrEqual(-0.01)
		expect(inner.position.X + inner.size.X).toBeLessThanOrEqual(size.X + 0.01)
		expect(inner.position.Y + inner.size.Y).toBeLessThanOrEqual(size.Y + 0.01)
	end

	it("keeps every locker and the packs box on the page, under the page icons, 8 px apart", function()
		each(function(at, s, page, tabsEnd)
			local boxes = { at.lockers[1].box, at.lockers[2].box, at.lockers[3].box, at.packs.box }
			for i, box in boxes do
				inside(box, page)
				expect(box.position.Y).toBeGreaterThanOrEqual(tabsEnd)
				for j = i + 1, #boxes do
					local other = boxes[j]
					local apartX = math.max(
						other.position.X - box.position.X - box.size.X,
						box.position.X - other.position.X - other.size.X
					)
					local apartY = math.max(
						other.position.Y - box.position.Y - box.size.Y,
						box.position.Y - other.position.Y - other.size.Y
					)
					expect(math.max(apartX, apartY) * s).toBeGreaterThanOrEqual(7.5)
				end
			end
		end)
	end)

	it("keeps every button at least 44 px and every word at least 14 px high, inside its locker", function()
		each(function(at, s)
			for _, locker in at.lockers do
				inside(locker.buy, locker.box.size)
				inside(locker.name, locker.box.size)
				expect(locker.buy.size.X * s).toBeGreaterThanOrEqual(96) -- EQUIPPED and its tick
				expect(locker.buy.size.Y * s).toBeGreaterThanOrEqual(UiStyle.MinTouch)
				expect(locker.name.size.Y * s).toBeGreaterThanOrEqual(UiStyle.MinText)
				expect(locker.name.position.Y + locker.name.size.Y).toBeLessThanOrEqual(locker.buy.position.Y)
				if locker.line then
					inside(locker.line, locker.box.size)
					expect(locker.line.size.Y * s).toBeGreaterThanOrEqual(UiStyle.MinText)
					expect(locker.line.position.Y).toBeGreaterThanOrEqual(
						locker.name.position.Y + locker.name.size.Y - 0.01
					)
					expect(locker.line.position.Y + locker.line.size.Y).toBeLessThanOrEqual(locker.buy.position.Y)
				end
			end
			local packs = at.packs
			for _, piece in { packs.title, packs.line, packs.open, packs.icon } do
				inside(piece, packs.box.size)
			end
			expect(packs.open.size.Y * s).toBeGreaterThanOrEqual(UiStyle.MinTouch)
			expect(packs.title.size.Y * s).toBeGreaterThanOrEqual(UiStyle.MinText)
			expect(packs.line.size.Y * s).toBeGreaterThanOrEqual(UiStyle.MinText)
			expect(packs.line.position.Y + packs.line.size.Y).toBeLessThanOrEqual(packs.open.position.Y + 0.01)
		end)
	end)

	it("says what an item does on every screen but the shortest phone", function()
		each(function(at, s, page)
			if page.Y * s >= 280 then
				for _, locker in at.lockers do
					expect(locker.line).never.toBeNil()
				end
			end
		end)
	end)

	it("puts the cook's middle over the packs box", function()
		each(function(at, _s, page)
			local box = at.packs.box
			expect(at.cook).toBeCloseTo(box.position.X + box.size.X / 2 - page.X / 2, 3)
		end)
	end)
end)
