--!strict
-- One draft's state (#16): each player's stored offers and picks, the pick check and the auto-pick. Pure: the caller
-- owns the session and passes the time. A pick is valid only if the card is in that player's own stored offers, the
-- draft is open and before its end, and they have picks left (`Cards.has` is not enough).
-- Spec: tests/unit/server/Draft/DraftSession.spec.luau

export type Reject = "NoDraft" | "Closed" | "NotOffered" | "AlreadyPicked" | "NoPicksLeft"

export type Seat = {
	offers: { string }, -- frozen, in the order dealt
	picks: number,
	taken: { [number]: boolean }, -- by offer slot
	used: number,
}

export type Session = { endsAt: number, open: boolean, seats: { [number]: Seat } }

local MAX_CARD_ID_LENGTH = 64

local DraftSession = {}

function DraftSession.new(endsAt: number): Session
	return { endsAt = endsAt, open = true, seats = {} }
end

function DraftSession.deal(session: Session, id: number, offers: { string }, picks: number)
	session.seats[id] = { offers = table.freeze(table.clone(offers)), picks = picks, taken = {}, used = 0 }
end

local function take(seat: Seat, slot: number)
	seat.taken[slot] = true
	seat.used += 1
end

-- Checks and records one pick with no yield between the two, so two requests can't both pass.
function DraftSession.pick(session: Session?, id: number, cardId: string, now: number): (boolean, Reject?)
	local seat = session and session.seats[id]
	if session == nil or seat == nil then
		return false, "NoDraft"
	end
	if not session.open or now > session.endsAt then
		return false, "Closed"
	end
	-- Walk the player's own offers; never index a table with the client's string.
	local slot = table.find(seat.offers, cardId)
	if slot == nil then
		return false, "NotOffered"
	end
	if seat.taken[slot] then
		return false, "AlreadyPicked"
	end
	if seat.used >= seat.picks then
		return false, "NoPicksLeft"
	end
	take(seat, slot)
	return true, nil
end

-- Fills the player's unused picks, even after close: unpicked Upgrades in offer order (offers are already in random
-- order), then unpicked Curses. Returns the card ids it picked.
function DraftSession.autoPick(session: Session, id: number, isCurse: (cardId: string) -> boolean): { string }
	local seat = session.seats[id]
	local picked: { string } = {}
	if seat == nil then
		return picked
	end
	for _, curses in { false, true } do
		for slot, cardId in seat.offers do
			if seat.used < seat.picks and not seat.taken[slot] and isCurse(cardId) == curses then
				take(seat, slot)
				table.insert(picked, cardId)
			end
		end
	end
	return picked
end

function DraftSession.close(session: Session)
	session.open = false
end

-- Forgets a player who left mid-draft.
function DraftSession.drop(session: Session, id: number)
	session.seats[id] = nil
end

-- The player's offers (frozen), or nil without a seat.
function DraftSession.offersOf(session: Session, id: number): { string }?
	local seat = session.seats[id]
	return seat and seat.offers
end

-- The card id from a PickCard payload, or nil unless it is exactly { cardId = <string of at most 64 characters> }.
-- Never throws: a client can send anything.
function DraftSession.parsePick(payload: unknown): string?
	if typeof(payload) ~= "table" then
		return nil
	end
	local keys = 0
	for key in payload :: any do
		keys += 1
		if keys > 1 or key ~= "cardId" then
			return nil
		end
	end
	local cardId = (payload :: any).cardId
	if typeof(cardId) ~= "string" or #cardId > MAX_CARD_ID_LENGTH then
		return nil
	end
	return cardId
end

return table.freeze(DraftSession)
