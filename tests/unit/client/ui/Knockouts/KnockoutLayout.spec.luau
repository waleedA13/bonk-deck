--!strict
-- Where the knockout pop-up and the "bonked by" card may be drawn: never over what they'd hide.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Client = StarterPlayer.StarterPlayerScripts.Client
local CalloutRules = require(Client.ui.Callouts.CalloutRules)
local CardBarModel = require(Client.ui.CardBar.CardBarModel)
local HudModel = require(Client.ui.HudModel)
local KnockoutLayout = require(Client.ui.Knockouts.KnockoutLayout)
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

local function overlaps(a: KnockoutLayout.Box, position: Vector2, size: Vector2): boolean
	local aEnd, bEnd = a.position + a.size, position + size
	return a.position.X < bEnd.X and position.X < aEnd.X and a.position.Y < bEnd.Y and position.Y < aEnd.Y
end

describe("KnockoutLayout.popUp", function()
	it("stays right of the move stick and above the weapon strip on a phone", function()
		for _, safe in PHONES do
			local box = KnockoutLayout.popUp(safe, safe.X / 2)
			expect(box.position.X).toBeGreaterThan(103) -- Roblox's stick ring: 29 to 103 px from the safe edge
			local scale = HudModel.scale(safe)
			local strip = (92 + HudModel.Sizes.Margin) * scale -- the weapon slots and the room above them
			expect(box.position.Y + box.size.Y).toBeLessThan(safe.Y - strip)
		end
	end)

	it("ends before the reload box, also with a notch on one side (#347)", function()
		for _, safe in PHONES do
			local reload = WeaponBarModel.reloadLeft(safe.X, HudModel.scale(safe))
			for _, notch in { -47, 0, 47 } do
				local box = KnockoutLayout.popUp(safe, (safe.X + notch) / 2)
				expect(box.position.X + box.size.X).toBeLessThan(reload)
			end
		end
	end)

	it("leaves your Butter Fingers icon free, on the smallest phone all but its outline (#347)", function()
		for _, safe in PHONES do
			local box = KnockoutLayout.popUp(safe, safe.X / 2)
			local over = box.position.X + box.size.X - WeaponBarModel.curseLeft(safe.X, HudModel.scale(safe))
			expect(over).toBeLessThan(if safe.X == 568 then 1 else 0)
		end
	end)

	it("never covers a card in your hand, however many you hold", function()
		for _, safe in ALL do
			local box = KnockoutLayout.popUp(safe, safe.X / 2, true)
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

	it("sits between the round timer and the thumb buttons on a phone with hands on (#109)", function()
		for _, safe in PHONES do
			local box = KnockoutLayout.popUp(safe, safe.X / 2, true)
			local corner = box.position + box.size
			local buttons = TouchLayout.compute(safe, { left = 0, top = 0, right = 0, bottom = 0 })
			local timer = (safe.X + HudModel.Sizes.Pill.X * HudModel.scale(safe)) / 2
			expect(box.position.X).toBeGreaterThan(timer)
			expect(box.position.Y).toBeGreaterThanOrEqual(0)
			expect(corner.X).toBeLessThanOrEqual(safe.X)
			for _, name in { "Fire", "Jump", "Dodge", "Swap" } do
				local button = buttons[name]
				expect(corner.Y).toBeLessThanOrEqual(button.center.Y - button.size / 2)
			end
			expect(box.size.X).toBeGreaterThanOrEqual(130) -- a face and two lines of readable text
			expect(box.size.Y).toBeGreaterThanOrEqual(44)
		end
	end)

	it("keeps the crosshair free", function()
		for _, safe in ALL do
			local box = KnockoutLayout.popUp(safe, safe.X / 2)
			expect(box.position.X + box.size.X).toBeLessThanOrEqual(safe.X / 2 - CalloutRules.CROSSHAIR_CLEAR)
		end
	end)

	it("follows the crosshair when a notch on one side moves it off the safe area's middle", function()
		for _, safe in PHONES do
			local crosshair = safe.X / 2 - 14
			local box = KnockoutLayout.popUp(safe, crosshair)
			expect(box.position.X + box.size.X).toBeLessThanOrEqual(crosshair - CalloutRules.CROSSHAIR_CLEAR)
		end
	end)

	it("has room for a face and two lines of readable text on every phone", function()
		for _, safe in ALL do
			local box = KnockoutLayout.popUp(safe, safe.X / 2)
			expect(box.size.X).toBeGreaterThanOrEqual(130)
			expect(box.size.Y).toBeGreaterThanOrEqual(44)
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
		for _, box in { KnockoutLayout.popUp(Vector2.zero, 0), KnockoutLayout.card(Vector2.zero) } do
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
			local size = KnockoutLayout.popUp(safe, safe.X / 2).size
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
			local size = KnockoutLayout.popUp(safe, safe.X / 2).size
			local bonk = KnockoutLayout.popUpParts("Bonk", size).Burst.size.X
			local head = KnockoutLayout.popUpParts("Head", size).Burst.size.X
			local double = KnockoutLayout.popUpParts("Double", size).Burst.size.X
			expect(head).toBeGreaterThan(bonk * 1.1)
			expect(double).toBeGreaterThan(head * 1.1)
		end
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
			local box = KnockoutLayout.popUp(safe, safe.X / 2)
			local lean = math.rad(math.abs(KnockoutLayout.tilt("Bonk", box.size)))
			local width = box.size.X * math.cos(lean) + box.size.Y * math.sin(lean)
			local right = box.position.X + (box.size.X + width) / 2
			expect(right).toBeLessThanOrEqual(safe.X / 2 - CalloutRules.CROSSHAIR_CLEAR + 0.01)
		end
		expect(KnockoutLayout.tilt("Card", Vector2.new(640, 220))).never.toBe(0)
	end)

	-- How far the lowest corner of any part hangs under the box, leaning round the box's centre.
	local function under(kind: string, parts: KnockoutLayout.Parts, size: Vector2): number
		local lean = math.rad(KnockoutLayout.tilt(kind, size))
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
			local popUp = KnockoutLayout.popUp(safe, safe.X / 2)
			local _, _, hand = CardBarModel.layout(1, 1, safe)
			local room = hand.position.Y - popUp.position.Y - popUp.size.Y
			for _, kind in { "Bonk", "Head", "Double" } do
				local hangs = under(kind, KnockoutLayout.popUpParts(kind, popUp.size), popUp.size)
				expect(hangs).toBeLessThanOrEqual(room)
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
