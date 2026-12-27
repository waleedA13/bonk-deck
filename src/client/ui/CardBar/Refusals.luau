--!strict
-- Why a card can't be played right now, and the short line the card bar says about it (#109). `blocked` is the
-- bar's own check, so nothing is sent between rounds or while you are out; the server still judges every play.
-- Pure: no services, no instances. The reasons are HandService.Reject's names.
-- Spec: tests/unit/client/ui/CardBar/Refusals.spec.luau

local Refusals = {}

local TEXT: { [string]: string } = {
	NotInRound = "Wait for the next round",
	NotAlive = "You're out this round",
	NotSpawned = "Wait until you spawn", -- the bar's own: the server says NotAlive for this too
	NeedsTarget = "Needs a target",
	WeaponHeld = "You have this weapon",
	AddsNothing = "Adds nothing right now",
	NotHeld = "That card is gone",
	-- a Curse you threw (#106)
	BadTarget = "Pick another player",
	TargetDown = "They're out right now",
	Immune = "They're immune this round",
	TooFar = "Too far away",
	NoSight = "Something's in the way", -- a wall or another player
}

-- `phase`: workspace's RoundPhase. `inRound`: the player's own InRound, true a moment before their body is there.
-- `alive`: a body with health left.
function Refusals.blocked(phase: string?, inRound: boolean, alive: boolean): string?
	if phase ~= "Round" then
		return "NotInRound"
	end
	if not inRound then
		return "NotAlive"
	end
	return if alive then nil else "NotSpawned"
end

function Refusals.text(reason: string?): string
	return TEXT[reason or ""] or "Didn't work, try again"
end

return Refusals
