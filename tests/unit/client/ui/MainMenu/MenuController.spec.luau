--!strict
-- The Practice Range is its own place with no main menu (#24): its server sets the Workspace attribute PracticeRange.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Callouts = require(StarterPlayer.StarterPlayerScripts.Client.ui.Callouts.Callouts)
local MainMenu = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.MainMenu)
local MenuController = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.MenuController)
local MenuModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.MenuModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach

describe("MenuController.start", function()
	afterEach(function()
		MenuController.stop()
		workspace:SetAttribute("PracticeRange", nil)
	end)

	it("builds no menu in the Practice Range", function()
		workspace:SetAttribute("PracticeRange", true)
		expect(function()
			MenuController.start() -- building the menu takes a LocalPlayer, which a test server doesn't have: it throws
		end).never.toThrow()
	end)

	it("still builds it in the main place, where the attribute is false", function()
		workspace:SetAttribute("PracticeRange", false)
		expect(function()
			MenuController.start() -- throws at the missing LocalPlayer: it went on to build
		end).toThrow()
	end)
end)

describe("MenuController.rangeEntry", function()
	afterEach(function()
		workspace:SetAttribute("PracticeRangeOpen", nil)
	end)

	it("opens the Practice Range only where there is a range place, with its remote in the game", function()
		local event = Instance.new("RemoteEvent")
		local function opens(isOpen: boolean?, remote: unknown): boolean
			workspace:SetAttribute("PracticeRangeOpen", isOpen)
			return MenuController.rangeEntry(remote) ~= nil
		end
		expect(opens(true, event)).toBe(true)
		expect(opens(false, event)).toBe(false) -- Live before its range place exists
		expect(opens(nil, event)).toBe(false)
		expect(opens(true, nil)).toBe(false)
		event:Destroy()
	end)
end)

describe("MenuController.followNewModes", function()
	-- Whether the Practice Range card wears NEW for each value of the player's SeenWarmup.
	local function newTags(locked: boolean): { boolean }
		local parent = Instance.new("Folder")
		parent.Parent = workspace
		local menu = MainMenu.new(
			parent,
			MenuModel.withLocked(MenuModel.MODES, { PracticeRange = locked }),
			{ play = function() end, skins = function() end, settings = function() end }
		)
		local tag: GuiObject
		for _, card in menu.cards do
			if card.mode.id == "PracticeRange" then
				tag = card.button:FindFirstChild("New") :: GuiObject
			end
		end
		local player = Instance.new("Folder")
		MenuController.followNewModes(menu, player)
		local seen = { tag.Visible } -- no attribute yet: the save is still loading
		for _, value in { false, true } do
			player:SetAttribute("SeenWarmup", value)
			task.wait() -- the attribute signal may be deferred
			table.insert(seen, tag.Visible)
		end
		MenuController.stop()
		MainMenu.destroy(menu)
		parent:Destroy()
		return seen
	end

	it("tags the Practice Range NEW only once the save says you have not been there", function()
		expect(newTags(false)).toEqual({ false, true, false })
	end)

	it("never tags a SOON card NEW", function()
		expect(newTags(true)).toEqual({ false, false, false })
	end)
end)

describe("MenuController.showMatch", function()
	it(
		"hides everything the match draws while the menu is up, the kill feed, Leader arrow and pop-up words too",
		function()
			local playerGui = Instance.new("Folder")
			for _, name in { "Hud", "HudEdge", "TouchControls", "KillFeed", "LeaderArrow", Callouts.GUI_NAME } do
				local gui = Instance.new("ScreenGui")
				gui.Name = name
				gui.Parent = playerGui
			end
			MenuController.showMatch(playerGui, false)
			for _, gui in playerGui:GetChildren() do
				expect(`{gui.Name} {(gui :: ScreenGui).Enabled}`).toBe(`{gui.Name} false`)
			end
			MenuController.showMatch(playerGui, true)
			for _, gui in playerGui:GetChildren() do
				expect(`{gui.Name} {(gui :: ScreenGui).Enabled}`).toBe(`{gui.Name} true`)
			end
			playerGui:Destroy()
		end
	)
end)

describe("MenuController.placePacks", function()
	it("hides the STORE title wherever it would share the top left corner with PACKS", function()
		local parent = Instance.new("Folder")
		parent.Parent = workspace
		local menu = MainMenu.new(
			parent,
			MenuModel.MODES,
			{ play = function() end, skins = function() end, settings = function() end }
		)
		local title = menu.pages.Store:FindFirstChild("Title") :: TextLabel
		local packs = Instance.new("Frame")
		packs.Parent = menu.pages.Store
		MainMenu.applyScale(menu, Vector2.new(1920, 1080))
		MenuController.placePacks(menu, packs)
		local seen = { title.Visible }
		for _, screen in { Vector2.new(1024, 768), Vector2.new(1920, 1080), Vector2.new(844, 390) } do
			MainMenu.applyScale(menu, screen)
			task.wait() -- the property signals may be deferred
			table.insert(seen, title.Visible)
		end
		MainMenu.destroy(menu)
		parent:Destroy()
		expect(seen).toEqual({ true, false, true, false })
	end)
end)
