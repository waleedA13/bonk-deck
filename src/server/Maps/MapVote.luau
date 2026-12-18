--!strict
-- The vote for the next map (#128), pure. Two maps are on offer; each voter has one live vote (a new one replaces
-- it), only for an offered map and only before `endsAt` and the close. Most votes wins; a tie or no votes plays the
-- rotation's pick (`fallback`). MapVoteService runs it; MapService loads the winner.
-- Spec: tests/unit/server/Maps/MapVote.spec.luau
local MapVote = {}

export type Reject = "Closed" | "NotOffered"

export type State = {
	choices: { string },
	fallback: string,
	endsAt: number,
	open: boolean,
	votes: { [number]: string }, -- by voter (UserId)
}

local MAX_ID_LENGTH = 64

function MapVote.new(choices: { string }, fallback: string, endsAt: number): State
	return { choices = table.clone(choices), fallback = fallback, endsAt = endsAt, open = true, votes = {} }
end

-- The map id from a MapVote payload: exactly `{ mapId = <string> }`, at most 64 bytes of valid UTF-8. nil: refuse.
function MapVote.parse(payload: unknown): string?
	if typeof(payload) ~= "table" or getmetatable(payload :: any) ~= nil then
		return nil
	end
	local key, mapId = next(payload :: any)
	if key ~= "mapId" or next(payload :: any, key) ~= nil then
		return nil
	end
	if typeof(mapId) ~= "string" or #mapId > MAX_ID_LENGTH or utf8.len(mapId) == nil then
		return nil
	end
	return mapId
end

-- Takes `voter`'s vote for `mapId` at `now`. Returns ok, the reason when refused, and whether the tally changed
-- (the same vote again changes nothing).
function MapVote.cast(state: State, voter: number, mapId: string, now: number): (boolean, Reject?, boolean)
	if not state.open or now >= state.endsAt then
		return false, "Closed", false
	end
	if table.find(state.choices, mapId) == nil then
		return false, "NotOffered", false
	end
	local changed = state.votes[voter] ~= mapId
	state.votes[voter] = mapId
	return true, nil, changed
end

-- Drops `voter`'s vote (they left). True if they had one.
function MapVote.withdraw(state: State, voter: number): boolean
	if state.votes[voter] == nil then
		return false
	end
	state.votes[voter] = nil
	return true
end

-- Votes per choice, in the order of `choices`.
function MapVote.counts(state: State): { number }
	local counts = table.create(#state.choices, 0)
	for _, mapId in state.votes do
		local i = table.find(state.choices, mapId)
		if i then
			counts[i] += 1
		end
	end
	return counts
end

-- Closes the vote. Returns the map to play and whether the votes decided it (false: a tie or no votes, so the
-- rotation's pick).
function MapVote.close(state: State): (string, boolean)
	state.open = false
	local counts = MapVote.counts(state)
	local best, bestCount, tied = nil :: string?, 0, false
	for i, count in counts do
		if count > bestCount then
			best, bestCount, tied = state.choices[i], count, false
		elseif count == bestCount and count > 0 then
			tied = true
		end
	end
	if best == nil or tied then
		return state.fallback, false
	end
	return best, true
end

return table.freeze(MapVote)
