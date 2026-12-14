--!strict
-- Wires the draft screen (#17) to the server's events. Rules live in DraftModel (spec); this file only connects.
--   DraftOffers -> show this player's private offers (3 or 4) with the timer
--   tap / click / gamepad A on a card -> PickCard { cardId }; the server (#16) decides whether it counts
--   CardPicked (own) -> copies held, for the card's total line next draft
--   RoundState  -> hide when the draft phase ends; a new match clears the copies
-- Not shown yet: real draft events. #16 is not merged, so only the Studio preview (DraftPreview) feeds this.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local Cards = require(ReplicatedStorage.Shared.Cards)
local HudModel = require(script.Parent.Parent.HudModel)
local DraftModel = require(script.Parent.DraftModel)
local DraftScreen = require(script.Parent.DraftScreen)

local DraftController = {}

local CLOSE_GRACE = 0.6 -- seconds the screen stays after the timer ends, so the last pick's pop is seen

type State = {
	screen: DraftScreen.Screen,
	owned: { [string]: number },
	lastRound: number?,
	send: (cardId: string) -> (),
	connections: { RBXScriptConnection },
}

local state: State? = nil

local function current(): State
	return assert(state, "DraftController.start() has not run")
end

function DraftController.onDraftOffers(payload: Types.DraftOffersPayload)
	local s = current()
	local draft = DraftModel.new(payload)
	if draft then
		DraftScreen.show(s.screen, draft, s.owned)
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
	end
end

-- For the preview: where picks go instead of the server.
function DraftController.setSender(send: (cardId: string) -> ())
	current().send = send
end

local function pick(slot: number)
	local s = state
	if s == nil or s.screen.draft == nil then
		return
	end
	local id = DraftModel.pick(s.screen.draft, slot, Workspace:GetServerTimeNow())
	if id then
		DraftScreen.markPicked(s.screen, slot)
		s.send(id)
	end
end

local function render()
	local s = state
	if s == nil or s.screen.draft == nil then
		return
	end
	local now = Workspace:GetServerTimeNow()
	DraftScreen.update(s.screen, now)
	if now > s.screen.draft.endsAt + CLOSE_GRACE then
		DraftScreen.hide(s.screen)
	end
end

function DraftController.start()
	if state then
		return
	end
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local screen = DraftScreen.new(playerGui, pick, GuiService.ReducedMotionEnabled)
	local s: State = {
		screen = screen,
		owned = {},
		lastRound = nil,
		send = function() end,
		connections = {},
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
	DraftScreen.destroy(s.screen)
	state = nil
end

return DraftController
