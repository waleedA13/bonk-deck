--!strict
-- Spawn choice (#136), pure. An Intermission respawn goes to the pad with the most room: the one whose nearest
-- body is farthest away, measured on the floor plane. A random pick used to stack bodies on one pad (three bots on
-- one, a bot on a player's head), and stacked bodies push each other up and off the pad.
-- Ties (within TIE studs) are broken at random, so an empty hall still spreads spawns over every pad.
-- Round starts don't use this: they deal every participant their own pad (RoundService.startRound).
-- deathCounts: which body's death knocks a participant out (#136: not last round's while the new one loads).
-- Spec: tests/unit/server/Rounds/SpawnRules.spec.luau

local SpawnRules = {}

SpawnRules.TIE = 0.5 -- studs

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

-- The index in `pads` with the most room from `bodies`, or nil with no pads.
function SpawnRules.roomiest(pads: { Vector3 }, bodies: { Vector3 }, rng: Random): number?
	local rooms: { number } = {}
	local most = -math.huge
	for i, pad in pads do
		local room = math.huge
		for _, body in bodies do
			room = math.min(room, (flat(body) - flat(pad)).Magnitude)
		end
		rooms[i] = room
		most = math.max(most, room)
	end
	local best: { number } = {}
	for i, room in rooms do
		if room >= most - SpawnRules.TIE then
			table.insert(best, i)
		end
	end
	if #best == 0 then
		return nil
	end
	return best[rng:NextInteger(1, #best)]
end

-- Whether `body`'s death knocks its participant out: only the body they play in (`current`) counts, and not while
-- their next body is loading. At a round start a player's LoadCharacterAsync yields while last round's body is
-- still theirs; that body dying then must not take them out of the round they are about to spawn into.
function SpawnRules.deathCounts(current: Model?, body: Model, respawning: boolean): boolean
	return current == body and not respawning
end

return SpawnRules
