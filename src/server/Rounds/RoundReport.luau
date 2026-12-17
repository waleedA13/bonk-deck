--!strict
-- The round-end log line (#136), pure. RoundService prints one per round so a playtest's server console (F9, server
-- log) shows why each round ended: how long it ran, who was left, whether the timer ran out, and every knockout in
-- order with its cause.
-- Causes: "weapon" (a combat knockout, marked from CombatService.onKnockout), "storm", "killFloor", "noCharacter"
-- (a spawn failed, or the body went away without dying), "left" (left the match while standing in the round with no
-- bot taking the slot (quit the game, or MENU once #135 is in), or a bot removed mid-round), "other" (any death
-- nothing marked: Reset Character, a fall below FallenPartsDestroyHeight with no KillFloor, or a new damage source).
-- Ids are the original participant ids: a leaver's id is kept after a bot takes the slot (handOver).
-- Spec: tests/unit/server/Rounds/RoundReport.spec.luau

local RoundReport = {}

export type Cause = "weapon" | "storm" | "killFloor" | "noCharacter" | "left" | "other"
export type Knockout = { id: number, cause: Cause }

-- The cause to log: a mark (weapon from onKnockout, storm or kill floor set just before the health drops) wins,
-- because the round loop can see the death in the same step before Died fires; then the cause the caller saw;
-- else "other", so an unexplained death is never counted as a weapon knockout.
function RoundReport.cause(mark: Cause?, given: Cause?): Cause
	return mark or given or "other"
end

-- A combat knockout reported after its Died was already handled (signals firing immediately, not deferred): turns
-- this round's "other" entry for `victim` into "weapon". Returns false when there is none, so the caller marks the
-- cause for the Died still to come.
function RoundReport.markWeapon(knockouts: { Knockout }, victim: number): boolean
	for _, k in knockouts do
		if k.id == victim and k.cause == "other" then
			k.cause = "weapon"
			return true
		end
	end
	return false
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
