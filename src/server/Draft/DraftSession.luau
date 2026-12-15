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

-- Deals once per player per draft: a second deal for the same id changes nothing (its offers already went out, and
-- picks already made stay counted) and returns false.
function DraftSession.deal(session: Session, id: number, offers: { string }, picks: number): boolean
	if session.seats[id] then
		return false
	end
	session.seats[id] = { offers = table.freeze(table.clone(offers)), picks = picks, taken = {}, used = 0 }
	return true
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
	if not session.open or not (now <= session.endsAt) then -- written so a NaN time fails closed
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
-- order), then unpicked Curses. A card whose `isCurse` throws is skipped, so one bad card can't stop the close.
-- Returns the card ids it picked.
function DraftSession.autoPick(session: Session, id: number, isCurse: (cardId: string) -> boolean): { string }
	local seat = session.seats[id]
	local picked: { string } = {}
	if seat == nil then
		return picked
	end
	for _, curses in { false, true } do
		for slot, cardId in seat.offers do
			if seat.used < seat.picks and not seat.taken[slot] then
				local ok, curse = pcall(isCurse, cardId)
				if ok and curse == curses then
					take(seat, slot)
					table.insert(picked, cardId)
				end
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

-- The card id from a PickCard payload, or nil unless it is exactly { cardId = <valid UTF-8 string of at most 64
-- bytes> } with no metatable. Never throws: a client can send anything. Reads raw (`next`), so no metamethod runs.
function DraftSession.parsePick(payload: unknown): string?
	if typeof(payload) ~= "table" or getmetatable(payload :: any) ~= nil then
		return nil
	end
	local key, cardId = next(payload :: any)
	if key ~= "cardId" or next(payload :: any, key) ~= nil then
		return nil
	end
	if typeof(cardId) ~= "string" or #cardId > MAX_CARD_ID_LENGTH or utf8.len(cardId) == nil then
		return nil
	end
	return cardId
end

return table.freeze(DraftSession)
