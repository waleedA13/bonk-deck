--!strict
-- Whether a part is an unseen barrier: an invisible wall a map puts in open air to hold players in, like the ones above
-- the Backyard's fence and the Kitchen's guard. Shots stop at it, but there is nothing to draw a mark on.
-- Maps name them Barrier_... (HANDOFF 6). Invisible alone doesn't tell: the cafeteria's shell walls and the dressed
-- cover are invisible boxes with a visible model over them.
-- Spec: tests/unit/shared/Weapons/UnseenBarrier.spec.luau

local UnseenBarrier = {}

function UnseenBarrier.is(part: Instance): boolean
	return part:IsA("BasePart") and part.Transparency >= 1 and string.match(part.Name, "^Barrier_") ~= nil
end

return table.freeze(UnseenBarrier)
