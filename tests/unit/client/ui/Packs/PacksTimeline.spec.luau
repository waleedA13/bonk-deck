--!strict
-- The pack opening's timeline sampler (#111): which layers show at a time, and their eased pose.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Packs = StarterPlayer.StarterPlayerScripts.Client.ui.Packs
local PacksTimeline = require(Packs.PacksTimeline)
local PacksTiming = require(Packs.PacksTiming)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function row(layer: string, t0: number, t1: number, x0: number | "slot", x1: number | "slot"): PacksTiming.Row
	return {
		layer = layer,
		t0 = t0,
		t1 = t1,
		sx0 = 1,
		sy0 = 1,
		sx1 = 2,
		sy1 = 3,
		r0 = 0,
		r1 = 90,
		a0 = 1,
		a1 = 0,
		style = Enum.EasingStyle.Linear,
		dir = Enum.EasingDirection.Out,
		x0 = x0,
		y0 = 0,
		x1 = x1,
		y1 = 10,
		tint = nil,
		count = 1,
	}
end

local ROWS = { row("Card", 0, 1, "slot", 0), row("Card", 1, 2, 0, 100), row("Glow", 0.5, 1, 0, 0) }

describe("PacksTimeline.sample", function()
	it("eases every property between its row's from and to", function()
		local poses = PacksTimeline.sample(ROWS, 0.5, -552)
		local card = assert(poses.Card, "card shows")
		expect(card.sx).toBe(1.5)
		expect(card.sy).toBe(2)
		expect(card.rotation).toBe(45)
		expect(card.transparency).toBe(0.5)
		expect(card.x).toBe(-276) -- "slot" is the active card's slot offset
		expect(card.y).toBe(5)
		expect(card.u).toBe(0.5)
	end)

	it("hides a layer outside its rows and takes the new row at a boundary", function()
		expect(PacksTimeline.sample(ROWS, 0.25, 0).Glow).toBeNil()
		expect(PacksTimeline.sample(ROWS, 2, 0).Card).toBeNil()
		local atBoundary = assert(PacksTimeline.sample(ROWS, 1, 0).Card, "card shows")
		expect(atBoundary.x).toBe(0)
		expect(atBoundary.sx).toBe(1)
	end)

	it("uses the named Roblox easing", function()
		local eased = row("Card", 0, 1, 0, 100)
		eased.style = Enum.EasingStyle.Quad
		eased.dir = Enum.EasingDirection.In
		local pose = assert(PacksTimeline.sample({ eased }, 0.5, 0).Card, "card shows")
		expect(math.abs(pose.x - 25) < 1e-6).toBe(true)
	end)

	it("keeps transparency between 0 and 1 even when the easing overshoots", function()
		local back = row("Card", 0, 1, 0, 0)
		back.style = Enum.EasingStyle.Back
		back.a0, back.a1 = 1, 0
		for t = 0, 0.99, 0.03 do
			local pose = assert(PacksTimeline.sample({ back }, t, 0).Card, "card shows")
			expect(pose.transparency >= 0 and pose.transparency <= 1).toBe(true)
		end
	end)

	it("reads every row of the real timeline", function()
		for name, rows in PacksTiming :: any do
			for _, r in rows :: { PacksTiming.Row } do
				expect(r.style).never.toBeNil()
				expect(r.dir).never.toBeNil()
				expect(r.t1 > r.t0).toBe(true)
			end
			expect((next(PacksTimeline.sample(rows, 0, 0)))).never.toBeNil()
			expect(type(name)).toBe("string")
		end
	end)
end)
