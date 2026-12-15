--!strict
-- Spectator camera rules (#19): when it runs, who can be watched, next and previous, and the eye view.
local StarterPlayer = game:GetService("StarterPlayer")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local SpectateRules = require(StarterPlayer.StarterPlayerScripts.Client.Camera.SpectateRules)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local ME = 1001

describe("SpectateRules.active", function()
	it("doesn't start with nobody to watch, so the round winner never spectates", function()
		expect(SpectateRules.active("Round", false, false, false)).toBe(false)
		expect(SpectateRules.active("Round", false, true, false)).toBe(true) -- already watching: hold the view
	end)

	it("runs in a round once you are out of it", function()
		expect(SpectateRules.active("Round", false, false, true)).toBe(true)
		expect(SpectateRules.active("Round", true, false, true)).toBe(false)
		expect(SpectateRules.active("Round", true, true, true)).toBe(false) -- your new character: camera handed back
	end)

	it("keeps watching through the draft only if it was already watching", function()
		expect(SpectateRules.active("Draft", false, true, true)).toBe(true)
		expect(SpectateRules.active("Draft", false, false, true)).toBe(false)
	end)

	it("stops at match end and in the intermission", function()
		expect(SpectateRules.active("MatchEnd", false, true, true)).toBe(false)
		expect(SpectateRules.active("Intermission", false, true, true)).toBe(false)
		expect(SpectateRules.active(nil, false, true, true)).toBe(false)
	end)
end)

describe("SpectateRules.targets", function()
	it("lists everyone else still in the round, by id, never you", function()
		local list = SpectateRules.targets({
			{ id = 30, inRound = true },
			{ id = ME, inRound = true },
			{ id = 20, inRound = false },
			{ id = 10, inRound = true },
		}, ME)
		expect(list).toEqual({ 10, 30 })
	end)

	it("is empty when nobody else is standing", function()
		expect(#SpectateRules.targets({ { id = ME, inRound = false } }, ME)).toBe(0)
	end)
end)

describe("SpectateRules.cycle and keep", function()
	local options = { 10, 20, 30 }

	it("steps next and previous and wraps at both ends", function()
		expect(SpectateRules.cycle(options, 10, 1)).toBe(20)
		expect(SpectateRules.cycle(options, 30, 1)).toBe(10)
		expect(SpectateRules.cycle(options, 10, -1)).toBe(30)
	end)

	it("starts at the first option when the current one is gone", function()
		expect(SpectateRules.cycle(options, 99, 1)).toBe(10)
		expect(SpectateRules.cycle({}, 10, 1)).toBe(nil)
	end)

	it("keeps the watched player while they stand and moves on when they are out or leave", function()
		expect(SpectateRules.keep(options, 20)).toBe(20)
		expect(SpectateRules.keep({ 10, 30 }, 20)).toBe(10)
		expect(SpectateRules.keep({}, 20)).toBe(nil)
	end)
end)

describe("SpectateRules.eye", function()
	it("sits at the head and looks the way the body faces, level", function()
		local cf = SpectateRules.eye(Vector3.new(0, 5, 0), Vector3.new(1, -0.5, 0))
		expect(cf.Position).toEqual(Vector3.new(0, 5, 0))
		expect(cf.LookVector:FuzzyEq(Vector3.new(1, 0, 0), 1e-4)).toBe(true)
	end)

	it("falls back to a level view when the body points straight up or down (a ragdoll)", function()
		local cf = SpectateRules.eye(Vector3.new(0, 5, 0), Vector3.new(0, 1, 0))
		expect(math.abs(cf.LookVector.Y) < 1e-4).toBe(true)
	end)
end)

describe("SpectateRules.smoothing", function()
	it("is 0 with no time passed and approaches 1, never past it", function()
		expect(SpectateRules.smoothing(0, 12)).toBe(0)
		local a = SpectateRules.smoothing(1 / 60, 12)
		expect(a > 0 and a < 1).toBe(true)
		expect(SpectateRules.smoothing(10, 12) <= 1).toBe(true)
	end)
end)
