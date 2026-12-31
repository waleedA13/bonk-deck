--!strict
-- Pop Quiz's popcorn at each moment (#451): where every piece is and how big. Pure.
-- Everything is seen from the loser's feet, +Z toward whoever watches, `t` in seconds since the knockout.
-- Spec: tests/unit/client/vfx/PopQuizLook.spec.luau

local PopQuizLook = {}

PopQuizLook.BODY = 0.06 -- the body flashes until then, and is gone from then on
PopQuizLook.POP = 0.2 -- until then the first piece is ONE giant kernel in the body's place; then it bursts
PopQuizLook.LIFE = 0.6
PopQuizLook.CALM = 0.7 -- how long the popcorn stands there under Reduced Motion
PopQuizLook.CLEAREST = 0.35 -- the moment it stands still at then
PopQuizLook.BIG, PopQuizLook.SMALL = 10, 8
PopQuizLook.FLOOR = 0.45 -- a kernel's middle never goes lower

local STAR = 0.23 -- seconds
local GIANT = 4.2 -- studs: no bigger than the body it hides
local HOLD, SHRUNK = 0.035, 0.06 -- seconds the giant stays until the others show round it, then takes to be one of them
local GROW, SHRINK = 0.09, 0.09
local DRAG, FALL = 2.6, 19
local GOLDEN = math.rad(137.5) -- from one crumb to the next, so any first few of them are spread all round
local MIDDLE = Vector3.new(0, 3.1, 0) -- the kernels fly out from here, all round as whoever watches sees it
local HOP = 0.3 -- how much of its fall a kernel comes up again

export type Mesh = "KernelA" | "KernelB" | "KernelC" | "Crumb"
type Piece = { mesh: Mesh, size: number, from: Vector3, speed: Vector3, turn: Vector3, spin: Vector3 }

local function pieces(): { Piece }
	local rng = Random.new(11) -- the same burst every time
	local function three(): Vector3
		return Vector3.new(rng:NextNumber(), rng:NextNumber(), rng:NextNumber())
	end
	local list: { Piece } = {}
	for i = 1, PopQuizLook.BIG do
		local smiles = i == 1 -- in front of the others, and out to the side: a phone's round timer hangs over the head
		-- Ten ways, none straight up: there is the next enemy's head. Every third of them, so a phone's first six are
		-- spread all round too.
		local place = ((i - 1) * 3 + 1) % 10
		local way = math.rad(28 + 304 / 9 * place + (if smiles then 0 else rng:NextNumber(-6, 6)))
		local out = Vector3.new(math.sin(way), math.cos(way), 0)
		local fast = if smiles then 16 else (if place % 3 == 0 then 15 else 11) + rng:NextNumber(-1.5, 1.5)
		table.insert(list, {
			mesh = if smiles then "KernelB" elseif i % 2 == 0 then "KernelA" else "KernelC",
			size = if smiles then 1.65 else rng:NextNumber(1.2, 1.45),
			from = MIDDLE + out * 0.9 + Vector3.new(0, 0, if smiles then 1 else 0),
			-- hardly toward whoever watches: a kernel in the eyes hides the next enemy
			speed = out * fast + Vector3.new(0, 3, if smiles then 1 else rng:NextNumber(-6, 1.5)),
			turn = if smiles then Vector3.new(-0.05, 0.1, 0.25) else three() * 6,
			spin = if smiles then Vector3.new(0, 0, -0.9) else (three() - Vector3.one / 2) * 22,
		})
	end
	for i = PopQuizLook.BIG + 1, PopQuizLook.BIG + PopQuizLook.SMALL do
		local way = i * GOLDEN
		local out = rng:NextNumber(9, 17)
		local near = math.cos(way)
		table.insert(list, {
			mesh = "Crumb",
			size = 0.42,
			from = Vector3.new(0.7 * math.sin(way), 1.2 + 3.6 * (i * 0.618 % 1), 0.5 * near),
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
	return CFrame.new(MIDDLE) * CFrame.fromOrientation(-0.04, 0.08, 0.14 - 0.25 * k), if k < 0 then 0 else GIANT * swell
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
	local over = at.Y - PopQuizLook.FLOOR
	local y = PopQuizLook.FLOOR + (if over < 0 then -over * HOP else over)
	local pose = CFrame.new(at.X, y, at.Z) * CFrame.fromOrientation(turn.X, turn.Y, turn.Z)
	if i == 1 and t < HOLD + SHRUNK then
		local from, size = giant(PopQuizLook.POP)
		local small = math.max(t - HOLD, 0) / SHRUNK
		return from:Lerp(pose, small), size + (piece.size - size) * small
	end
	return pose, piece.size * (if i == 1 then 1 else grown) * left
end

-- How far the burst behind the body reaches, in studs; nil once it is over.
function PopQuizLook.star(t: number): number?
	if t >= STAR then
		return nil
	end
	return 2.1 + 1.6 * math.min(t / 0.1, 1)
end

return table.freeze(PopQuizLook)
