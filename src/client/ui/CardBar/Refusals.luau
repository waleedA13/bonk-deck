--!strict
-- Why a card can't be played right now, and the short line the card bar says about it (#109). `blocked` is the
-- bar's own check, so nothing is sent between rounds or while you are out; the server still judges every play.
-- Pure: no services, no instances. The reasons are HandService.Reject's names.
-- Spec: tests/unit/client/ui/CardBar/Refusals.spec.luau

local Refusals = {}

local TEXT: { [string]: string } = {
	NotInRound = "Wait for the next round",
	NotAlive = "You're out this round",
	NeedsTarget = "Needs a target",
	WeaponHeld = "You already hold this weapon",
	AddsNothing = "Adds nothing right now",
	NotHeld = "That card is gone",
}

-- `phase`: workspace's RoundPhase. `inRound`: the player's own InRound.
function Refusals.blocked(phase: string?, inRound: boolean, _alive: boolean): string?
	if phase ~= "Round" then
		return "NotInRound"
	end
	return if inRound then nil else "NotAlive"
end

function Refusals.text(reason: string?): string
	return TEXT[reason or ""] or "Didn't work, try again"
end

return Refusals
