--!strict
-- Wires the map vote screen (#129) to the server's vote (#128). Rules live in MapVoteModel (spec); this file only
-- connects.
--   Workspace.Round -> from round 2, load and draw the art: Roblox does neither while the screen is hidden
--   MapVoteOpen   -> show both maps, the counts and the countdown (also sent to a player who joins while it's open)
--   tap / click / gamepad A on a card -> MapVote { mapId }; the server decides whether it counts
--   a waiting pack -> OPEN PACK beside the cards; its opening covers the vote, which goes on under it (PacksController)
--   MapVoteTally  -> the counts, each bumping when it changes
--   MapVoteResult -> the winner for MapVoteModel.RESULT_SECONDS, then the screen closes (at once with no winner)
-- A short tap and win sound play with the visible change, never instead of it.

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
local PacksController = require(script.Parent.Parent.Packs.PacksController)
local VfxWarm = require(script.Parent.Parent.Parent.vfx.VfxWarm)

local MapVoteController = {}

local FREE_MOUSE = "BonkMapVoteMouse"

type State = {
	screen: MapVoteScreen.Screen,
	playerGui: Instance,
	vote: MapVoteModel.Vote?,
	packs: number?, -- how many wait; nil until the server has said
	freeing: boolean, -- the mouse is free to click a card
	iconWas: boolean,
	shown: number, -- bumps on every open and close, so an old countdown or close timer stops
	cool: (() -> ())?, -- lets go of the pictures drawn ahead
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

-- Takes a gamepad's selection off the cards.
local function dropFocus(s: State)
	local selected = GuiService.SelectedObject
	if selected and selected:IsDescendantOf(s.screen.gui) then
		GuiService.SelectedObject = nil
	end
end

local function close(s: State)
	s.shown += 1
	s.vote = nil
	setFree(s, false)
	dropFocus(s)
	MapVoteScreen.hide(s.screen)
	PacksController.warm(false)
	if s.cool then
		s.cool()
		s.cool = nil
	end
end

local function menuOpen(s: State): boolean
	local menu = s.playerGui:FindFirstChild("MainMenu")
	return menu ~= nil and menu:IsA("ScreenGui") and menu.Enabled
end

-- Hides the vote behind the main menu (its dim is see-through, and a player there is not in the match) and brings
-- it back, as DraftController does. A gamepad with nothing selected gets the first card until the vote closes, but
-- never behind Settings or LEAVE THE MATCH?: A would vote for a map the player can't see.
local function followMenu(s: State, vote: MapVoteModel.Vote)
	local show = not menuOpen(s)
	if show and not s.screen.gui.Enabled then
		MapVoteModel.shown(vote, Workspace:GetServerTimeNow())
	end
	s.screen.gui.Enabled = show
	s.screen.backdrop.Enabled = show
	local windowOpen = not (CombatInput.get().Fire.Parent :: InputContext).Enabled -- off while either of them is open
	if windowOpen then
		MapVoteModel.shown(vote, Workspace:GetServerTimeNow()) -- a second tap on STAY lands on the card under it
	end
	if not show or windowOpen or vote.closed then
		dropFocus(s)
	elseif GuiService.SelectedObject == nil and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
		MapVoteModel.shown(vote, Workspace:GetServerTimeNow()) -- the A that closed a box over the vote is no vote
		GuiService.SelectedObject = s.screen.cards[1].button
	end
end

-- The pack button, and the machine drawn ahead behind the vote: the awards let go of theirs as they end.
local function followPack(s: State, vote: MapVoteModel.Vote)
	local openable = PacksController.openable(Workspace:GetServerTimeNow())
	local pack: MapVoteModel.Pack? = MapVoteModel.pack(vote, s.packs, openable)
	MapVoteScreen.setPack(s.screen, pack, s.packs or 0)
	PacksController.warm(pack == "Open" and s.screen.gui.Enabled)
end

-- OPEN PACK was pressed. A thumb still on DODGE as the vote opens opens nothing, as it votes for nothing.
function MapVoteController.openPack(s: State)
	local vote = s.vote
	if vote and not vote.closed and Workspace:GetServerTimeNow() >= vote.readyAt then
		PacksController.openInMatch()
	end
end

-- The countdown, then a safety close if the result never comes (the server failed to load a map). It keeps
-- following the menu while the winner shows.
function MapVoteController.countdown(s: State, shown: number, vote: MapVoteModel.Vote)
	while s.shown == shown do
		followMenu(s, vote)
		followPack(s, vote)
		if not vote.closed then
			local now = Workspace:GetServerTimeNow()
			MapVoteScreen.seconds(s.screen, MapVoteModel.secondsLeft(vote, now))
			if now > vote.endsAt + MapVoteModel.WAIT_SECONDS then
				close(s)
				return
			end
		end
		task.wait(0.2)
	end
end

function MapVoteController.onOpen(payload: any)
	local s = state
	local vote = MapVoteModel.new(payload, Workspace:GetServerTimeNow())
	if s == nil or vote == nil then
		return
	end
	s.shown += 1
	s.vote = vote
	s.screen.reducedMotion = GuiService.ReducedMotionEnabled
	MapVoteScreen.show(s.screen, vote)
	setFree(s, true)
	task.spawn(MapVoteController.countdown, s, s.shown, vote) -- hides it at once if the menu is open
end

function MapVoteController.onTally(payload: any)
	local s = state
	local vote = if s then s.vote else nil
	if s and vote and MapVoteModel.tally(vote, payload) then
		MapVoteScreen.counts(s.screen, vote, true)
	end
end

function MapVoteController.result(s: State, payload: any)
	local vote = s.vote
	if vote == nil or vote.closed then
		return
	end
	if MapVoteModel.finish(vote, payload) == nil then
		close(s) -- neither card plays next (a map failed to load): there is no winner to show
		return
	end
	MapVoteScreen.reveal(s.screen, vote)
	followMenu(s, vote)
	if s.screen.gui.Enabled and not PacksController.coversMatch() then -- not where nothing shows the win
		Sfx.play("VoteWin")
	end
	local shown = s.shown
	task.delay(MapVoteModel.RESULT_SECONDS, function()
		if s.shown == shown then
			close(s)
		end
	end)
end

function MapVoteController.onResult(payload: any)
	if state then
		MapVoteController.result(state, payload)
	end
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

-- Draws the pictures too small to see until the vote closes: one that is only downloaded still comes about 0.3 s late
-- the first time it is drawn, and the first vote opened as plain yellow and blue cards.
function MapVoteController.warm(s: State)
	s.cool = s.cool or VfxWarm.start(s.playerGui, MapVoteScreen.pictures(s.screen), {})
end

function MapVoteController.start()
	if state then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local s: State = {
		screen = MapVoteScreen.new(playerGui, tap, function()
			if state then
				MapVoteController.openPack(state)
			end
		end, GuiService.ReducedMotionEnabled),
		playerGui = playerGui,
		vote = nil,
		packs = nil,
		shown = 0,
		freeing = false,
		iconWas = true,
		send = function() end,
	}
	state = s
	PacksController.followCount(function(packs)
		s.packs = packs
	end)

	-- The attribute, not RoundState: a late joiner's catch-up event goes to the HUD only (see Spectate).
	local function loadArt()
		local round = Workspace:GetAttribute("Round")
		if type(round) == "number" and round >= 2 then
			MapVoteController.warm(s)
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
