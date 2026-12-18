--!strict
-- Which map the next match plays (#98), pure. A shuffled bag: every map plays once before any repeats, and a new
-- bag never starts with the map that just played, so no map plays twice in a row (with two maps they alternate).
-- The list of maps is read again each time: a map that went away is skipped, a new one joins at the next shuffle.
-- The map vote (#128) asks `offer` for two choices (the rotation's pick and one other) and tells it the result with
-- `chose`; a tie or no votes plays the rotation's pick.
-- Spec: tests/unit/server/Maps/MapRotation.spec.luau
local MapRotation = {}

export type State = {
	bag: { string }, -- what is left of this shuffle, next first
	last: string?,
}

export type Offer = {
	choices: { string }, -- two map ids, sorted (so the order doesn't show which is the fallback)
	fallback: string, -- the rotation's own pick: plays on a tie or with no votes
}

function MapRotation.new(): State
	return { bag = {}, last = nil }
end

function MapRotation.next(state: State, maps: { string }, rng: Random): string?
	if #maps == 0 then
		return nil
	end
	local present: { [string]: boolean } = {}
	for _, name in maps do
		present[name] = true
	end
	local bag: { string } = {}
	for _, name in state.bag do
		if present[name] then
			table.insert(bag, name)
		end
	end
	if #bag == 0 then
		bag = table.clone(maps)
		table.sort(bag) -- the same shuffle for the same seed, whatever order the maps were listed in
		for i = #bag, 2, -1 do
			local j = rng:NextInteger(1, i)
			bag[i], bag[j] = bag[j], bag[i]
		end
		if #bag > 1 and bag[1] == state.last then
			local j = rng:NextInteger(2, #bag)
			bag[1], bag[j] = bag[j], bag[1]
		end
	end
	local pick = table.remove(bag, 1) :: string
	state.bag = bag
	state.last = pick
	return pick
end

-- Two maps to vote between: the rotation's next pick (taken from the bag as `next` does) and one other map at
-- random, never the map that just played when there are three or more (with two maps it is the only other one).
-- nil with fewer than two maps: there is nothing to vote on.
function MapRotation.offer(state: State, maps: { string }, rng: Random): Offer?
	if #maps < 2 then
		return nil
	end
	local played = state.last
	local fallback = MapRotation.next(state, maps, rng) :: string
	local others: { string } = {}
	for _, name in maps do
		if name ~= fallback and (name ~= played or #maps == 2) then
			table.insert(others, name)
		end
	end
	table.sort(others)
	local choices = { fallback, others[rng:NextInteger(1, #others)] }
	table.sort(choices)
	return { choices = choices, fallback = fallback }
end

-- The vote's result. When it isn't the rotation's pick, the voted map is the one that played (taken out of the bag
-- if it was waiting there) and the skipped pick goes back to the front of the bag, so the rotation offers it next.
function MapRotation.chose(state: State, fallback: string, chosen: string)
	if chosen ~= fallback then
		local i = table.find(state.bag, chosen)
		if i then
			table.remove(state.bag, i)
		end
		table.insert(state.bag, 1, fallback)
	end
	state.last = chosen
end

return table.freeze(MapRotation)
