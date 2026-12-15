--!strict
-- Pure rules for the spectator camera (#19): when it runs, who can be watched, next and previous, and the view
-- through the watched player's eyes. `cycle` and `keep` are ported from ragdoll-meme-party's SpectateRules (our
-- own code). No services, so it has specs. Spec: tests/unit/client/Camera/SpectateRules.spec.luau

local SpectateRules = {}

-- Runs in a round once you are out of it (knocked out, or joined late), stays on the last view through the draft
-- (the draft screen covers it and nobody is in a round then), and hands the camera back when your next round
-- starts (InRound true again), at match end and in the intermission. Never starts with nobody to watch: at a
-- round's end InRound clears for everyone, the winner too, before the next phase arrives.
function SpectateRules.active(phase: any, inRound: boolean, wasActive: boolean, hasTargets: boolean): boolean
	if phase == "Round" then
		return not inRound and (wasActive or hasTargets)
	end
	return phase == "Draft" and wasActive
end

export type Entry = { id: number, inRound: boolean }

-- Everyone else still standing in this round, in a stable order (by id).
function SpectateRules.targets(entries: { Entry }, localId: number): { number }
	local list = {}
	for _, entry in entries do
		if entry.inRound and entry.id ~= localId then
			table.insert(list, entry.id)
		end
	end
	table.sort(list)
	return list
end

-- The option `step` places after `current` (1 next, -1 previous), wrapping at both ends. Starts at the first
-- option when `current` isn't in the list.
function SpectateRules.cycle<T>(options: { T }, current: T?, step: number): T?
	local index = if current ~= nil then table.find(options, current) else nil
	if index == nil then
		return options[1]
	end
	return options[(index - 1 + step) % #options + 1]
end

-- Keeps `current` while it's still an option (still standing), otherwise moves to the first one.
function SpectateRules.keep<T>(options: { T }, current: T?): T?
	if current ~= nil and table.find(options, current) then
		return current
	end
	return options[1]
end

-- The watched player's eyes: at their head, looking level the way their body faces. Only the body's turn
-- replicates (the engine sends no look pitch for another player), so the view is level. A body facing straight
-- up or down (a ragdoll) keeps a level view along -Z rather than a broken one.
function SpectateRules.eye(headPosition: Vector3, facing: Vector3): CFrame
	local flat = Vector3.new(facing.X, 0, facing.Z)
	if flat.Magnitude < 1e-3 then
		flat = Vector3.new(0, 0, -1)
	end
	return CFrame.lookAt(headPosition, headPosition + flat.Unit)
end

-- How far to move toward the goal this frame (frame-rate independent): 0 with no time, never past 1.
function SpectateRules.smoothing(dt: number, rate: number): number
	return math.clamp(1 - math.exp(-rate * dt), 0, 1)
end

return SpectateRules
