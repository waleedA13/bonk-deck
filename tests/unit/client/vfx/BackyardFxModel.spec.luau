--!strict
-- When and how big each Backyard warning is (#102), from the server's times alone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local BackyardFxModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.BackyardFxModel)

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

describe("BackyardFxModel.foam", function()
	local DEGREES = 20
	local COUNTS = { BackyardFxModel.counts(true).Foam, BackyardFxModel.counts(false).Foam }
	local OPEN = BackyardFxModel.slices(36, DEGREES, function()
		return 36
	end)

	-- Lump `i` of `n` in an open wedge: degrees from its middle and free degrees beside it.
	local function lane(i: number, n: number): (number, number)
		local side, _, free = BackyardFxModel.lane(i, n, OPEN)
		return side, free
	end

	local function foam(i: number, n: number, since: number): (number, number, Vector3)
		local _, free = lane(i, n)
		return BackyardFxModel.foam(i, n, 36, free, since)
	end

	-- Slices as long as these, left to right.
	local function slicesOf(lengths: { number }): { BackyardFxModel.Slice }
		local slices = table.clone(OPEN)
		for k, length in lengths do
			slices[k] = { from = OPEN[k].from, to = OPEN[k].to, length = length }
		end
		return slices
	end

	-- The share of the wedge's floor that has landed foam over it.
	local function coverage(n: number, slices: { BackyardFxModel.Slice }): number
		local places = {}
		for i = 1, n do
			local side, length, free = BackyardFxModel.lane(i, n, slices)
			local out, _, size = BackyardFxModel.foam(i, n, length, free, 0.2)
			places[i] = { at = CFrame.Angles(0, -math.rad(side), 0) * CFrame.new(0, 0, -out), size = size }
		end
		local all, covered = 0, 0
		for degrees = -9, 9 do
			for distance = 4, math.floor(BackyardFxModel.sliceAt(slices, degrees).length) - 1 do
				local spot = CFrame.Angles(0, -math.rad(degrees), 0) * Vector3.new(0, 0, -distance)
				all += distance -- a degree is wider farther out
				for _, place in places do
					local on = place.at:PointToObjectSpace(spot) / place.size * 2
					if on.X ^ 2 + on.Z ^ 2 < 1 then
						covered += distance
						break
					end
				end
			end
		end
		return covered / all
	end

	it("stays in its lane's length, so none comes out behind a hedge, and is gone at the end", function()
		for _, n in COUNTS do
			for _, length in { 1, 5, 36 } do
				for i = 1, n do
					for step = 0, 50 do
						local since = step / 50 * BackyardFxModel.FOAM_SECONDS
						local distance, height, size = BackyardFxModel.foam(i, n, length, select(2, lane(i, n)), since)
						expect(distance).toBeGreaterThanOrEqual(0)
						expect(distance + size.Z / 2).toBeLessThanOrEqual(length + 0.001)
						-- A player standing in the lane keeps their view: their eyes are 4.5 studs up.
						expect(height + size.Y / 2).toBeLessThan(4)
					end
					local _, _, last = BackyardFxModel.foam(i, n, length, 5, BackyardFxModel.FOAM_SECONDS)
					expect(last.Magnitude).toBeCloseTo(0)
				end
			end
		end
	end)

	it("covers the lane at once, end to end: the server hits everyone in it at the spray", function()
		for _, n in COUNTS do
			local tenths = {}
			for i = 1, n do
				local distance = foam(i, n, 0.1)
				tenths[math.floor(distance / 3.6)] = true
			end
			for tenth = 1, 8 do
				expect(tenths[tenth]).toBe(true)
			end
		end
	end)

	it("lies over more than half of the wedge, so it reads as foam and not as pebbles", function()
		for _, n in COUNTS do
			expect(coverage(n, OPEN)).toBeGreaterThan(0.6)
		end
	end)

	it("is many small lumps, none as big as a balloon", function()
		expect(BackyardFxModel.counts(true).Foam).toBeGreaterThanOrEqual(20)
		for _, n in COUNTS do
			for i = 1, n do
				for step = 0, 50 do
					local _, _, size = foam(i, n, step / 100)
					expect(math.max(size.X, size.Y, size.Z)).toBeLessThan(4.8)
				end
			end
		end
	end)

	it("gives two lumps that touch different tints: no ink can show where one goes into the other", function()
		for _, n in COUNTS do
			local places = {}
			for i = 1, n do
				local side, free = lane(i, n)
				local out, _, size = BackyardFxModel.foam(i, n, 36, free, 0.2)
				places[i] = { at = CFrame.Angles(0, -math.rad(side), 0) * Vector3.new(0, 0, -out), size = size }
			end
			local touching = 0
			for i, place in places do
				for j = i + 1, n do
					local apart = (place.at - places[j].at) / ((place.size + places[j].size) / 2)
					-- 1: edge to edge. Their lower part is in the sheet, so over it they meet only under 0.92.
					if Vector2.new(apart.X, apart.Z).Magnitude < 0.92 then
						touching += 1
						expect(BackyardFxModel.foamWhite(i)).never.toBe(BackyardFxModel.foamWhite(j))
					end
				end
			end
			expect(touching).toBeGreaterThan(10) -- one mass, not pebbles
		end
	end)

	it("fans out over the wedge, and no lump hangs over its sides: foam there would claim a hit", function()
		for _, n in COUNTS do
			local left, right = 0, 0
			for i = 1, n do
				local side, free = lane(i, n)
				expect(math.abs(side) + free).toBeLessThanOrEqual(DEGREES / 2 + 0.001)
				left, right = math.min(left, side), math.max(right, side)
				for step = 0, 50 do
					local distance, _, size = foam(i, n, step / 100)
					if distance > 7 then
						local room = distance * math.sin(math.rad(free))
						expect(size.X / 2).toBeLessThanOrEqual(room + 0.05)
					end
				end
			end
			expect(left).toBeLessThan(-4)
			expect(right).toBeGreaterThan(4)
		end
	end)

	it("stays one mass before a wall that stands at an angle, where every slice has its own length", function()
		for _, n in COUNTS do
			expect(coverage(n, slicesOf({ 16.4, 17.2, 18, 18.8, 19.6 }))).toBeGreaterThan(0.6)
			expect(coverage(n, slicesOf({ 31, 32.2, 33.4, 34.6, 35.8 }))).toBeGreaterThan(0.5)
			expect(coverage(n, slicesOf({ 29, 24, 20, 17, 14 }))).toBeGreaterThan(0.38)
		end
	end)

	it("fills the open floor beside cover, almost to its end", function()
		for _, n in COUNTS do
			for short = 1, BackyardFxModel.SLICES do
				local slices = slicesOf({ 36, 36, 36, 36, 36 })
				slices[short].length = 15
				local far, farthest = 0, 0
				for i = 1, n do
					local _, length, free = BackyardFxModel.lane(i, n, slices)
					local out, _, size = BackyardFxModel.foam(i, n, length, free, 0.2)
					if length == 36 then
						far += 1
						farthest = math.max(farthest, out + size.Z / 2)
					end
				end
				expect(far).toBeGreaterThan(6)
				expect(farthest).toBeGreaterThan(30)
			end
		end
	end)

	it("never lies behind cover: at most a stud of a lump is inside it", function()
		local shapes = {
			{ 15, 36, 36, 36, 36 },
			{ 36, 15, 36, 36, 36 },
			{ 36, 36, 15, 36, 36 },
			{ 36, 15, 36, 15, 36 },
			{ 15, 36, 36, 36, 15 },
			{ 31, 32.2, 33.4, 34.6, 35.8 },
			{ 29, 24, 20, 17, 14 },
		}
		for _, n in COUNTS do
			for _, lengths in shapes do
				local slices = slicesOf(lengths)
				for i = 1, n do
					local side, length, free = BackyardFxModel.lane(i, n, slices)
					expect(free).toBeGreaterThan(1.9) -- not a thread
					local out, _, size = BackyardFxModel.foam(i, n, length, free, 0.2)
					for turn = 0, 350, 10 do -- round the lump, a tenth inside its sides
						local across = 0.45 * size.X * math.cos(math.rad(turn))
						local along = out + 0.5 * size.Z * math.sin(math.rad(turn))
						local degrees = side + math.deg(math.atan2(across, along))
						local reaches = BackyardFxModel.sliceAt(slices, degrees).length
						expect(Vector2.new(across, along).Magnitude).toBeLessThan(reaches + 1.05)
					end
				end
			end
		end
	end)

	-- When lump `i` stops flying.
	local function lands(i: number, n: number): number
		local rest = foam(i, n, 0.25)
		for step = 1, 250 do
			if math.abs(foam(i, n, step / 1000) - rest) < 0.001 then
				return step / 1000
			end
		end
		return math.huge
	end

	it("lands from the nozzle outwards, not all in one frame, and shrinks in that order", function()
		for _, n in COUNTS do
			expect(lands(n, n) - lands(1, n)).toBeGreaterThan(0.03)
			expect(lands(n, n)).toBeLessThan(0.17)
			local function left(i: number): number
				local _, _, whole = foam(i, n, 0.27)
				local _, _, now = foam(i, n, 0.42)
				return now.X / whole.X
			end
			expect(left(1)).toBeLessThan(left(n) - 0.1)
		end
	end)

	it("squashes as it lands, then settles into the sheet as a mound", function()
		local n = COUNTS[1]
		local flying, squashed = 0, math.huge
		for step = 1, 27 do
			local _, _, size = foam(6, n, step / 100)
			flying = math.max(flying, size.Y / size.X)
			squashed = math.min(squashed, size.Y / size.X)
		end
		local _, height, landed = foam(6, n, 0.27)
		local settled = landed.Y / landed.X
		expect(settled).toBeLessThan(flying * 0.75)
		expect(squashed).toBeLessThan(settled * 0.97)
		expect(height).toBeGreaterThan(0)
		expect(height).toBeLessThan(landed.Y * 0.3) -- the lower part is in the floor: no egg standing on its tip
	end)
end)

describe("BackyardFxModel.foamWiped", function()
	it("leaves the sheet whole while the foam lies on it, then wipes it from the gnome outwards", function()
		expect(BackyardFxModel.foamWiped(-1)).toBe(0) -- still warning
		expect(BackyardFxModel.foamWiped(0.25)).toBe(0)
		local before = 0
		for step = 6, 10 do
			local wiped = BackyardFxModel.foamWiped(step / 20)
			expect(wiped).toBeGreaterThan(before)
			before = wiped
		end
		expect(BackyardFxModel.foamWiped(BackyardFxModel.FOAM_SECONDS)).toBe(1)
	end)

	it("never bares the floor under the middle of a lump that is still there", function()
		local open = BackyardFxModel.slices(36, 20, function()
			return 36
		end)
		for _, n in { BackyardFxModel.counts(true).Foam, BackyardFxModel.counts(false).Foam } do
			for step = 1, 50 do
				local since = step / 100
				local bare = 36 * BackyardFxModel.foamWiped(since)
				for i = 1, n do
					local _, length, free = BackyardFxModel.lane(i, n, open)
					local distance, _, size = BackyardFxModel.foam(i, n, length, free, since)
					if size.X > 0.6 then
						expect(distance).toBeGreaterThan(bare)
					end
				end
			end
		end
	end)
end)

describe("BackyardFxModel.counts", function()
	it("keeps an effect inside 30 pieces on a phone, and the gnome's foam inside 42", function()
		local phone = BackyardFxModel.counts(true)
		-- 2: a lump and its ink edge.
		expect(2 * phone.Puff).toBeLessThanOrEqual(30)
		expect(2 * phone.Drops).toBeLessThanOrEqual(30)
		-- A map has one gnome and it sprays for half a second, 12 seconds apart (#409). 1: its bubble.
		expect(2 * (phone.Foam + 1)).toBeLessThanOrEqual(42)
	end)
end)
