--!strict
-- The deck builder's data (#110): #104's DeckState fills it, SaveDeck sends the deck, DeckSaveResult answers.
-- MenuController starts it with the main menu's DECK page body. A player who never opens the page keeps the deck
-- the server saved for them (the starter Auto Build deck), so nobody has to build one (Zoey, Kai).
-- The status line always says what the next step is: the rule to fix (the same check the server runs), ready to
-- save, saving, saved, or the server's own refusal.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local DeckBuilderModel = require(script.Parent.DeckBuilderModel)
local DeckBuilderScreen = require(script.Parent.DeckBuilderScreen)
local MenuPages = require(script.Parent.Parent.MainMenu.MenuPages)

local DeckBuilderController = {}

local SAVE_TIMEOUT = 5 -- s without a DeckSaveResult before SAVE can be pressed again (the reply was dropped)
local SLOT = 1 -- one saved deck per player (Config.Deck.MaxSavedDecks)

type State = {
	screen: DeckBuilderScreen.Screen,
	builder: DeckBuilderModel.Builder?,
	saving: number?, -- os.clock() of the save in flight
	sent: { string }?, -- the deck that save carries
	reply: Types.DeckSaveResultPayload?, -- the server's last answer, shown until the deck changes
	connections: { RBXScriptConnection },
}

local state: State? = nil

local function status(s: State, b: DeckBuilderModel.Builder): DeckBuilderScreen.Status
	local totals = DeckBuilderModel.totals(b)
	if s.saving then
		return { text = "SAVING...", kind = "Saving", canSave = false }
	end
	local reply = s.reply
	if reply and not reply.ok then
		return {
			text = DeckBuilderModel.message(reply.reason or "BadPayload", reply.cardId, totals),
			kind = "Problem",
			canSave = true,
		}
	end
	if DeckBuilderModel.isSaved(b) then
		return { text = "DECK SAVED", kind = "Saved", canSave = false }
	end
	local ok, reason, cardId = DeckBuilderModel.check(b)
	if not ok then
		return {
			text = DeckBuilderModel.message(reason :: Types.DeckRefusal, cardId, totals),
			kind = "Problem",
			canSave = false,
		}
	end
	return { text = "READY TO SAVE", kind = "Ready", canSave = true }
end

local function redraw()
	local s = state
	if s and s.builder then
		DeckBuilderScreen.draw(s.screen, s.builder, status(s, s.builder))
	end
end

-- Any edit clears the last server answer: it was about the deck before the edit.
local function edited(changed: boolean)
	local s = state
	if s and changed then
		s.reply = nil
		redraw()
	end
end

local function isState(payload: any): boolean
	return type(payload) == "table" and type(payload.ownedCards) == "table" and type(payload.decks) == "table"
end

function DeckBuilderController.onDeckState(payload: Types.DeckStatePayload)
	local s = state
	if s == nil or not isState(payload) then
		return
	end
	local fresh = DeckBuilderModel.merge(s.builder, DeckBuilderModel.new(payload))
	s.builder = fresh
	if DeckBuilderModel.isSaved(fresh) then
		s.saving = nil -- the save's echo; any other DeckState (a pack mid-save) leaves the save in flight
	end
	redraw()
end

function DeckBuilderController.onSaveResult(payload: Types.DeckSaveResultPayload)
	local s = state
	if s == nil or type(payload) ~= "table" then
		return
	end
	s.saving = nil
	s.reply = if payload.ok then nil else payload
	if payload.ok and s.builder and s.sent then
		s.builder.saved = s.sent -- saved now, so SAVE can't send it twice before DeckState arrives
	end
	redraw()
end

function DeckBuilderController.start(body: Frame, parts: MenuPages.Parts)
	if state then
		return
	end
	local s: State
	local send: ((cards: { string }) -> ())? = nil
	local screen = DeckBuilderScreen.new(body, parts, {
		add = function(cardId: string)
			edited(s.builder ~= nil and DeckBuilderModel.add(s.builder, cardId))
		end,
		remove = function(cardId: string)
			edited(s.builder ~= nil and DeckBuilderModel.remove(s.builder, cardId))
		end,
		autoBuild = function()
			edited(s.builder ~= nil and DeckBuilderModel.autoBuild(s.builder, Random.new()))
		end,
		save = function()
			local b = s.builder
			if b == nil or send == nil or s.saving then
				return
			end
			local now = os.clock()
			s.saving = now
			s.reply = nil
			local cards = DeckBuilderModel.cards(b)
			s.sent = cards
			send(cards)
			redraw()
			task.delay(SAVE_TIMEOUT, function()
				if state == s and s.saving == now then
					s.saving = nil
					s.reply = { ok = false, reason = "BadPayload" }
					redraw()
				end
			end)
		end,
	})
	s = { screen = screen, builder = nil, saving = nil, sent = nil, reply = nil, connections = {} }
	DeckBuilderScreen.loading(screen)
	state = s
	-- Remotes waits for the server's folder, so connect off the menu's thread.
	task.spawn(function()
		local Remotes = require(ReplicatedStorage.Shared.Remotes)
		if state ~= s then
			return
		end
		send = function(cards: { string })
			Remotes.SaveDeck:FireServer({ slot = SLOT, cards = cards })
		end
		table.insert(s.connections, Remotes.DeckState.OnClientEvent:Connect(DeckBuilderController.onDeckState))
		table.insert(s.connections, Remotes.DeckSaveResult.OnClientEvent:Connect(DeckBuilderController.onSaveResult))
	end)
end

-- Where a gamepad starts on the DECK page.
function DeckBuilderController.firstButton(): GuiObject?
	return if state then DeckBuilderScreen.firstButton(state.screen) else nil
end

function DeckBuilderController.stop()
	local s = state
	if s == nil then
		return
	end
	state = nil
	for _, c in s.connections do
		c:Disconnect()
	end
	DeckBuilderScreen.destroy(s.screen)
end

return DeckBuilderController
