--!strict
-- The play moments of the six cards whose lasting look lives elsewhere (#138).
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local CardMomentLook = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CardMomentLook)
local TouchLayout = require(StarterPlayer.StarterPlayerScripts.Client.Input.TouchLayout)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

local function shown(cardId: string, t: number, more: { [string]: any }?): { any }
	local s: { [string]: any } = { own = false, calm = false, phone = false, aspect = 1.78 }
	local changes: { [string]: any } = more or {}
	for key, value in changes do
		s[key] = value
	end
	return CardMomentLook.pieces(cardId, t, s :: any) or {}
end

local function named(pieces: { any }, name: string): { any }
	local found = {}
	for _, piece in pieces do
		if string.sub(piece.name, 1, #name) == name then
			table.insert(found, piece)
		end
	end
	return found
end

-- The Curses' are on the body they hit; the one who is hit sees only drops, checked on their own
local function everyFrame(check: (cardId: string, t: number, own: boolean) -> ())
	for cardId, long in CardMomentLook.LONG do
		if CardMomentLook.ON_TARGET[cardId] then
			continue
		end
		for frame = 0, math.floor(long * 60) - 1 do
			check(cardId, frame / 60, true)
			check(cardId, frame / 60, false)
		end
	end
end

describe("CardMomentLook", function()
	it("shows something in both views at once, and is over within 0.75 s", function()
		for cardId, long in CardMomentLook.LONG do
			expect(long).toBeLessThan(0.75)
			local views: { boolean } = if CardMomentLook.ON_TARGET[cardId] then { false } else { true, false }
			for _, own in views do
				expect(#shown(cardId, 0.05, { own = own })).toBeGreaterThan(0)
				expect(CardMomentLook.pieces(cardId, long, { own = own } :: any)).toBeNil()
			end
		end
	end)

	it("never gives a piece a broken size, and gives every piece its own id", function()
		everyFrame(function(cardId, t, own)
			local ids: { [string]: boolean } = {}
			for _, piece in shown(cardId, t, { own = own }) do
				expect(ids[piece.id]).toBeNil()
				ids[piece.id] = true
				expect(math.min(piece.sx, piece.sy, piece.sz)).toBeGreaterThan(0)
			end
		end)
	end)

	it("keeps the middle of your own screen free", function()
		everyFrame(function(cardId, t)
			for _, piece in shown(cardId, t, { own = true }) do
				expect(piece.at).toBe("screen")
				local x, y = (piece.x - 0.5) * 1.78, piece.y - 0.5
				expect(math.sqrt(x * x + y * y)).toBeGreaterThan(0.09 + 0.3 * piece.sx)
			end
		end)
	end)

	it("Reduce Motion: no flash or ring, and nothing moves", function()
		everyFrame(function(cardId, t, own)
			local first = shown(cardId, 0, { own = own, calm = true })
			local now = shown(cardId, t, { own = own, calm = true })
			expect(#first).toBeGreaterThan(0)
			expect(#now).toBe(#first)
			for i, piece in now do
				expect(piece.x).toBe(first[i].x)
				expect(piece.y).toBe(first[i].y)
				expect(piece.roll).toBe(first[i].roll)
			end
			for _, name in { "Pop", "Glint", "Ring" } do
				expect(#named(now, name)).toBe(0)
			end
		end)
	end)

	it("Banana Drop: the banana is thrown up, peels, and the peel lies flat on the floor", function()
		expect(#named(shown("BananaDrop", 0.1), "Banana")).toBe(1)
		expect(#named(shown("BananaDrop", 0.35), "Banana")).toBe(0)
		local peel = named(shown("BananaDrop", 0.62), "Peel")[1]
		expect(peel.y).toBeCloseTo(0.03, 1)
		expect(peel.roll).toBe(0)
	end)

	it("Bubble Wrap Armor: bubbles on every side of the player, fewer on phones", function()
		local all = named(shown("BubbleWrapArmor", 0.4), "Bubble")
		expect(#all).toBe(14)
		expect(#named(shown("BubbleWrapArmor", 0.4, { phone = true }), "Bubble")).toBe(8)
		local corners = { 0, 0, 0, 0 }
		for _, bubble in all do
			corners[(if bubble.x > 0 then 1 else 3) + (if bubble.z > 0 then 1 else 0)] += 1
		end
		for _, count in corners do
			expect(count).toBeGreaterThan(1)
		end
	end)

	it("Bubble Wrap Armor: your own bubbles stay off the buttons, the weapons and your hand of cards", function()
		-- Boxes as shares of the screen { left, top, right, bottom }: TouchLayout, WeaponBar, CardBarModel, KillFeed (PC), and the
		-- thumbstick as filmed on the A06 emulator
		local screens = {
			{
				w = 1280,
				h = 720,
				phone = false,
				keep = { { 0.71, 0.86, 1, 1 }, { 0, 0.46, 0.5, 1 }, { 0.7, 0.09, 1, 0.3 } },
			},
			{
				w = 844,
				h = 390,
				phone = true,
				keep = {
					{ 0.79, 0.52, 0.98, 0.95 },
					{ 0.92, 0.05, 0.98, 0.17 },
					{ 0, 0, 0.5, 0.5 },
					{ 0.09, 0.67, 0.19, 0.89 },
				},
			},
			{
				w = 568,
				h = 320,
				phone = true,
				keep = {
					{ 0.73, 0.5, 0.98, 0.95 },
					{ 0.89, 0.05, 0.98, 0.19 },
					{ 0, 0, 0.5, 0.5 },
					{ 0.09, 0.67, 0.19, 0.89 },
				},
			},
		}
		for _, screen in screens do
			local aspect = screen.w / screen.h
			local stretch = math.sqrt(1 + (0.7 * aspect) ^ 2) -- a ball at the edge is drawn this much wider
			for frame = 0, 41 do
				for _, calm in { false, true } do
					local more = { own = true, phone = screen.phone, aspect = aspect, calm = calm }
					local all = named(shown("BubbleWrapArmor", frame / 60, more), "Bubble")
					expect(#all).toBeGreaterThan(0)
					for _, bubble in all do
						local tall = 0.58 * bubble.sx -- half the model's height with its ink
						local wide = tall * stretch / aspect
						for _, box in screen.keep do
							local over = bubble.x + wide > box[1]
								and bubble.x - wide < box[3]
								and bubble.y + tall > box[2]
								and bubble.y - tall < box[4]
							expect(if over then `{bubble.id}, frame {frame}, {screen.w} px` else nil).toBeNil()
						end
					end
				end
			end
		end
	end)

	it(
		"a thrown Curse: a wide comic star in front of the body it hits, that leaves their head and legs in sight",
		function()
			for _, cardId in { "ButterFingers", "SauceTrail" } do
				local star = named(shown(cardId, 0.03), "Pop")
				expect(#star).toBe(3) -- ink, the card's colour, white
				for i, piece in star do
					expect(piece.face).toBe(true)
					expect(piece.near).toBeGreaterThan(if i == 1 then 0.9 else star[i - 1].near) -- a chest is half as deep
					expect(piece.y + piece.sy).toBeLessThan(3.8) -- the model reaches 1 from its middle; a head starts there
					expect(piece.y - piece.sy).toBeGreaterThan(1.5)
					expect(piece.sx / piece.sy).toBeGreaterThan(1.8)
				end
				-- They glow, and the game's bloom turns bright ones into one white ball: ink, the card's colour, a pale middle
				local middle = Color3.fromHex(star[3].color :: string)
				expect(math.max(middle.R, middle.G, middle.B)).toBeLessThan(0.6)
				expect(math.min(middle.R, middle.G, middle.B)).toBeGreaterThan(0.4)
				expect(star[2].sx / star[1].sx).toBeGreaterThan(0.85) -- a comic shape, not a spark: colour with a thin ink edge
				expect(star[3].sx / star[1].sx).toBeLessThan(0.5)
				-- Nearly all of it is there in the first frame, and nothing is over the crosshair for longer than 0.1 s
				expect(named(shown(cardId, 0), "Pop")[1].sx / named(shown(cardId, 0.017), "Pop")[1].sx).toBeGreaterThan(
					0.8
				)
				expect(#named(shown(cardId, 0.1), "Pop")).toBe(0)
				expect(#shown(cardId, 0.1, { calm = true })).toBe(0) -- only the look they are left with
			end
		end
	)

	it("a thrown Curse: drops fly off to every side, thick end first, never as high as the face", function()
		for _, cardId in { "ButterFingers", "SauceTrail" } do
			local early, late = named(shown(cardId, 0.05), "Dab"), named(shown(cardId, 0.25), "Dab")
			expect(#late).toBe(8)
			expect(#named(shown(cardId, 0.25, { phone = true }), "Dab")).toBe(4)
			local x, z = 0, 0
			for i, piece in late do
				local was, is = Vector2.new(early[i].x, early[i].z), Vector2.new(piece.x, piece.z)
				expect(is.Magnitude).toBeGreaterThan(was.Magnitude + 0.5)
				x, z = x + piece.x, z + piece.z
			end
			expect(math.abs(x) + math.abs(z)).toBeLessThan(1.2) -- as many to every side
			for frame = 0, math.floor(CardMomentLook.LONG[cardId] * 60) do
				local t = frame / 60
				local after = named(shown(cardId, t + 1e-3), "Dab")
				for i, piece in named(shown(cardId, t), "Dab") do
					expect(piece.y).toBeLessThan(3.2)
					if after[i] then
						local thin = CFrame.fromEulerAnglesYXZ(
							math.rad(piece.pitch),
							math.rad(piece.yaw),
							math.rad(piece.roll)
						).UpVector
						local way = Vector3.new(after[i].x - piece.x, after[i].y - piece.y, after[i].z - piece.z).Unit
						expect(thin:Dot(way)).toBeLessThan(-0.98)
					end
				end
			end
		end
	end)

	it("a thrown Curse: sauce flies further than butter, which is heavy", function()
		local function out(cardId: string): (number, number)
			local far, low = 0, math.huge
			for _, piece in named(shown(cardId, 0.25), "Dab") do
				far, low = math.max(far, Vector2.new(piece.x, piece.z).Magnitude), math.min(low, piece.y)
			end
			return far, low
		end
		local butter, butterLow = out("ButterFingers")
		local sauce, sauceLow = out("SauceTrail")
		expect(sauce).toBeGreaterThan(butter * 1.15)
		expect(butterLow).toBeLessThan(sauceLow)
	end)

	it("a thrown Curse colours the whole body it hits for a tenth of a second, for everybody but them", function()
		for cardId in CardMomentLook.ON_TARGET do
			local color, there = CardMomentLook.tint(cardId, 0, false, 10)
			local tint = Color3.fromHex(color)
			expect(math.min(tint.R, tint.G)).toBeGreaterThan(0.6) -- nothing like the white of a shot, nothing red
			expect(tint.B).toBeLessThan(0.6)
			expect(there).toBeGreaterThan(0.4)
			expect(there).toBeLessThan(0.5) -- you still see who it is
			local before = there
			for frame = 1, 5 do
				local _, now = CardMomentLook.tint(cardId, frame / 60, false, 10)
				expect(now).toBeLessThanOrEqual(before) -- one flash, no pulse
				before = now
			end
			for _, t in { -0.01, 0.1, 1 } do
				local _, gone = CardMomentLook.tint(cardId, t, false, 10)
				expect(gone).toBe(0)
			end
			local _, still = CardMomentLook.tint(cardId, 0, true, 10)
			expect(still).toBe(0)
		end
		local _, other = CardMomentLook.tint("BananaDrop", 0, false, 10)
		expect(other).toBe(0)
	end)

	it(
		"the one a thrown Curse hits: drops burst off their gun hand, low on the right, clear of the crosshair",
		function()
			for _, cardId in { "ButterFingers", "SauceTrail" } do
				for _, view in { { aspect = 1.78 }, { aspect = 2.1, phone = true } } do
					expect(#shown(cardId, 0.05, { own = true, phone = view.phone, aspect = view.aspect })).toBe(
						if view.phone then 4 else 6
					)
					for frame = 0, 14 do
						for _, piece in
							shown(cardId, frame / 60, { own = true, phone = view.phone, aspect = view.aspect })
						do
							expect(piece.name).toBe("Dab")
							expect(piece.at).toBe("screen")
							expect(piece.x).toBeGreaterThan(0.6)
							expect(piece.y).toBeGreaterThan(0.62)
							expect(piece.sx).toBeLessThan(0.5)
						end
					end
				end
				expect(#shown(cardId, 0.05, { own = true, calm = true })).toBe(0)
				expect(#shown(cardId, 0.24, { own = true })).toBe(0)
			end
		end
	)

	it("the one a thrown Curse hits: on a phone the drops keep off FIRE, JUMP, DODGE and the weapons", function()
		-- `size`: what the camera calls the view, in px; the buttons lie in it under a top bar of 58 px. A phone with a
		-- notch has a bigger picture than that: `middle` and `h` are the picture's, measured on the A06 emulator like
		-- `slots`, the right end and the top of the weapon slots
		type Screen = { size: Vector2, middle: Vector2, h: number, slots: Vector2? }
		local screens: { Screen } = {
			{
				size = Vector2.new(705, 338),
				middle = Vector2.new(352.5, 179.5),
				h = 359,
				slots = Vector2.new(444.75, 261.5),
			},
			{ size = Vector2.new(568, 320), middle = Vector2.new(284, 160), h = 320 },
			{ size = Vector2.new(844, 390), middle = Vector2.new(422, 195), h = 390 },
			{ size = Vector2.new(1024, 768), middle = Vector2.new(512, 384), h = 768 },
		}
		for _, screen in screens do
			local none = { left = 0, top = 0, right = 0, bottom = 0 }
			local buttons = TouchLayout.compute(Vector2.new(screen.size.X, screen.size.Y - 58), none)
			local aspect = screen.size.X / screen.size.Y
			for cardId in CardMomentLook.ON_TARGET do
				for frame = 0, 14 do
					for _, drop in shown(cardId, frame / 60, { own = true, phone = true, aspect = aspect }) do
						local middle = screen.middle + Vector2.new((drop.x - 0.5) * aspect, drop.y - 0.5) * screen.h
						local turn = math.rad(drop.roll)
						local long = Vector2.new(-math.sin(turn), -math.cos(turn)) * 0.14 * drop.sy * screen.h
						local across = Vector2.new(math.cos(turn), -math.sin(turn)) * 0.109 * drop.sx * screen.h
						for _, tip in { middle + long, middle - long, middle + across, middle - across } do
							for _, name in { "Fire", "Jump", "Dodge" } do
								local at = buttons[name].center + Vector2.new(0, 58)
								expect((tip - at).Magnitude).toBeGreaterThan(buttons[name].size / 2 + 6)
							end
							local slots = screen.slots
							if slots then
								expect(tip.X > slots.X + 6 or tip.Y < slots.Y - 6).toBe(true)
							end
						end
					end
				end
			end
		end
	end)

	it(
		"a thrown Curse on somebody 5 studs away: on a phone its drops show beside the ammo box and the weapons",
		function()
			-- Both on the A06, in shares of the picture's height from its middle: { left, right, top, bottom }
			local boxes = { { -0.088, 0.205, 0.107, 0.241 }, { -0.196, 0.257, 0.228, 0.42 } }
			for cardId in CardMomentLook.ON_TARGET do
				for frame = 3, 9 do
					local seen = 0
					for _, drop in named(shown(cardId, frame / 60, { phone = true }), "Dab") do
						local far = 1.4 * (5 + drop.z) -- they face you, eyes 4.5 studs up
						local x, y, hidden = drop.x / far, (4.5 - drop.y) / far, false
						for _, box in boxes do
							hidden = hidden or (x > box[1] and x < box[2] and y > box[3] and y < box[4])
						end
						seen += if hidden then 0 else 1
						expect(drop.y).toBeLessThan(3.2) -- lower than their face
					end
					expect(seen).toBeGreaterThanOrEqual(2)
				end
			end
		end
	)

	it(
		"a thrown Curse from far off: the body takes a stronger colour, as the butter and the sauce are too small",
		function()
			for cardId in CardMomentLook.ON_TARGET do
				local near, there = CardMomentLook.tint(cardId, 0, false, 15)
				local far, more = CardMomentLook.tint(cardId, 0, false, 35)
				local close, distant = Color3.fromHex(near), Color3.fromHex(far)
				expect(distant.B).toBeLessThan(close.B - 0.1) -- purer, so it is not the pale flash of a shot
				if cardId == "SauceTrail" then
					expect(distant.G).toBeGreaterThan(distant.R + 0.3)
				else
					expect(distant.R).toBeGreaterThan(distant.G + 0.1)
					expect(distant.G).toBeGreaterThan(0.7) -- butter, not orange
				end
				expect(more).toBeGreaterThan(there + 0.1)
				expect(more).toBeLessThan(0.65)
				for _, never in { { t = 0.1, calm = false }, { t = 0, calm = true } } do
					local _, left = CardMomentLook.tint(cardId, never.t, never.calm, 35)
					expect(left).toBe(0)
				end
			end
		end
	)

	it("Fast Hands: a wheel of gloves that claps together at the end", function()
		expect(#named(shown("FastHands", 0.3), "Glove")).toBe(4)
		expect(#named(shown("FastHands", 0.3, { phone = true }), "Glove")).toBe(2)
		expect(#named(shown("FastHands", 0.5), "Pop")).toBe(1)
	end)

	it("Mewing Streak: the jaw's halves snap together at 0.09 s with a glint", function()
		local apart = named(shown("MewingStreak", 0), "Chin")
		local shut = named(shown("MewingStreak", 0.09), "Chin")
		expect(apart[2].x - apart[1].x).toBeGreaterThan(2)
		expect(shut[2].x - shut[1].x).toBeCloseTo(0, 2)
		expect(#named(shown("MewingStreak", 0.05), "Glint")).toBe(0)
		expect(#named(shown("MewingStreak", 0.12), "Glint")).toBe(1)
	end)
end)
