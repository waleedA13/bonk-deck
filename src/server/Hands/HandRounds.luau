--!strict
-- Hands in the round loop (#105): when cards are dealt, from which deck, and which character card. HandService holds
-- the hands and plays the cards; HandRules is how a hand is dealt. Only while Config.Hands.Enabled is true: then this
-- takes the place of the draft's offers (DraftService deals none).
--   Round: anyone in the match without a hand gets the first deal (6), before their body for this round spawns. That
--     is everyone in round 1, and later whoever joined since the last round started (hatimthegoat-ui: a joiner gets
--     the full 6, at their first spawn). Someone who already had their first hand this match and comes back, from
--     the menu or after leaving the server, gets a later deal (3) instead: their old hand stays with the bot that
--     took it (hatimthegoat-ui).
--   Draft (the 12 s between rounds): the round's cards leave every build, then 3 more and the character card for
--     everyone with a hand, so the deal is on screen for the whole phase.
--   MatchEnd: every hand goes.
-- The character card is the one of the skin worn at the first deal, for the whole match (hatimthegoat-ui: a skin
-- change mid-match changes the look only). It is kept through MENU and by a bot that takes the slot. A player whose
-- save hasn't loaded by then has no known skin: the first deal after it loads brings the card.
-- Curses are left out of the deal until #106 gives them a target.
-- Bots play every Upgrade they hold as they spawn (design note), one weapon card a round.
-- Specs: tests/unit/server/Hands/HandRounds.spec.luau (fakes through `use`), tests/integration/HandMatch.spec.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoBuild = require(ReplicatedStorage.Shared.Decks.AutoBuild)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CharacterCards = require(ReplicatedStorage.Shared.Cards.CharacterCards)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local BotDraft = require(script.Parent.Parent.Bots.BotDraft)
local WeaponStats = require(script.Parent.Parent.Combat.WeaponStats)
local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local RoundService = require(script.Parent.Parent.Rounds.RoundService)
local HandRules = require(script.Parent.HandRules)
local HandService = require(script.Parent.HandService)

-- Everything the module touches besides HandService; specs pass fakes through `use`.
export type Deps = {
	enabled: () -> boolean,
	rng: Random,
	deckOf: (id: number) -> { string }, -- a legal deck, Curses included
	characterOf: (id: number) -> string?, -- the character card of the skin they wear now, "" for none; nil: not known yet
	armed: (id: number) -> boolean, -- a card weapon is in slot 2
}

local HandRounds = {}

local starters: { [string]: Types.OwnedCard } = {}
for _, cardId in Config.Deck.StarterCards do
	starters[cardId] = { level = 1, dupes = 0 }
end

-- What a real server runs on. The player list comes in, for the spec.
function HandRounds.defaults(playerOf: (id: number) -> Player?): Deps
	local rng = Random.new()
	return {
		enabled = function()
			return Config.Hands.Enabled
		end,
		rng = rng,
		deckOf = function(id)
			local player = playerOf(id)
			-- bots, and a player whose save isn't loaded, play an Auto Build deck of starter cards
			return (player and DataRuntime.deckFor(player)) or AutoBuild.build(starters, "balanced", rng) or {}
		end,
		characterOf = function(id)
			local player = playerOf(id)
			if player == nil then
				-- A bot gets the card of the skin it wears (hatimthegoat-ui). BotBody dresses bots in no skin today,
				-- so they get none; a bot skin has to be read here.
				return ""
			end
			local skin = player:GetAttribute("EquippedSkin") -- set once the save has loaded (SkinService)
			return if type(skin) == "string" then CharacterCards.forSkin(skin) or "" else nil
		end,
		armed = function(id)
			return WeaponStats.cardWeapon(id) ~= nil
		end,
	}
end

local deps: Deps = HandRounds.defaults(function(id)
	return Players:GetPlayerByUserId(id)
end)

-- Each id's character card this match ("": none), fixed at the first deal that knows their skin.
local characters: { [number]: string } = {}
local dealtBefore: { [number]: boolean } = {} -- who had their first deal this match, also after they left
local started = false

function HandRounds.use(fakes: Deps)
	deps = fakes
end

local function deal(id: number, hand: HandRules.Hand, count: number)
	local character = characters[id] or deps.characterOf(id)
	if character then
		characters[id] = character
	end
	HandRules.startRound(hand, count, if character ~= "" then character else nil, deps.rng)
	HandService.give(id, hand)
end

local function newHand(id: number): HandRules.Hand
	local deck = {}
	for _, cardId in deps.deckOf(id) do
		local card = Cards.get(cardId)
		if card and card.type ~= "Curse" then
			table.insert(deck, cardId)
		end
	end
	return HandRules.new(deck, deps.rng)
end

-- The round loop's phase listener. Runs before anyone spawns for the phase and never yields.
function HandRounds.phase(phase: Types.RoundPhase, snapshot: RoundService.Snapshot)
	if not deps.enabled() then
		return
	end
	if phase == "Round" then
		for _, id in snapshot.participants do
			if HandService.handOf(id) == nil then
				deal(id, newHand(id), HandRules.dealSize(if dealtBefore[id] then snapshot.round + 1 else 1))
				dealtBefore[id] = true
			end
		end
		return
	end
	HandService.endRound()
	if phase == "Draft" then
		for _, id in snapshot.participants do
			local hand = HandService.handOf(id)
			if hand then
				deal(id, hand, HandRules.dealSize(snapshot.round + 1))
			end
		end
	else
		HandService.clear()
		table.clear(characters)
		table.clear(dealtBefore)
	end
end

-- #22: a bot takes a leaver's slot with their hand, deck, character card and this round's cards. Call it after
-- DraftService.adopt, which gives the bot an empty build.
function HandRounds.adopt(fromId: number, toId: number)
	if HandService.handOf(fromId) then
		characters[toId] = characters[fromId]
		HandService.adopt(fromId, toId)
	end
end

local function givesWeapon(card: CardTypes.Card): boolean
	for _, effect in card.effects do
		if effect.kind == "weapon" then
			return true
		end
	end
	return false
end

-- A bot's body is in: it plays every Upgrade it holds, its theme's first. One weapon card a round, since a second
-- would only throw the first away; the other stays in the hand.
function HandRounds.playAll(id: number, theme: BotDraft.Theme)
	local hand = HandService.handOf(id)
	if hand == nil then
		return
	end
	local held: { CardTypes.Card } = {}
	for _, cardId in hand.cards do
		table.insert(held, Cards.get(cardId) :: CardTypes.Card) -- dealt from the catalog
	end
	if hand.character then
		table.insert(held, Cards.get(hand.character) :: CardTypes.Card)
	end
	local armed = deps.armed(id)
	-- with no gap to the Leader, `choose` leaves out Curses
	for _, cardId in BotDraft.choose(held, #held, { theme = theme, leaderGap = 0 }) do
		local weapon = givesWeapon(Cards.get(cardId) :: CardTypes.Card)
		if not (weapon and armed) and HandService.play(id, cardId) then
			armed = armed or weapon
		end
	end
end

function HandRounds.start()
	if started then
		return
	end
	started = true
	RoundService.onPhase(HandRounds.phase)
end

return HandRounds
