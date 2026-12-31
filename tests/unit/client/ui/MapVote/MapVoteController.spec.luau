--!strict
-- The map vote behind the menu and other windows (#129), on a stand-in screen: CI has no local player, so the combat
-- input and the sounds are stand-ins too.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, jest = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.jest
local beforeEach, afterEach = JestGlobals.beforeEach, JestGlobals.afterEach

local Client = StarterPlayer.StarterPlayerScripts.Client
jest.mock(Client.Weapons.CombatInput, function()
	local context = Instance.new("InputContext")
	local fire = Instance.new("InputAction")
	fire.Parent = context
	return {
		context = context, -- the spec's own, so it can be switched and isn't collected
		get = function()
			return { Fire = fire }
		end,
	}
end)
jest.mock(Client.sfx.Sfx, function()
	return { play = jest.fn() }
end)

local combat: InputContext = (require(Client.Weapons.CombatInput) :: any).context
local play = (require(Client.sfx.Sfx) :: any).play
local MapVoteArt = require(Client.ui.MapVote.MapVoteArt)
local MapVoteController = require(Client.ui.MapVote.MapVoteController)
local MapVoteModel = require(Client.ui.MapVote.MapVoteModel)
local MapVoteScreen = require(Client.ui.MapVote.MapVoteScreen)
local PacksController = require(Client.ui.Packs.PacksController)
local VfxWarm = require(Client.vfx.VfxWarm)

describe("MapVoteController", function()
	local playerGui: Folder
	local menu: ScreenGui
	local state: any
	local vote: MapVoteModel.Vote
	local function noop() end

	beforeEach(function()
		play.mockClear()
		combat.Enabled = true
		playerGui = Instance.new("Folder")
		menu = Instance.new("ScreenGui")
		menu.Name = "MainMenu"
		menu.Enabled = false
		menu.Parent = playerGui
		local gui, backdrop = Instance.new("ScreenGui"), Instance.new("ScreenGui")
		gui.Parent, backdrop.Parent = playerGui, playerGui
		local sign = Instance.new("TextLabel")
		sign.Parent = gui
		local screen = {
			gui = gui,
			backdrop = backdrop,
			cards = {},
			title = sign,
			clock = sign,
			timer = sign,
			versus = sign,
			stamp = Instance.new("Frame"),
			pack = MapVoteScreen.newPack(gui, noop),
			reducedMotion = true,
			fx = { stop = noop },
		}
		local now = Workspace:GetServerTimeNow()
		local choices = { { id = "CafeteriaClash" }, { id = "GrandmasBackyard" } }
		vote = assert(MapVoteModel.new({ choices = choices, endsAt = now + 60 }, now - 10)) -- opened long ago
		state = { screen = screen, playerGui = playerGui, vote = vote, shown = 1, freeing = false }
	end)

	afterEach(function()
		state.shown += 1 -- ends the loop and the close timer
		playerGui:Destroy()
	end)

	local function result(id: string)
		MapVoteController.result(state, { id = id, counts = { 2, 1 } })
	end

	it("hides the winner behind the menu a player opens after the vote closed", function()
		MapVoteModel.finish(vote, { id = "CafeteriaClash", counts = { 2, 1 } })
		task.spawn(MapVoteController.countdown, state, 1, vote)
		expect(state.screen.gui.Enabled and state.screen.backdrop.Enabled).toBe(true)
		menu.Enabled = true -- M, then LEAVE, while NEXT! shows
		task.wait(0.5)
		expect(state.screen.gui.Enabled).toBe(false)
		expect(state.screen.backdrop.Enabled).toBe(false)
	end)

	it("makes taps wait again once the menu over the cards closes", function()
		menu.Enabled = true
		task.spawn(MapVoteController.countdown, state, 1, vote)
		menu.Enabled = false
		local closed = Workspace:GetServerTimeNow()
		task.wait(0.5)
		expect(vote.readyAt).toBeGreaterThanOrEqual(closed + MapVoteModel.OPEN_SECONDS)
	end)

	it("takes no vote from the second tap on the button that closes a box over the cards", function()
		combat.Enabled = false -- LEAVE THE MATCH? or Settings is open
		task.spawn(MapVoteController.countdown, state, 1, vote)
		combat.Enabled = true -- STAY
		local now = Workspace:GetServerTimeNow()
		expect(MapVoteModel.choose(vote, 1, now)).toBeNil()
		expect(MapVoteModel.choose(vote, 1, now + 2 * MapVoteModel.OPEN_SECONDS)).toBe("CafeteriaClash")
	end)

	it("plays the win sound with the winner", function()
		result("CafeteriaClash")
		expect(play).toHaveBeenCalledWith("VoteWin")
	end)

	it("plays no win sound behind the menu", function()
		menu.Enabled = true
		result("CafeteriaClash")
		expect(play).never.toHaveBeenCalled()
		expect(state.screen.gui.Enabled).toBe(false)
	end)

	it("plays no win sound behind an opening pack (#367)", function()
		local covers = PacksController.coversMatch;
		(PacksController :: any).coversMatch = function()
			return true
		end
		result("CafeteriaClash");
		(PacksController :: any).coversMatch = covers
		expect(play).never.toHaveBeenCalled()
		expect(state.screen.gui.Enabled).toBe(true)
	end)

	-- OPEN PACK in the vote: `openable` is how many packs PacksController says can still be opened.
	local function withPacks(openable: number, run: (opened: () -> number, warm: () -> boolean) -> ())
		local packs: any = PacksController
		local was = { openable = packs.openable, openInMatch = packs.openInMatch, warm = packs.warm }
		local opened, warm = 0, false
		function packs.openable()
			return openable
		end
		function packs.openInMatch()
			opened += 1
		end
		function packs.warm(on: boolean)
			warm = on
		end
		local ok, problem = pcall(run :: any, function()
			return opened
		end, function()
			return warm
		end)
		for name, original in was do
			packs[name] = original
		end
		assert(ok, problem)
	end

	it("offers a waiting pack beside the cards, and has the machine ready behind the vote", function()
		state.packs = 2
		state.screen.cards = { { button = Instance.new("TextButton") }, { button = Instance.new("TextButton") } }
		state.screen.stamp.Visible = false
		withPacks(2, function(_opened, warm)
			task.spawn(MapVoteController.countdown, state, 1, vote)
			expect(state.screen.pack.holder.Visible).toBe(true)
			expect(state.screen.pack.button.Interactable).toBe(true)
			expect(warm()).toBe(true)
			state.screen.cards = {}
			result("SomeOtherMap") -- closes at once
			expect(warm()).toBe(false)
		end)
	end)

	it("opens a pack, but not for a thumb still on JUMP as the vote opens, nor once a map has won", function()
		withPacks(1, function(opened)
			vote.readyAt = Workspace:GetServerTimeNow() + 5
			MapVoteController.openPack(state)
			expect(opened()).toBe(0)
			vote.readyAt = 0
			MapVoteController.openPack(state)
			expect(opened()).toBe(1)
			expect(vote.mine).toBeNil() -- it is no vote
			MapVoteModel.finish(vote, { id = "CafeteriaClash", counts = { 2, 1 } })
			MapVoteController.openPack(state)
			expect(opened()).toBe(1)
		end)
	end)

	it("closes at once when neither card plays next", function()
		result("SomeOtherMap")
		expect(state.vote).toBeNil()
		expect(state.screen.gui.Enabled).toBe(false)
	end)

	-- A picture that is only downloaded still takes about 0.3 s to appear the first time it is drawn.
	it("draws every picture once before the first vote opens, and lets them go when it closes", function()
		local tray = Instance.new("ImageLabel")
		tray.Image = MapVoteArt.CardFrame
		tray.Parent = state.screen.gui
		tray:Clone().Parent = state.screen.gui -- one per card
		MapVoteController.warm(state) -- round 2
		MapVoteController.warm(state) -- round 3
		local drawn: { string } = {}
		for _, object in playerGui:GetDescendants() do
			if object:IsA("ImageLabel") and object.Parent and object.Parent.Name == VfxWarm.GUI_NAME then
				table.insert(drawn, object.Image)
			end
		end
		table.sort(drawn)
		local wanted = { MapVoteArt.CardFrame, MapVoteArt.PackSheet }
		for _, id in MapVoteArt.Maps do
			table.insert(wanted, id)
		end
		table.sort(wanted)
		expect(drawn).toEqual(wanted)
		result("SomeOtherMap") -- closes at once
		expect(playerGui:FindFirstChild(VfxWarm.GUI_NAME)).toBeNil()
	end)
end)
