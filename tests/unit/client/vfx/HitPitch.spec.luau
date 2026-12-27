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

	it("leaves the sound alone when there is no streak", function()
		expect(speed(nil)).toBeNil()
		expect(speed(1)).toBeNil()
	end)

	it("leaves everybody else's hits alone", function()
		expect(speed(4, 8)).toBeNil()
	end)

	it("leaves the sound alone when the count isn't a number", function()
		expect(HitPitch.speed({ attacker = ME, hitStreak = "4" }, ME)).toBeNil()
	end)
end)
