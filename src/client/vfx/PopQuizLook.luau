--!strict
-- Pop Quiz's popcorn at each moment (#451): where every piece is and how big. Pure.
-- Everything is seen from the loser's feet, +Z toward whoever watches, `t` in seconds since the knockout.
-- Spec: tests/unit/client/vfx/PopQuizLook.spec.luau

local PopQuizLook = {}

PopQuizLook.BODY = 0.06 -- the body flashes until then, and is gone from then on
PopQuizLook.POP = 0.17 -- until then the first piece is ONE giant kernel in the body's place; then it bursts
PopQuizLook.LIFE = 0.6
PopQuizLook.CALM = 0.7 -- how long the popcorn stands there under Reduced Motion
PopQuizLook.CLEAREST = 0.35 -- the moment it stands still at then
PopQuizLook.BIG, PopQuizLook.SMALL = 10, 8
PopQuizLook.FLOOR = 0.45 -- a kernel's middle never goes lower

local STAR = 0.21 -- seconds
local GIANT, GIANT_AT = 4.2, Vector3.new(0, 3.1, 0) -- studs: no bigger than the body it hides
local SHRUNK = 0.06 -- seconds the giant takes to be one kernel among the others
local GROW, SHRINK = 0.09, 0.09
local DRAG, FALL = 2.6, 19
local GOLDEN = math.rad(137.5) -- from one piece to the next, so any first few of them are spread all round

export type Mesh = "KernelA" | "KernelB" | "KernelC" | "Crumb"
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
			mesh = if small then "Crumb" elseif i % 2 == 0 then "KernelA" else "KernelC",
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

local function giant(t: number): (CFrame, number)
	local k = (t - PopQuizLook.BODY) / (PopQuizLook.POP - PopQuizLook.BODY)
	local swell = 0.86 + 0.24 * math.sin(math.pi * 0.8 * math.min(k * 1.25, 1))
	return CFrame.new(GIANT_AT) * CFrame.fromOrientation(-0.04, 0.08, 0.14 - 0.25 * k),
		if k < 0 then 0 else GIANT * swell
end

function PopQuizLook.piece(i: number, now: number): (CFrame, number)
	local t = now - PopQuizLook.POP
	if t < 0 then
		if i == 1 then
			return giant(now)
		end
		t = 0
	end
	local piece = PopQuizLook.Pieces[i]
	local at = piece.from + piece.speed * ((1 - math.exp(-DRAG * t)) / DRAG) - Vector3.yAxis * (FALL * t * t)
	local turn = piece.turn + piece.spin * t
	local grown = math.min(t / GROW, 1) + 0.28 * math.sin(math.pi * math.min(t / 0.16, 1))
	local left = math.clamp((PopQuizLook.LIFE - now) / SHRINK, 0, 1)
	if i == 1 then
		local pose, size = giant(PopQuizLook.POP)
		local small = math.min(t / SHRUNK, 1)
		at = pose.Position:Lerp(at, small)
		grown = (size + (piece.size - size) * small) / piece.size
	end
	return CFrame.new(at.X, math.max(at.Y, PopQuizLook.FLOOR), at.Z) * CFrame.fromOrientation(turn.X, turn.Y, turn.Z),
		piece.size * grown * left
end

-- How far the burst behind the body reaches, in studs; nil once it is over.
function PopQuizLook.star(t: number): number?
	if t >= STAR then
		return nil
	end
	return 2.1 + 1.6 * math.min(t / 0.1, 1)
end

return table.freeze(PopQuizLook)
