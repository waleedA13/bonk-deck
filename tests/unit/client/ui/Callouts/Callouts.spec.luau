--!strict
-- The pop-up words on a phone and the kill feed they share a corner with (#347): the feed gets its lines back whenever
-- the words go. How it looks is checked by eye in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Ui = StarterPlayer.StarterPlayerScripts.Client.ui
local CalloutRules = require(Ui.Callouts.CalloutRules) :: any
local Callouts = require(Ui.Callouts.Callouts) :: any
local KillFeed = require(Ui.KillFeed.KillFeed) :: any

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

	it("gives it back when the words are cut short", function()
		Callouts.call("LeaderDown")
		Callouts.stop()
		expect(kept).toBeNil()
	end)
end)
