--!strict
-- The curse handler (#5): what Curse cards do to the Leader. #16 keeps one list per Leader and calls Curse.apply when
-- a curse lands. Combat reads a cursed stat with Curse.value (read-only, call it as often as you like) and calls
-- Curse.spend once per real use (each reload when it starts, for ReloadTime; HANDOFF §7). Clients draw Curse.marks.
-- A curse runs for `seconds`, or for its `uses`, and never past `roundEndsAt` (one round at most).
-- The same Curse card again refreshes its timer and uses; its strength stays one copy (person's decision).
-- Different curses on one stat combine like the stat stack: (value + sum(add)) * product(mul).
-- Pure apart from the list it is given: no services, no clock of its own. Spec: tests/unit/server/Cards/Curse.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CardTypes = require(ReplicatedStorage.Shared.Cards.CardTypes)
local ModifierStack = require(script.Parent.ModifierStack)

export type ActiveCurse = {
	cardId: string,
	effectIndex: number,
	effect: CardTypes.CurseEffect,
	endsAt: number, -- server time: the earlier of its own end and the round's end
	usesLeft: number?, -- set for `uses` curses
}

local Curse = {}

function Curse.isActive(curse: ActiveCurse, now: number): boolean
	return now < curse.endsAt and (curse.usesLeft == nil or curse.usesLeft > 0) -- false for a NaN `now`
end

-- Puts every effect of `card` on the Leader's `curses` list, or refreshes it if that card is already there.
function Curse.apply(curses: { ActiveCurse }, card: CardTypes.Card, now: number, roundEndsAt: number)
	assert(card.type == "Curse", `{card.id} is not a Curse card`)
	assert(roundEndsAt == roundEndsAt and roundEndsAt < math.huge, "roundEndsAt must be a finite server time")
	for index, effect in card.effects do
		assert(effect.kind == "curse", `{card.id}: a Curse card only has curse effects`)
		local curseEffect = effect :: CardTypes.CurseEffect
		local endsAt = if curseEffect.seconds then math.min(now + curseEffect.seconds, roundEndsAt) else roundEndsAt
		local existing: ActiveCurse? = nil
		for _, curse in curses do
			if curse.cardId == card.id and curse.effectIndex == index then
				existing = curse
				break
			end
		end
		if existing then
			existing.endsAt = endsAt
			existing.usesLeft = curseEffect.uses
		else
			table.insert(curses, {
				cardId = card.id,
				effectIndex = index,
				effect = curseEffect,
				endsAt = endsAt,
				usesLeft = curseEffect.uses,
			})
		end
	end
end

-- `value` of `stat` with every running curse on it. Read-only: spends nothing.
function Curse.value(curses: { ActiveCurse }, stat: CardTypes.StatName, value: number, now: number): number
	local modifiers: { ModifierStack.Modifier } = {}
	for _, curse in curses do
		if curse.effect.stat == stat and Curse.isActive(curse, now) then
			table.insert(modifiers, { add = curse.effect.add, mul = curse.effect.mul, copy = 1 })
		end
	end
	return ModifierStack.resolve(value, modifiers)
end

-- One real use of `stat` happened (a reload starting, HANDOFF §7): spends one use of each running `uses` curse on it.
function Curse.spend(curses: { ActiveCurse }, stat: CardTypes.StatName, now: number)
	for _, curse in curses do
		local usesLeft = curse.usesLeft
		if usesLeft and curse.effect.stat == stat and Curse.isActive(curse, now) then
			curse.usesLeft = usesLeft - 1
		end
	end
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
