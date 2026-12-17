--!strict
-- The round-end log line (#136), pure. RoundService prints one per round so a playtest's server console (F9, server
-- log) shows why each round ended: how long it ran, who was left, whether the timer ran out, and every knockout in
-- order with its cause.
-- Causes: "weapon" (died to combat), "storm", "killFloor", "noCharacter" (a spawn failed, or the body went away
-- without dying), "left" (left the match while standing, by quitting or pressing MENU, and nobody took the slot).
-- Spec: tests/unit/server/Rounds/RoundReport.spec.luau

local RoundReport = {}

export type Cause = "weapon" | "storm" | "killFloor" | "noCharacter" | "left"
export type Knockout = { id: number, cause: Cause }

-- The cause to log: a storm or kill-floor mark (set just before the health drops) wins, because the round loop
-- can see the death in the same step before Died fires; then the cause the caller saw; else a weapon death.
function RoundReport.cause(mark: Cause?, given: Cause?): Cause
	return mark or given or "weapon"
end

function RoundReport.line(
	round: number,
	seconds: number,
	alive: number,
	timedOut: boolean,
	knockouts: { Knockout }
): string
	local parts = table.create(#knockouts)
	for i, k in knockouts do
		parts[i] = `{k.id}({k.cause})`
	end
	local list = if #parts > 0 then table.concat(parts, ", ") else "none"
	return string.format(
		"[Rounds] round %d ended after %.1fs: alive=%d, timedOut=%s, knockouts: %s",
		round,
		seconds,
		alive,
		tostring(timedOut),
		list
	)
end

return RoundReport
