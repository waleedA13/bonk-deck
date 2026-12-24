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
local PIECES = { "Burst", "Face", "Plate", "Tag", "Lines", "Slashes", "Star", "Sparkle", "Gun", "Body" }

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
		for _, name in { "Burst", "Face", "Lines", "Star", "Sparkle", "Gun", "Body" } do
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

	it("never lets the card's character grow past the slab it stands behind", function()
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

describe("KnockoutMotion.whole", function()
	it("slams in big, shakes, then only creeps closer", function()
		expect(KnockoutMotion.whole(0, HOLD).scale).toBeGreaterThan(1.3)
		local shaken = 0
		for t = 0.07, 0.3, 1 / 60 do
			shaken = math.max(shaken, math.abs(KnockoutMotion.whole(t, HOLD).x))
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

describe("KnockoutMotion.flying", function()
	it("throws the loose stars out of the burst, never far to the right where the crosshair is", function()
		for i = 1, KnockoutMotion.FLYING do
			expect(far(KnockoutMotion.flying(i, 0.4), KnockoutMotion.flying(i, 0.1))).toBeGreaterThan(0.2)
			for t = 0, KnockoutMotion.FLY_SECONDS, 0.05 do
				expect(KnockoutMotion.flying(i, t).x).toBeLessThanOrEqual(0.7)
			end
			expect(KnockoutMotion.flying(i, KnockoutMotion.FLY_SECONDS).scale).toBeCloseTo(0)
		end
	end)
end)
