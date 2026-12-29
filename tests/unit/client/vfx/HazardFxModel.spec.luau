--!strict
-- The shapes that the effects of more than one map share (#102).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local HazardFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HazardFxModel)

describe("HazardFxModel.progress", function()
	it("runs 0 to 1 and is full exactly when the server acts", function()
		expect(HazardFxModel.progress(10, 12, 9)).toBe(0)
		expect(HazardFxModel.progress(10, 12, 11)).toBeCloseTo(0.5)
		expect(HazardFxModel.progress(10, 12, 12)).toBe(1)
		expect(HazardFxModel.progress(10, 12, 15)).toBe(1)
	end)

	it("is full, not NaN, when both times are the same", function()
		expect(HazardFxModel.progress(10, 10, 10)).toBe(1)
	end)
end)

describe("HazardFxModel.hoop", function()
	it("shoots up from the mat as high as the throw goes, closes in and thins away", function()
		local up, share, tall = HazardFxModel.hoop(1, 14, 0)
		expect(up).toBe(0)
		expect(share).toBe(1)
		expect(tall).toBeGreaterThan(0.5)
		local halfway = HazardFxModel.hoop(1, 14, HazardFxModel.HOOP_SECONDS / 2)
		expect(halfway).toBeGreaterThan(10) -- fast, then slow
		local top, narrow, thin = HazardFxModel.hoop(1, 14, HazardFxModel.HOOP_SECONDS * 0.99)
		expect(top).toBeCloseTo(14, 1)
		expect(narrow).toBeLessThan(0.7)
		expect(thin).toBeLessThan(0.1)
	end)

	it("sends the hoops one after another, and none before the throw or once it is over", function()
		local first = HazardFxModel.hoop(1, 14, 0.1)
		local second = HazardFxModel.hoop(2, 14, 0.1)
		local third = HazardFxModel.hoop(3, 14, 0.1)
		expect(first).toBeGreaterThan(second)
		expect(second).toBeGreaterThan(third)
		for i = 1, HazardFxModel.HOOPS do
			local _, _, before = HazardFxModel.hoop(i, 14, -0.01)
			local _, _, after = HazardFxModel.hoop(i, 14, 0.7)
			expect(before).toBe(0)
			expect(after).toBe(0)
		end
	end)
end)

describe("HazardFxModel.drop", function()
	it("throws the water out of the middle and never past the ring that pushes", function()
		for _, n in { 14, 16 } do
			for i = 1, n do
				for step = 0, 20 do
					local offset, size = HazardFxModel.drop(i, n, 8, step / 20)
					local out = Vector3.new(offset.X, 0, offset.Z).Magnitude
					expect(out + size * 0.9).toBeLessThanOrEqual(8) -- 0.9: half a drop, with the point of its ink
					expect(offset.Y).toBeGreaterThanOrEqual(0)
				end
				local start = HazardFxModel.drop(i, n, 8, 0)
				expect(Vector3.new(start.X, 0, start.Z).Magnitude).toBeCloseTo(0)
				local _, last = HazardFxModel.drop(i, n, 8, 1)
				expect(last).toBeCloseTo(0)
			end
		end
	end)

	it("bursts: every lump is more than half way out after a third of its flight", function()
		for i = 1, 12 do
			local early = HazardFxModel.drop(i, 12, 8, 1 / 3)
			local landed = HazardFxModel.drop(i, 12, 8, 1)
			local out, whole = Vector3.new(early.X, 0, early.Z).Magnitude, Vector3.new(landed.X, 0, landed.Z).Magnitude
			expect(out).toBeGreaterThan(whole / 2)
		end
	end)

	it("stays landed after the end, where the drawing looks for the way a lump is flying", function()
		local landed = HazardFxModel.drop(5, 12, 8, 1)
		local past = HazardFxModel.drop(5, 12, 8, 1.02)
		expect((past - landed).Magnitude).toBeCloseTo(0)
	end)
end)

describe("HazardFxModel.outline", function()
	-- How far along a ray from `eye` an egg starts; nil when the ray misses it.
	local function enters(eye: Vector3, direction: Vector3, cframe: CFrame, size: Vector3): number?
		local from = cframe:PointToObjectSpace(eye) / (size / 2)
		local along = cframe:VectorToObjectSpace(direction) / (size / 2)
		local a, b, c = along:Dot(along), from:Dot(along), from:Dot(from) - 1
		local d = b * b - a * c
		return if d < 0 then nil else (-b - math.sqrt(d)) / a
	end

	it("stays behind its lump and shows as a rim all round it, from near and far", function()
		local cframe = CFrame.new(3, 2, 1) * CFrame.Angles(0.4, 0.9, 0.2)
		for _, size in { Vector3.new(0.32, 0.32, 1.3), Vector3.new(3.6, 1.35, 3.6), Vector3.one * 1.8 } do
			for _, away in { 5, 12, 40 } do
				local eye = cframe.Position + Vector3.new(0.5, 0.6, 0.62).Unit * away
				local behind, bigger = HazardFxModel.outline(cframe, size, eye)
				local view = CFrame.lookAt(eye, cframe.Position)
				for turn = 0, 300, 60 do
					local rim = 0
					for step = 0, 80 do
						local across = Vector3.new(step / 80 * 4 / away, 0, -1)
						local direction = view:VectorToWorldSpace(CFrame.Angles(0, 0, math.rad(turn)) * across).Unit
						local body, ink = enters(eye, direction, cframe, size), enters(eye, direction, behind, bigger)
						if body and ink then
							expect(ink).toBeGreaterThan(body - 0.01)
						elseif ink then
							rim += 1
						end
					end
					expect(rim).toBeGreaterThan(0)
				end
			end
		end
	end)

	it("is thinner round a thin lump, or a drop would be more ink than water", function()
		local function rim(thick: number): number
			local size = Vector3.new(thick, thick, 1.3)
			local _, bigger = HazardFxModel.outline(CFrame.identity, size, Vector3.new(20, 0, 0))
			return (bigger.X - thick) / 2
		end
		expect(rim(1.2)).toBeGreaterThan(0.12)
		expect(rim(0.3)).toBeLessThan(0.08)
		expect(rim(0.3)).toBeGreaterThan(0.04) -- but still there
	end)

	it("is left out when the camera is almost on the lump, where it would fill the screen", function()
		for _, away in { 0, 0.5, 1 } do
			local cframe, size = HazardFxModel.outline(CFrame.new(0, 0, away), Vector3.one * 1.5, Vector3.zero)
			expect(size.Magnitude).toBe(0)
			expect(cframe.X == cframe.X and cframe.Z == cframe.Z).toBe(true) -- not NaN
		end
	end)
end)

describe("HazardFxModel.shardOutline", function()
	local SIZE = Vector3.new(2, 3, 2)

	-- How far a corner wedge's five faces stand off `point`, which is in its own space (negative: inside).
	local function gaps(size: Vector3, point: Vector3): { number }
		local half = size / 2
		local slant = Vector3.new(-size.Y, size.X, 0).Unit -- of the face from the bottom's far edge up to the tip
		local tip = Vector3.new(half.X, half.Y, -half.Z)
		return {
			point.X - half.X,
			-half.Z - point.Z,
			-half.Y - point.Y,
			slant:Dot(point - tip),
			Vector3.new(0, slant.Y, -slant.X):Dot(point - tip),
		}
	end

	it("keeps the same width of ink round every side of the shard", function()
		local shard = CFrame.new(5, 6, 7) * CFrame.Angles(0.2, 0.9, 0)
		local eye = shard.Position + Vector3.new(0, 1, 12)
		local dark, bigger = HazardFxModel.shardOutline(shard, SIZE, eye)
		local away = (shard.Position - eye).Unit
		local back = dark - away * HazardFxModel.SHARD_BEHIND
		-- The shard's own corners, seen from the dark one before it is pushed back: `EDGE` inside all five faces at most.
		for _, corner in { Vector3.new(1, 1.5, -1), Vector3.new(-1, -1.5, -1), Vector3.new(1, -1.5, 1) } do
			local most = -math.huge
			for _, gap in gaps(bigger, back:PointToObjectSpace(shard * corner)) do
				most = math.max(most, gap)
			end
			expect(most).toBeCloseTo(-HazardFxModel.EDGE, 2)
		end
		expect(away:Dot(dark.Position - shard.Position)).toBeGreaterThan(0.5)
	end)

	it("stays a rim on a shard that is flat still, not a dark sheet far bigger than it", function()
		for tall, most in { [0.06] = 0.6, [0.1] = 0.7, [0.3] = 1, [0.8] = 1.3 } do
			local size = Vector3.new(2.9, tall, 2.9)
			local at = CFrame.new(0, tall / 2, 0)
			local dark, bigger = HazardFxModel.shardOutline(at, size, Vector3.new(0, 5, 20))
			expect(bigger.X).toBeLessThan(2.9 * 1.4)
			expect((dark.Position - at.Position).Magnitude).toBeLessThan(most)
		end
	end)

	it("is not drawn when the eye is on the shard, or the shard is gone", function()
		local at = CFrame.new(1, 2, 3)
		local _, near = HazardFxModel.shardOutline(at, SIZE, at.Position)
		expect(near).toEqual(Vector3.zero)
		local _, gone = HazardFxModel.shardOutline(at, Vector3.zero, Vector3.new(0, 0, 50))
		expect(gone).toEqual(Vector3.zero)
	end)
end)

describe("HazardFxModel.loudness", function()
	it("is full close by, fades across the garden and ends in silence", function()
		expect(HazardFxModel.loudness(0)).toBe(1)
		expect(HazardFxModel.loudness(20)).toBe(1)
		expect(HazardFxModel.loudness(45)).toBeCloseTo(0.5)
		expect(HazardFxModel.loudness(70)).toBe(0)
		expect(HazardFxModel.loudness(500)).toBe(0)
	end)
end)

describe("HazardFxModel.puff", function()
	it("rolls out over the mat's edge after the flash, low, and is gone in half a second", function()
		for _, n in { 10, 16 } do
			for i = 1, n do
				local function out(since: number): (number, number, number)
					local offset, size = HazardFxModel.puff(i, n, 4, since)
					return Vector3.new(offset.X, 0, offset.Z).Magnitude, offset.Y, size
				end
				local _, _, early = out(0.01)
				expect(early).toBe(0)
				local near, _, first = out(0.05)
				local far, height, size = out(0.25)
				expect(first).toBeGreaterThan(0)
				expect(near).toBeLessThan(4)
				expect(far).toBeGreaterThan(4)
				expect(far).toBeLessThan(7)
				expect(height).toBeLessThan(1.5)
				expect(size).toBeGreaterThan(first)
				local _, _, last = out(0.5)
				expect(last).toBe(0)
			end
		end
	end)
end)
