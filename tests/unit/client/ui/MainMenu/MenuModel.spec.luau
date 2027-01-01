--!strict
-- The main menu's mode list and layout numbers (#52): pure, so the menu only draws what these return.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local MenuModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.MenuModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("MenuModel.MODES", function()
	it("starts with the launch mode, enabled, saying exactly what it is", function()
		local first = MenuModel.MODES[1]
		expect(first.id).toBe("CafeteriaClash")
		expect(first.enabled).toBe(true)
		expect(first.detail).toBe(`{Config.Match.MaxPlayers} PLAYERS · FIRST TO {Config.Match.WinsNeeded}`)
	end)

	it("gives every mode a unique id, a name and a menu colour, and only real pictures", function()
		local seen = {}
		for _, mode in MenuModel.MODES do
			expect(seen[mode.id]).toBeNil()
			seen[mode.id] = true
			expect(#mode.name > 0).toBe(true)
			expect(UiStyle.Menu.Paint[mode.color]).never.toBeNil()
			if mode.picture then -- a placeholder id would draw an empty card; none draws the mode's icon
				expect(string.match(mode.picture, "^rbxassetid://[1-9]%d+$")).never.toBeNil()
			end
		end
	end)
end)

describe("MenuModel.MODES Practice Range", function()
	it("lists the Practice Range (#24) as playable, marked new until the warm-up is seen", function()
		local range
		for _, mode in MenuModel.MODES do
			if mode.id == "PracticeRange" then
				range = mode
			end
		end
		expect(range).never.toBeNil()
		expect(range.enabled).toBe(true)
		expect(range.newUntil).toBe("SeenWarmup")
	end)
end)

describe("MenuModel.compact", function()
	it("uses the phone layout on short screens only", function()
		expect(MenuModel.compact(Vector2.new(844, 390))).toBe(true)
		expect(MenuModel.compact(Vector2.new(667, 375))).toBe(true)
		expect(MenuModel.compact(Vector2.new(1024, 600))).toBe(false)
		expect(MenuModel.compact(Vector2.new(1920, 1080))).toBe(false)
	end)
end)

describe("MenuModel.layout", function()
	local function check(safeArea: Vector2)
		local scale = HudModel.scale(safeArea)
		local design = safeArea / scale
		local layout = MenuModel.layout(MenuModel.compact(safeArea))
		local unit, centre = MenuModel.stage(safeArea)
		for _, list in { MenuModel.trays(safeArea), MenuModel.BOARDS } do
			for _, rect in list do
				expect(rect.hitW * unit >= UiStyle.MinTouch).toBe(true)
				expect(rect.hitH * unit >= UiStyle.MinTouch).toBe(true)
				local top = centre.Y + (rect.y + rect.hitY - rect.hitH / 2) * unit
				expect(top >= 0 and top + rect.hitH * unit <= safeArea.Y).toBe(true)
				expect(centre.X - (math.abs(rect.x) + rect.hitW / 2) * unit >= 0).toBe(true)
			end
		end
		expect(layout.settings.Y * scale >= UiStyle.MinTouch).toBe(true)
		expect(layout.back.size.X * scale >= UiStyle.MinTouch).toBe(true)
		expect(layout.back.size.Y * scale >= UiStyle.MinTouch).toBe(true)
		-- The mode cards stay under the tabs and BACK, on the screen and apart, with their lean and one of them
		-- hovered. 6 px drawn keeps the ink outlines from meeting too.
		local lean = math.rad(MenuModel.CARD_LEAN)
		local apart = 6 / scale
		for count = 1, #MenuModel.MODES do
			local row = MenuModel.cards(design, layout, count)
			local w, h = row.size.X, row.size.Y
			local wide, tall = w * math.cos(lean) + h * math.sin(lean), w * math.sin(lean) + h * math.cos(lean)
			local half = Vector2.new(wide, tall) / 2 * MenuModel.CARD_HOVER
			expect(#row.xs).toBe(count)
			expect(row.y - half.Y).toBeGreaterThanOrEqual(layout.tabsY + layout.tab + apart)
			expect(design.Y - row.y - half.Y).toBeGreaterThanOrEqual(apart)
			for i, x in row.xs do
				expect(design.X / 2 - math.abs(x) - half.X).toBeGreaterThanOrEqual(apart)
				if i > 1 then
					expect(x - row.xs[i - 1] - half.X - wide / 2).toBeGreaterThanOrEqual(apart)
				end
			end
		end
	end

	it("stands two mode cards either side of the cook, so he is never covered", function()
		for _, size in { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(1024, 710), Vector2.new(1920, 964) } do
			local design = size / HudModel.scale(size)
			local row = MenuModel.cards(design, MenuModel.layout(MenuModel.compact(size)), 2)
			local cook = MenuModel.CAPY_HALF * MenuModel.stage(design)
			expect(row.xs[1]).toBe(-row.xs[2])
			expect(row.xs[2] - row.size.X / 2 * MenuModel.CARD_HOVER).toBeGreaterThan(cook)
		end
	end)

	it("makes the mode cards big, up to a limit on big monitors", function()
		for _, size in { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(1257, 741), Vector2.new(1920, 964) } do
			local design = size / HudModel.scale(size)
			local layout = MenuModel.layout(MenuModel.compact(size))
			local card = MenuModel.cards(design, layout, 2).size
			expect(card.Y / (design.Y - layout.tabsY - layout.tab)).toBeGreaterThan(0.65)
		end
		local huge = Vector2.new(3840, 2160) / HudModel.MAX_SCALE
		expect(MenuModel.cards(huge, MenuModel.layout(false), 3).size.X).toBe(MenuModel.CARD_MAX)
	end)

	it(
		"keeps a mode card's picture big, its parts inside and in order, and PLAY tappable on the smallest phones",
		function()
			for _, size in
				{ Vector2.new(568, 240), Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(1920, 964) }
			do
				local scale = HudModel.scale(size)
				local row = MenuModel.cards(size / scale, MenuModel.layout(MenuModel.compact(size)), 2)
				local card = MenuModel.card(row.size)
				local panel = card.panel
				expect(card.name.position.Y + card.name.size.Y).toBeLessThanOrEqual(panel.position.Y)
				expect(panel.position.Y + panel.size.Y + MenuModel.CARD_LIP).toBeLessThan(row.size.Y)
				local bottom = 0
				for _, part in { card.art, card.detail, card.play } do -- inside the panel, top to bottom
					expect(part.position.Y).toBeGreaterThanOrEqual(bottom)
					bottom = part.position.Y + part.size.Y
					expect(part.position.X + part.size.X).toBeLessThan(panel.size.X)
				end
				expect(bottom).toBeLessThan(panel.size.Y)
				expect(card.play.size.Y * scale).toBeGreaterThanOrEqual(UiStyle.MinTouch)
				expect(card.art.size.X * scale).toBeGreaterThan(150)
				expect(card.art.size.Y * scale).toBeGreaterThan(if size.Y < 262 then 44 else 60)
			end
		end
	)

	it("keeps every button tappable and on screen from a small phone to a big monitor", function()
		for _, size in
			{
				Vector2.new(568, 320),
				Vector2.new(705, 280), -- Galaxy A06's safe area under the top bar (measured in Studio)
				Vector2.new(667, 375),
				Vector2.new(844, 390),
				Vector2.new(932, 430),
				Vector2.new(1024, 600),
				Vector2.new(1366, 768),
				Vector2.new(1920, 1080),
			}
		do
			check(size)
		end
	end)

	it("keeps at least 8 px between neighbouring trays and boards, on the smallest phone too", function()
		local unit = MenuModel.stage(Vector2.new(705, 280))
		for _, names in { { "Deck", "Skins", "Packs", "Play" }, { "WarmUp", "CafeteriaClash", "PracticeRange" } } do
			for i = 2, #names do
				for _, trays in { MenuModel.TRAYS, MenuModel.PHONE_TRAYS } do
					local left = trays[names[i - 1]] or MenuModel.BOARDS[names[i - 1]]
					local right = trays[names[i]] or MenuModel.BOARDS[names[i]]
					local gap = (right.x - right.hitW / 2) - (left.x + left.hitW / 2)
					expect(gap * unit).toBeGreaterThanOrEqual(8)
				end
			end
		end
	end)

	it("keeps the bigger phone trays far enough apart that their tilted pictures don't touch", function()
		for _, phone in { Vector2.new(705, 280), Vector2.new(748, 332), Vector2.new(568, 262) } do
			local unit, trays = MenuModel.stage(phone), MenuModel.trays(phone)
			for i, name in { "Skins", "Packs", "Play" } do
				local left, right = trays[({ "Deck", "Skins", "Packs" })[i]], trays[name]
				local gap = (right.x - right.hitW / 2) - (left.x + left.hitW / 2)
				expect(gap * unit).toBeGreaterThanOrEqual(12)
			end
		end
	end)

	it("makes the small trays bigger on a phone, where the screen is wider than the counter", function()
		for _, phone in { Vector2.new(705, 280), Vector2.new(748, 332), Vector2.new(568, 262) } do
			expect(MenuModel.trays(phone)).toBe(MenuModel.PHONE_TRAYS)
		end
		for _, other in { Vector2.new(568, 320), Vector2.new(1080, 752), Vector2.new(1920, 1022) } do
			expect(MenuModel.trays(other)).toBe(MenuModel.TRAYS)
		end
		local trays = MenuModel.PHONE_TRAYS
		for _, name in { "Deck", "Skins", "Packs" } do
			expect(trays[name].hitW).toBeGreaterThan(MenuModel.TRAYS[name].hitW * 1.1)
			expect(trays[name].hitW * trays[name].hitH).toBeLessThan(trays.Play.hitW * trays.Play.hitH) -- PLAY stays the biggest
		end
	end)

	it(
		"gives SHOP a tray of its own: five in the row, on the screen, apart, big enough, PLAY still the biggest",
		function()
			for _, size in
				{
					Vector2.new(568, 240),
					Vector2.new(568, 262),
					Vector2.new(705, 280),
					Vector2.new(844, 390),
					Vector2.new(1024, 710),
					Vector2.new(1257, 741),
					Vector2.new(1920, 1022),
					Vector2.new(3440, 1382),
				}
			do
				local unit, centre = MenuModel.stage(size)
				local trays = MenuModel.trays(size, true)
				local edge = -centre.X / unit
				for _, name in { "Deck", "Skins", "Packs", "Shop", "Play" } do
					local rect = trays[name]
					local left = rect.x - rect.hitW / 2
					expect((left - edge) * unit).toBeGreaterThanOrEqual(7.9)
					expect(rect.hitW * unit).toBeGreaterThanOrEqual(UiStyle.MinTouch)
					expect(rect.hitH * unit).toBeGreaterThanOrEqual(UiStyle.MinTouch)
					expect(rect.hitW * rect.hitH).toBeLessThanOrEqual(trays.Play.hitW * trays.Play.hitH)
					edge = rect.x + rect.hitW / 2
				end
				expect(centre.X - edge * unit).toBeGreaterThanOrEqual(7.9)
			end
			expect(MenuModel.trays(Vector2.new(1920, 1022)).Shop).toBeNil() -- while the shop is off
		end
	)

	it("has a board for every mode", function()
		for _, mode in MenuModel.MODES do
			expect(MenuModel.BOARDS[mode.id]).never.toBeNil()
		end
	end)
end)

describe("MenuModel.shot", function()
	it("takes a map's own MenuCamera part first, then our spot for that map, else nothing", function()
		local map = Instance.new("Folder")
		map.Name = "PoolParty"
		expect(MenuModel.shot(nil)).toBeNil()
		expect(MenuModel.shot(map)).toBeNil()
		for _, name in { MenuModel.MAP_NAME, "GrandmasBackyard", "MicrowaveKitchen" } do
			map.Name = name
			local shot = MenuModel.shot(map) :: CFrame
			expect(shot.Position.Y >= 10).toBe(true) -- over the heads of the players down there
		end
		local spot = Instance.new("Part")
		spot.Name = "MenuCamera"
		spot.CFrame = CFrame.new(1, 2, 3)
		spot.Parent = map
		expect(MenuModel.shot(map)).toEqual(CFrame.new(1, 2, 3))
		map:Destroy()
	end)
end)

describe("MenuModel.stagger", function()
	it("delays each item by one step", function()
		expect(MenuModel.stagger(3, 0.05)).toEqual({ 0, 0.05, 0.1 })
	end)

	it("squeezes long lists so the whole entrance stays short", function()
		local delays = MenuModel.stagger(20, 0.05)
		expect(delays[20] <= MenuModel.MAX_STAGGER + 1e-6).toBe(true)
		expect(delays[1]).toBe(0)
	end)

	it("returns nothing for nothing", function()
		expect(MenuModel.stagger(0, 0.05)).toEqual({})
	end)
end)

describe("MenuModel.count", function()
	it("adds thousands separators", function()
		expect(MenuModel.count(0)).toBe("0")
		expect(MenuModel.count(999)).toBe("999")
		expect(MenuModel.count(1250)).toBe("1,250")
		expect(MenuModel.count(100000)).toBe("100,000")
		expect(MenuModel.count(1234567)).toBe("1,234,567")
	end)

	it("never shows a broken number", function()
		expect(MenuModel.count(-5)).toBe("0")
		expect(MenuModel.count(0 / 0)).toBe("0")
		expect(MenuModel.count(math.huge)).toBe("0")
		expect(MenuModel.count(12.9)).toBe("12")
	end)
end)

local function everyMode(): { MenuModel.Mode }
	local modes = {}
	for i, mode in MenuModel.MODES do
		modes[i] = table.clone(mode)
		modes[i].enabled = true
	end
	return modes
end

-- #135: a player has no body until PLAY, so a mode whose way in isn't in the game yet (the Practice Range until its
-- place exists) must not show, or it would close the menu onto nothing
describe("MenuModel.openModes", function()
	local function ids(modes: { MenuModel.Mode }): { string }
		local list = {}
		for i, mode in modes do
			list[i] = mode.id
		end
		return list
	end

	it("lists only the modes that are open, and one switch brings a mode back", function()
		expect(ids(MenuModel.openModes(MenuModel.MODES, {}))).toEqual({ "CafeteriaClash", "PracticeRange" })
		expect(ids(MenuModel.openModes(MenuModel.MODES, { PracticeRange = true }))).toEqual({ "CafeteriaClash" })
		expect(#MenuModel.openModes(everyMode(), {})).toBe(#MenuModel.MODES)
	end)
end)

describe("MenuModel.signs", function()
	it("hangs one or two signs bigger in the middle, and three where they always hung", function()
		local one = MenuModel.signs(MenuModel.openModes(MenuModel.MODES, { PracticeRange = true }))
		expect(one).toEqual({ CafeteriaClash = { x = 0, grow = MenuModel.SIGN_GROW } })
		local two = MenuModel.signs(MenuModel.openModes(MenuModel.MODES, {}))
		expect(two.CafeteriaClash.x).toBeCloseTo(-1.619, 3)
		expect(two.PracticeRange.x).toBeCloseTo(1.619, 3)
		local three = MenuModel.signs(everyMode())
		for id, board in MenuModel.BOARDS do
			expect(three[id]).toEqual({ x = board.x, grow = 1 })
		end
	end)

	it("keeps every sign off its neighbour and out of the corners, which get what three signs leave", function()
		for _, modes in { MenuModel.openModes(MenuModel.MODES, {}), everyMode() } do
			local reach = -3.95 -- stage units from the middle: MainMenu.applyScale gives the logo and badge the rest
			table.sort(modes, function(a, b)
				return MenuModel.BOARDS[a.id].x < MenuModel.BOARDS[b.id].x
			end)
			for _, mode in modes do
				local sign = MenuModel.signs(modes)[mode.id]
				local half = 2.59 / 2 * sign.grow -- the board's picture
				expect(sign.x - half).toBeGreaterThanOrEqual(reach)
				reach = sign.x + half
			end
			expect(reach).toBeLessThanOrEqual(3.95)
		end
	end)
end)

describe("MenuModel.asksToLeave", function()
	it("asks while there is a match to lose, and no more once it is over", function()
		for _, phase in { "Intermission", "Round", "Draft" } do
			expect(MenuModel.asksToLeave(phase)).toBe(true)
		end
		expect(MenuModel.asksToLeave(nil)).toBe(true) -- the server has not said yet
		expect(MenuModel.asksToLeave("MatchEnd")).toBe(false) -- the cards are gone and the XP is paid
	end)
end)
