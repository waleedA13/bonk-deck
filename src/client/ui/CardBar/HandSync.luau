--!strict
-- The hand to show (#105): what the server last said you hold, less the cards whose play is still on its way.
-- The bar takes a card out before the server has said yes, and a reply lists the hand as it was after ONE play, so
-- without this a second quick play would flicker back in. Every play is numbered; the reply says which one it answers.
--   receive  a reply drops its own play and every earlier one (remotes arrive in order, so an earlier play with no
--            reply yet was over the rate limit). A hand that answers nothing (a deal) drops them all.
--   giveUp   a play with no reply after WAIT_SECONDS: its card comes back.
-- Pure: no services, no instances. The contract is Types.HandStatePayload's.
-- Spec: tests/unit/client/ui/CardBar/HandSync.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

local HandSync = {}

HandSync.WAIT_SECONDS = 2

export type Sync = {
	cards: { string }, -- the server's word, sorted
	character: string?,
	requests: number, -- plays sent so far
	waiting: { Types.PlayCardPayload }, -- plays with no answer yet, oldest first
}

function HandSync.new(): Sync
	return { cards = {}, character = nil, requests = 0, waiting = {} }
end

-- Counts a play and returns what to send for it. Its card stays hidden until the answer. `target`: who a Curse is
-- thrown at; the server refuses an Upgrade that has one.
function HandSync.play(sync: Sync, cardId: string, target: number?): Types.PlayCardPayload
	sync.requests += 1
	local payload: Types.PlayCardPayload = { cardId = cardId, request = sync.requests, target = target }
	table.insert(sync.waiting, payload)
	return payload
end

-- Returns the card of the play this refuses, if it was still waited for.
function HandSync.receive(sync: Sync, payload: Types.HandStatePayload): string?
	local refused: string? = nil
	sync.cards, sync.character = payload.cards, payload.character
	local answers = payload.answers or math.huge
	while sync.waiting[1] and sync.waiting[1].request <= answers do
		local play = table.remove(sync.waiting, 1)
		if play and payload.refused and play.request == answers then
			refused = play.cardId
		end
	end
	return refused
end

-- Stops waiting for a play. False when it was answered already.
function HandSync.giveUp(sync: Sync, request: number): boolean
	for i, play in sync.waiting do
		if play.request == request then
			table.remove(sync.waiting, i)
			return true
		end
	end
	return false
end

-- The deck cards and the character card to show. Takes the character card first, as the server does (HandRules.play).
function HandSync.shown(sync: Sync): ({ string }, string?)
	local cards, character = table.clone(sync.cards), sync.character
	for _, play in sync.waiting do
		if character == play.cardId then
			character = nil
		else
			local index = table.find(cards, play.cardId)
			if index then
				table.remove(cards, index)
			end
		end
	end
	return cards, character
end

return HandSync
