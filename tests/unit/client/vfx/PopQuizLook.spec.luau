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
	for i = 0, 56 do
		run(i / 100)
	end
end

describe("PopQuizLook.piece", function()
	it("pops out of nothing, swells past its size and is gone at the end", function()
		for i = 1, #PopQuizLook.Pieces do
			local full = PopQuizLook.Pieces[i].size
			local _, first = PopQuizLook.piece(i, 0)
			local _, most = PopQuizLook.piece(i, 0.08)
			local _, later = PopQuizLook.piece(i, 0.3)
			local _, last = PopQuizLook.piece(i, PopQuizLook.LIFE)
			expect(first).toBe(0)
			expect(most).toBeGreaterThan(full * 1.1)
			expect(later).toBeCloseTo(full, 3)
			expect(last).toBe(0)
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
			local from = PopQuizLook.piece(i, 0)
			local to = PopQuizLook.piece(i, 0.3)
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
		expect(PopQuizLook.star(PopQuizLook.LIFE / 2)).toBeNil()
	end)
end)
