--!strict
-- The pop-up words on a phone and what they share a corner with (#347): the kill feed gets its lines back whenever the
-- words go, and your knockout's pop-up goes first. How it looks is checked by eye in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Ui = StarterPlayer.StarterPlayerScripts.Client.ui
local Sfx = require(StarterPlayer.StarterPlayerScripts.Client.sfx.Sfx) :: any
local CalloutRules = require(Ui.Callouts.CalloutRules) :: any
local Callouts = require(Ui.Callouts.Callouts)
local KillFeed = require(Ui.KillFeed.KillFeed) :: any
local Knockouts = require(Ui.Knockouts.Knockouts)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach

describe("Callouts on a phone (#347)", function()
	local UP = 0.2 -- s a line stays up here
	local real = { place = CalloutRules.place, seconds = CalloutRules.seconds, crosshair = CalloutRules.crosshair }
	local realKeep = KillFeed.keep
	local player: Folder -- stands in for the Player: a test server has none
	local kept: number?

	beforeEach(function()
		player = Instance.new("Folder")
		local playerGui = Instance.new("Folder")
		playerGui.Name = "PlayerGui"
		playerGui.Parent = player
		CalloutRules.crosshair = function()
			return 102
		end
		CalloutRules.place = function()
			return 46, Rect.new(390, 46, 558, 79), 1
		end
		CalloutRules.seconds = function()
			return UP
		end
		kept = nil
		KillFeed.keep = function(lines: number?)
			kept = lines
		end
		Callouts.start(player)
	end)
	afterEach(function()
		Callouts.stop()
		Sfx.stop() -- a round's start is heard for real, and another spec would find this mixer
		CalloutRules.place, CalloutRules.seconds, CalloutRules.crosshair = real.place, real.seconds, real.crosshair
		KillFeed.keep = realKeep
		player:Destroy()
	end)

	it("has the feed make room while the words are up, and gives it back after", function()
		Callouts.call("LeaderDown")
		expect(kept).toBe(1)
		task.wait(2 * UP)
		expect(kept).toBeNil()
	end)

	it("keeps the room for the words that come next, then gives it back", function()
		Callouts.call("LeaderDown")
		Callouts.call("RoundStart")
		task.wait(1.5 * UP)
		expect(kept).toBe(1)
		task.wait(1.5 * UP)
		expect(kept).toBeNil()
	end)

	local function seen(): string?
		local screen = (player :: any).PlayerGui:FindFirstChild(Callouts.GUI_NAME)
		return if screen.Sticker.Visible then screen.Sticker.Caption.Text else nil
	end
	-- What the pop-up tells whoever shares its corner.
	local function cover(on: boolean)
		Knockouts.onCover.Callouts(on)
	end
	local function said(event: string): string
		return CalloutRules.LINES[event][1].text
	end

	it("waits for your knockout's pop-up, which is where the words go", function()
		cover(true)
		Callouts.call("LeaderDown")
		expect(seen()).toBeNil()
		cover(false)
		expect(seen()).toBe(said("LeaderDown"))
	end)

	it("makes way for a pop-up that comes later, and is back after it", function()
		Callouts.call("LeaderDown")
		cover(true)
		expect(seen()).toBeNil()
		cover(false)
		expect(seen()).toBe(said("LeaderDown"))
	end)

	it("doesn't come up behind the pop-up when the words before it are over", function()
		Callouts.call("LeaderDown")
		Callouts.call("RoundNoWinner")
		cover(true)
		task.wait(1.5 * UP)
		expect(seen()).toBeNil()
		cover(false)
		expect(seen()).toBe(said("RoundNoWinner"))
	end)

	it("says the match win right after the pop-up, not the older words it hid", function()
		Callouts.call("LeaderDown")
		cover(true)
		Callouts.call("MatchWin")
		expect(seen()).toBeNil()
		cover(false)
		expect(seen()).toBe(said("MatchWin"))
	end)

	it("keeps how to win for the first round you see, not one behind the menu (#28)", function()
		local screen = (player :: any).PlayerGui:FindFirstChild(Callouts.GUI_NAME)
		screen.Enabled = false -- the main menu is open while the others play
		Callouts.onRoundState({ phase = "Draft", round = 1, endsAt = 0 })
		Callouts.onRoundState({ phase = "Round", round = 2, endsAt = 0 })
		Callouts.onRoundState({ phase = "Draft", round = 2, endsAt = 0 })
		task.wait(1.5 * UP)
		screen.Enabled = true
		Callouts.onRoundState({ phase = "Round", round = 3, endsAt = 0 })
		expect(seen()).toBe(said("RoundStart"))
	end)

	it("says what to do in the storm at once, and stops when you are back inside (#28)", function()
		Callouts.call("LeaderDown")
		Callouts.storm(true, true)
		expect(seen()).toBe(said("Storm"))
		Callouts.storm(false, true)
		expect(seen()).toBeNil()
		expect(kept).toBeNil()
	end)

	it("says it once while you stay out there (#28)", function()
		Callouts.storm(true, true)
		task.wait(1.5 * UP)
		Callouts.storm(true, true) -- the HUD asks every frame
		expect(seen()).toBeNil()
	end)

	it("doesn't say it after a knockout's pop-up when you are back inside by then (#28)", function()
		cover(true)
		Callouts.storm(true, true)
		Callouts.storm(false, true)
		cover(false)
		expect(seen()).toBeNil()
	end)

	it("hasn't taught you anything while a knockout's pop-up hid it (#28)", function()
		local read = CalloutRules.STORM_READ
		CalloutRules.STORM_READ = 0
		cover(true)
		Callouts.storm(true, true)
		Callouts.storm(false, true)
		cover(false)
		Callouts.storm(true, true)
		CalloutRules.STORM_READ = read
		expect(seen()).toBe(said("Storm"))
	end)

	it("doesn't take the place of how the round ended behind a knockout's pop-up (#28)", function()
		cover(true)
		Callouts.storm(true, true)
		Callouts.call("RoundNoWinner")
		Callouts.storm(false, false)
		cover(false)
		expect(seen()).toBe(said("RoundNoWinner"))
	end)

	it("makes room for how the round ended when it ends with you in the storm (#28)", function()
		Callouts.storm(true, true)
		Callouts.call("RoundNoWinner")
		expect(seen()).toBe(said("Storm"))
		Callouts.storm(false, false)
		expect(seen()).toBe(said("RoundNoWinner"))
	end)

	it("gives it back when the words are cut short", function()
		Callouts.call("LeaderDown")
		Callouts.stop()
		expect(kept).toBeNil()
	end)
end)

describe("Callouts, how a round starts and ends (#28)", function()
	local realPlay, realQuiet = Sfx.play, Knockouts.quietIn
	local realPhase = Workspace:GetAttribute("RoundPhase")
	local player: Folder
	local heard: { string }
	local QUIET = 0.2

	local function phase(name: string, winner: number?)
		Callouts.onRoundState({ phase = name, round = 1, endsAt = 0, winner = winner })
	end

	beforeEach(function()
		player = Instance.new("Folder")
		local playerGui = Instance.new("Folder")
		playerGui.Name = "PlayerGui"
		playerGui.Parent = player
		heard = {}
		Sfx.play = function(name: string): boolean
			table.insert(heard, name)
			return true
		end
		Knockouts.quietIn = function()
			return 0
		end
		Callouts.start(player)
		phase("Intermission")
	end)
	afterEach(function()
		Callouts.stop()
		Sfx.play, Knockouts.quietIn = realPlay, realQuiet
		Workspace:SetAttribute("RoundPhase", realPhase)
		player:Destroy()
	end)

	it("sounds the start and the end, with a winner or without", function()
		phase("Round")
		expect(heard).toEqual({ "RoundStart" })
		phase("Draft", 5)
		task.wait(0.05)
		phase("Round")
		phase("Draft")
		task.wait(0.05)
		expect(heard).toEqual({ "RoundStart", "RoundEnd", "RoundStart", "RoundEnd" })
	end)

	-- The HUD gets the RoundState that was sent to a joiner, so the first one here is already a change.
	it("sounds the first start you play through when you joined a running match", function()
		Callouts.stop()
		Workspace:SetAttribute("RoundPhase", "Draft")
		Callouts.start(player)
		phase("Round")
		expect(heard).toEqual({ "RoundStart" })
	end)

	it("ends the round after your own knockout's sounds, never over them", function()
		Knockouts.quietIn = function()
			return QUIET
		end
		phase("Round")
		phase("Draft", 5)
		task.wait(QUIET / 4)
		expect(heard).toEqual({ "RoundStart" })
		task.wait(QUIET * 1.5)
		expect(heard).toEqual({ "RoundStart", "RoundEnd" })
	end)

	it("leaves the match's end to the awards' fanfare", function()
		phase("Round")
		phase("MatchEnd", 5)
		task.wait(0.05)
		expect(heard).toEqual({ "RoundStart" })
	end)

	it("is silent behind the menu, also when it opens while the end waits", function()
		local screen = (player :: any).PlayerGui:FindFirstChild(Callouts.GUI_NAME)
		screen.Enabled = false
		phase("Round")
		screen.Enabled = true
		Knockouts.quietIn = function()
			return QUIET
		end
		phase("Draft", 5)
		screen.Enabled = false
		task.wait(QUIET * 1.5)
		expect(heard).toEqual({})
	end)
end)
