--!strict
-- The map vote's tally (#128), pure. The choices come from MapRotation.offer, the rotation's pick first. One live
-- vote per voter (a new one replaces the old), only an offered map id counts, nothing counts after the close. Most
-- votes wins; a tie or no votes keeps the first choice, the rotation's pick.
-- Spec: tests/unit/server/Maps/MapVote.spec.luau
local MapVote = {}

export type State = {
	choices: { string },
	votes: { [number]: string }, -- voter (UserId) -> map id
	open: boolean,
}

function MapVote.new(choices: { string }): State
	return { choices = table.clone(choices), votes = {}, open = true }
end

function MapVote.choices(state: State): { string }
	return table.clone(state.choices)
end

function MapVote.isOpen(state: State): boolean
	return state.open
end

-- Counts `choice` as `voter`'s vote. Returns true only when the tally changed: false for a closed vote, anything
-- that isn't an offered map id (never compared as anything but a string), or the voter's current vote again.
function MapVote.cast(state: State, voter: number, choice: unknown): boolean
	if not state.open or type(choice) ~= "string" or table.find(state.choices, choice) == nil then
		return false
	end
	if state.votes[voter] == choice then
		return false
	end
	state.votes[voter] = choice
	return true
end

-- A voter left: their vote stops counting. Returns true if they had one.
function MapVote.withdraw(state: State, voter: number): boolean
	if state.votes[voter] == nil then
		return false
	end
	state.votes[voter] = nil
	return true
end

function MapVote.close(state: State)
	state.open = false
end

-- Votes per choice, in the order of `choices`.
function MapVote.counts(state: State): { number }
	local counts = table.create(#state.choices, 0)
	for _, choice in state.votes do
		local i = table.find(state.choices, choice)
		if i then
			counts[i] += 1
		end
	end
	return counts
end

-- The map that plays: the only choice with the most votes, else the rotation's pick.
function MapVote.winner(state: State): string
	local counts = MapVote.counts(state)
	local best, bestCount, tied = 1, counts[1] or 0, false
	for i = 2, #counts do
		if counts[i] > bestCount then
			best, bestCount, tied = i, counts[i], false
		elseif counts[i] == bestCount then
			tied = true
		end
	end
	return if tied or bestCount == 0 then state.choices[1] else state.choices[best]
end

return table.freeze(MapVote)
