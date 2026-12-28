--!strict
-- How the knockout pop-up and card move: in, held and out. Pure, so every moment can be checked.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local KnockoutMotion = require(StarterPlayer.StarterPlayerScripts.Client.ui.Knockouts.KnockoutMotion)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local HOLD = 1
local PIECES = { "Burst", "Face", "Plate", "Lines", "Slashes", "Star", "Sparkle", "Body" }

local function far(a: KnockoutMotion.Pose, b: KnockoutMotion.Pose): number
	return math.abs(a.x - b.x) + math.abs(a.y - b.y) + math.abs(a.scale - b.scale) + math.abs(a.turn - b.turn) / 90
end

describe("KnockoutMotion.piece", function()
	it("has every piece in its place by the time you read it", function()
		for _, name in PIECES do
			for t = 0.45, HOLD, 0.05 do
				local pose = KnockoutMotion.piece(name, t)
				expect(`{name} {t} {math.abs(pose.x) <= 0.2 and math.abs(pose.y) <= 0.08}`).toBe(`{name} {t} true`)
				expect(math.abs(pose.scale - 1)).toBeLessThanOrEqual(0.25)
			end
		end
	end)

	it("never stands still while it is up, except the words you read", function()
		for _, name in { "Burst", "Face", "Lines", "Star", "Sparkle", "Body" } do
			for t = 0.4, HOLD, 0.1 do
				local moved = 0
				for step = 1, 6 do
					moved += far(
						KnockoutMotion.piece(name, t + step / 60),
						KnockoutMotion.piece(name, t + (step - 1) / 60)
					)
				end
				expect(moved).toBeGreaterThan(0.004)
			end
		end
		expect(KnockoutMotion.piece("Plate", 0.5)).toEqual(KnockoutMotion.piece("Plate", 0.9))
	end)

	it("never lets the card's character grow much, it is cut off below the chest", function()
		for t = 0, HOLD, 1 / 60 do
			expect(KnockoutMotion.piece("Body", t).scale).toBeLessThanOrEqual(1.06)
		end
	end)

	it("starts the face and the stars small, so they burst out", function()
		for _, name in { "Face", "Star", "Sparkle" } do
			expect(KnockoutMotion.piece(name, 0).scale).toBeLessThan(0.3)
		end
	end)
end)

describe("KnockoutMotion, a streak (#315)", function()
	it("slams in softer, never past what fits, and stands still to be read", function()
		for _, most in { 1, 1.06 } do
			local biggest = 0
			for t = 0, HOLD, 1 / 120 do
				local whole = KnockoutMotion.whole(t, HOLD, most)
				biggest = math.max(biggest, whole.scale)
				if t > 0.22 then
					expect(far(whole, KnockoutMotion.whole(HOLD, HOLD, most))).toBeCloseTo(0, 5)
				end
			end
			expect(biggest).toBeLessThanOrEqual(most)
			expect(biggest).toBeGreaterThan(most - 0.02)
		end
		local first, rest = KnockoutMotion.whole(0, HOLD, 1), KnockoutMotion.whole(0.5, HOLD, 1)
		expect(first.scale).toBeLessThan(0.75)
		expect(first.x).toBeLessThan(-0.2) -- in from its side of the screen
		expect(rest.x).toBeCloseTo(0, 5)
		expect(rest.scale).toBe(1)
	end)

	it("leaves like every pop-up", function()
		local gone = KnockoutMotion.whole(HOLD + KnockoutMotion.OUT_SECONDS, HOLD, 1)
		expect(gone.away).toBeCloseTo(1)
	end)

	it("stamps the number on, big from the first frame, and it rests by 0.19 s", function()
		expect(KnockoutMotion.piece("Number", 0).scale).toBeGreaterThan(0.8)
		expect(KnockoutMotion.piece("Number", 0.07).scale).toBeGreaterThan(1.1)
		for t = 0.19, HOLD, 0.05 do
			expect(KnockoutMotion.piece("Number", t).scale).toBeCloseTo(1, 5)
		end
	end)

	it("bumps a number that counts on, and never makes it smaller: every shot can add one", function()
		expect(KnockoutMotion.piece("Count", 0).scale).toBeGreaterThan(1.2)
		for t = 0, HOLD, 0.01 do
			expect(KnockoutMotion.piece("Count", t).scale).toBeGreaterThanOrEqual(1)
		end
		expect(KnockoutMotion.piece("Count", 0.16).scale).toBeCloseTo(1, 5)
	end)
end)

describe("KnockoutMotion.whole", function()
	it("hits with the character already there", function()
		for _, name in { "Face", "Body" } do
			expect(KnockoutMotion.piece(name, 0.075).scale).toBeGreaterThan(0.9)
		end
	end)

	it("slams past its size, freezes, shakes, then only creeps closer", function()
		local hit, frozen = KnockoutMotion.whole(0.075, HOLD), KnockoutMotion.whole(0.1, HOLD)
		expect(hit.scale).toBeGreaterThan(KnockoutMotion.whole(0, HOLD).scale * 1.4)
		expect(hit.scale).toBeGreaterThan(1.05)
		expect(frozen).toEqual(hit)
		expect(hit.x).toBeLessThan(-0.1) -- it grows away from the crosshair
		local shaken = 0
		for t = 0.12, 0.3, 1 / 60 do
			shaken = math.max(shaken, math.abs(KnockoutMotion.whole(t, HOLD).y))
		end
		expect(shaken).toBeGreaterThan(0.02)
		local before = KnockoutMotion.whole(0.4, HOLD)
		for t = 0.5, HOLD, 0.1 do
			local held = KnockoutMotion.whole(t, HOLD)
			expect(held.scale).toBeGreaterThan(before.scale)
			expect(held.scale).toBeLessThanOrEqual(1.0001) -- never past its box
			expect(held.x).toBeLessThanOrEqual(0.0001)
			before = held
		end
	end)

	it("winds up and then leaves to the left, all the way", function()
		expect(KnockoutMotion.whole(HOLD + KnockoutMotion.WIND_UP, HOLD).x).toBeGreaterThan(0)
		local gone = KnockoutMotion.whole(HOLD + KnockoutMotion.OUT_SECONDS, HOLD)
		expect(gone.away).toBeCloseTo(1)
		expect(gone.away).toBeGreaterThan(KnockoutMotion.whole(HOLD + KnockoutMotion.WIND_UP, HOLD).away)
	end)
end)
