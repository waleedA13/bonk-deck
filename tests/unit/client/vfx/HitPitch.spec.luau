--!strict
-- Your hits in a row (#315): each sounds a semitone higher, five steps at most, and a miss starts over.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local HitPitch = require(StarterPlayer.StarterPlayerScripts.Client.vfx.HitPitch)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local ME = 7

local function speed(hitStreak: number?, attacker: number?): number?
	return HitPitch.speed({ attacker = attacker or ME, hitStreak = hitStreak }, ME)
end

describe("HitPitch.speed", function()
	it("raises each hit in a row by one semitone", function()
		expect(speed(2)).toBeCloseTo(2 ^ (1 / 12), 5)
		expect(speed(3)).toBeCloseTo(2 ^ (2 / 12), 5)
		expect(speed(6)).toBeCloseTo(2 ^ (5 / 12), 5)
	end)

	it("stops climbing after five steps", function()
		expect(speed(7)).toBe(speed(6))
		expect(speed(200)).toBe(speed(6))
	end)

	-- With its random pitch (up to 1.06) the first hit could sound as high as the second (1.059).
	it("plays your first hit at the sound's own pitch, so the second is always higher", function()
		expect(speed(nil)).toBe(1)
		expect(speed(1)).toBe(1)
	end)

	it("leaves everybody else's hits alone", function()
		expect(speed(4, 8)).toBeNil()
	end)

	it("counts no streak from something that isn't a number", function()
		expect(HitPitch.speed({ attacker = ME, hitStreak = "4" }, ME)).toBe(1)
	end)
end)
