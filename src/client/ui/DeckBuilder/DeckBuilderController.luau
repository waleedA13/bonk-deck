--!strict
-- The deck builder's data (#110): #104's DeckState fills it, SaveDeck sends the deck, DeckSaveResult answers.
-- MenuController starts it with the main menu's DECK page body. A player who never opens the page keeps the deck
-- the server saved for them (the starter Auto Build deck), so nobody has to build one (Zoey, Kai).
-- The status line always says what the next step is: the rule to fix (the same check the server runs), ready to
-- save, saving, saved, or the server's own refusal.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)
local DeckBuilderModel = require(script.Parent.DeckBuilderModel)
local DeckBuilderScreen = require(script.Parent.DeckBuilderScreen)
local MenuPages = require(script.Parent.Parent.MainMenu.MenuPages)
local Sfx = require(script.Parent.Parent.Parent.sfx.Sfx)

local DeckBuilderController = {}

local SAVE_TIMEOUT = 5 -- s without a DeckSaveResult before SAVE can be pressed again (the reply was dropped)
local SLOT = 1 -- one saved deck per player (Config.Deck.MaxSavedDecks)

type State = {
	screen: DeckBuilderScreen.Screen,
	builder: DeckBuilderModel.Builder?,
	save: () -> (),
	saving: number?, -- os.clock() of the save in flight
	reply: Types.DeckSaveResultPayload?, -- the server's last answer, shown until the deck changes
	connections: { RBXScriptConnection },
}

local state: State? = nil

-- On until it's set, like the HUD. No LocalPlayer when CI runs the spec on a server.
local function memeModeOn(): boolean
	local player = Players.LocalPlayer
	return player == nil or player:GetAttribute("SettingMemeMode") ~= 0
end

local function redraw()
	local s = state
	if s == nil then
		return
	end
	local memeMode = memeModeOn()
	if s.builder then
		local status = DeckBuilderModel.status(s.builder, s.saving ~= nil, s.reply, memeMode)
		DeckBuilderScreen.draw(s.screen, s.builder, status, memeMode)
	else
		DeckBuilderScreen.loading(s.screen, memeMode)
	end
end

-- Any edit clears the last server answer: it was about the deck before the edit. Its sound (#181) replaces the menu's
-- press on that button, so a card or an Auto Build that can't go in still answers.
local function edited(changed: boolean, sound: string)
	local s = state
	if s == nil then
		return
	end
	Sfx.play(if changed then sound else "DeckBlocked")
	if changed then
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
	-- An ok doesn't say which save it answers, so what is saved comes only from the DeckState sent right after it.
	if payload.ok then
		Sfx.play("DeckSaved")
	elseif s.reply == nil then -- a refusal that comes after the timeout's own is not a second one to hear
		Sfx.play("DeckRefused")
	end
	s.reply = if payload.ok then nil else payload
	redraw()
end

function DeckBuilderController.start(body: Frame, parts: MenuPages.Parts)
	if state then
		return
	end
	local s: State
	local send: ((cards: { string }) -> ())? = nil
	local actions: DeckBuilderScreen.Actions = {
		add = function(cardId: string)
			local b = s.builder
			if b then
				edited(DeckBuilderModel.add(b, cardId), "DeckAdd")
			end
		end,
		remove = function(cardId: string)
			local b = s.builder
			if b and DeckBuilderModel.remove(b, cardId) then
				edited(true, "DeckRemove")
			end
		end,
		autoBuild = function()
			local b = s.builder
			if b then
				Sfx.cut("DeckAutoBuild") -- its last flicks may still be on their way
				edited(DeckBuilderModel.autoBuild(b, Random.new()), "DeckAutoBuild")
			end
		end,
		save = function()
			local b = s.builder
			if b == nil or send == nil or s.saving then
				return
			end
			local now = os.clock()
			s.saving = now
			s.reply = nil
			send(DeckBuilderModel.cards(b))
			redraw()
			task.delay(SAVE_TIMEOUT, function()
				if state == s and s.saving == now then
					s.saving = nil
					s.reply = { ok = false, reason = "BadPayload" }
					Sfx.play("DeckRefused")
					redraw()
				end
			end)
		end,
	}
	local screen = DeckBuilderScreen.new(body, parts, actions)
	s = { screen = screen, builder = nil, save = actions.save, saving = nil, reply = nil, connections = {} }
	state = s
	redraw()
	local player = Players.LocalPlayer
	if player then
		table.insert(s.connections, player:GetAttributeChangedSignal("SettingMemeMode"):Connect(redraw))
	end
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

-- PLAY: a deck that is ready but not saved is saved first, so the match uses it. One that breaks a rule can't be: it
-- waits on the page, and the match uses the last saved deck.
function DeckBuilderController.keep()
	local s = state
	if s and s.builder and DeckBuilderModel.status(s.builder, s.saving ~= nil, s.reply).canSave then
		s.save()
	end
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
