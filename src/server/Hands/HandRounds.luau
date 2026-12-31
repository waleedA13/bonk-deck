--!strict
-- Hands in the round loop (#105): when cards are dealt, from which deck, and which character card. HandService holds
-- the hands and plays the cards; HandRules is how a hand is dealt. Only while Config.Hands.Enabled is true: then this
-- takes the place of the draft's offers (DraftService deals none).
--   Round: anyone in the match without a hand gets the first deal (6), before their body for this round spawns. That
--     is everyone in round 1, and later whoever joined since the last round started (hatimthegoat-ui: a joiner gets
--     the full 6, at their first spawn). Someone who already had their first hand this match and comes back, from
--     the menu or after leaving the server, gets a later deal (3) instead: their old hand stays with the bot that
--     took it (hatimthegoat-ui). If they were dealt cards since the last round started, the 3 are those same ones
--     (hatimthegoat-ui). Otherwise they are the next ones of their own deck, which is fixed at their first deal (build
--     choice): leaving never puts played cards back in, and a deck saved meanwhile counts from the next match.
--   Draft (the 12 s between rounds): the round's cards leave every build, then 3 more and the character card for
--     everyone with a hand, so the deal is on screen for the whole phase.
--   MatchEnd: every hand goes.
-- The character card is the one of the skin worn at the first deal, for the whole match (hatimthegoat-ui: a skin
-- change mid-match changes the look only). It is kept through MENU and by a bot that takes the slot. A player whose
-- save hasn't loaded by then has no known skin: the skin it loads with counts, not one picked after seeing that hand
-- (hatimthegoat-ui), and the next deal brings the card.
-- Bots play every Upgrade they hold as they spawn (design note), one weapon card a round, and throw their Curses at
-- whoever they fight, a short wait apart (#106). They play their character card only with BotConfig.CharacterCards on,
-- and leave the cards of BotConfig.SkipCards alone (#430).
-- Specs: tests/unit/server/Hands/HandRounds.spec.luau (fakes through `use`), tests/integration/HandMatch.spec.luau.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local AutoBuild = require(ReplicatedStorage.Shared.Decks.AutoBuild)
local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CharacterCards = require(ReplicatedStorage.Shared.Cards.CharacterCards)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local BotConfig = require(script.Parent.Parent.Bots.BotConfig)
local BotDraft = require(script.Parent.Parent.Bots.BotDraft)
local BotSkins = require(script.Parent.Parent.Bots.BotSkins)
local AimedCurses = require(script.Parent.Parent.Combat.AimedCurses)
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
	botCharacterCards: boolean, -- bots play the character card they hold
}

local HandRounds = {}

local starters: { [string]: Types.OwnedCard } = {}
local botStarters: { [string]: Types.OwnedCard } = {} -- without BotConfig.SkipCards
for _, cardId in Config.Deck.StarterCards do
	starters[cardId] = { level = 1, dupes = 0 }
	if not BotConfig.SkipCards[cardId] then
		botStarters[cardId] = starters[cardId]
	end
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
			local owned = if player == nil and id <= BotConfig.FirstId then botStarters else starters
			return (player and DataRuntime.deckFor(player)) or AutoBuild.build(owned, "balanced", rng) or {}
		end,
		characterOf = function(id)
			local player = playerOf(id)
			if player == nil then
				-- a bot gets the card of the skin it plays in (hatimthegoat-ui). The deal comes just before its body, so
				-- the skin is settled here: it may leave the one from the lobby to a player who wears it too. Later in
				-- the match a new skin changes the look only, as for a player.
				local isBot = id <= BotConfig.FirstId
				local skins = ReplicatedStorage:FindFirstChild("Skins")
				local skin = if isBot then BotSkins.choose(id, skins, RoundService.players(), rng) else nil
				return CharacterCards.forSkin(skin) or ""
			end
			local skin = player:GetAttribute("EquippedSkin") -- set once the save has loaded (SkinService)
			return if type(skin) == "string" then CharacterCards.forSkin(skin) or "" else nil
		end,
		armed = function(id)
			return WeaponStats.cardWeapon(id) ~= nil
		end,
		botCharacterCards = BotConfig.CharacterCards,
	}
end

local deps: Deps = HandRounds.defaults(function(id)
	return Players:GetPlayerByUserId(id)
end)

-- Each id's character card this match ("": none), fixed at their first deal, or by a save that loads after it.
local characters: { [number]: string } = {}
-- Each id's own deck this match, from their first deal on, also while they are away. The bot in their slot plays on
-- with the hand itself, so its draws don't move this one.
type Own = {
	deck: { string },
	pile: { string }, -- cards left to draw
	dealt: { string }?, -- what they were dealt since the last round started; nil: nothing yet
}
local own: { [number]: Own } = {}
local throwAt: { [number]: number } = {} -- bots: no Curse from them before this, from their body on until the round ends
local started = false

function HandRounds.use(fakes: Deps)
	deps = fakes
end

-- Fixes this match's character card for `id` if it isn't yet and their skin is known. Nil: not known.
local function lockCharacter(id: number): string?
	local character = characters[id] or deps.characterOf(id)
	if character then
		characters[id] = character
	end
	return character
end

local function deal(id: number, hand: HandRules.Hand, count: number)
	local character = lockCharacter(id)
	local drawn = HandRules.startRound(hand, count, if character ~= "" then character else nil, deps.rng)
	own[id] = { deck = hand.deck, pile = table.clone(hand.pile), dealt = drawn }
	HandService.give(id, hand)
end

local function newHand(id: number): HandRules.Hand
	local deck = {}
	for _, cardId in deps.deckOf(id) do
		if Cards.get(cardId) then
			table.insert(deck, cardId)
		end
	end
	return HandRules.new(deck, deps.rng)
end

-- A round starts and `id` has no hand: their first deal this match, or a smaller one if they come back.
local function dealIn(id: number, round: number)
	local mine = own[id]
	if mine == nil then
		deal(id, newHand(id), HandRules.dealSize(1))
	else
		local hand = { deck = mine.deck, pile = mine.pile, cards = mine.dealt or {}, character = nil }
		deal(id, hand, if mine.dealt then 0 else HandRules.dealSize(round + 1))
	end
end

-- A player's save has loaded, so their skin is known. Before their first deal nothing is fixed yet.
function HandRounds.skinKnown(id: number)
	if own[id] then
		lockCharacter(id)
	end
end

-- The round loop's phase listener. Runs before anyone spawns for the phase and never yields.
function HandRounds.phase(phase: Types.RoundPhase, snapshot: RoundService.Snapshot)
	if not deps.enabled() then
		return
	end
	if phase == "Round" then
		for _, id in snapshot.participants do
			if HandService.handOf(id) == nil then
				dealIn(id, snapshot.round)
			end
		end
		for _, mine in own do
			mine.dealt = nil -- whoever is still away missed these
		end
		return
	end
	HandService.endRound()
	table.clear(throwAt)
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
		table.clear(own)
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

-- A bot waits a moment before its next Curse, so its cards don't all fly at once.
local function waitToThrow(id: number, now: number)
	throwAt[id] = now + deps.rng:NextNumber(BotConfig.Curse.DelayMin, BotConfig.Curse.DelayMax)
end

-- A bot's body is in: it plays every Upgrade it holds, its theme's first (BotDraft.choose leaves BotConfig.SkipCards
-- out), the character card only with BotConfig.CharacterCards on. One weapon card a round, since a second would only
-- throw the first away; the other stays in the hand.
function HandRounds.playAll(id: number, theme: BotDraft.Theme, now: number)
	local hand = HandService.handOf(id)
	if hand == nil then
		return
	end
	local held: { CardTypes.Card } = {}
	for _, cardId in hand.cards do
		table.insert(held, Cards.get(cardId) :: CardTypes.Card) -- dealt from the catalog
	end
	if hand.character and deps.botCharacterCards then
		table.insert(held, Cards.get(hand.character) :: CardTypes.Card)
	end
	local armed = deps.armed(id)
	-- with no gap to the Leader, `choose` leaves out Curses
	for _, cardId in BotDraft.choose(held, #held, { theme = theme, leaderGap = 0 }) do
		local weapon = givesWeapon(Cards.get(cardId) :: CardTypes.Card)
		if not (weapon and armed) and HandService.play(id, cardId, now) then
			armed = armed or weapon
		end
	end
	waitToThrow(id, now)
end

-- A bot throws the first Curse it holds at `target`, whoever it is fighting (#106). True when it landed: then it
-- waits again. It never wastes one on somebody a Curse still runs on. HandService refuses the rest (immune, out of
-- sight, too far), and a refused card stays in the hand for the next try.
function HandRounds.throwCurse(id: number, target: number, now: number): boolean
	local at, hand = throwAt[id], HandService.handOf(id)
	if at == nil or now < at or hand == nil or AimedCurses.running(target, now) then
		return false
	end
	for _, cardId in hand.cards do
		if (Cards.get(cardId) :: CardTypes.Card).type == "Curse" then
			local landed = HandService.play(id, cardId, now, nil, target)
			if landed then
				waitToThrow(id, now)
			end
			return landed
		end
	end
	return false
end

-- `players`: the Players service; the specs pass a stand-in.
function HandRounds.start(players: { GetPlayers: (any) -> { Player }, PlayerAdded: RBXScriptSignal }?)
	if started then
		return
	end
	started = true
	RoundService.onPhase(HandRounds.phase)
	local function watch(player: Player)
		local id = player.UserId -- the listener holds no Player, so one who left can be freed
		player:GetAttributeChangedSignal("EquippedSkin"):Once(function() -- SkinService sets it as the save loads
			HandRounds.skinKnown(id)
		end)
	end
	local from: any = players or Players
	from.PlayerAdded:Connect(watch)
	for _, player in from:GetPlayers() do
		watch(player)
	end
end

return HandRounds
