--!strict
-- A played card's own part (#138): its edges charge up, it breaks into chunks, and they go into the gun.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardPlayLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardPlayLook)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local BOX_X, BOX_Y = 0.16, 0.2 -- the crosshair box, parts of half the screen (ViewmodelCard.spec)
local TAN = 0.7002 -- of half the 70 degree view

describe("CardPlayLook", function()
	it("cuts the card into chunks that cover all of it once", function()
		for _, cuts in CardPlayLook.CUTS :: { [string]: { CardPlayLook.Cut } } do
			for i = 0, 19 do
				for j = 0, 19 do
					local x, y, covers = (i + 0.5) / 20, (j + 0.5) / 20, 0
					for _, cut in cuts do
						if x > cut.x and x < cut.x + cut.w and y > cut.y and y < cut.y + cut.h then
							covers += 1
						end
					end
					expect(covers).toBe(1)
				end
			end
		end
	end)

	it("is whole with dark edges until it winds up, and burning bright as it breaks", function()
		expect(CardPlayLook.charge(0.5)).toBe(0)
		expect(CardPlayLook.charge(0.06)).toBeGreaterThan(0.1)
		expect(CardPlayLook.charge(0)).toBe(1)
	end)

	it("runs one glint across the face while it is shown", function()
		local seen, last = 0, -2
		for frame = 0, 60 do
			local at = CardPlayLook.glint(frame / 60)
			if at then
				expect(at).toBeGreaterThan(last)
				seen, last = seen + 1, at
			end
		end
		expect(seen).toBeGreaterThan(8)
		expect(CardPlayLook.glint(0)).toBeNil()
	end)

	it("flies every chunk from the card into the gun, the first as the card hits it and the last just after", function()
		for i = 1, #CardPlayLook.CUTS.pc do
			local start = CardPlayLook.flight(i, 0, -0.4, -0.2, -0.7, 0.35, -0.3, -0.92, 0.05, 0.05, false)
			assert(start, "a chunk starts at once")
			expect(start.x).toBeCloseTo(-0.35, 3)
			expect(start.y).toBeCloseTo(-0.15, 3)
			expect(start.size).toBeCloseTo(1, 3)
			local ends = 0
			for frame = 0, 60 do
				local s = frame / 240
				local at = CardPlayLook.flight(i, s, -0.4, -0.2, -0.7, 0.35, -0.3, -0.92, 0.05, 0.05, false)
				if at then
					ends = s
					if s > CardPlayLook.BREAK + 0.06 then
						expect(math.abs(at.x - 0.35)).toBeLessThan(0.25)
					end
				end
			end
			expect(ends).toBeGreaterThan(CardPlayLook.BREAK - 0.01)
			expect(ends).toBeLessThan(CardPlayLook.BREAK + 0.1)
		end
	end)

	it("keeps the card whole until it is nearly on the gun", function()
		expect(CardPlayLook.BREAK).toBeLessThan(0.04)
		for i = 1, #CardPlayLook.CUTS.pc do -- and every chunk is in before the burst is out
			expect(CardPlayLook.flight(i, CardPlayLook.BREAK + 0.05, 0, 0, -1, 1, 0, -1, 0, 0, false)).toBeNil()
		end
	end)

	it("holds the burst at its full size for 3 frames, then shrinks it away", function()
		local function size(t: number): number
			return CardPlayLook.burst(t, "FF761C", 3, false)[1].sx
		end
		expect(size(0.05)).toBeCloseTo(size(0.02), 5)
		expect(size(0.13)).toBeLessThan(0.4 * size(0.05))
	end)

	it("keeps the chunks out of the crosshair box, whatever the screen", function()
		local function check(cuts: { CardPlayLook.Cut }, tan: number, aspect: number, low: number)
			-- The card breaks left of the crosshair, anywhere from just below it to under the screen's edge (ViewmodelCard)
			local depth = 0.72
			local x, y = -0.34 * depth * tan * aspect, low * depth * tan
			local tx, ty = CardPlayLook.clear(0.36, -0.31, 0.92, tan, aspect, 0.17)
			for i, cut in cuts do
				local ox, oy = (cut.x + cut.w / 2 - 0.5) * 0.3, (0.5 - cut.y - cut.h / 2) * 0.42
				for frame = 0, 48 do
					local at =
						CardPlayLook.flight(i, frame / 240, x, y, -depth, tx, ty, -0.92, ox * 0.5, oy * 0.5, false)
					if at then
						local sx, sy = at.x / (-at.z * tan * aspect), at.y / (-at.z * tan)
						if math.abs(sx) < BOX_X and sy > -BOX_Y then
							error(`chunk {i} at {frame / 240} s on {aspect}, {tan}: {sx}, {sy}`)
						end
					end
				end
			end
		end
		for _, tan in { TAN, math.tan(math.rad(55)) } do
			for _, aspect in { 4 / 3, 16 / 9, 2.17, 21 / 9 } do
				for _, low in { -0.3, -0.7, -1.1 } do
					check(CardPlayLook.CUTS.pc, tan, aspect, low)
					check(CardPlayLook.CUTS.phone, tan, aspect, low)
				end
			end
		end
	end)

	it("keeps an after-image behind the card, and no nearer than it was", function()
		for _, was in { 0.45, 0.6, 0.74, 1.2 } do
			local times = CardPlayLook.behind(was, 0.7)
			expect(was * times).toBeGreaterThan(0.8)
			expect(times).toBeGreaterThanOrEqual(1)
		end
		expect(CardPlayLook.behind(1.2, 0.7)).toBe(1)
	end)

	it("goes straight in with Reduce Motion: no turning, no spread", function()
		local a = CardPlayLook.flight(2, 0.04, -0.4, -0.2, -0.7, 0.35, -0.3, -0.92, 0, 0, true)
		assert(a, "still on its way")
		expect(a.turn).toBe(0)
		local share = (a.x + 0.4) / 0.75
		expect(a.y).toBeCloseTo(-0.2 - 0.1 * share, 3)
	end)

	it(
		"bursts at the gun for a sixth of a second in the card's colour, with an ink edge, more for a rarer card",
		function()
			for pips = 1, 5 do
				local list = CardPlayLook.burst(0.03, "FF761C", pips, false)
				expect(list[1].name).toBe("Pop")
				expect(list[1].color).toBe(CardPlayLook.INK)
				expect(list[2].color).toBe("FF761C")
				expect(list[2].sx).toBeLessThan(list[1].sx)
				expect(list[3].sx).toBeLessThan(list[2].sx)
				if pips > 1 then
					expect(#list).toBeGreaterThan(#CardPlayLook.burst(0.03, "FF761C", pips - 1, false))
					expect(list[1].sx).toBeGreaterThan(CardPlayLook.burst(0.03, "FF761C", pips - 1, false)[1].sx)
				end
				expect(#CardPlayLook.burst(0.25, "FF761C", pips, false)).toBe(0)
				expect(#CardPlayLook.burst(-0.01, "FF761C", pips, false)).toBe(0)
			end
		end
	)

	it("moves the burst's place away from the crosshair box, only as far as it must", function()
		-- Every place a gun's side can be, on a PC, a wide phone and a tall field of view
		for _, tan in { TAN, math.tan(math.rad(55)) } do
			for _, aspect in { 4 / 3, 16 / 9, 2.17 } do
				for right = 0, 12 do
					for down = 0, 12 do
						local x0, y0 = right * 0.04, -down * 0.04
						local x, y = CardPlayLook.clear(x0, y0, 0.7, tan, aspect, 0.17)
						local bx, by = BOX_X * 0.7 * tan * aspect, -BOX_Y * 0.7 * tan
						local reach = 1.07 * 0.17 -- the biggest star's own, 5 pips
						for point = 0, 23 do
							local angle = math.rad(point * 15)
							local px, py = x + math.cos(angle) * reach, y + math.sin(angle) * reach
							if px < bx - 1e-6 and py > by + 1e-6 then
								error(`from {x0}, {y0} on {aspect}: {px}, {py} is in the box`)
							end
						end
						if x0 > bx + reach or y0 < by - reach then
							expect(x).toBe(x0)
							expect(y).toBe(y0)
						end
					end
				end
			end
		end
	end)

	it("keeps the burst off the crosshair and small enough to see past", function()
		for pips = 1, 5 do
			for frame = 0, 15 do
				for _, piece in CardPlayLook.burst(frame / 60, "FF761C", pips, false) do
					local half = math.max(piece.sx, piece.sy) -- the star is 2 studs across
					expect(half).toBeLessThan(1.25)
					-- The eight points of the star, where CardPieceFx.contact puts it on the Chicken Blaster: in studs from
					-- your eyes, at the 0.17 the gun is drawn at
					for point = 0, 7 do
						local angle, out = math.rad(piece.roll + 45 * point), if piece.name == "Pop" then half else 0
						local x = 0.256 + (piece.x + math.cos(angle) * out) * 0.17
						local y = -0.207 + (piece.y + math.sin(angle) * out) * 0.17
						local sx, sy = x / (0.733 * TAN * 16 / 9), y / (0.733 * TAN)
						if math.abs(sx) < BOX_X and sy > -BOX_Y then
							error(`{piece.id} of a {pips} pip card at frame {frame}: {sx}, {sy}`)
						end
					end
				end
			end
		end
	end)

	it("a thrown card shrinks evenly from the hand to somebody far away, never gone in a frame", function()
		local near, far, frames = 0.74, 40, math.floor(CardPlayLook.FLIGHT * 60)
		local last = math.huge
		for frame = 0, frames do
			local at = CardPlayLook.thrown(frame / frames, near, far, 4.5, false)
			local seen = at.size / (near + (far - near) * at.part)
			if last < math.huge then
				expect(seen).toBeLessThan(last)
				expect(seen / last).toBeGreaterThan(0.7)
			end
			last = seen
		end
		expect(CardPlayLook.thrown(0, near, far, 4.5, false).part).toBe(0)
		local there = CardPlayLook.thrown(1, near, far, 4.5, false)
		expect(there.part).toBeCloseTo(1, 5)
		expect(there.size).toBeCloseTo(4.5, 5)
	end)

	it("a thrown card spins, flies straight when it comes closer, and keeps still with Reduce Motion", function()
		expect(CardPlayLook.thrown(0.5, 40, 10, 1, false).part).toBeCloseTo(0.5, 5)
		expect(CardPlayLook.thrown(1, 1, 40, 1, false).turn).toBe(360)
		for step = 1, 9 do -- 30 frames a second: slow enough to see what the card is
			local was = CardPlayLook.thrown((step - 1) / 9, 1, 40, 1, false).turn
			expect(CardPlayLook.thrown(step / 9, 1, 40, 1, false).turn - was).toBeLessThan(62)
		end
		for step = 0, 10 do
			local at = CardPlayLook.thrown(step / 10, 1, 40, 1, true)
			expect(at.turn).toBe(0)
			expect(at.tip).toBe(0)
		end
	end)

	it("a thrown card never hides somebody close, and with nobody to hit stays where your hand let it go", function()
		local close = CardPlayLook.thrown(1, 0.74, 3, 4.5, false)
		expect(close.size / 3).toBeLessThanOrEqual(0.2 / 0.74 + 1e-6)
		local from = Vector3.new(-0.3, -0.1, -0.7)
		local to = CardPlayLook.past(from)
		expect(to.Z).toBeLessThan(-40)
		for step = 0, 10 do
			local at = from:Lerp(to, CardPlayLook.thrown(step / 10, from.Magnitude, to.Magnitude, 4.5, false).part)
			expect(at.X / -at.Z).toBeCloseTo(from.X / -from.Z, 4) -- no nearer to the crosshair, on any screen
		end
	end)

	it("another player's thrown card keeps its size, wherever you stand", function()
		for _, ends in { { 30, 33 }, { 33, 30 }, { 5, 60 }, { 60, 5 } } do
			expect(CardPlayLook.thrown(1, ends[1], ends[2], 1, false).size).toBeCloseTo(1, 6)
		end
	end)

	it("your thrown card is well on its way to them before the last frames, so you see where it goes", function()
		local from, to = Vector3.new(-0.35, -0.09, -0.74), Vector3.new(0, -1, -15)
		local function side(u: number): number
			local spot = CardPlayLook.thrown(u, from.Magnitude, to.Magnitude, 4.5, false)
			local at = CardPlayLook.way(Vector3.zero, from, to, u, spot.part)
			return at.X / at.Z
		end
		expect(side(0.8) / side(0)).toBeLessThan(0.45)
	end)

	it("your thrown card flies beside the crosshair and turns in at the end, so who it hits stays in sight", function()
		local from, wide, tall = Vector3.new(-0.35, -0.09, -0.74), 0.15, 0.21 -- half the card in your hand
		for _, screen in { { tan = TAN, aspect = 16 / 9 }, { tan = 0.5774, aspect = 4 / 3 } } do -- the widest and the narrowest view
			for _, studs in { 5, 10, 20, 40, 80, -5, -20, -80 } do
				local far = math.abs(studs)
				local to = Vector3.new(0, -1, -studs) -- the middle of somebody you aim at
				if studs < 0 then -- or of somebody at the top right of your screen: the card has to go past the box
					to = Vector3.new(0.9 * screen.tan * screen.aspect, 0.8 * screen.tan, -1) * far
				end
				local over = 0 -- frames at 120 a second with more than a tenth of the box covered
				for frame = 0, 36 do
					local u = frame / 36
					local spot = CardPlayLook.thrown(u, from.Magnitude, to.Magnitude, 4.5, false)
					local at = CardPlayLook.way(Vector3.zero, from, to, u, spot.part)
					local x, y = at.X / (-at.Z * screen.tan * screen.aspect), at.Y / (-at.Z * screen.tan)
					local w, h =
						wide * spot.size / (-at.Z * screen.tan * screen.aspect), tall * spot.size / (-at.Z * screen.tan)
					local across = math.max(0, math.min(BOX_X, x + w) - math.max(-BOX_X, x - w))
					local up = math.max(0, math.min(BOX_Y, y + h) - math.max(-BOX_Y, y - h))
					local covers = across * up / (4 * BOX_X * BOX_Y)
					expect(covers).toBeLessThan(if studs < 0 then 0.3 else 0.2)
					over += if covers > 0.1 then 1 else 0
				end
				expect(over / 120).toBeLessThan(if studs < 0 then 0.07 else 0.05)
				expect((CardPlayLook.way(Vector3.zero, from, to, 0, 0) - from).Magnitude).toBeLessThan(1e-3)
				expect((CardPlayLook.way(Vector3.zero, from, to, 1, 1) - to).Magnitude).toBeLessThan(1e-3)
			end
		end
	end)
end)
