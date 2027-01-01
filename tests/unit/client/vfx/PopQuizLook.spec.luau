--!strict
-- Where each piece of the Pop Quiz popcorn is at each moment (#451).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local PopQuizLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.PopQuizLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local PHONE = 6 -- big kernels at touch quality
-- Of the body that was there, in studs from its feet
local MIDDLE, HEAD = Vector2.new(0, 3), Vector2.new(0, 4.9)

local function moments(run: (number) -> ())
	for i = 0, 60 do
		run(i / 100)
	end
end

describe("PopQuizLook.piece", function()
	it("pops out of nothing as the giant bursts, swells past its size and is gone at the end", function()
		for i = 2, #PopQuizLook.Pieces do
			local full = PopQuizLook.Pieces[i].size
			local _, first = PopQuizLook.piece(i, PopQuizLook.POP)
			local _, most = PopQuizLook.piece(i, PopQuizLook.POP + 0.08)
			local _, later = PopQuizLook.piece(i, PopQuizLook.POP + 0.25)
			local _, last = PopQuizLook.piece(i, PopQuizLook.LIFE)
			expect(first).toBe(0)
			expect(most).toBeGreaterThan(full * 1.1)
			expect(later).toBeCloseTo(full, 3)
			expect(last).toBe(0)
		end
	end)

	it(
		"is ONE giant kernel first, as big as the body it takes the place of, then one kernel among the others",
		function()
			local small = PopQuizLook.Pieces[1].size
			local _, before = PopQuizLook.piece(1, PopQuizLook.BODY - 0.01)
			expect(before).toBe(0) -- the flash is still on the body
			for t = PopQuizLook.BODY, PopQuizLook.POP - 0.01, 0.01 do
				local pose, size = PopQuizLook.piece(1, t)
				expect(size).toBeGreaterThan(small * 1.8)
				expect(pose.Y + size / 2).toBeLessThan(6) -- hides no more than a body did
				expect(pose.Y - size / 2).toBeGreaterThan(0)
				for i = 2, #PopQuizLook.Pieces do
					local _, other = PopQuizLook.piece(i, t)
					expect(other).toBe(0)
				end
			end
			local _, after = PopQuizLook.piece(1, PopQuizLook.POP + 0.1)
			expect(after).toBeCloseTo(small, 3)
			local _, last = PopQuizLook.piece(1, PopQuizLook.LIFE)
			expect(last).toBe(0)
			expect(PopQuizLook.LIFE).toBeLessThanOrEqual(0.6)
			expect(PopQuizLook.POP - PopQuizLook.BODY).toBeGreaterThan(4 / 30) -- seen on a slow phone too
		end
	)

	it("the giant goes over into the flying kernel without a jerk", function()
		local before, big = PopQuizLook.piece(1, PopQuizLook.POP - 0.001)
		local after, still = PopQuizLook.piece(1, PopQuizLook.POP + 0.001)
		expect((after.Position - before.Position).Magnitude).toBeLessThan(0.2)
		expect(after.XVector:Dot(before.XVector)).toBeGreaterThan(0.99)
		expect(math.abs(still - big)).toBeLessThan(0.2)
	end)

	it("the smile stays below a phone's round timer, which hangs over the head", function()
		for t = PopQuizLook.POP + 0.1, PopQuizLook.LIFE, 0.01 do
			local pose, size = PopQuizLook.piece(1, t)
			expect(pose.Y + size / 2).toBeLessThan(5.5)
		end
	end)

	it("the giant stays until the others show round it", function()
		local _, giant = PopQuizLook.piece(1, PopQuizLook.POP - 0.001)
		local _, still = PopQuizLook.piece(1, PopQuizLook.POP + 0.03)
		expect(still).toBeCloseTo(giant, 1)
		expect(PopQuizLook.star(PopQuizLook.POP + 0.02)).never.toBeNil()
	end)

	it("its crumbs have a light shape of their own, for a phone", function()
		for i, piece in PopQuizLook.Pieces do
			expect(piece.mesh == "Crumb").toBe(i > PopQuizLook.BIG)
		end
	end)

	it("never goes through the floor or into the eyes of whoever watches", function()
		moments(function(t)
			for i in PopQuizLook.Pieces do
				local pose = PopQuizLook.piece(i, t)
				expect(pose.Y).toBeGreaterThanOrEqual(PopQuizLook.FLOOR)
				expect(pose.Z).toBeLessThan(2.2) -- +Z is toward them
			end
		end)
	end)

	it("the first one smiles at whoever watches, all the way", function()
		expect(PopQuizLook.Pieces[1].mesh).toBe("KernelB")
		moments(function(t)
			expect((PopQuizLook.piece(1, t)).ZVector.Z).toBeGreaterThan(0.9)
		end)
		for i = 2, #PopQuizLook.Pieces do
			expect(PopQuizLook.Pieces[i].mesh).never.toBe("KernelB")
		end
	end)

	it("flies out to all sides as they see it, with a phone's few pieces too", function()
		for count, most in { [PopQuizLook.BIG] = 70, [PHONE] = 130 } do
			local ways: { number } = {}
			for i = 1, count do
				local pose = PopQuizLook.piece(i, PopQuizLook.POP + 0.1)
				table.insert(ways, math.deg(math.atan2(pose.X, pose.Y - MIDDLE.Y)) % 360)
			end
			table.sort(ways)
			local gap = ways[1] + 360 - ways[count]
			for i = 2, count do
				gap = math.max(gap, ways[i] - ways[i - 1])
			end
			expect(gap).toBeLessThan(most) -- no clumps
		end
	end)

	it("soon leaves the body's place open, then its head's: whoever stands behind it can be seen", function()
		for t = PopQuizLook.POP + 0.12, PopQuizLook.LIFE, 0.01 do
			for i = 1, PopQuizLook.BIG do
				local pose, size = PopQuizLook.piece(i, t)
				local at = Vector2.new(pose.X, pose.Y)
				expect((at - MIDDLE).Magnitude - size / 2).toBeGreaterThan(0.75)
				if t > PopQuizLook.POP + 0.16 then
					expect((at - HEAD).Magnitude - size / 2).toBeGreaterThan(0.4)
				end
			end
		end
	end)
end)

describe("PopQuizLook.star", function()
	it("jumps out behind the body and is gone before the popcorn is", function()
		expect(PopQuizLook.star(0) :: number).toBeGreaterThan(2)
		expect(PopQuizLook.star(PopQuizLook.BODY) :: number).toBeGreaterThan(PopQuizLook.star(0) :: number)
		expect(PopQuizLook.star(PopQuizLook.POP) :: number).toBeGreaterThan(3) -- its points show round the giant
		expect(PopQuizLook.star(PopQuizLook.LIFE / 2)).toBeNil()
	end)
end)
