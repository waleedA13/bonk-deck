--!strict
-- The map vote's loop (#129) on a stand-in screen: CI has no local player, so the combat input is a stand-in too.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, jest = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.jest

local Client = StarterPlayer.StarterPlayerScripts.Client
jest.mock(Client.Weapons.CombatInput, function()
	local context = Instance.new("InputContext")
	local fire = Instance.new("InputAction")
	fire.Parent = context
	return {
		get = function()
			return { Fire = fire }
		end,
	}
end)

local MapVoteController = require(Client.ui.MapVote.MapVoteController)
local MapVoteModel = require(Client.ui.MapVote.MapVoteModel)

describe("MapVoteController.countdown", function()
	it("hides the winner behind the menu a player opens after the vote closed", function()
		local playerGui = Instance.new("Folder")
		local menu = Instance.new("ScreenGui")
		menu.Name = "MainMenu"
		menu.Enabled = false
		menu.Parent = playerGui
		local gui, backdrop = Instance.new("ScreenGui"), Instance.new("ScreenGui")
		local state: any = { screen = { gui = gui, backdrop = backdrop, cards = {} }, playerGui = playerGui, shown = 1 }
		local choices = { { id = "CafeteriaClash" }, { id = "GrandmasBackyard" } }
		local vote = assert(MapVoteModel.new({ choices = choices, endsAt = 10 }, 0))
		MapVoteModel.finish(vote, { id = "CafeteriaClash", counts = { 2, 1 } })

		task.spawn(MapVoteController.countdown, state, 1, vote)
		local shownFirst = gui.Enabled and backdrop.Enabled
		menu.Enabled = true -- M, then LEAVE, while NEXT! shows
		task.wait(0.5)
		local hidden = not gui.Enabled and not backdrop.Enabled
		state.shown = 2 -- ends the loop
		playerGui:Destroy()
		gui:Destroy()
		backdrop:Destroy()

		expect(shownFirst).toBe(true)
		expect(hidden).toBe(true)
	end)
end)
