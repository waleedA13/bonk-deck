--!strict
-- Which map the next match plays (#98), pure. A shuffled bag: every map plays once before any repeats, and a new
-- bag never starts with the map that just played, so no map plays twice in a row (with two maps they alternate).
-- The list of maps is read again each time: a map that went away is skipped, a new one joins at the next shuffle.
-- Spec: tests/unit/server/Maps/MapRotation.spec.luau
local MapRotation = {}

export type State = {
	bag: { string }, -- what is left of this shuffle, next first
	last: string?,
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

-- #128: the map vote's choices. The first is the rotation's pick, taken as `next` takes it (it plays on a tie or no
-- votes). The second is the next map in the shuffle, or a random other map when the shuffle is spent, never the map
-- that just played unless only two maps exist. Fewer than two maps: no vote, so one choice or none. Call `settle`
-- with the map that really plays.
function MapRotation.offer(state: State, maps: { string }, rng: Random): { string }
	local before = state.last
	local pick = MapRotation.next(state, maps, rng)
	if pick == nil then
		return {}
	end
	for _, name in state.bag do
		if name ~= before then
			return { pick, name }
		end
	end
	local others: { string } = {}
	local fallback: string? = nil
	for _, name in maps do
		if name ~= pick then
			if name == before then
				fallback = name
			else
				table.insert(others, name)
			end
		end
	end
	if #others == 0 then
		return if fallback then { pick, fallback } else { pick }
	end
	table.sort(others) -- the same choice for the same seed, whatever order the maps were listed in
	return { pick, others[rng:NextInteger(1, #others)] }
end

-- #128: `played` went in instead of `pick`, the rotation's choice from `offer`. The pick that lost goes back to the
-- front of the shuffle, the winner leaves it, and the winner is the map not to repeat.
function MapRotation.settle(state: State, pick: string, played: string)
	if played == pick then
		return
	end
	local i = table.find(state.bag, played)
	if i then
		table.remove(state.bag, i)
	end
	table.insert(state.bag, 1, pick)
	state.last = played
end

return table.freeze(MapRotation)
