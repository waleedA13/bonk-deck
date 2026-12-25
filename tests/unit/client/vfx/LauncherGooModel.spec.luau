--!strict
-- Jelly shapes (#157): pure, so LauncherGoo only places parts. What matters for play: nothing ever reaches past the
-- server's ring, the tall part is over fast and gives way to a camera near it, and every client draws the same one.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Goo = require(StarterPlayer.StarterPlayerScripts.Client.vfx.LauncherGooModel)

local describe, it, expect = JestGlobals.describe, JestGlobals.it, JestGlobals.expect

local RADIUS = Goo.RADIUS
local ORIGIN, LANDING = Vector3.new(0, 6, 0), Vector3.new(0, 0, 40)
local PAYLOAD = { origin = ORIGIN, landing = LANDING }
local FAR = Goo.view(40)

-- How far from the landing a shape's footprint reaches over the floor: its box for a mesh, its curve for a ball.
local function boxReach(blob: any): number
	local axes = CFrame.lookAt(Vector3.zero, blob.along)
	local side = axes.RightVector * blob.size.X / 2
	local front = axes.LookVector * blob.size.Z / 2
	local furthest = 0
	for _, corner in { side + front, side - front, front - side, -side - front } do
		local at = blob.offset + corner
		furthest = math.max(furthest, Vector3.new(at.X, 0, at.Z).Magnitude)
	end
	return furthest
end

-- A ball's width along each of the world's axes, however it is turned.
local function spans(blob: any): Vector3
	local axes = CFrame.lookAt(Vector3.zero, blob.along)
	local function span(axis: Vector3): number
		return (axes:VectorToObjectSpace(axis) * blob.size).Magnitude
	end
	return Vector3.new(span(Vector3.xAxis), span(Vector3.yAxis), span(Vector3.zAxis))
end

local function ballReach(blob: any): number
	local flat = Vector3.new(blob.offset.X, 0, blob.offset.Z)
	local out = if flat.Magnitude > 1e-6 then flat.Unit else Vector3.xAxis
	local axes = CFrame.lookAt(Vector3.zero, blob.along)
	return flat.Magnitude + (axes:VectorToObjectSpace(out) * blob.size).Magnitude / 2
end

describe("LauncherGooModel.windUp", function()
	local rest = CFrame.new(3, 5, -2)
	local size = Vector3.new(3, 2, 3)

	it("presses the jelly down in three pulls, each flatter than the last", function()
		local lows = {}
		local before, falling = 2, false
		for step = 1, 100 do
			local _, now = Goo.windUp(PAYLOAD, step / 100, rest, size, false)
			if now.Y > before + 1e-4 and falling then
				table.insert(lows, before)
			end
			if math.abs(now.Y - before) > 1e-4 then
				falling = now.Y < before
			end
			before = now.Y
		end
		table.insert(lows, before)
		expect(#lows).toBe(4) -- the third pull catches its breath once before the hold
		for i = 2, #lows do
			expect(lows[i]).toBeLessThan(lows[i - 1])
		end
		expect(before).toBeLessThan(1)
	end)

	it("keeps the jelly's base on the arm through every pull and lean, whichever way it is turned", function()
		for _, turn in { 0, 0.8, math.pi / 2 } do
			for step = 0, 50 do
				local cframe, now = Goo.windUp(PAYLOAD, step / 50, rest * CFrame.Angles(0, turn, 0), size, false)
				local lowest = cframe.Position.Y
					- math.abs(cframe.RightVector.Y) * now.X / 2
					- math.abs(cframe.UpVector.Y) * now.Y / 2
					- math.abs(cframe.LookVector.Y) * now.Z / 2
				expect(lowest).toBeCloseTo(4, 4)
			end
		end
	end)

	it("starts at rest, wherever the art model turned it", function()
		local turned = rest * CFrame.Angles(0, 1, 0)
		local cframe, now = Goo.windUp(PAYLOAD, 0, turned, size, false)
		expect((cframe.Position - turned.Position).Magnitude).toBeCloseTo(0, 5)
		expect(cframe.LookVector:Dot(turned.LookVector)).toBeCloseTo(1, 5)
		expect(now.X).toBeCloseTo(3, 5)
	end)

	it("only sinks, once and straight, under Reduced Motion", function()
		local before = 2
		for step = 0, 50 do
			local cframe, now = Goo.windUp(PAYLOAD, step / 50, rest, size, true)
			expect(now.Y).toBeLessThanOrEqual(before + 1e-6)
			expect(cframe.UpVector.Y).toBeCloseTo(1, 5)
			before = now.Y
		end
		expect(before).toBeGreaterThan(1.2)
	end)
end)

describe("LauncherGooModel.flight", function()
	it("leaves the arm as flat as the wind-up pressed it, then springs tall", function()
		for _, calm in { false, true } do
			local _, pressed = Goo.windUp(PAYLOAD, 1, CFrame.identity, Vector3.new(3, 2, 3), calm)
			local _, scale = Goo.flight(PAYLOAD, 0, 18, calm)
			expect(scale.Y * 2).toBeCloseTo(pressed.Y, 4)
			local _, sprung = Goo.flight(PAYLOAD, 0.05 / 1.5, 18, calm)
			expect(sprung.Y).toBeGreaterThan(scale.Y)
		end
	end)

	it("turns over once, forwards, and is upright again before it lands", function()
		local early = Goo.flight(PAYLOAD, 0.1, 18, false)
		expect(early.UpVector.Z).toBeGreaterThan(0.1) -- towards the landing
		expect((Goo.flight(PAYLOAD, 0.47, 18, false)).UpVector.Y).toBeLessThan(-0.9)
		for i = 0, 4 do
			expect((Goo.flight(PAYLOAD, 0.95 + i / 80, 18, false)).UpVector.Y).toBeCloseTo(1, 2)
		end
	end)

	it("comes down with its base on the floor, at its own size", function()
		local cframe, scale = Goo.flight(PAYLOAD, 1, 18, false)
		expect((cframe.Position - LANDING - Vector3.yAxis).Magnitude).toBeCloseTo(0, 4)
		expect((scale - Vector3.one).Magnitude).toBeCloseTo(0, 4)
	end)

	it("doesn't tumble under Reduced Motion", function()
		for i = 0, 10 do
			expect((Goo.flight(PAYLOAD, i / 10, 18, true)).UpVector.Y).toBeCloseTo(1, 4)
		end
	end)

	it("survives a launch straight up", function()
		local cframe = Goo.flight({ origin = ORIGIN, landing = ORIGIN }, 0.5, 18, false)
		expect(cframe.Position.X == cframe.Position.X).toBe(true)
		expect(cframe.UpVector.Y == cframe.UpVector.Y).toBe(true)
	end)
end)

describe("LauncherGooModel.core", function()
	it("starts as the jelly that landed, is squashed flat, and swells back only as the wave falls", function()
		local start = Goo.core(0, FAR, false)
		expect((start.size - Vector3.new(3, 2, 3)).Magnitude).toBeCloseTo(0, 4)
		expect(start.offset.Y).toBeCloseTo(1, 4)
		local flat = Goo.core(0.033, FAR, false)
		expect(flat.size.Y).toBeLessThan(0.7)
		expect(flat.size.X).toBeGreaterThan(5)
		expect(Goo.core(0.12, FAR, false).size.Y).toBeLessThan(1.5) -- the gap under the tall wave stays open
		expect(Goo.core(0.2, FAR, false).size.Y).toBeGreaterThan(1.7)
	end)

	it("stays low for a camera in the ring, and under Reduced Motion", function()
		for step = 0, 40 do
			expect(Goo.core(step / 40, Goo.view(5), false).size.Y).toBeLessThan(1.36)
			expect(Goo.core(step / 40, FAR, true).size.Y).toBeLessThan(2.3)
		end
	end)
end)

describe("LauncherGooModel.sheet", function()
	it("throws up one tall sheet and lower ones, all over in 0.36 s", function()
		local tallest = {}
		for i = 1, Goo.SHEETS do
			expect(Goo.sheet(i, 0, 1)).toBeNil()
			expect(Goo.sheet(i, 0.36, 1)).toBeNil()
			local top = 0
			for step = 0, 360 do
				local blob = Goo.sheet(i, step / 1000, 1)
				top = math.max(top, if blob then blob.size.Y else 0)
			end
			table.insert(tallest, top)
		end
		expect(tallest[1]).toBeGreaterThan(9)
		for i = 2, #tallest do
			expect(tallest[i]).toBeLessThan(tallest[1] * 0.75)
		end
	end)

	it("stands taller than a player for under 0.2 s", function()
		local tall = 0
		for step = 0, 360 do
			for i = 1, Goo.SHEETS do
				local blob = Goo.sheet(i, step / 1000, 1)
				if blob and blob.size.Y > 5.5 then
					tall += 1
					break
				end
			end
		end
		expect(tall).toBeLessThan(200)
	end)

	it("never reaches past the server's ring", function()
		for i = 1, Goo.SHEETS do
			for step = 0, 72 do
				local blob = Goo.sheet(i, step / 200, 1)
				expect(if blob then boxReach(blob) else 0).toBeLessThanOrEqual(RADIUS)
			end
		end
	end)

	it("stands in the puddle, not on the bare floor", function()
		local tallest = Goo.sheet(1, 0.12, 1) :: any
		expect(boxReach(tallest)).toBeLessThan(Goo.puddle(0.12, false).size.X / 2)
	end)

	it("is lower for a smaller share and gone at none", function()
		expect((Goo.sheet(1, 0.12, 0.5) :: any).size.Y).toBeLessThan((Goo.sheet(1, 0.12, 1) :: any).size.Y * 0.6)
		expect(Goo.sheet(1, 0.12, 0)).toBeNil()
	end)
end)

describe("LauncherGooModel.view", function()
	-- Which way sheet 1 and drop 1 stand, so the camera can be put in front of or behind them.
	local sheet = (Goo.sheet(1, 0.12, 1) :: any).offset
	local drop = (Goo.drop(1, 1.2, true, false) :: any).offset
	local toSheet, toDrop = Vector3.new(sheet.X, 0, sheet.Z).Unit, drop.Unit

	it("hides what stands between a near camera and the landing, and shows everything from far away", function()
		for _, distance in { 0, 5, 10 } do
			expect(Goo.share(Goo.view(distance), 1, toSheet)).toBe(0)
			expect(Goo.flies(Goo.view(distance), 1, toDrop)).toBe(false)
		end
		local beyond = Goo.share(Goo.view(5), 1, -toSheet)
		expect(beyond).toBeGreaterThan(0)
		expect(beyond).toBeLessThan(1)
		expect(Goo.flies(Goo.view(5), 1, -toDrop)).toBe(true)
		expect(Goo.flies(Goo.view(1), 1, -toDrop)).toBe(false)
		expect(Goo.share(FAR, 1, toSheet)).toBe(1)
		expect(Goo.flies(FAR, 1, toDrop)).toBe(true)
	end)

	it("never flashes at a player in the ring and never grows as they walk in", function()
		expect(Goo.view(7.9).flash).toBe(0)
		expect(FAR.flash).toBe(1)
		for step = 1, 60 do
			local near, far = Goo.view((step - 1) / 2), Goo.view(step / 2)
			expect(near.core).toBeLessThanOrEqual(far.core)
			expect(near.spray).toBeLessThanOrEqual(far.spray)
			expect(near.sparks).toBeLessThanOrEqual(far.sparks)
		end
	end)
end)

describe("LauncherGooModel.burst", function()
	local most = { sheets = 3, bridges = 2, drops = 5, spray = 6, sparks = 3 }

	it("never goes over the device's counts, nor over what a near camera may see", function()
		expect(Goo.burst(most, Goo.view(100), false)).toEqual({ Splat = 6, Spark = 3, Flash = 1 })
		expect(Goo.burst(most, Goo.view(10), false)).toEqual({ Splat = 3, Spark = 1, Flash = 0 })
		expect(Goo.burst(most, Goo.view(1), false)).toEqual({ Splat = 0, Spark = 0, Flash = 0 })
	end)

	it("is nothing at all under Reduced Motion", function()
		expect(Goo.burst(most, Goo.view(100), true)).toEqual({})
	end)
end)

describe("LauncherGooModel.drop", function()
	it("never reaches past the server's ring", function()
		for i = 1, Goo.DROPS do
			for step = 0, 120 do
				local blob = Goo.drop(i, step / 100, true, false)
				expect(if blob then ballReach(blob) else 0).toBeLessThanOrEqual(RADIUS)
			end
		end
	end)

	it("is drawn out along its path, more the faster it goes, not hung upright like an egg", function()
		for i = 1, Goo.DROPS do
			local longest, shortest = 0, math.huge
			for step = 260, 660 do
				local blob = Goo.drop(i, step / 1000, true, false) :: any
				local later = Goo.drop(i, step / 1000 + 0.001, true, false) :: any
				if later == nil or later.offset.Y < 0.01 then
					break -- on the floor
				end
				local path = (later.offset - blob.offset).Unit
				expect(blob.along:Dot(path)).toBeGreaterThan(0.99)
				longest, shortest = math.max(longest, blob.size.Z), math.min(shortest, blob.size.Z)
			end
			expect(longest).toBeGreaterThan(shortest * 1.3)
		end
	end)

	it("tears the first one off under the wave's lip while that stands: on its face it looks like an eye", function()
		for step = 0, 30 do
			local t = step / 200
			local drop, wave = Goo.drop(1, t, true, false), Goo.sheet(1, t, 1)
			if drop and wave then
				expect(drop.offset.Y).toBeLessThan(wave.offset.Y + wave.size.Y * 0.1)
			end
		end
	end)

	it("moves smoothly from tearing off to the floor", function()
		for i = 1, Goo.DROPS do
			local before: any = nil
			for step = 0, 1200 do
				local blob = Goo.drop(i, step / 1000, true, false) :: any
				if before and blob then
					expect((blob.offset - before.offset).Magnitude).toBeLessThan(0.1)
					expect((spans(blob) - spans(before)).Magnitude).toBeLessThan(0.1)
				end
				before = blob
			end
		end
	end)

	it("leaves five low blobs round the splat; the others fall into it", function()
		for i = 1, Goo.DROPS do
			local rest = Goo.drop(i, Goo.SETTLED, true, false)
			expect(rest ~= nil).toBe(i <= Goo.DOLLOPS)
			if rest then
				expect(rest.offset.Y).toBeCloseTo(0, 5)
				expect(rest.size.Y / 2).toBeLessThan(0.6)
			end
		end
	end)

	it("grows its blob out of the floor when it isn't shown flying, and under Reduced Motion", function()
		for _, calm in { false, true } do
			for i = 1, Goo.DROPS do
				for step = 0, 120 do
					local blob = Goo.drop(i, step / 100, calm, calm)
					expect(if blob then blob.offset.Y else 0).toBeCloseTo(0, 5)
				end
			end
			local shown, flown = Goo.drop(1, 1.2, calm, calm) :: any, Goo.drop(1, 1.2, true, false) :: any
			expect((shown.offset - flown.offset).Magnitude).toBeCloseTo(0, 5)
		end
	end)
end)

describe("LauncherGooModel.bridge", function()
	it("hangs between a sheet and its drop, inside the ring, and only while both are there", function()
		local seen = 0
		for i = 1, Goo.BRIDGES do
			for step = 0, 120 do
				local t = step / 200
				local blob = Goo.bridge(i, t, 1, true)
				if blob then
					seen += 1
					expect(Goo.sheet(i, t, 1)).never.toBeNil()
					expect(Goo.drop(i, t, true, false)).never.toBeNil()
					expect(ballReach(blob)).toBeLessThanOrEqual(RADIUS)
				end
				expect(Goo.bridge(i, t, 1, false)).toBeNil()
				expect(Goo.bridge(i, t, 0.35, true)).toBeNil()
			end
		end
		expect(seen).toBeGreaterThan(10)
	end)

	it("snaps before the drops fly clear, so they never look like eyes on stalks", function()
		for i = 1, Goo.BRIDGES do
			expect(Goo.bridge(i, 0.15, 1, true)).never.toBeNil()
			expect(Goo.bridge(i, 0.181, 1, true)).toBeNil()
		end
	end)
end)

describe("LauncherGooModel splat", function()
	it("spreads out inside the ring, on the floor", function()
		for _, calm in { false, true } do
			for step = 0, 60 do
				local puddle = Goo.puddle(step / 50, calm)
				expect(puddle.size.X / 2).toBeLessThanOrEqual(RADIUS)
				expect(puddle.offset.Y - puddle.size.Y / 2).toBeCloseTo(0.015, 5)
			end
			expect(Goo.puddle(Goo.SETTLED, calm).size.X).toBeGreaterThan(13)
		end
	end)

	it("has the jelly's own mound standing out of the middle", function()
		local mound, puddle = Goo.core(Goo.SETTLED, FAR, false), Goo.puddle(Goo.SETTLED, false)
		expect(mound.offset.Y + mound.size.Y / 2).toBeGreaterThan(puddle.offset.Y + puddle.size.Y / 2 + 0.2)
		expect(mound.size.X).toBeLessThan(puddle.size.X / 2)
	end)

	it("holds still from SETTLED on, so nothing moves per frame", function()
		for _, calm in { false, true } do
			for _, draw in
				{
					function(t: number): any
						return Goo.core(t, FAR, calm)
					end,
					function(t: number): any
						return Goo.puddle(t, calm)
					end,
					function(t: number): any
						return Goo.drop(1, t, true, calm)
					end,
				}
			do
				local a, b = draw(Goo.SETTLED), draw(Goo.SETTLED + 1)
				expect((a.size - b.size).Magnitude).toBeCloseTo(0, 5)
				expect((a.offset - b.offset).Magnitude).toBeCloseTo(0, 5)
			end
		end
	end)

	it("shrinks away at the end, slowly at first", function()
		expect(Goo.shrink(1)).toBeCloseTo(1, 5)
		expect(Goo.shrink(0.9)).toBeGreaterThan(0.95)
		expect(Goo.shrink(0.1)).toBeLessThan(0.25)
		expect(Goo.shrink(0)).toBeCloseTo(0, 5)
	end)
end)

describe("LauncherGooModel launch", function()
	it("spits drops out of the launcher and drips behind the jelly, both short-lived", function()
		local dir = Vector3.new(0, 1, 1).Unit
		expect(Goo.spit(1, 0.1, dir)).never.toBeNil()
		expect(Goo.spit(1, 1, dir)).toBeNil()
		expect(Goo.drip(1, PAYLOAD, 0, 18)).toBeNil()
		local drip = Goo.drip(1, PAYLOAD, 0.5, 18) :: any
		expect(drip.offset.Z).toBeLessThan(20) -- behind the jelly
	end)
end)
