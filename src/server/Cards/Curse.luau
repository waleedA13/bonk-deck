--!strict
-- The curse handler (#5): what a Curse card does to the Leader. #16 picks the Leader, calls Curse.start when the
-- curse lands and drops the list at round end (curses last one round at most). Combat asks Curse.modify for a
-- cursed stat (a reload, say) and the client is told which marks to draw (Curse.marks).
-- A curse runs for `seconds` from `now` (server time), or for the next `uses` times its stat is used.
-- Pure: no services, no clock of its own. Spec: tests/unit/server/Cards/Curse.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)

export type ActiveCurse = {
	cardId: string,
	effect: CardTypes.CurseEffect,
	endsAt: number?, -- server time; set for `seconds` curses
	usesLeft: number?, -- set for `uses` curses
}

local Curse = {}

function Curse.start(card: CardTypes.Card, now: number): { ActiveCurse }
	assert(card.type == "Curse", `{card.id} is not a Curse card`)
	local curses = {}
	for _, effect in card.effects do
		assert(effect.kind == "curse", `{card.id}: a Curse card only has curse effects`)
		local curseEffect = effect :: CardTypes.CurseEffect
		table.insert(curses, {
			cardId = card.id,
			effect = curseEffect,
			endsAt = if curseEffect.seconds then now + curseEffect.seconds else nil,
			usesLeft = curseEffect.uses,
		})
	end
	return curses
end

function Curse.isActive(curse: ActiveCurse, now: number): boolean
	if curse.endsAt then
		return now < curse.endsAt -- false for NaN
	end
	return (curse.usesLeft or 0) > 0
end

-- `value` of `stat` after every running curse on it. Spends one use of each `uses` curse it applies.
function Curse.modify(curses: { ActiveCurse }, stat: CardTypes.StatName, value: number, now: number): number
	local result = value
	for _, curse in curses do
		local effect = curse.effect
		if effect.stat ~= stat or not Curse.isActive(curse, now) then
			continue
		end
		result = (result + (effect.add or 0)) * (effect.mul or 1)
		if curse.usesLeft then
			curse.usesLeft -= 1
		end
	end
	return math.max(0, result)
end

-- The marks of every running curse, for clients to draw (one each, in order).
function Curse.marks(curses: { ActiveCurse }, now: number): { CardTypes.CurseMark }
	local marks: { CardTypes.CurseMark } = {}
	for _, curse in curses do
		local mark = curse.effect.mark
		if mark and Curse.isActive(curse, now) and not table.find(marks, mark) then
			table.insert(marks, mark)
		end
	end
	return marks
end

return table.freeze(Curse)
