--!strict
-- Wires the map vote screen (#129) to the server's vote (#128). Rules live in MapVoteModel (spec); this file only
-- connects.
--   Workspace.Round -> from round 2, load the art: Roblox fetches none of it while the screen is hidden
--   MapVoteOpen   -> show both maps, the counts and the countdown (also sent to a player who joins while it's open)
--   tap / click / gamepad A on a card -> MapVote { mapId }; the server decides whether it counts
--   MapVoteTally  -> the counts, each bumping when it changes
--   MapVoteResult -> the winner for MapVoteModel.RESULT_SECONDS, then the screen closes
-- A short tap and win sound play with the visible change, never instead of it.

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CombatInput = require(script.Parent.Parent.Parent.Weapons.CombatInput)
local Sfx = require(script.Parent.Parent.Parent.sfx.Sfx)
local MapVoteModel = require(script.Parent.MapVoteModel)
local MapVoteScreen = require(script.Parent.MapVoteScreen)

local MapVoteController = {}

local FREE_MOUSE = "BonkMapVoteMouse"

type State = {
	screen: MapVoteScreen.Screen,
	playerGui: Instance,
	vote: MapVoteModel.Vote?,
	freeing: boolean, -- the mouse is free to click a card
	iconWas: boolean,
	shown: number, -- bumps on every open and close, so an old countdown or close timer stops
	send: (mapId: string) -> (),
}

local state: State? = nil

-- First person's camera locks the mouse again every frame (Modal alone doesn't free it there), so while the vote is
-- on screen it is freed after the camera each frame, as DraftController does.
local function setFree(s: State, on: boolean)
	if s.freeing == on then
		return
	end
	s.freeing = on
	if on then
		s.iconWas = UserInputService.MouseIconEnabled
		RunService:BindToRenderStep(FREE_MOUSE, Enum.RenderPriority.Camera.Value + 10, function()
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end)
	else
		RunService:UnbindFromRenderStep(FREE_MOUSE)
		UserInputService.MouseIconEnabled = s.iconWas
	end
end

local function close(s: State)
	s.shown += 1
	s.vote = nil
	setFree(s, false)
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(s.screen.gui) then
		GuiService.SelectedObject = nil
	end
	MapVoteScreen.hide(s.screen)
end

local function menuOpen(s: State): boolean
	local menu = s.playerGui:FindFirstChild("MainMenu")
	return menu ~= nil and menu:IsA("ScreenGui") and menu.Enabled
end

-- Hides the vote behind the main menu (its dim is see-through, and a player there is not in the match) and brings
-- it back, as DraftController does. A gamepad with nothing selected gets the first card, but never behind Settings or
-- LEAVE THE MATCH?: A would vote for a map the player can't see.
local function followMenu(s: State)
	local gui = s.screen.gui
	local show = not menuOpen(s)
	gui.Enabled = show
	s.screen.backdrop.Enabled = show
	local windowOpen = not (CombatInput.get().Fire.Parent :: InputContext).Enabled -- off while either of them is open
	local selected = GuiService.SelectedObject
	if not show or windowOpen then
		if selected and selected:IsDescendantOf(gui) then
			GuiService.SelectedObject = nil
		end
	elseif selected == nil and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		GuiService.SelectedObject = s.screen.cards[1].button
	end
end

-- The countdown, then a safety close if the result never comes (the server failed to load a map).
local function countdown(s: State, shown: number, vote: MapVoteModel.Vote)
	while s.shown == shown and not vote.closed do
		followMenu(s)
		local now = Workspace:GetServerTimeNow()
		MapVoteScreen.seconds(s.screen, MapVoteModel.secondsLeft(vote, now))
		if now > vote.endsAt + MapVoteModel.WAIT_SECONDS then
			close(s)
			return
		end
		task.wait(0.2)
	end
end

function MapVoteController.onOpen(payload: any)
	local s = state
	local vote = MapVoteModel.new(payload)
	if s == nil or vote == nil then
		return
	end
	s.shown += 1
	s.vote = vote
	s.screen.reducedMotion = GuiService.ReducedMotionEnabled
	MapVoteScreen.show(s.screen, vote)
	setFree(s, true)
	followMenu(s)
	task.spawn(countdown, s, s.shown, vote)
end

function MapVoteController.onTally(payload: any)
	local s = state
	local vote = if s then s.vote else nil
	if s and vote and MapVoteModel.tally(vote, payload) then
		MapVoteScreen.counts(s.screen, vote, true)
	end
end

function MapVoteController.onResult(payload: any)
	local s = state
	local vote = if s then s.vote else nil
	if s == nil or vote == nil or vote.closed then
		return
	end
	local winner = MapVoteModel.finish(vote, payload)
	MapVoteScreen.reveal(s.screen, vote)
	if winner then
		Sfx.play("VoteWin")
	end
	local shown = s.shown
	task.delay(MapVoteModel.RESULT_SECONDS, function()
		if s.shown == shown then
			close(s)
		end
	end)
end

local function tap(slot: number)
	local s = state
	local vote = if s then s.vote else nil
	if s == nil or vote == nil then
		return
	end
	local mapId = MapVoteModel.choose(vote, slot, Workspace:GetServerTimeNow())
	if mapId then
		MapVoteScreen.mark(s.screen, vote)
		Sfx.play("VoteTap")
		s.send(mapId)
	end
end

function MapVoteController.start()
	if state then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local s: State = {
		screen = MapVoteScreen.new(playerGui, tap, GuiService.ReducedMotionEnabled),
		playerGui = playerGui,
		vote = nil,
		shown = 0,
		freeing = false,
		iconWas = true,
		send = function() end,
	}
	state = s

	-- The attribute, not RoundState: a late joiner's catch-up event goes to the HUD only (see Spectate).
	local function loadArt()
		local round = Workspace:GetAttribute("Round")
		if type(round) == "number" and round >= 2 then
			ContentProvider:PreloadAsync(MapVoteScreen.pictures(s.screen))
		end
	end
	Workspace:GetAttributeChangedSignal("Round"):Connect(loadArt)
	task.spawn(loadArt)

	-- Remotes waits for the server's folder, so connect once the screen is up.
	task.spawn(function()
		local Remotes = require(ReplicatedStorage.Shared.Remotes)
		s.send = function(mapId: string)
			Remotes.MapVote:FireServer({ mapId = mapId })
		end
		Remotes.MapVoteOpen.OnClientEvent:Connect(MapVoteController.onOpen)
		Remotes.MapVoteTally.OnClientEvent:Connect(MapVoteController.onTally)
		Remotes.MapVoteResult.OnClientEvent:Connect(MapVoteController.onResult)
	end)
end

return MapVoteController
