--!strict
-- When and how big each Backyard warning is (#102), from the server's times alone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local BackyardFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.BackyardFxModel)

describe("BackyardFxModel.progress", function()
	it("runs 0 to 1 and is full exactly when the server acts", function()
		expect(BackyardFxModel.progress(10, 12, 9)).toBe(0)
		expect(BackyardFxModel.progress(10, 12, 11)).toBeCloseTo(0.5)
		expect(BackyardFxModel.progress(10, 12, 12)).toBe(1)
		expect(BackyardFxModel.progress(10, 12, 15)).toBe(1)
	end)

	it("is full, not NaN, when both times are the same", function()
		expect(BackyardFxModel.progress(10, 10, 10)).toBe(1)
	end)
end)

describe("BackyardFxModel.sweep", function()
	it("wipes the floor from the piece to the edge, fast then slow", function()
		local whole = BackyardFxModel.SWEEP_SECONDS
		expect(BackyardFxModel.sweep(-1)).toBe(0) -- still warning
		expect(BackyardFxModel.sweep(0)).toBe(0)
		expect(BackyardFxModel.sweep(whole / 3)).toBeGreaterThan(0.5)
		expect(BackyardFxModel.sweep(whole)).toBe(1)
		expect(BackyardFxModel.sweep(5)).toBe(1)
	end)
end)

describe("BackyardFxModel.wave", function()
	it("stands until it reaches the edge, then falls flat", function()
		expect(BackyardFxModel.wave(-0.01)).toBe(0)
		expect(BackyardFxModel.wave(0.1)).toBeCloseTo(BackyardFxModel.WAVE_STUDS)
		expect(BackyardFxModel.wave(BackyardFxModel.SWEEP_SECONDS)).toBeCloseTo(BackyardFxModel.WAVE_STUDS)
		expect(BackyardFxModel.wave(BackyardFxModel.SPLASH_SECONDS)).toBe(0)
	end)
end)

describe("BackyardFxModel.hoop", function()
	it("shoots up from the mat as high as the throw goes, closes in and thins away", function()
		local up, share, tall = BackyardFxModel.hoop(1, 14, 0)
		expect(up).toBe(0)
		expect(share).toBe(1)
		expect(tall).toBeGreaterThan(0.5)
		local halfway = BackyardFxModel.hoop(1, 14, BackyardFxModel.HOOP_SECONDS / 2)
		expect(halfway).toBeGreaterThan(10) -- fast, then slow
		local top, narrow, thin = BackyardFxModel.hoop(1, 14, BackyardFxModel.HOOP_SECONDS * 0.99)
		expect(top).toBeCloseTo(14, 1)
		expect(narrow).toBeLessThan(0.7)
		expect(thin).toBeLessThan(0.1)
	end)

	it("sends the hoops one after another, and none before the throw or once it is over", function()
		local first = BackyardFxModel.hoop(1, 14, 0.1)
		local second = BackyardFxModel.hoop(2, 14, 0.1)
		local third = BackyardFxModel.hoop(3, 14, 0.1)
		expect(first).toBeGreaterThan(second)
		expect(second).toBeGreaterThan(third)
		for i = 1, BackyardFxModel.HOOPS do
			local _, _, before = BackyardFxModel.hoop(i, 14, -0.01)
			local _, _, after = BackyardFxModel.hoop(i, 14, BackyardFxModel.SPRING_SECONDS)
			expect(before).toBe(0)
			expect(after).toBe(0)
		end
	end)
end)

describe("BackyardFxModel.matOffset", function()
	local STEPPED, LAUNCH = 10, 10.25

	it("sinks to the full dip at the throw", function()
		expect(BackyardFxModel.matOffset(STEPPED, LAUNCH, STEPPED)).toBeCloseTo(0)
		expect(BackyardFxModel.matOffset(STEPPED, LAUNCH, LAUNCH)).toBeCloseTo(-BackyardFxModel.DIP_STUDS)
		local half = BackyardFxModel.matOffset(STEPPED, LAUNCH, 10.12)
		expect(half).toBeLessThan(0)
		expect(half).toBeGreaterThan(-BackyardFxModel.DIP_STUDS)
	end)

	it("springs past its rest height after the throw, then lies still", function()
		local highest = -math.huge
		for i = 0, 100 do
			highest = math.max(
				highest,
				BackyardFxModel.matOffset(STEPPED, LAUNCH, LAUNCH + i / 100 * BackyardFxModel.SPRING_SECONDS)
			)
		end
		expect(highest).toBeGreaterThan(0)
		expect(highest).toBeLessThan(BackyardFxModel.DIP_STUDS)
		expect(BackyardFxModel.matOffset(STEPPED, LAUNCH, LAUNCH + BackyardFxModel.SPRING_SECONDS)).toBeCloseTo(0, 6)
	end)
end)

describe("BackyardFxModel.slices", function()
	it("covers the whole wedge, edge to edge, with no gap", function()
		local slices = BackyardFxModel.slices(36, 20, function()
			return 36
		end)
		expect(slices[1].from).toBeCloseTo(-10)
		expect(slices[#slices].to).toBeCloseTo(10)
		for i = 2, #slices do
			expect(slices[i].from).toBeCloseTo(slices[i - 1].to)
		end
		for _, slice in slices do
			expect(slice.length).toBe(36)
		end
	end)

	it("stops where tall cover stops the spray", function()
		local slices = BackyardFxModel.slices(36, 20, function(degrees)
			return if degrees < 0 then 12 else 36
		end)
		expect(slices[1].length).toBe(12)
		expect(slices[#slices].length).toBe(36)
	end)

	it("never shows a spot as safe when part of its slice gets through", function()
		-- Only the very first ray passes: the slice it borders still shows its full length.
		local slices = BackyardFxModel.slices(36, 20, function(degrees)
			return if degrees < -9.9 then 36 else 5
		end)
		expect(slices[1].length).toBe(36)
		expect(slices[2].length).toBe(5)
	end)
end)

describe("BackyardFxModel.sliceAt", function()
	it("finds the slice a direction falls in, its outer edges included", function()
		local slices = BackyardFxModel.slices(36, 20, function()
			return 36
		end)
		expect(BackyardFxModel.sliceAt(slices, -10)).toBe(slices[1])
		expect(BackyardFxModel.sliceAt(slices, 0)).toBe(slices[3])
		expect(BackyardFxModel.sliceAt(slices, 5)).toBe(slices[4])
		expect(BackyardFxModel.sliceAt(slices, 10)).toBe(slices[5])
	end)
end)

describe("BackyardFxModel.plate", function()
	it("is off outside a round, cooling until ReadyAt, then ready", function()
		expect(BackyardFxModel.plate(nil, 5)).toBe("Off")
		expect(BackyardFxModel.plate(0, 5)).toBe("Off")
		expect(BackyardFxModel.plate(6, 5)).toBe("Cooling")
		expect(BackyardFxModel.plate(6, 6)).toBe("Ready")
	end)
end)

describe("BackyardFxModel.drop", function()
	it("throws the water out of the middle and never past the ring that pushes", function()
		for _, n in { BackyardFxModel.counts(true).Drops, BackyardFxModel.counts(false).Drops } do
			for i = 1, n do
				for step = 0, 20 do
					local offset, size = BackyardFxModel.drop(i, n, 8, step / 20)
					local out = Vector3.new(offset.X, 0, offset.Z).Magnitude
					expect(out + size * 0.75).toBeLessThanOrEqual(8) -- 0.75: half a lump, stretched
					expect(offset.Y).toBeGreaterThanOrEqual(0)
				end
				local start = BackyardFxModel.drop(i, n, 8, 0)
				expect(Vector3.new(start.X, 0, start.Z).Magnitude).toBeCloseTo(0)
				local _, last = BackyardFxModel.drop(i, n, 8, 1)
				expect(last).toBeCloseTo(0)
			end
		end
	end)

	it("bursts: every lump is more than half way out after a third of its flight", function()
		for i = 1, 12 do
			local early = BackyardFxModel.drop(i, 12, 8, 1 / 3)
			local landed = BackyardFxModel.drop(i, 12, 8, 1)
			local out, whole = Vector3.new(early.X, 0, early.Z).Magnitude, Vector3.new(landed.X, 0, landed.Z).Magnitude
			expect(out).toBeGreaterThan(whole / 2)
		end
	end)

	it("stays landed after the end, where the drawing looks for the way a lump is flying", function()
		local landed = BackyardFxModel.drop(5, 12, 8, 1)
		local past = BackyardFxModel.drop(5, 12, 8, 1.02)
		expect((past - landed).Magnitude).toBeCloseTo(0)
	end)
end)

describe("BackyardFxModel.foam", function()
	local N = 11

	it("stays in its lane's length, so none comes out behind a hedge, and is gone at the end", function()
		for _, length in { 1, 5, 36 } do
			for i = 1, N do
				for step = 0, 50 do
					local since = step / 50 * BackyardFxModel.FOAM_SECONDS
					local distance, height, size = BackyardFxModel.foam(i, N, length, since)
					expect(distance).toBeGreaterThanOrEqual(0)
					expect(distance + size.Z / 2).toBeLessThanOrEqual(length + 0.001)
					-- A player standing in the lane keeps their view: their eyes are 4.5 studs up.
					expect(height + size.Y / 2).toBeLessThan(4)
				end
				local _, _, last = BackyardFxModel.foam(i, N, length, BackyardFxModel.FOAM_SECONDS)
				expect(last.Magnitude).toBeCloseTo(0)
			end
		end
	end)

	it("covers the lane at once, end to end: the server hits everyone in it at the spray", function()
		local tenths = {}
		for i = 1, N do
			local distance = BackyardFxModel.foam(i, N, 36, 0.1)
			tenths[math.floor(distance / 3.6)] = true
		end
		for tenth = 1, 8 do
			expect(tenths[tenth]).toBe(true)
		end
	end)

	it("fans out over the wedge and never past its sides", function()
		local left, right = 0, 0
		for i = 1, N do
			local side = BackyardFxModel.side(i, 20)
			expect(math.abs(side)).toBeLessThan(10)
			left, right = math.min(left, side), math.max(right, side)
		end
		expect(left).toBeLessThan(-6)
		expect(right).toBeGreaterThan(6)
	end)

	it("lands flat", function()
		local _, _, flying = BackyardFxModel.foam(6, N, 36, 0.08)
		local _, height, landed = BackyardFxModel.foam(6, N, 36, 0.24)
		expect(landed.Y / landed.X).toBeLessThan(flying.Y / flying.X * 0.6)
		expect(height).toBeCloseTo(landed.Y / 2)
	end)
end)

describe("BackyardFxModel.outline", function()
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
		for _, size in { Vector3.new(0.8, 0.8, 1.5), Vector3.new(3.6, 1.35, 3.6), Vector3.one * 1.8 } do
			for _, away in { 5, 12, 40 } do
				local eye = cframe.Position + Vector3.new(0.5, 0.6, 0.62).Unit * away
				local behind, bigger = BackyardFxModel.outline(cframe, size, eye)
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

	it("is left out when the camera is almost on the lump, where it would fill the screen", function()
		for _, away in { 0, 0.5, 1 } do
			local cframe, size = BackyardFxModel.outline(CFrame.new(0, 0, away), Vector3.one * 1.5, Vector3.zero)
			expect(size.Magnitude).toBe(0)
			expect(cframe.X == cframe.X and cframe.Z == cframe.Z).toBe(true) -- not NaN
		end
	end)
end)

describe("BackyardFxModel.loudness", function()
	it("is full close by, fades across the garden and ends in silence", function()
		expect(BackyardFxModel.loudness(0)).toBe(1)
		expect(BackyardFxModel.loudness(20)).toBe(1)
		expect(BackyardFxModel.loudness(45)).toBeCloseTo(0.5)
		expect(BackyardFxModel.loudness(70)).toBe(0)
		expect(BackyardFxModel.loudness(500)).toBe(0)
	end)
end)

describe("BackyardFxModel.puff", function()
	it("rolls out over the mat's edge after the flash, low, and is gone in half a second", function()
		for _, n in { BackyardFxModel.counts(true).Puff, BackyardFxModel.counts(false).Puff } do
			for i = 1, n do
				local function out(since: number): (number, number, number)
					local offset, size = BackyardFxModel.puff(i, n, 4, since)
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

describe("BackyardFxModel.counts", function()
	it("keeps every piece inside the 30 pieces a phone gets for one effect", function()
		local phone = BackyardFxModel.counts(true)
		-- 2: a lump and its ink edge. 1: the gnome's bubble.
		for _, lumps in { phone.Puff, phone.Drops, phone.Foam + 1 } do
			expect(2 * lumps).toBeLessThanOrEqual(30)
		end
	end)
end)
