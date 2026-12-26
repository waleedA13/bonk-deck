--!strict
-- The Practice Range is its own place with no main menu (#24): its server sets the Workspace attribute PracticeRange.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx)
local SoundManifest = require(StarterPlayer.StarterPlayerScripts.Client.sfx.SoundManifest)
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

describe("MenuController.cue", function()
	it("plays the menu's own press and hover sounds through Sfx, so both sliders reach them (#181)", function()
		local played: { string } = {}
		local play = Sfx.play;
		(Sfx :: any).play = function(name: string)
			table.insert(played, name)
			return SoundManifest.Sounds[name] ~= nil
		end
		MenuController.cue("Press")
		MenuController.cue("Hover");
		(Sfx :: any).play = play
		expect(played).toEqual({ "MenuPress", "MenuHover" })
		for _, name in played do
			expect(SoundManifest.Sounds[name]).toBeDefined()
		end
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
	it("hides the STORE title wherever PACKS leaves it no room, and keeps PACKS clear of BACK", function()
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
			local left = menu.design.X + packs.Position.X.Offset - packs.Size.X.Offset
			local back = menu.sideBacks.Store.holder
			expect(left).toBeGreaterThan(back.Position.X.Offset + back.Size.X.Offset)
		end
		MainMenu.destroy(menu)
		parent:Destroy()
		expect(seen).toEqual({ true, false, true, false })
	end)
end)
