--!strict
-- The pack opening's timeline sampler (#111): which layers show at a time, and their eased pose.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Packs = StarterPlayer.StarterPlayerScripts.Client.ui.Packs
local PacksModel = require(Packs.PacksModel)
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

-- The rip: the pack comes to the middle, light climbs along its seam, the top tears off, the cards shoot out.
describe("the pack's rip", function()
	local HINTS = { "#9AA3AD", "#3B8CFF", "#A24CFF" }
	local VENDS: { [string]: number } = { VendMid = 1, VendBased = 2, VendGoated = 3 } -- how far each one's light may climb

	local function first(rows: { PacksTiming.Row }, layer: string): number
		local t = math.huge
		for _, r in rows do
			if r.layer == layer then
				t = math.min(t, r.t0)
			end
		end
		return t
	end

	it("climbs one colour at a time and never past the best card", function()
		for name, top in VENDS do
			local seen = 0
			for _, r in (PacksTiming :: any)[name] :: { PacksTiming.Row } do
				if r.layer == "Leak" then
					local hint = table.find(HINTS, r.tint :: string) or 99
					expect(hint >= seen and hint <= math.min(seen + 1, top)).toBe(true)
					seen = hint
				elseif r.tint and table.find(HINTS, r.tint) then
					expect((table.find(HINTS, r.tint) :: number) <= top).toBe(true)
				end
			end
			expect(seen).toBe(top)
		end
	end)

	it("lets no card out before the top is torn, and bursts once", function()
		for name in VENDS do
			local rows = (PacksTiming :: any)[name] :: { PacksTiming.Row }
			local burst = first(rows, "Bits")
			expect(first(rows, "Strip") < burst).toBe(true)
			for i = 1, 3 do
				expect(first(rows, `Spread{i}`) >= burst).toBe(true)
			end
			local bursts = 0
			for _, r in rows do
				bursts += if r.layer == "Bits" then 1 else 0
			end
			expect(bursts).toBe(1)
		end
	end)

	it("keeps the torn halves together and ends with the cards resting where the flips begin", function()
		for name in VENDS do
			local rows = (PacksTiming :: any)[name] :: { PacksTiming.Row }
			local length = PacksTimeline.length(rows)
			for t = first(rows, "Strip"), first(rows, "Bits"), 0.01 do
				expect(PacksTimeline.sample(rows, t, 0).PackFly).never.toBeNil()
			end
			local poses = PacksTimeline.sample(rows, length - 1e-4, 552)
			for i = 1, 3 do
				local card = assert(poses[`Spread{i}`], "card shows")
				expect(math.abs(card.x - (i - 2) * 552) < 1 and math.abs(card.y) < 1).toBe(true)
				expect(math.abs(card.sx - 0.82) < 0.01 and card.transparency < 0.01).toBe(true)
				expect(math.abs(card.rotation - PacksModel.LEAN[i]) < 0.1).toBe(true) -- thrown down, not lined up
			end
		end
	end)

	it("knocks the pack and the screen at every new colour", function()
		for name in VENDS do
			local rows, seen = (PacksTiming :: any)[name] :: { PacksTiming.Row }, 0
			for _, r in rows do
				local hint = if r.layer == "Leak" then table.find(HINTS, r.tint :: string) or 0 else 0
				if hint > seen then
					seen = hint
					local poses = PacksTimeline.sample(rows, r.t0, 0)
					expect(poses.PackFly.sx > 1.3 * poses.PackFly.sy).toBe(true)
					expect(math.abs(poses.ShakeRoot.y) >= 5).toBe(true)
				end
			end
		end
	end)

	it("hides the torn pack behind one big light, and has it gone a quarter second after", function()
		for name in VENDS do
			local rows = (PacksTiming :: any)[name] :: { PacksTiming.Row }
			local burst = first(rows, "Bits")
			for t = burst, burst + 0.045, 0.005 do -- 3 frames at 60 a second
				local light = PacksTimeline.sample(rows, t, 0).WhiteFlash
				expect(light ~= nil and light.transparency <= 0.2 and light.tint == nil).toBe(true)
			end
			expect(PacksTimeline.sample(rows, burst + 0.26, 0).PackFly).toBeNil()
		end
	end)

	it("lets its light fade in a colour: white fading over a dark room is grey", function()
		for _, name in { "VendMid", "VendBased", "VendGoated", "FlipGoated", "FlipGoatedQuick" } do
			for _, r in (PacksTiming :: any)[name] :: { PacksTiming.Row } do
				if r.layer == "WhiteFlash" and r.a1 > r.a0 then
					expect(r.tint).never.toBeNil()
				end
			end
		end
	end)

	it("drops the torn pack out of the way before the first card lands", function()
		for name in VENDS do
			local rows = (PacksTiming :: any)[name] :: { PacksTiming.Row }
			local landed = false
			for t = first(rows, "Spread1"), PacksTimeline.length(rows) - 0.01, 0.01 do
				local poses = PacksTimeline.sample(rows, t, 0)
				landed = landed or (poses.Spread1.x == -552 and poses.Spread1.y >= 0)
				if landed then
					expect(poses.PackFly).toBeNil()
				end
			end
			expect(landed).toBe(true)
		end
	end)
end)

-- One card's turn: Mid is quick, Based teases, the pack's best Goated card builds longest and hits hardest.
describe("a card's reveal", function()
	-- length, and when the card lands
	local FLIPS: { [string]: { number } } = {
		FlipMid = { 0.87, 0.24 },
		FlipBased = { 1.4, 0.6 },
		FlipGoated = { 2.8, 1.3 },
		FlipGoatedQuick = { 1.45, 0.43 },
	}
	local SLOT = 552

	local function rowsOf(name: string, layer: string): { PacksTiming.Row }
		local found: { PacksTiming.Row } = {}
		for _, r in (PacksTiming :: any)[name] :: { PacksTiming.Row } do
			if r.layer == layer then
				table.insert(found, r)
			end
		end
		return found
	end

	it("takes the agreed time and lands on the agreed moment", function()
		for name, want in FLIPS do
			expect(math.abs(PacksTimeline.length((PacksTiming :: any)[name]) - want[1]) < 1e-6).toBe(true)
			expect(math.abs(rowsOf(name, "Pop")[1].t0 - want[2]) < 1e-6).toBe(true)
		end
	end)

	it("moves the card and the room without a jump, from its slot and back to it", function()
		for name in FLIPS do
			local length = PacksTimeline.length((PacksTiming :: any)[name])
			for _, layer in { "Card", "CardCalm", "Turn", "Flood" } do
				local rows = rowsOf(name, layer)
				expect(rows[1].t0).toBe(0)
				expect(math.abs(rows[#rows].t1 - length) < 1e-6).toBe(true)
				for i = 2, #rows do
					local a, b = rows[i - 1], rows[i]
					expect({ a.t1, a.sx1, a.sy1, a.r1, a.a1, a.x1, a.y1 } :: { any }).toEqual(
						{ b.t0, b.sx0, b.sy0, b.r0, b.a0, b.x0, b.y0 } :: { any }
					)
				end
			end
			for _, t in { 0, length - 1e-4 } do
				for _, reduced in { false, true } do
					local card =
						assert(PacksTimeline.card(PacksTimeline.sample((PacksTiming :: any)[name], t, SLOT), reduced))
					expect(math.abs(card.x - SLOT) < 1 and math.abs(card.y) < 1).toBe(true)
					expect(math.abs(card.sx - 0.82) < 0.01 and math.abs(card.sy - 0.82) < 0.01).toBe(true)
				end
			end
		end
	end)

	it("shows the back until the card is edge-on, then the face, once", function()
		for name in FLIPS do
			local rows = (PacksTiming :: any)[name]
			local edge = rowsOf(name, "Edge")[1].t0
			for t = 0, PacksTimeline.length(rows) - 0.01, 0.01 do
				if math.abs(t - edge) > 0.005 then
					for _, reduced in { false, true } do
						local card = assert(PacksTimeline.card(PacksTimeline.sample(rows, t, SLOT), reduced))
						expect(card.face).toBe(t > edge)
					end
				end
			end
		end
	end)

	it("is calm with Reduce Motion: no swelling, no tilt, no turn", function()
		for name in FLIPS do
			local rows = (PacksTiming :: any)[name]
			for t = 0, PacksTimeline.length(rows) - 0.01, 0.01 do
				local card = assert(PacksTimeline.card(PacksTimeline.sample(rows, t, SLOT), true))
				expect(card.sx <= 1 and card.sx == card.sy and card.rotation == 0 and card.yaw % 180 == 0).toBe(true)
			end
		end
	end)

	it("grows the summary's cards from where the reveals leave them", function()
		local start = PacksTimeline.sample(PacksTiming.Summary, 0, 0)
		local held = PacksTimeline.sample(PacksTiming.Summary, 0.59, 0)
		for i = 1, 3 do
			local from, to = start[`Face{i}`], held[`Face{i}`]
			expect({ from.sx, from.sy, from.x, from.y }).toEqual({ 0.82, 0.82, (i - 2) * 552, 0 })
			expect({ to.sx, to.sy, to.x, to.y }).toEqual({ 0.98, 0.98, (i - 2) * 552, -58 })
			local halo = start[`Halo{i}`]
			expect({ halo.sx, halo.transparency }).toEqual({ 0.8, 0.58 }) -- as it rests beside a reveal
		end
	end)

	it("ends its glow where the resting card's halo is, so nothing blinks between cards", function()
		for name in FLIPS do
			for _, layer in { "FocusGlow", "CalmGlow" } do
				local rows = rowsOf(name, layer)
				local last = rows[#rows]
				expect({ last.sx1, last.sy1, last.a1, last.x1 } :: { any }).toEqual(
					{ 0.8, 0.8, 0.58, "slot" } :: { any }
				)
			end
		end
	end)

	it("never charges the best Goated card in the dark", function()
		for t = 0.6, 1.19, 0.01 do
			local rays = PacksTimeline.sample(PacksTiming.FlipGoated, t, SLOT).Shafts
			expect(rays ~= nil and rays.transparency <= 0.65 and rays.sx >= 0.75).toBe(true)
		end
	end)

	it(
		"lets a Based card's rays go before it is read, and keeps soft ones behind a Goated card until it leaves",
		function()
			local ends: { [string]: number } = { FlipBased = 0.95, FlipGoated = 2.8, FlipGoatedQuick = 1.45 }
			for name, gone in ends do
				local rows = rowsOf(name, "Rays")
				expect(math.abs(rows[#rows].t1 - gone) < 1e-6).toBe(true)
				expect(rows[#rows].a1).toBe(1)
			end
		end
	)

	it("pulls the best Goated card in small before it hits at full size", function()
		for t = 1.05, 1.19, 0.01 do
			expect(PacksTimeline.sample(PacksTiming.FlipGoated, t, SLOT).Card.sx <= 0.78 + 1e-6).toBe(true)
		end
		expect(PacksTimeline.sample(PacksTiming.FlipGoated, 1.3, SLOT).Card.sx).toBe(1.28)
	end)

	it("leans a Based card as it grows, then holds it still before the turn", function()
		local peak = PacksTimeline.sample(PacksTiming.FlipBased, 0.2, SLOT).Card
		expect(peak.sx).toBe(1.08)
		expect(peak.rotation).toBe(7)
		local held = PacksTimeline.sample(PacksTiming.FlipBased, 0.29, SLOT).Card
		expect(held.sx < 1).toBe(true)
		for t = 0.29, 0.34, 0.01 do
			local poses = PacksTimeline.sample(PacksTiming.FlipBased, t, SLOT)
			expect({ poses.Card.sx, poses.Card.y, poses.Card.rotation }).toEqual({ held.sx, held.y, held.rotation })
			expect(poses.Turn.rotation).toBe(0)
		end
	end)

	it("brightens its glow at most twice a card, the hit included", function()
		for name in FLIPS do
			local times, brighter = 0, false
			for _, r in rowsOf(name, "FocusGlow") do
				if r.a1 < r.a0 and not brighter then
					times += 1
				end
				if r.a1 ~= r.a0 then
					brighter = r.a1 < r.a0
				end
			end
			expect(times <= 2).toBe(true)
		end
	end)

	it("flashes at most once a card, so no pack passes 3 flashes in a second", function()
		local shortest = math.huge
		for name in FLIPS do
			local rows = rowsOf(name, "WhiteFlash")
			for i = 2, #rows do
				expect(rows[i].t0).toBe(rows[i - 1].t1) -- one flash that fades
				expect(rows[i].a0 >= rows[i - 1].a1).toBe(true)
			end
			shortest = math.min(shortest, PacksTimeline.length((PacksTiming :: any)[name]))
		end
		expect(shortest > 1 / 3).toBe(true)
	end)

	it("never moves more than 40 specks and shards at once (phone budget)", function()
		for name in PacksTiming :: any do
			local rows = (PacksTiming :: any)[name]
			for t = 0, PacksTimeline.length(rows), 0.02 do
				local moving = 0
				local poses = PacksTimeline.sample(rows, t, 0)
				for _, layer in { "Bits", "Stars", "Dust", "Motes", "Shards", "Rise" } do
					moving += if poses[layer] then poses[layer].count else 0
				end
				expect(moving <= 40).toBe(true)
			end
		end
	end)
end)
