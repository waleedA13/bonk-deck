--!strict
-- The slow fall (#205, Gravity Is Optional): how much of gravity it takes away and the speed it holds a fall to. Real
-- physics doesn't run in specs, so `fall` below steps the rule by hand; the times on a real body were measured in Studio.
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local GlideRules = require(ReplicatedStorage.Shared.Movement.GlideRules)
local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local G = 196.2
local LEVEL_1, LEVEL_5 = 0.75, 0.81

-- Seconds a body takes from the top of its flight down `height` studs, stepped at `fps` with physics running 4 times a
-- frame. `up`: its speed at the first frame (0: it steps off a ledge). `held`: jump is held the whole time.
local function fall(height: number, cut: number, fps: number, up: number, held: boolean): number
	local state = GlideRules.new()
	local floor = up * up / (2 * G) - height
	local y, v, t, top = 0, up, 0, 0
	local dt = 1 / fps / 4
	while y > floor or v > 0 do
		local lift, speed = GlideRules.step(state, true, held, cut, y, v, G)
		v = speed or v
		for _ = 1, 4 do
			if v > 0 then
				top = t
			end
			v -= (G - lift) * dt
			y += v * dt
			t += dt
			if v < 0 and y <= floor then
				break
			end
		end
	end
	return t - top
end

-- The average over jumps that turn at different points of a frame.
local function jumpFall(height: number, cut: number, fps: number, held: boolean): number
	local sum = 0
	for i = 0, 29 do
		sum += fall(height, cut, fps, math.sqrt(2 * G * height) * (1 - 0.004 * i), held)
	end
	return sum / 30
end

describe("GlideRules.cut", function()
	it("passes a card's share through and turns anything odd into 0", function()
		expect(GlideRules.cut(0.75)).toBe(0.75)
		expect(GlideRules.cut(0)).toBe(0)
		expect(GlideRules.cut(-1)).toBe(0)
		expect(GlideRules.cut(0 / 0)).toBe(0)
		expect(GlideRules.cut("0.75")).toBe(0)
		expect(GlideRules.cut(nil)).toBe(0)
	end)

	it("never lets a fall stop: at most MaxCut", function()
		expect(GlideRules.Config.MaxCut).toBe(0.9)
		expect(GlideRules.cut(1)).toBe(0.9)
		expect(GlideRules.cut(math.huge)).toBe(0.9)
	end)
end)

describe("GlideRules.step", function()
	it("leaves a sixteenth of gravity while jump is held in a fall (level 1)", function()
		local state = GlideRules.new()
		GlideRules.step(state, true, true, LEVEL_1, 10, 0, G)
		local lift = GlideRules.step(state, true, true, LEVEL_1, 9.9, -0.1, G)
		expect(G - lift).toBeCloseTo(G / 16, 6)
	end)

	it("does nothing on the ground, on the way up, without jump held or without the card", function()
		local cases: { { any } } = {
			{ false, true, LEVEL_1, -20 }, -- not in Freefall: on the ground or jumping
			{ true, true, LEVEL_1, 20 }, -- going up
			{ true, false, LEVEL_1, -20 }, -- jump not held, or a body that may not glide (spinning, knocked out)
			{ true, true, 0, -20 }, -- no card
		}
		for _, case in cases do
			local state = GlideRules.new()
			GlideRules.step(state, true, true, LEVEL_1, 10, 0, G)
			local lift, speed = GlideRules.step(state, case[1], case[2], case[3], 5, case[4], G)
			expect(lift).toBe(0)
			expect(speed).toBeNil()
		end
	end)

	it("makes a fall take 4 times as long, on a slow phone as on a fast PC", function()
		for _, fps in { 30, 60, 240 } do
			for height, seconds in { [7.2] = 0.271, [18] = 0.428 } do -- a normal jump, and the 18 stud flight cap
				local slowed = 4 * seconds -- 1.08 s and 1.71 s
				expect(math.abs(fall(height, LEVEL_1, fps, 0, false) - seconds)).toBeLessThan(0.03)
				expect(math.abs(fall(height, LEVEL_1, fps, 0, true) - slowed)).toBeLessThan(0.03)
				expect(math.abs(jumpFall(height, LEVEL_1, fps, true) - slowed)).toBeLessThan(0.06) -- 5% short at 30 fps
			end
		end
	end)

	it("makes it about 5.3 times as long at level 5", function()
		expect(math.abs(fall(7.2, LEVEL_5, 60, 0, true) - 5.263 * 0.271)).toBeLessThan(0.03)
	end)

	it("cuts a fall that is already fast to a quarter of its speed when jump goes down late", function()
		local state = GlideRules.new()
		GlideRules.step(state, true, false, LEVEL_1, 18, 0, G)
		local full = math.sqrt(2 * G * 10)
		local _, speed = GlideRules.step(state, true, true, LEVEL_1, 8, -full, G)
		expect(speed).toBeCloseTo(-full / 4, 4)
	end)

	it("gives nothing extra for tapping jump: the speed is the same as holding it", function()
		local state = GlideRules.new()
		GlideRules.step(state, true, false, LEVEL_1, 18, 0, G)
		local slow = math.sqrt(2 * G * 10) / 4
		for _ = 1, 5 do
			GlideRules.step(state, true, false, LEVEL_1, 8, -slow, G)
			local _, speed = GlideRules.step(state, true, true, LEVEL_1, 8, -slow, G)
			expect(speed == nil or math.abs(speed + slow) < 1e-6).toBe(true)
		end
	end)

	it("slows a fall it first sees at full speed to a quarter, never to a stop", function()
		-- a card played from the hand in mid-fall, with jump already held
		local _, speed = GlideRules.step(GlideRules.new(), true, true, LEVEL_1, 10, -60, G)
		expect(speed).toBeCloseTo(-15, 4)
	end)

	it("never hangs in the air after a teleport up in the middle of a fall", function()
		local state = GlideRules.new()
		GlideRules.step(state, true, true, LEVEL_1, 5, 0, G)
		GlideRules.step(state, true, true, LEVEL_1, 4, -5, G)
		GlideRules.step(state, true, true, LEVEL_1, 20, -5, G) -- moved up, still falling: the fall starts here
		local _, speed = GlideRules.step(state, true, true, LEVEL_1, 19, -60, G)
		expect(speed).toBeCloseTo(-math.sqrt(2 * G * 1) / 4, 4)
	end)

	it("counts a fall from its own top: an air jump or a landing starts a new one", function()
		for _, startsOver in { { true, 20 }, { false, 0 } } :: { { any } } do
			local state = GlideRules.new()
			GlideRules.step(state, true, true, LEVEL_1, 18, 0, G)
			GlideRules.step(state, true, true, LEVEL_1, 8, -10, G)
			GlideRules.step(state, startsOver[1], true, LEVEL_1, 8, startsOver[2], G)
			local _, speed = GlideRules.step(state, true, true, LEVEL_1, 7, -60, G)
			expect(speed).toBeCloseTo(-math.sqrt(2 * G * 1) / 4, 4)
		end
	end)
end)

return nil
