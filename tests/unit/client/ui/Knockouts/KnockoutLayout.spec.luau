--!strict
-- Where the knockout pop-up and the "bonked by" card may be drawn: never over what they'd hide.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local CalloutRules = require(Client.ui.Callouts.CalloutRules)
local AwardsLayout = require(Client.ui.Awards.AwardsLayout)
local CardBarModel = require(Client.ui.CardBar.CardBarModel)
local HudModel = require(Client.ui.HudModel)
local KillFeedModel = require(Client.ui.KillFeed.KillFeedModel)
local KnockoutLayout = require(Client.ui.Knockouts.KnockoutLayout)
local KnockoutRules = require(Client.ui.Knockouts.KnockoutRules)
local SpectateRules = require(Client.Camera.SpectateRules)
local TouchLayout = require(Client.Input.TouchLayout)
local WeaponBarModel = require(Client.ui.WeaponBarModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

-- Safe areas under Roblox's top bar: the smallest phone, the Galaxy A06, two common phones, a tablet and PC.
local PHONES = { Vector2.new(568, 262), Vector2.new(705, 280), Vector2.new(667, 317), Vector2.new(748, 332) }
local BIG = { Vector2.new(1024, 710), Vector2.new(1280, 662), Vector2.new(1920, 1022) }
local ALL = table.move(BIG, 1, #BIG, #PHONES + 1, table.clone(PHONES))

-- Every streak look, with a number of two digits too.
local STREAKS: { KnockoutRules.Show } = {
	{ kind = "Streak", who = { 1 }, streak = 2 },
	{ kind = "Streak", who = { 1 }, streak = 3 },
	{ kind = "Streak", who = { 1 }, streak = 5 },
	{ kind = "Streak", who = { 1 }, streak = 12 },
	{ kind = "Heads", who = { 1 }, streak = 2 },
	{ kind = "Heads", who = { 1 }, streak = 12 },
	{ kind = "Double", who = { 2, 1 }, streak = 3 },
	{ kind = "Double", who = { 2, 1 }, streak = 12 },
}

local function overlaps(a: KnockoutLayout.Box, position: Vector2, size: Vector2): boolean
	local aEnd, bEnd = a.position + a.size, position + size
	return a.position.X < bEnd.X and position.X < aEnd.X and a.position.Y < bEnd.Y and position.Y < aEnd.Y
end

describe("KnockoutLayout.popUp", function()
	it("leaves the weapon slots and the reload box over them free on a phone (#347)", function()
		for _, safe in PHONES do
			local box = KnockoutLayout.popUp(safe)
			local strip = (HudModel.Sizes.Margin + WeaponBarModel.TOUCH_HEIGHT) * HudModel.scale(safe)
			expect(box.position.Y + box.size.Y).toBeLessThan(safe.Y - strip)
		end
	end)

	it("never covers a card in your hand, however many you hold", function()
		for _, safe in ALL do
			local box = KnockoutLayout.popUp(safe)
			for count = 1, CardBarModel.MAX_SHOWN do
				local size, places, lifted = CardBarModel.layout(count, count, safe)
				local inset = Vector2.new(CardBarModel.MARGIN, 0)
				expect(overlaps(box, lifted.position + inset, lifted.size)).toBe(false)
				for _, place in places do
					expect(overlaps(box, place.position + inset, size)).toBe(false)
				end
			end
		end
	end)

	it("sits between the round timer and the thumb buttons on a phone, under the feed's newest line (#315)", function()
		for _, safe in PHONES do
			local box = KnockoutLayout.popUp(safe)
			local corner = box.position + box.size
			local buttons = TouchLayout.compute(safe, { left = 0, top = 0, right = 0, bottom = 0 })
			local timer = (safe.X + HudModel.Sizes.Pill.X * HudModel.scale(safe)) / 2
			expect(box.position.X).toBeGreaterThan(timer)
			local line = KillFeedModel.layout(safe).top + KillFeedModel.LINE_HEIGHT
			expect(box.position.Y).toBeGreaterThan(line)
			expect(corner.X).toBeLessThanOrEqual(safe.X)
			for _, name in { "Fire", "Jump", "Dodge", "Swap" } do
				local button = buttons[name]
				expect(corner.Y).toBeLessThanOrEqual(button.center.Y - button.size / 2)
			end
		end
	end)

	it("keeps the crosshair free", function()
		for _, safe in ALL do
			local box = KnockoutLayout.popUp(safe)
			local left, right = box.position.X - safe.X / 2, safe.X / 2 - box.position.X - box.size.X
			expect(math.max(left, right)).toBeGreaterThanOrEqual(CalloutRules.CROSSHAIR_CLEAR)
		end
	end)

	it("has room for a face and two lines of readable text on every phone", function()
		for _, safe in ALL do
			local box = KnockoutLayout.popUp(safe)
			expect(box.size.X).toBeGreaterThanOrEqual(174) -- what the streaks were drawn for (#315)
			expect(box.size.Y).toBeGreaterThanOrEqual(58)
		end
	end)
end)

describe("KnockoutLayout.card", function()
	it("sits under the round timer and never hides the spectating bar or its tag", function()
		for _, safe in ALL do
			local box = KnockoutLayout.card(safe)
			local spectate = SpectateRules.layout(safe)
			local barTop = safe.Y - spectate.barOffset - spectate.barHeight
			expect(box.position.Y + box.size.Y).toBeLessThanOrEqual(barTop - 27) -- the tilted tag's top edge, see Spectate
			local timer = (HudModel.Sizes.Margin + HudModel.Sizes.Pill.Y) * HudModel.scale(safe)
			expect(box.position.Y).toBeGreaterThanOrEqual(timer)
		end
	end)

	it("has its place to itself on a phone: the watched player's cards wait until it is gone (#28)", function()
		local layout = (SpectateRules :: any).layout
		for _, safe in PHONES do
			expect(layout(safe, true).cardScale).toBe(0)
		end
		for _, safe in BIG do
			expect(layout(safe, true).cardScale).toBe(SpectateRules.layout(safe).cardScale) -- there the card leans clear of them
		end
	end)

	it("ends where the timer does, so the kill feed beside it stays readable", function()
		for _, safe in ALL do
			local box = KnockoutLayout.card(safe)
			expect(box.position.X + box.size.X).toBeLessThanOrEqual(
				(safe.X + HudModel.Sizes.Pill.X * HudModel.scale(safe)) / 2
			)
		end
	end)

	it("has room for a face, a 20 letter name and a gun on every phone", function()
		for _, safe in ALL do
			local box = KnockoutLayout.card(safe)
			expect(box.size.X).toBeGreaterThanOrEqual(360)
			expect(box.size.Y).toBeGreaterThanOrEqual(36)
		end
	end)
end)

describe("KnockoutLayout before the screen has a size", function()
	it("never gives a negative size", function()
		for _, box in { KnockoutLayout.popUp(Vector2.zero), KnockoutLayout.card(Vector2.zero) } do
			expect(box.size.X).toBeGreaterThanOrEqual(0)
			expect(box.size.Y).toBeGreaterThanOrEqual(0)
		end
	end)
end)

-- Every part that must be read lies inside `size` (the bursts' spikes may stick out).
local function inside(parts: KnockoutLayout.Parts, size: Vector2, names: { string })
	for _, name in names do
		local part = parts[name]
		local far = part.position + part.size
		local ok = part.position.X >= 0 and part.position.Y >= 0 and far.X <= size.X + 0.01 and far.Y <= size.Y + 0.01
		expect(`{name} at {size} {ok}`).toBe(`{name} at {size} true`)
	end
end

local LONG = string.rep("n", 20) -- the longest name Roblox allows
local MIN_TEXT = 14

local function fits(text: string, part: KnockoutLayout.Box): boolean
	return part.size.Y >= MIN_TEXT and utf8.len(text) :: number * KnockoutLayout.LETTER * MIN_TEXT <= part.size.X
end

describe("KnockoutLayout.popUpParts", function()
	it("keeps the faces and words inside the box and readable on every screen", function()
		for _, safe in ALL do
			local size = KnockoutLayout.popUp(safe).size
			local bonk = KnockoutLayout.popUpParts("Bonk", size)
			inside(bonk, size, { "Face1", "Slab", "Words", "Tag", "Name" })
			expect(fits("BONKED!", bonk.Words)).toBe(true)
			expect(fits("PuddingPal", bonk.Name)).toBe(true)
			local head = KnockoutLayout.popUpParts("Head", size)
			inside(head, size, { "Face1", "Slab", "Words", "Tag", "Name" })
			expect(fits("HEAD BONK!", head.Words)).toBe(true)
			local double = KnockoutLayout.popUpParts("Double", size)
			inside(double, size, { "Face1", "Face2", "Slab", "Words" })
			expect(fits("DOUBLE BONK!", double.Words)).toBe(true)
			expect(double.Name).toBeNil() -- two faces, no name
		end
	end)

	it("makes a head bonk bigger than a bonk and a double the biggest, where there is room", function()
		for _, safe in BIG do
			local size = KnockoutLayout.popUp(safe).size
			local bonk = KnockoutLayout.popUpParts("Bonk", size).Burst.size.X
			local head = KnockoutLayout.popUpParts("Head", size).Burst.size.X
			local double = KnockoutLayout.popUpParts("Double", size).Burst.size.X
			expect(head).toBeGreaterThan(bonk * 1.1)
			expect(double).toBeGreaterThan(head * 1.1)
		end
	end)
end)

describe("KnockoutLayout.popUpParts, streaks (#315)", function()
	-- Where a part's four corners are once the whole leans round the middle of its box.
	local function corners(part: KnockoutLayout.Box, size: Vector2, degrees: number): { Vector2 }
		local a, points = math.rad(degrees), {}
		for _, x in { 0, part.size.X } do
			for _, y in { 0, part.size.Y } do
				local v = part.position + Vector2.new(x, y) - size / 2
				local turned = Vector2.new(v.X * math.cos(a) - v.Y * math.sin(a), v.X * math.sin(a) + v.Y * math.cos(a))
				table.insert(points, turned + size / 2)
			end
		end
		return points
	end

	it("keeps every plate, burst and word in its place on every screen, leaning too", function()
		for _, safe in ALL do
			local size = KnockoutLayout.popUp(safe).size
			for _, show in STREAKS do
				local parts = KnockoutLayout.popUpParts(show.kind, size, show.streak)
				for _, name in { "Burst", "Slab", "Words", "Tag", "Name", "Number" } do
					if not parts[name] then
						continue
					end
					for _, corner in corners(parts[name], size, KnockoutLayout.tilt(show.kind, size, show.streak)) do
						-- The corners of a burst's box are empty: its points stop short of them.
						local free = (if name == "Burst" then 3 else 1) * KnockoutLayout.streakScale(size)
						local out = math.max(-corner.X, -corner.Y, corner.X - size.X, corner.Y - size.Y)
						local ok = out <= free
						expect(`{show.kind} {show.streak} {name} {size} {ok}`).toBe(
							`{show.kind} {show.streak} {name} {size} true`
						)
					end
				end
			end
		end
	end)

	-- FredokaOne's own width of a text, and what a plate has between its slanted ends.
	local function wide(text: string, size: number): number
		return AwardsLayout.em(text) * size / AwardsLayout.LINE
	end
	local function flat(plate: KnockoutLayout.Box): number
		return plate.size.X - 0.6 * plate.size.Y
	end

	it("keeps the words on their plates at 16 px or more, the number the biggest thing on it", function()
		for _, safe in ALL do
			local size = KnockoutLayout.popUp(safe).size
			for _, show in STREAKS do
				local parts = KnockoutLayout.popUpParts(show.kind, size, show.streak)
				local title, line = KnockoutRules.words(show)
				local text = KnockoutLayout.streakText(parts.Words)
				expect(text).toBeGreaterThanOrEqual(16)
				expect(wide(title, text)).toBeLessThanOrEqual(flat(parts.Slab))
				expect(parts.Words.size.X).toBeLessThanOrEqual(flat(parts.Slab) + 0.01) -- a longer translation stops there
				if line then
					local small = KnockoutLayout.streakText(parts.Name)
					expect(small).toBeGreaterThanOrEqual(16)
					expect(wide(line, small)).toBeLessThanOrEqual(flat(parts.Tag))
					expect(parts.Name.size.X).toBeLessThanOrEqual(flat(parts.Tag) + 0.01)
					expect(overlaps(parts.Name, parts.Words.position, parts.Words.size)).toBe(false)
				end
				if show.kind == "Double" then
					expect(parts.Number).toBeNil() -- the line has it
					expect(parts.Face2).never.toBeNil()
				else
					expect(parts.Number.size.Y).toBeGreaterThan(1.5 * text)
					expect(parts.Face1).toBeNil()
				end
			end
		end
	end)

	it("grows at 3 and at 5, then only the number changes", function()
		local size = KnockoutLayout.popUp(PHONES[1]).size
		local function burst(streak: number): number
			return KnockoutLayout.popUpParts("Streak", size, streak).Burst.size.X
		end
		expect(burst(3)).toBeGreaterThan(burst(2) * 1.1)
		expect(burst(4)).toBe(burst(3))
		expect(burst(5)).toBeGreaterThan(burst(3) * 1.1)
		expect(burst(12)).toBe(burst(5))
		expect(KnockoutLayout.popUpParts("Streak", size, 4).Points).toBeNil()
		expect(KnockoutLayout.popUpParts("Streak", size, 5).Points).never.toBeNil()
	end)

	it("lets one slam past its size only where there is room", function()
		for _, safe in ALL do
			local size = KnockoutLayout.popUp(safe).size
			for _, show in STREAKS do
				local most = KnockoutLayout.most(show.kind, size, show.streak) :: number
				expect(most).toBeGreaterThanOrEqual(1)
				expect(most).toBeLessThanOrEqual(1.06)
			end
			expect(KnockoutLayout.most("Bonk", size)).toBeNil()
		end
		local phone = KnockoutLayout.popUp(PHONES[1]).size
		expect(KnockoutLayout.most("Streak", phone, 2)).toBe(1.06)
		expect(KnockoutLayout.most("Streak", phone, 5)).toBeLessThan(1.03)
	end)
end)

describe("KnockoutLayout.cardParts", function()
	it("fits the character, a 20 letter name and the gun on every screen", function()
		for _, safe in ALL do
			local size = KnockoutLayout.card(safe).size
			local parts = KnockoutLayout.cardParts(size)
			inside(parts, size, { "Face1", "Tag", "Words", "Name", "Gun", "GunPlate" })
			expect(overlaps(parts.GunPlate, parts.Name.position, parts.Name.size)).toBe(false)
			expect(parts.GunPlate.size.X).toBeGreaterThanOrEqual(2 * parts.GunPlate.size.Y) -- or its ends are squeezed
			expect(fits(LONG, parts.Name)).toBe(true)
			expect(fits("BONKED BY", parts.Words)).toBe(true)
			expect(overlaps(parts.Gun, parts.Name.position, parts.Name.size)).toBe(false)
			expect(overlaps(parts.Words, parts.Name.position, parts.Name.size)).toBe(false)
		end
	end)

	it("fills a very low strip with the words and the gun, without a face in the lowest", function()
		for height = 18, 40 do
			local size = Vector2.new(360, height)
			local parts = KnockoutLayout.cardParts(size)
			inside(parts, size, { "Tag", "Words", "Name", "Gun", "GunPlate" })
			expect(`{height} {parts.Face1 ~= nil}`).toBe(`{height} {height >= 22}`)
			expect(parts.Gun.size.Y).toBeGreaterThanOrEqual(16)
			expect(parts.GunPlate.size.X).toBeGreaterThanOrEqual(2 * parts.GunPlate.size.Y)
			expect(fits("BONKED BY", parts.Words)).toBe(true)
			expect(fits(LONG, parts.Name)).toBe(true)
			expect(overlaps(parts.GunPlate, parts.Name.position, parts.Name.size)).toBe(false)
			expect(overlaps(parts.Tag, parts.Name.position, parts.Name.size)).toBe(false)
		end
	end)

	it("names the gun where there is room for its plate", function()
		for _, safe in BIG do
			local parts = KnockoutLayout.cardParts(KnockoutLayout.card(safe).size)
			expect(fits("Rubber Chicken Blaster", parts.GunName)).toBe(true)
		end
	end)
end)

describe("KnockoutLayout.tilt", function()
	it("leans only where the leaning corners stay clear of the crosshair", function()
		for _, safe in ALL do
			local box = KnockoutLayout.popUp(safe)
			local lean = math.rad(math.abs(KnockoutLayout.tilt("Bonk", box.size)))
			local width = box.size.X * math.cos(lean) + box.size.Y * math.sin(lean)
			local off = math.abs(box.position.X + box.size.X / 2 - safe.X / 2) - width / 2
			expect(off).toBeGreaterThanOrEqual(CalloutRules.CROSSHAIR_CLEAR - 0.01)
		end
		expect(KnockoutLayout.tilt("Card", Vector2.new(640, 220))).never.toBe(0)
	end)

	-- How far the lowest corner of any part hangs under the box, leaning round the box's centre.
	local function under(kind: string, parts: KnockoutLayout.Parts, size: Vector2, streak: number?): number
		local lean = math.rad(KnockoutLayout.tilt(kind, size, streak))
		local lowest = -math.huge
		for _, part in parts do
			for _, x in { part.position.X, part.position.X + part.size.X } do
				local corner = Vector2.new(x, part.position.Y + part.size.Y) - size / 2
				lowest = math.max(lowest, corner.X * math.sin(lean) + corner.Y * math.cos(lean))
			end
		end
		return lowest - size.Y / 2
	end

	it("never dips the card onto the spectating bar, or a pop-up onto your cards", function()
		for _, safe in BIG do
			local card = KnockoutLayout.card(safe).size
			expect(under("Card", KnockoutLayout.cardParts(card), card)).toBeLessThanOrEqual(0)
			local popUp = KnockoutLayout.popUp(safe)
			local _, _, hand = CardBarModel.layout(1, 1, safe)
			local room = hand.position.Y - popUp.position.Y - popUp.size.Y
			for _, kind in { "Bonk", "Head", "Double" } do
				local hangs = under(kind, KnockoutLayout.popUpParts(kind, popUp.size), popUp.size)
				expect(hangs).toBeLessThanOrEqual(room)
			end
			for _, show in STREAKS do
				local parts = KnockoutLayout.popUpParts(show.kind, popUp.size, show.streak)
				expect(under(show.kind, parts, popUp.size, show.streak)).toBeLessThanOrEqual(room)
			end
		end
	end)
end)

describe("KnockoutLayout.textSize", function()
	it("fills the height with a short name, shrinks a long one, never under 14 px", function()
		local part = { position = Vector2.zero, size = Vector2.new(200, 40) }
		expect(KnockoutLayout.textSize("Bo", part)).toBe(40)
		local long = KnockoutLayout.textSize(LONG, part)
		expect(long).toBeLessThan(40)
		expect(20 * long * KnockoutLayout.LETTER).toBeLessThanOrEqual(200)
		expect(KnockoutLayout.textSize(LONG, { position = Vector2.zero, size = Vector2.new(30, 40) })).toBe(MIN_TEXT)
	end)

	it("shrinks a name in wide letters more than one in narrow letters", function()
		local part = { position = Vector2.zero, size = Vector2.new(200, 40) }
		for _, wide in { "WWWWWWWW", string.rep(utf8.char(0x6F22), 8) } do
			expect(8 * KnockoutLayout.textSize(wide, part)).toBeLessThanOrEqual(200) -- they are about as wide as high
		end
		expect(KnockoutLayout.textSize("nnnnnnn", part)).toBe(40)
	end)

	it("takes an empty or broken name", function()
		local part = { position = Vector2.zero, size = Vector2.new(200, 40) }
		expect(KnockoutLayout.textSize("", part)).toBe(40)
		expect(KnockoutLayout.textSize("\255", part)).toBe(40)
	end)
end)
