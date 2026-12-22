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
			}
		end
	end
	return poses
end

export type CardPose = {
	x: number,
	y: number,
	sx: number,
	sy: number,
	rotation: number,
	yaw: number, -- 0 shows the back, 90 is edge-on, 180 shows the face
	face: boolean,
	veil: number, -- how far the back has faded off the face
}

-- The card being revealed. Reduced motion doesn't turn it: the back fades off the face.
function PacksTimeline.card(poses: { [string]: Pose }, reducedMotion: boolean): CardPose?
	local turn: Pose?, pose: Pose? = poses.Turn, if reducedMotion then poses.CardCalm else poses.Card
	if turn == nil or pose == nil then
		return nil
	end
	local face = turn.rotation >= 90
	return {
		x = pose.x,
		y = pose.y,
		sx = pose.sx,
		sy = pose.sy,
		rotation = pose.rotation,
		yaw = if not reducedMotion then turn.rotation elseif face then 180 else 0,
		face = face,
		veil = if not face then 0 elseif reducedMotion then pose.transparency else 1,
	}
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
