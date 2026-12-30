--!strict
-- A bot's jump in a fight (#430): whether it wants one, where it comes down, and whether there is room for it. It jumps
-- on the straight way to its next node, so it stays on lines the map checked (BotNav). BotService says when.
-- Spec: tests/unit/server/Bots/BotJump.spec.luau
local BotNav = require(script.Parent.BotNav)
local BotTarget = require(script.Parent.BotTarget)

-- The space a jump needs round the root, in studs: as wide as the corridor of a checked link (BotLinkCheck), from
-- knee height (it steps over what is lower) to over its head.
local WIDTH = 2.4
local BELOW = 1.5
local ABOVE = 2.5

export type Walk = {
	position: Vector3, -- its root
	node: Vector3, -- the node it is walking to
	velocity: Vector3, -- its root's
	walkSpeed: number,
	jumpHeight: number,
	gravity: number,
	centre: Vector3?, -- the storm circle; nil: no storm
	radius: number?,
}
export type Jump = { from: Vector3, landing: Vector3, height: number, seconds: number }

local BotJump = {}

-- In a fight, unless it is heading for cover or sitting in it. Never against a player in their first match (#332).
function BotJump.wants(target: BotTarget.Target?, hiding: boolean, _everyone: { BotTarget.Target }): boolean
	return target ~= nil and not target.firstMatch and not hiding
end

-- The jump from here, or nil: it has to come down before the node (the route may turn there) and inside the storm.
function BotJump.plan(walk: Walk): Jump?
	local path = Vector3.new(walk.node.X - walk.position.X, 0, walk.node.Z - walk.position.Z)
	local seconds = 2 * math.sqrt(2 * walk.jumpHeight / walk.gravity) -- up, and down to the same height
	local carry = walk.walkSpeed * seconds
	if not (carry > 0 and carry <= path.Magnitude) then
		return nil
	end
	local landing = walk.position + path.Unit * carry
	if not BotNav.insideStorm(landing, walk.centre, walk.radius) then
		return nil
	end
	return { from = walk.position, landing = landing, height = walk.jumpHeight, seconds = seconds }
end

-- Nothing to bump into on the whole way, other fighters included. `body` is the bot's own.
function BotJump.hasRoom(jump: Jump, body: Instance): boolean
	local path = jump.landing - jump.from
	local top = ABOVE + jump.height
	local middle = jump.from + path / 2 + Vector3.yAxis * (top - BELOW) / 2
	local size = Vector3.new(WIDTH, BELOW + top, path.Magnitude + WIDTH)
	local params = OverlapParams.new()
	params.FilterDescendantsInstances = { body }
	params.RespectCanCollide = true
	params.MaxParts = 1
	return #workspace:GetPartBoundsInBox(CFrame.lookAt(middle, middle + path), size, params) == 0
end

return table.freeze(BotJump)
