--!strict
-- One player's hand in a match (#105), after the design note (vault Ideas/Bonk Deck Hands, Decks and Character
-- Cards.md): cards are dealt from the player's own shuffled deck, unplayed cards carry over, played cards are gone.
-- Pure: no services, and the caller passes the server's Random. Numbers live in Config.Hands. HandService plays cards
-- with it, HandRounds deals them as the rounds go on.
-- Spec: tests/unit/server/Hands/HandRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

-- Ids repeat: each entry is one copy.
export type Hand = {
	deck: { string }, -- the whole deck the player brought; never changes
	pile: { string }, -- cards left to draw; the last entry is the top
	cards: { string }, -- deck cards held, oldest first, at most Config.Hands.MaxCards
	character: string?, -- the character card while it is held; it doesn't count toward MaxCards
}

local HandRules = {}

local function shuffled(cards: { string }, rng: Random): { string }
	local pile = table.clone(cards)
	rng:Shuffle(pile)
	return pile
end

-- The deck without the copies in the hand, so a reshuffle never deals more copies of a card than the deck has.
local function notHeld(hand: Hand): { string }
	local rest = table.clone(hand.deck)
	for _, id in hand.cards do
		local index = table.find(rest, id)
		if index then
			table.remove(rest, index)
		end
	end
	return rest
end

-- How many cards round `round` of the match deals.
function HandRules.dealSize(round: number): number
	return if round <= 1 then Config.Hands.FirstDeal else Config.Hands.LaterDeal
end

-- A hand for a new match: the deck shuffled, nothing dealt yet.
function HandRules.new(deck: { string }, rng: Random): Hand
	return { deck = table.clone(deck), pile = shuffled(deck, rng), cards = {}, character = nil }
end

-- Deals `count` cards onto the ones kept and puts the character card in the hand (nil: this player has none). There
-- is only ever one: an unplayed one from the last round is the same card. Cards past MaxCards are drawn and lost.
-- Returns every card it drew, the lost ones too.
function HandRules.startRound(hand: Hand, count: number, characterCard: string?, rng: Random): { string }
	hand.character = characterCard
	local drawn = {}
	for _ = 1, count do
		if #hand.pile == 0 then
			hand.pile = shuffled(notHeld(hand), rng)
		end
		local id = table.remove(hand.pile)
		if id == nil then
			break -- the whole deck is in the hand
		end
		table.insert(drawn, id)
		if #hand.cards < Config.Hands.MaxCards then
			table.insert(hand.cards, id)
		end
	end
	return drawn
end

-- Takes one copy of `cardId` out of the hand. False, with nothing changed, when it isn't there.
function HandRules.play(hand: Hand, cardId: string): boolean
	if hand.character ~= nil and hand.character == cardId then
		hand.character = nil
		return true
	end
	local index = table.find(hand.cards, cardId)
	if index == nil then
		return false
	end
	table.remove(hand.cards, index)
	return true
end

return table.freeze(HandRules)
