--!strict
-- Samples the pack opening's timeline (#111): for a phase's rows (PacksTiming) and a local time, the pose of every
-- layer that shows. Pure apart from TweenService:GetValue (the same easing curves the motion spec names), so
-- PacksScreen only applies what this returns. Spec: tests/unit/client/ui/Packs/PacksTimeline.spec.luau

local TweenService = game:GetService("TweenService")

local PacksTiming = require(script.Parent.PacksTiming)

local PacksTimeline = {}

export type Pose = {
	sx: number,
	sy: number,
	rotation: number,
	transparency: number,
	x: number,
	y: number,
	tint: string?,
	count: number,
	u: number, -- linear progress through the row, for flipbooks and particle ages
	t0: number, -- the row's start, so a layer can tell a new row from the same one
}

local function lerp(a: number, b: number, k: number): number
	return a + (b - a) * k
end

-- Rows cover [t0, t1); a layer with no row at `t` is hidden. `slot` resolves "slot" offsets.
function PacksTimeline.sample(rows: { PacksTiming.Row }, t: number, slot: number): { [string]: Pose }
	local poses: { [string]: Pose } = {}
	for _, r in rows do
		if t >= r.t0 and t < r.t1 then
			local u = math.clamp((t - r.t0) / (r.t1 - r.t0), 0, 1)
			local k = TweenService:GetValue(u, r.style, r.dir)
			local x0 = if r.x0 == "slot" then slot else r.x0 :: number
			local x1 = if r.x1 == "slot" then slot else r.x1 :: number
			poses[r.layer] = {
				sx = lerp(r.sx0, r.sx1, k),
				sy = lerp(r.sy0, r.sy1, k),
				rotation = lerp(r.r0, r.r1, k),
				transparency = math.clamp(lerp(r.a0, r.a1, k), 0, 1),
				x = lerp(x0, x1, k),
				y = lerp(r.y0, r.y1, k),
				tint = r.tint,
				count = r.count,
				u = u,
				t0 = r.t0,
			}
		end
	end
	return poses
end

-- The phase's length: where its last row ends.
function PacksTimeline.length(rows: { PacksTiming.Row }): number
	local length = 0
	for _, r in rows do
		length = math.max(length, r.t1)
	end
	return length
end

return table.freeze(PacksTimeline)
