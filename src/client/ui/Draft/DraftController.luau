--!strict
-- Wires the draft screen (#17) to the server's events. Rules live in DraftModel (spec); this file only connects.
--   DraftOffers -> show this player's private offers (3 or 4)
--   tap / click / gamepad A on a card, not in the first half second -> PickCard { cardId }; the server (#16) decides
--   whether it counts
--   CardPicked (own) -> copies held, for the card's total line next draft
--   RoundState  -> hide when the draft phase ends; a new match clears the copies
--   InMatch     -> player attribute: out of the match (MENU), the open draft and the copies go
-- While the main menu (#52) is open the draft stays hidden, and nothing on it can be picked; it comes back if the
-- menu closes before the draft ends. The menu's gui is read by name, as the menu itself switches the HUD.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CombatInput = require(script.Parent.Parent.Parent.Weapons.CombatInput)
local HudModel = require(script.Parent.Parent.HudModel)
local DraftModel = require(script.Parent.DraftModel)
local DraftScreen = require(script.Parent.DraftScreen)

local DraftController = {}

local FREE_MOUSE = "BonkDraftMouse"
local CLOSE_GRACE = 0.6 -- seconds the screen stays after the draft's end, so a late pick is seen flying

type State = {
	screen: DraftScreen.Screen,
	owned: { [string]: number },
	lastRound: number?,
	send: (cardId: string) -> (),
	connections: { RBXScriptConnection },
	freeing: boolean,
	iconWas: boolean,
}

local state: State? = nil

local function menuOpen(): boolean
	local playerGui = Players.LocalPlayer:FindFirstChild("PlayerGui")
	local menu = playerGui and playerGui:FindFirstChild("MainMenu")
	return menu ~= nil and menu:IsA("ScreenGui") and menu.Enabled
end

-- Hide the draft behind the menu, or bring it back, laid out again.
local function followMenu(s: State)
	local screen = s.screen
	local show = not menuOpen()
	if screen.gui.Enabled == show then
		return
	end
	screen.gui.Enabled = show
	if show then
		screen.shownAt = os.clock() -- the tap that closed the menu takes no card
		DraftScreen.layout(screen)
	elseif GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(screen.gui) then
		GuiService.SelectedObject = nil
	end
end

local function current(): State
	return assert(state, "DraftController.start() has not run")
end

function DraftController.onDraftOffers(payload: Types.DraftOffersPayload)
	local s = current()
	local draft = DraftModel.new(payload)
	if draft then
		DraftScreen.setHand(s.screen, s.owned)
		DraftScreen.show(s.screen, draft, s.owned)
		followMenu(s)
	end
end

function DraftController.onRoundState(payload: Types.RoundStatePayload)
	local s = current()
	if typeof(payload) ~= "table" or typeof(payload.phase) ~= "string" then
		return
	end
	if typeof(payload.round) == "number" then
		if HudModel.clearsHand(s.lastRound, payload.round) then
			table.clear(s.owned)
		end
		s.lastRound = payload.round
	end
	if payload.phase ~= "Draft" then
		DraftScreen.hide(s.screen)
	end
end

function DraftController.onCardPicked(payload: Types.CardPickedPayload)
	local s = current()
	-- A Curse you pick goes on the Leader, not into your hand, so it must not count as a copy you own.
	if HudModel.ownPick(payload, Players.LocalPlayer.UserId) and HudModel.joinsHand(Cards.get(payload.cardId)) then
		s.owned[payload.cardId] = (s.owned[payload.cardId] or 0) + 1
		DraftScreen.setHand(s.screen, s.owned) -- your pick joins the fan
	end
end

-- #135: you left the match (MENU): the server drops your open picks and your cards, so a PLAY again in the same match
-- starts with neither.
function DraftController.dropCards(screen: DraftScreen.Screen, owned: { [string]: number })
	table.clear(owned)
	DraftScreen.setHand(screen, owned)
	DraftScreen.hide(screen)
end

-- For the preview: where picks go instead of the server.
function DraftController.setSender(send: (cardId: string) -> ())
	current().send = send
end

local function pick(slot: number)
	local s = state
	if s == nil or s.screen.draft == nil or not s.screen.gui.Enabled then
		return
	end
	local id = DraftModel.pick(s.screen.draft, slot, Workspace:GetServerTimeNow())
	if id then
		DraftScreen.markPicked(s.screen, slot)
		s.send(id)
	end
end

-- First person's camera locks the mouse again every frame (Modal alone doesn't free it there), so while the draft
-- is on screen it is freed after the camera each frame, as SettingsController does.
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

local function render()
	local s = state
	if s == nil then
		return
	end
	if s.screen.draft then
		followMenu(s)
	end
	-- Only while there is a pick to make: a player who has picked is back in the fight (owner playtest, 16 Dec).
	setFree(s, s.screen.draft ~= nil and s.screen.gui.Enabled and not DraftModel.done(s.screen.draft))
	if s.screen.draft == nil then
		return
	end
	-- A gamepad needs a card selected, but never one behind Settings or LEAVE THE MATCH?: A would pick it unseen.
	local selected = GuiService.SelectedObject
	if not (CombatInput.get().Fire.Parent :: InputContext).Enabled then -- off while either of them is open
		s.screen.shownAt = os.clock() -- a second tap on STAY lands on the card under it
		if selected and selected:IsDescendantOf(s.screen.gui) then
			GuiService.SelectedObject = nil
		end
	elseif
		selected == nil
		and s.freeing
		and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
		and DraftModel.tapCounts(s.screen.shownAt, os.clock()) -- the A of a jump, held as the cards came, takes none
	then
		GuiService.SelectedObject = DraftScreen.openButton(s.screen)
	end
	local now = Workspace:GetServerTimeNow()
	DraftScreen.setCount(s.screen, now)
	if now > s.screen.draft.endsAt + CLOSE_GRACE then
		DraftScreen.hide(s.screen)
	end
end

function DraftController.start()
	if state then
		return
	end
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	local screen = DraftScreen.new(playerGui, pick, GuiService.ReducedMotionEnabled)
	local s: State = {
		screen = screen,
		owned = {},
		lastRound = nil,
		send = function() end,
		connections = {},
		freeing = false,
		iconWas = UserInputService.MouseIconEnabled,
	}
	state = s
	table.insert(
		s.connections,
		screen.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
			DraftScreen.layout(screen)
		end)
	)
	table.insert(
		s.connections,
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
			screen.reducedMotion = GuiService.ReducedMotionEnabled
		end)
	)
	table.insert(
		s.connections,
		player:GetAttributeChangedSignal("InMatch"):Connect(function()
			if HudModel.dropsHand(player:GetAttribute("InMatch")) then
				DraftController.dropCards(screen, s.owned)
			end
		end)
	)
	table.insert(s.connections, RunService.RenderStepped:Connect(render))

	-- Remotes waits for the server's folder, so connect once the screen is up.
	task.spawn(function()
		local Remotes = require(ReplicatedStorage.Shared.Remotes)
		if state ~= s then
			return
		end
		s.send = function(cardId: string)
			Remotes.PickCard:FireServer({ cardId = cardId })
		end
		table.insert(s.connections, Remotes.DraftOffers.OnClientEvent:Connect(DraftController.onDraftOffers))
		table.insert(s.connections, Remotes.RoundState.OnClientEvent:Connect(DraftController.onRoundState))
		table.insert(s.connections, Remotes.CardPicked.OnClientEvent:Connect(DraftController.onCardPicked))
	end)
end

function DraftController.stop()
	local s = state
	if s == nil then
		return
	end
	for _, connection in s.connections do
		connection:Disconnect()
	end
	setFree(s, false)
	DraftScreen.destroy(s.screen)
	state = nil
end

return DraftController
