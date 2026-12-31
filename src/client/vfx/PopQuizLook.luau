--!strict
-- Pop Quiz's popcorn at each moment (#451): where every piece is and how big. Pure.
-- Everything is seen from the loser's feet, +Z toward whoever watches, `t` in seconds since the knockout.
-- Spec: tests/unit/client/vfx/PopQuizLook.spec.luau

local PopQuizLook = {}

PopQuizLook.BODY = 0.06 -- the body flashes until then, and is gone from then on
PopQuizLook.LIFE = 0.56
PopQuizLook.CALM = 0.7 -- how long the popcorn stands there under Reduced Motion
PopQuizLook.CLEAREST = 0.18 -- the moment it stands still at then
PopQuizLook.BIG, PopQuizLook.SMALL = 10, 8
PopQuizLook.FLOOR = 0.45 -- a kernel's middle never goes lower

local STAR = 0.16 -- seconds
local GROW, SHRINK = 0.09, 0.09
local DRAG, FALL = 2.6, 19
local GOLDEN = math.rad(137.5) -- from one piece to the next, so any first few of them are spread all round

export type Mesh = "KernelA" | "KernelB" | "KernelC"
type Piece = { mesh: Mesh, size: number, from: Vector3, speed: Vector3, turn: Vector3, spin: Vector3 }

local function pieces(): { Piece }
	local rng = Random.new(11) -- the same burst every time
	local function three(): Vector3
		return Vector3.new(rng:NextNumber(), rng:NextNumber(), rng:NextNumber())
	end
	-- The first one smiles, in front of the others
	local list: { Piece } = {
		{
			mesh = "KernelB",
			size = 1.85,
			from = Vector3.new(0.2, 3.7, 1.2),
			speed = Vector3.new(0.5, 18, 1.2),
			turn = Vector3.new(-0.05, 0.1, 0.35),
			spin = Vector3.new(0, 0, -1.1),
		},
	}
	for i = 2, PopQuizLook.BIG + PopQuizLook.SMALL do
		local small = i > PopQuizLook.BIG
		local way = i * GOLDEN
		local out = rng:NextNumber(7, 13) * (if small then 1.35 else 1)
		local near = math.cos(way)
		table.insert(list, {
			mesh = if i % 2 == 0 then "KernelA" else "KernelC",
			size = if small then 0.42 else rng:NextNumber(1.55, 1.9),
			from = Vector3.new(0.7 * math.sin(way), 1.2 + 3.6 * (i * 0.618 % 1), 0.5 * near),
			-- hardly toward whoever watches: a kernel in the eyes hides the next enemy
			speed = Vector3.new(
				math.sin(way) * out,
				rng:NextNumber(11, 26),
				near * out * (if near > 0 then 0.25 else 0.7)
			),
			turn = three() * 6,
			spin = (three() - Vector3.one / 2) * 22,
		})
	end
	return table.freeze(list) :: any
end
PopQuizLook.Pieces = pieces()

function PopQuizLook.piece(i: number, t: number): (CFrame, number)
	local piece = PopQuizLook.Pieces[i]
	local at = piece.from + piece.speed * ((1 - math.exp(-DRAG * t)) / DRAG) - Vector3.yAxis * (FALL * t * t)
	local turn = piece.turn + piece.spin * t
	local grown = math.min(t / GROW, 1) + 0.28 * math.sin(math.pi * math.min(t / 0.16, 1))
	local left = math.clamp((PopQuizLook.LIFE - t) / SHRINK, 0, 1)
	return CFrame.new(at.X, math.max(at.Y, PopQuizLook.FLOOR), at.Z) * CFrame.fromOrientation(turn.X, turn.Y, turn.Z),
		piece.size * grown * left
end

-- How far the burst behind the body reaches, in studs; nil once it is over.
function PopQuizLook.star(t: number): number?
	if t >= STAR then
		return nil
	end
	return if t < 0.08 then 1.7 + 1.45 * math.min((t + 0.04) / 0.1, 1) else 2.86
end

return table.freeze(PopQuizLook)
