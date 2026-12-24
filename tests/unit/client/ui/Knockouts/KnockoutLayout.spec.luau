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
			local box = KnockoutLayout.popUp(safe)
			expect(box.position.X).toBeGreaterThan(103) -- Roblox's stick ring: 29 to 103 px from the safe edge
			local strip = (92 + HudModel.Sizes.Margin) * HudModel.scale(safe) -- WeaponBar.SIZE.Y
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

	it("keeps the crosshair free", function()
		for _, safe in ALL do
			local box = KnockoutLayout.popUp(safe)
			expect(box.position.X + box.size.X).toBeLessThanOrEqual(safe.X / 2 - CalloutRules.CROSSHAIR_CLEAR)
		end
	end)

	it("has room for a face and two lines of readable text on every phone", function()
		for _, safe in ALL do
			local box = KnockoutLayout.popUp(safe)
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
		for _, box in { KnockoutLayout.popUp(Vector2.zero), KnockoutLayout.card(Vector2.zero) } do
			expect(box.size.X).toBeGreaterThanOrEqual(0)
			expect(box.size.Y).toBeGreaterThanOrEqual(0)
		end
	end)
end)
