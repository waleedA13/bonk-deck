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

	it("gives every mode a unique id, a name and a world palette colour", function()
		local seen = {}
		for _, mode in MenuModel.MODES do
			expect(seen[mode.id]).toBeNil()
			seen[mode.id] = true
			expect(#mode.name > 0).toBe(true)
			expect((UiStyle.World :: any)[mode.color]).never.toBeNil()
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

describe("MenuModel.defaultMode", function()
	it("focuses the first enabled mode", function()
		expect(MenuModel.defaultMode(MenuModel.MODES)).toBe(1)
		local modes = table.clone(MenuModel.MODES)
		modes[1] = { id = "x", name = "X", detail = "", color = "Steel", enabled = false }
		modes[2] = { id = "y", name = "Y", detail = "", color = "Steel", enabled = true }
		expect(MenuModel.defaultMode(modes)).toBe(2)
	end)

	it("falls back to the first card when nothing can be played", function()
		expect(MenuModel.defaultMode({ { id = "x", name = "X", detail = "", color = "Steel", enabled = false } })).toBe(
			1
		)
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
		local b = layout.buttons
		for _, rect: MenuModel.Rect in { b.Play, b.Deck, b.Skins, b.Settings, b.Store } do
			-- drawn size, not design size: the smallest tap target on the smallest screen
			expect(rect.size.X * scale >= UiStyle.MinTouch).toBe(true)
			expect(rect.size.Y * scale >= UiStyle.MinTouch).toBe(true)
			expect(rect.position.Y + rect.size.Y <= design.Y).toBe(true)
			expect(rect.size.X <= design.X).toBe(true)
		end
		expect(layout.card.Y * MenuModel.FOCUS_SCALE + layout.cardTop <= design.Y).toBe(true)
		expect(layout.back.size.X * scale >= UiStyle.MinTouch).toBe(true)
		expect(layout.back.size.Y * scale >= UiStyle.MinTouch).toBe(true)
		-- BACK (anchored bottom-left) never overlaps a card, with every mode card in the row and either end focused
		local count = #MenuModel.MODES
		local focusW = layout.card.X * MenuModel.FOCUS_SCALE
		local backRight = layout.back.position.X + layout.back.size.X
		local backTop = design.Y - layout.back.position.Y - layout.back.size.Y
		local firstLeft = design.X / 2 + layout.rowShift - (count - 1) / 2 * layout.cardGap - focusW / 2
		local lastRight = design.X / 2 + layout.rowShift + (count - 1) / 2 * layout.cardGap + focusW / 2
		local cardBottom = layout.cardTop + layout.card.Y * MenuModel.FOCUS_SCALE
		expect(backRight <= firstLeft or backTop >= cardBottom).toBe(true)
		expect(lastRight <= design.X).toBe(true)
		-- neighbours never overlap, even beside the bigger focused card
		expect(layout.cardGap >= (layout.card.X * (MenuModel.FOCUS_SCALE + MenuModel.REST_SCALE)) / 2).toBe(true)
	end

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

	it("keeps at least 8 px between any two home buttons", function()
		local gap = 8 / HudModel.MIN_SCALE
		for _, compact in { true, false } do
			local b = MenuModel.layout(compact).buttons
			local names = { "Play", "Deck", "Skins", "Settings", "Store" }
			for i, first in names do
				for j = i + 1, #names do
					local p, q = b[first], b[names[j]]
					-- x is the centre's offset from the middle of the screen, y is the top edge
					local apartX = math.abs(p.position.X - q.position.X) - (p.size.X + q.size.X) / 2
					local apartY = math.abs(p.position.Y - q.position.Y) - math.min(p.size.Y, q.size.Y)
					expect(apartX >= gap or apartY >= gap).toBe(true)
				end
			end
		end
	end)
end)

describe("MenuModel.shot", function()
	it("takes a map's own MenuCamera part first, then our spot for that map, else nothing", function()
		local map = Instance.new("Folder")
		map.Name = "PoolParty"
		expect(MenuModel.shot(nil)).toBeNil()
		expect(MenuModel.shot(map)).toBeNil()
		for _, name in { MenuModel.MAP_NAME, "GrandmasBackyard" } do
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

-- #135: a player has no body until PLAY, so a mode whose way in isn't in the game yet (the Practice Range until #24's
-- remote exists) must stay locked instead of closing the menu onto nothing
describe("MenuModel.withLocked", function()
	it("locks the listed modes (SOON) and leaves the rest and the shared list alone", function()
		local shown = MenuModel.withLocked(MenuModel.MODES, { PracticeRange = true })
		expect(#shown).toBe(#MenuModel.MODES)
		for i, mode in shown do
			local original = MenuModel.MODES[i]
			expect(mode.id).toBe(original.id)
			expect(mode.enabled).toBe(if mode.id == "PracticeRange" then false else original.enabled)
		end
		for _, mode in MenuModel.MODES do
			if mode.id == "PracticeRange" then
				expect(mode.enabled).toBe(true)
			end
		end
	end)

	it("keeps the launch mode as the one the picker opens on", function()
		local shown = MenuModel.withLocked(MenuModel.MODES, { PracticeRange = true })
		expect(shown[MenuModel.defaultMode(shown)].id).toBe("CafeteriaClash")
	end)
end)
