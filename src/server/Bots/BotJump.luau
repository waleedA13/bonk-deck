--!strict
-- When and where a bot jumps in a fight (#430). Not written yet: the spec comes first.
-- Spec: tests/unit/server/Bots/BotJump.spec.luau
local BotTarget = require(script.Parent.BotTarget)

export type Walk = {
	position: Vector3,
	node: Vector3,
	walkSpeed: number,
	jumpHeight: number,
	gravity: number,
	centre: Vector3?,
	radius: number?,
}
export type Jump = { from: Vector3, landing: Vector3, height: number, seconds: number }

local BotJump = {}

function BotJump.wants(_target: BotTarget.Target?, _hiding: boolean): boolean
	return false
end

function BotJump.plan(_walk: Walk): Jump?
	return nil
end

function BotJump.hasRoom(_jump: Jump, _body: Instance): boolean
	return false
end

return table.freeze(BotJump)
