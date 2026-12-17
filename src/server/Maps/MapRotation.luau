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

return table.freeze(MapRotation)
