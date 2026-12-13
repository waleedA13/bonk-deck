--!strict
-- The stat modifier stack (#5): stat = (base + sum(add)) * product(mul), never below 0.
-- Soft cap (GDD): the 1st and 2nd copy of a card count in full, every copy after that counts half. Half value means
-- half the change: +25 becomes +12.5, x1.2 becomes x1.1, x0.9 becomes x0.95.
-- Pure: no services, no state. Spec: tests/unit/server/Cards/ModifierStack.spec.luau

export type Modifier = {
	add: number?,
	mul: number?,
	copy: number, -- which copy of its card this is (1 for the first)
}

local FULL_COPIES = 2
local LATER_COPY_WEIGHT = 0.5

local ModifierStack = {}

-- How much a card's numbers count for its nth copy.
function ModifierStack.copyWeight(copy: number): number
	return if copy <= FULL_COPIES then 1 else LATER_COPY_WEIGHT
end

function ModifierStack.resolve(base: number, modifiers: { Modifier }): number
	local added = 0
	local multiplier = 1
	for _, modifier in modifiers do
		local weight = ModifierStack.copyWeight(modifier.copy)
		if modifier.add then
			added += modifier.add * weight
		end
		if modifier.mul then
			multiplier *= 1 + (modifier.mul - 1) * weight
		end
	end
	return math.max(0, (base + added) * multiplier)
end

return table.freeze(ModifierStack)
