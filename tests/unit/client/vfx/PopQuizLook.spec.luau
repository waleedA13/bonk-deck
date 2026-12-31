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
		end
	)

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

	it("flies out to all sides, with a phone's few pieces too", function()
		local ways: { number } = {}
		for i = 2, PHONE do
			local from = PopQuizLook.piece(i, PopQuizLook.POP)
			local to = PopQuizLook.piece(i, PopQuizLook.POP + 0.3)
			local out = to.Position - from.Position
			expect((out * Vector3.new(1, 0, 1)).Magnitude).toBeGreaterThan(1)
			table.insert(ways, math.atan2(out.X, out.Z))
		end
		local left, right = 0, 0
		for _, way in ways do
			left += if way < 0 then 1 else 0
			right += if way > 0 then 1 else 0
		end
		expect(math.min(left, right)).toBeGreaterThanOrEqual(2)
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
