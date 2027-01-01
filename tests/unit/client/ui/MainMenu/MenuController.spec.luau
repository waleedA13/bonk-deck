--!strict
-- The Practice Range is its own place with no main menu (#24): its server sets the Workspace attribute PracticeRange.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)
local Music = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Music)
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx)
local SoundManifest = require(StarterPlayer.StarterPlayerScripts.Client.sfx.SoundManifest)
local Callouts = require(StarterPlayer.StarterPlayerScripts.Client.ui.Callouts.Callouts)
local LeaveBox = require(StarterPlayer.StarterPlayerScripts.Client.ui.MainMenu.LeaveBox)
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

	it("leaves out the hover sound on touch, where a tap enters the button and presses it at once (#28)", function()
		local played: { string } = {}
		local play = Sfx.play;
		(Sfx :: any).play = function(name: string)
			table.insert(played, name)
			return true
		end
		MenuController.cue("Hover", Enum.PreferredInput.Touch)
		MenuController.cue("Press", Enum.PreferredInput.Touch)
		MenuController.cue("Hover", Enum.PreferredInput.KeyboardAndMouse)
		MenuController.cue("Hover", Enum.PreferredInput.Gamepad);
		(Sfx :: any).play = play
		expect(played).toEqual({ "MenuPress", "MenuHover", "MenuHover" })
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
	it("tags the Practice Range NEW only once the save says you have not been there", function()
		local parent = Instance.new("Folder")
		parent.Parent = workspace
		local menu = MainMenu.new(
			parent,
			MenuModel.openModes(MenuModel.MODES, {}),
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
		expect(seen).toEqual({ false, true, false })
	end)
end)

describe("MenuController.showMatch", function()
	it("hides everything the match draws while the menu is up, the kill feed and pop-up words too", function()
		local playerGui = Instance.new("Folder")
		for _, name in { "Hud", "HudEdge", "TouchControls", "KillFeed", Callouts.GUI_NAME } do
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
	end)
end)

describe("MenuController.followMatchEnd", function()
	local parent: Folder

	afterEach(function()
		MenuController.stop()
		workspace:SetAttribute("RoundPhase", nil)
		parent:Destroy()
	end)

	it("closes LEAVE THE MATCH? as the match ends, and not before (#28)", function()
		parent = Instance.new("Folder")
		workspace:SetAttribute("RoundPhase", "Round")
		local left = false
		local box = LeaveBox.new(parent, function() end, function()
			left = true
		end)
		MenuController.followMatchEnd(box)
		box.open()
		workspace:SetAttribute("RoundPhase", "Draft")
		task.wait()
		expect(box.gui.Enabled).toBe(true)
		workspace:SetAttribute("RoundPhase", "MatchEnd")
		task.wait()
		expect(box.gui.Enabled).toBe(false)
		expect(left).toBe(false)
	end)
end)

describe("MenuController.followTheme", function()
	local fade = Music.FADE

	afterEach(function()
		MenuController.stop()
		Music.stop()
		Sfx.stop()
		Music.FADE = fade
	end)

	it("plays the theme only while the menu shows, whatever switches it", function()
		Music.FADE = TweenInfo.new(0.1) -- the suite has 60 s on the test server
		Music.start()
		local theme = Sfx.bus("Music"):FindFirstChild("MenuTheme") :: AudioPlayer
		local gui = Instance.new("ScreenGui")
		gui.Enabled = false
		MenuController.followTheme(gui)
		task.wait(0.3)
		expect(theme.Volume).toBe(0)
		gui.Enabled = true
		task.wait(0.3)
		expect(theme.Volume).toBeCloseTo(AudioConfig.Tracks.MenuTheme.volume, 3)
		gui.Enabled = false
		task.wait(0.3)
		expect(theme.Volume).toBeCloseTo(0, 3)
	end)
end)
