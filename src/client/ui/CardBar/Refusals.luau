--!strict
-- Why a card can't be played right now, and the short line the card bar says about it (#109). `blocked` is the
-- bar's own check, so nothing is sent between rounds or while you are out; the server still judges every play.
-- Pure: no services, no instances. The reasons are HandService.Reject's names.
-- Spec: tests/unit/client/ui/CardBar/Refusals.spec.luau

local Refusals = {}

function Refusals.blocked(_phase: string?, _inRound: boolean): string?
	return nil
end

function Refusals.text(_reason: string?): string
	return ""
end

return Refusals
