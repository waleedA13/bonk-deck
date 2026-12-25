--!strict
-- How often a dodge meets a shot (#205). Signatures only: the spec comes first.
-- Spec: tests/unit/server/Combat/DodgeCount.spec.luau

local ProjectileSim = require(script.Parent.ProjectileSim)

local DodgeCount = {}

function DodgeCount.shot(
	_shot: ProjectileSim.Shot,
	_raycast: ProjectileSim.Raycast,
	_targets: { ProjectileSim.Target }
)
end

function DodgeCount.dodge(_id: number, _t: number, _ping: number) end

function DodgeCount.met(_id: number, _at: number) end

function DodgeCount.line(): string
	return ""
end

function DodgeCount.reset() end

return table.freeze(DodgeCount)
