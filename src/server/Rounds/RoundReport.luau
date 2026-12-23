--!strict
-- The round-end log line (#136), pure. RoundService prints one per round so a playtest's server console (F9, server
-- log) shows why each round ended: how long it ran, who was left, whether the timer ran out, and every knockout in
-- order with its cause.
-- Causes: "weapon" (a combat knockout, marked from CombatService.onKnockout), "launcher" (a food launcher's
-- knockout, #84, marked the same way), "gnome" (the gnome turret's, #101), "storm", "killFloor", "noCharacter"
-- (a spawn failed, or the body went away without dying), "left" (left the match while standing in the round with no
-- bot taking the slot (quit the game or MENU), or a bot removed mid-round), "other" (any death
-- nothing marked: Reset Character, a fall below FallenPartsDestroyHeight with no KillFloor, or a new damage source).
-- Ids are the original participant ids: a leaver's id is kept after a bot takes the slot (handOver).
-- Spec: tests/unit/server/Rounds/RoundReport.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local RoundReport = {}

export type Cause = "weapon" | "launcher" | "gnome" | "storm" | "killFloor" | "noCharacter" | "left" | "other"
export type Knockout = { id: number, cause: Cause }

-- The cause to log: a mark (weapon from onKnockout, storm or kill floor set just before the health drops) wins,
-- because the round loop can see the death in the same step before Died fires; then the cause the caller saw;
-- else "other", so an unexplained death is never counted as a weapon knockout.
function RoundReport.cause(mark: Cause?, given: Cause?): Cause
	return mark or given or "other"
end

-- The cause for a combat knockout with `weaponId` (from CombatService.onKnockout): "launcher" for a food launcher
-- (#84), "gnome" for the gnome turret (#101), "weapon" for anything else.
function RoundReport.combatCause(weaponId: string?): Cause
	return if weaponId == Config.FoodLauncher.WeaponId
		then "launcher"
		elseif weaponId == Config.GnomeTurret.WeaponId then "gnome"
		else "weapon"
end

-- A combat knockout reported after its Died was already handled (signals firing immediately, not deferred): turns
-- this round's "other" entry for `victim` into `cause` ("weapon" by default). Returns false when there is none, so
-- the caller marks the cause for the Died still to come.
function RoundReport.markWeapon(knockouts: { Knockout }, victim: number, cause: Cause?): boolean
	for _, k in knockouts do
		if k.id == victim and k.cause == "other" then
			k.cause = cause or "weapon"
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

-- The warning for a round that starts with `pads` spawn pads, or nil when there are any. A plain `rojo build` place
-- has no map: with no pads everyone starts on one spot, and with no floor they fall out of the round (#136).
function RoundReport.noPads(round: number, pads: number): string?
	if pads > 0 then
		return nil
	end
	return `[Rounds] round {round} started with no Spawn pads: this place most likely has no map, so everyone falls and the fight ends in about 3 s. Playtest in a build that has the map (docs/CI.md).`
end

return RoundReport
