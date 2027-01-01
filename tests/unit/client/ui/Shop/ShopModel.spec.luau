--!strict
-- The shop's rules and sizes: what an item's button says, and where everything goes on every screen.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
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
		expect(state({ owned = "NotOwned" })).toBe("Soon")
		expect(state({ passId = 1, owned = "NotOwned", product = { name = "Pop Quiz" } })).toBe("Soon")
	end)

	it("sells only when both Roblox has named the price and the server has said it isn't owned", function()
		expect(state({ passId = 1 })).toBe("Loading")
		expect(state({ passId = 1, owned = "NotOwned" })).toBe("Loading")
		expect(state({ passId = 1, product = product })).toBe("Loading") -- the server hasn't said: never sell it twice
		expect(state({ passId = 1, product = product, owned = "Unknown" })).toBe("Loading") -- nor while it is asking
		expect(state({ passId = 1, product = product, owned = "NotOwned" })).toBe("Buy")
	end)

	it("shows what is owned whatever Roblox says about the price", function()
		expect(state({ passId = 1, owned = "Owned", failed = true })).toBe("Equip")
		expect(state({ passId = 1, owned = "Owned", worn = true, asking = 0 })).toBe("Equipped")
		expect(state({ owned = "Owned" })).toBe("Equip") -- a pass taken off the list later stays usable
	end)

	it("waits while Roblox's own window is open, and says how it went", function()
		local facts = { passId = 1, product = product, owned = "NotOwned" }
		local function with(more: { [string]: any }): string
			local all: { [string]: any } = table.clone(facts) :: any
			for key, value in more do
				all[key] = value
			end
			return state(all)
		end
		expect(with({ asking = 0 })).toBe("Loading")
		expect(with({ cancelled = true })).toBe("Cancelled")
		expect(with({ bought = true })).toBe("Bought") -- paid: never BUY again, even before the server knows
		expect(with({ bought = true, failed = true })).toBe("Bought")
		expect(with({ bought = true, owned = "Unknown", checked = true })).toBe("Bought")
		expect(with({ bought = true, checked = true })).toBe("Late") -- the server asked Roblox and has given up
		expect(with({ failed = true })).toBe("Failed")
	end)
end)

describe("ShopModel.ITEMS", function()
	it("has the shared list's items in its order", function()
		local names = {}
		for i, item in ShopModel.ITEMS do
			names[i] = item.name
			expect(item.id).toBe(ShopItems.List[i].id)
		end
		expect(names).toEqual({ "POP QUIZ", "BIG CHEESE", "TOASTED" })
		expect(#ShopModel.ITEMS).toBe(#ShopItems.List)
	end)

	it("says what kind of thing each one is, and never calls one a card: cards are not for sale", function()
		local kinds = {}
		for i, item in ShopModel.ITEMS do
			kinds[i] = item.kind
			for _, words in { item.kind, item.short, item.line, item.long } do
				local low = string.lower(words)
				expect(string.find(low, "card") or string.find(low, "pack")).toBeNil()
			end
		end
		expect(kinds).toEqual({ "KNOCKOUT ANIMATION", "WINNER CROWN", "KNOCKOUT SCREEN" })
	end)

	it("says who sees it and when in three rows where a board has room for 23 letters", function()
		for _, item in ShopModel.ITEMS do
			local rows = string.split(item.long, "\n")
			expect(#rows).toBe(3)
			for _, row in rows do
				expect(#row).toBeLessThanOrEqual(23)
			end
		end
	end)

	it("says what each one does in two short rows: a phone's board has room for 15 letters", function()
		local lines = { ShopModel.LATE }
		for _, item in ShopModel.ITEMS do
			table.insert(lines, item.line)
		end
		for _, line in lines do
			local rows = string.split(line, "\n")
			expect(#rows).toBe(2)
			for _, row in rows do
				expect(#row).toBeLessThanOrEqual(15)
			end
		end
	end)

	it("shows the shop on the home screen", function()
		expect(ShopModel.ON_HOME).toBe(true)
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

	local function overlap(a: MenuModel.Rect, b: MenuModel.Rect): boolean
		local far = 0.01
		return a.position.X + a.size.X > b.position.X + far
			and b.position.X + b.size.X > a.position.X + far
			and a.position.Y + a.size.Y > b.position.Y + far
			and b.position.Y + b.size.Y > a.position.Y + far
	end

	it(
		"keeps every locker, name, button and the board on the page, under the page icons, and none over another",
		function()
			each(function(at, _, page, tabsEnd)
				local all = { at.title, at.line }
				for _, spot in at.items do
					table.insert(all, spot.view)
					table.insert(all, spot.name)
					table.insert(all, spot.buy)
				end
				for i, box in all do
					inside(box, page)
					expect(box.position.Y).toBeGreaterThanOrEqual(tabsEnd)
					for j = i + 1, #all do
						expect(overlap(box, all[j])).toBe(false)
					end
				end
			end)
		end
	)

	it("keeps every button at least 44 px, 8 px apart, and every word at least 14 px high", function()
		each(function(at, s)
			for i, spot in at.items do
				expect(spot.buy.size.X * s).toBeGreaterThanOrEqual(96) -- EQUIPPED and its tick
				expect(spot.buy.size.Y * s).toBeGreaterThanOrEqual(UiStyle.MinTouch)
				expect(spot.name.size.Y * s).toBeGreaterThanOrEqual(UiStyle.MinText)
				for j, other in at.items do
					if i ~= j then
						local apart = math.abs(other.buy.position.X - spot.buy.position.X) - spot.buy.size.X
						expect(apart * s).toBeGreaterThanOrEqual(7.5)
					end
				end
			end
			expect(at.title.size.Y * s).toBeGreaterThanOrEqual(UiStyle.MinText)
			expect(at.line.size.Y * s).toBeGreaterThanOrEqual(UiStyle.MinText * 2) -- two rows
			expect(at.line.size.X * s).toBeGreaterThanOrEqual(UiStyle.MinText * 8) -- the longest row, measured
		end)
	end)

	it(
		"hangs a tag over every name on every screen, none into a name or another tag, its word at least 14 px",
		function()
			local full = {}
			each(function(at, s, page)
				expect(at.word * s).toBeGreaterThanOrEqual(UiStyle.MinText - 0.01)
				table.insert(full, at.items[1].kind == ShopModel.ITEMS[1].kind)
				for i, spot in at.items do
					inside(spot.tag, page)
					expect(spot.kind).toBe(if full[#full] then ShopModel.ITEMS[i].kind else ShopModel.ITEMS[i].short)
					-- Its outline is 3 wide, and its shadow falls 3 to the right and 5 down.
					expect(spot.tag.position.Y + spot.tag.size.Y).toBeLessThanOrEqual(spot.name.position.Y - 3)
					expect(spot.tag.size.Y).toBeGreaterThanOrEqual(at.word * 1.22)
					for j, other in at.items do
						if i ~= j then
							local apart = math.abs(
								other.tag.position.X + other.tag.size.X / 2 - spot.tag.position.X - spot.tag.size.X / 2
							) - (other.tag.size.X + spot.tag.size.X) / 2
							expect(apart).toBeGreaterThanOrEqual(9)
						end
					end
				end
			end)
			-- Small phones have room for the short words only; bigger phones, tablets and computers for all of them.
			expect(full).toEqual({ false, false, false, true, true, true, true, true, true })
		end
	)

	it("fills the screen with the room, up to its sides", function()
		each(function(at, _, page)
			expect(at.origin.X - 15 * at.unit).toBeLessThanOrEqual(0)
			expect(at.origin.X + 15 * at.unit).toBeGreaterThanOrEqual(page.X)
			expect(at.origin.Y).toBeLessThanOrEqual(page.Y + 0.01)
		end)
	end)
end)
