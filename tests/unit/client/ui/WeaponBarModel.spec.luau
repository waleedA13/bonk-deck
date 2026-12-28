--!strict
-- The weapon strip's logic (#82): one slot per weapon, shown with its key when held (#177), the held one marked, and
-- the ammo split into the big count, the magazine size and the weapon's name.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local WeaponConfig = require(ReplicatedStorage.Shared.Weapons.WeaponConfig)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local TouchLayout = require(StarterPlayer.StarterPlayerScripts.Client.Input.TouchLayout)
local CalloutRules = require(StarterPlayer.StarterPlayerScripts.Client.ui.Callouts.CalloutRules)
local CardBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardBar.CardBarModel)
local HudModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.HudModel)
local WeaponBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.WeaponBarModel)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect

describe("WeaponBarModel.slots", function()
	it("has one slot per weapon in WeaponConfig.Order, showing only the held ones, keyed by slot (#177)", function()
		local slots = WeaponBarModel.slots("StarterPistol", { "StarterPistol", "NoodleSniper" })
		expect(#slots).toBe(#WeaponConfig.Order)
		for i, id in WeaponConfig.Order do
			expect(slots[i].id).toBe(id)
		end
		expect(slots[1]).toEqual({ id = "StarterPistol", key = "1", held = true, shown = true })
		expect(slots[2]).toEqual({ id = "ChickenBlaster", key = "", held = false, shown = false })
		expect(slots[3]).toEqual({ id = "NoodleSniper", key = "2", held = false, shown = true })
	end)

	it("shows the pistol alone before a weapon card", function()
		local slots = WeaponBarModel.slots("StarterPistol", { "StarterPistol" })
		expect(slots[1].shown).toBe(true)
		expect(slots[2].shown).toBe(false)
		expect(slots[3].shown).toBe(false)
	end)

	it("shows all three on keys 1 to 3 in the Practice Range", function()
		local slots = WeaponBarModel.slots("ChickenBlaster", WeaponConfig.Order)
		for i, slot in slots do
			expect(slot.key).toBe(tostring(i))
			expect(slot.shown).toBe(true)
		end
		expect(slots[2].held).toBe(true)
	end)

	it("marks nothing held for an unknown weapon", function()
		for _, slot in WeaponBarModel.slots(nil, { "StarterPistol" }) do
			expect(slot.held).toBe(false)
		end
	end)
end)

describe("WeaponBarModel sizes (#178, in screen px on a phone)", function()
	it("draws the held slot 76 x 46 and the others 60 x 36", function()
		local held = WeaponBarModel.HELD_SLOT * HudModel.MIN_SCALE
		local other = WeaponBarModel.SLOT * HudModel.MIN_SCALE
		expect(held.X).toBeCloseTo(76, 1)
		expect(held.Y).toBeCloseTo(46, 1)
		expect(other.X).toBeCloseTo(60, 1)
		expect(other.Y).toBeCloseTo(36, 1)
	end)

	it("gives every slot a tap area of at least 44 x 44 px, in the whole px a UDim offset holds", function()
		for _, small in { true, false } do
			for _, held in { true, false } do
				local tap = WeaponBarModel.tapSize(held, small, Enum.PreferredInput.Touch)
				local drawn = UDim2.fromOffset(tap.X, tap.Y)
				expect(drawn.X.Offset * HudModel.MIN_SCALE).toBeGreaterThanOrEqual(UiStyle.MinTouch)
				expect(drawn.Y.Offset * HudModel.MIN_SCALE).toBeGreaterThanOrEqual(UiStyle.MinTouch)
			end
		end
	end)
end)

describe("WeaponBarModel on touch (#304)", function()
	local MATCH = { "StarterPistol", "ChickenBlaster" }
	local RANGE = WeaponConfig.Order
	local TOP_BAR = 58 -- px of Roblox's top bar on a phone: the crosshair is the middle of the whole screen
	local PHONE = Vector2.new(568, 262) -- the smallest phone's safe area
	local A06 = Vector2.new(705, 280)
	local TABLET = Vector2.new(1024, 710)
	local TOUCH = Enum.PreferredInput.Touch
	local BOTTOM_INSET = { [PHONE] = 0, [A06] = 21, [TABLET] = 0 }

	-- where the camera looks, px from the safe area's top
	local function crosshair(safeArea: Vector2): number
		return (safeArea.Y + BOTTOM_INSET[safeArea] - TOP_BAR) / 2
	end

	-- the top of the reload box (#347), px from the safe area's top
	local function stripTop(safeArea: Vector2): number
		return safeArea.Y - (HudModel.Sizes.Margin + WeaponBarModel.TOUCH_HEIGHT) * HudModel.scale(safeArea)
	end

	-- px across where the last slot ends, on a screen with this safe area
	local function rightEdge(safeArea: Vector2, heldList: { string }): number
		local small = WeaponBarModel.small(TOUCH, heldList)
		local wide = (#heldList - 1) * WeaponBarModel.gap(TOUCH)
		for i in heldList do
			wide += WeaponBarModel.tapSize(i == 1, small, TOUCH).X
		end
		return WeaponBarModel.TOUCH_LEFT * safeArea.X + wide * HudModel.scale(safeArea)
	end

	it("draws small slots only for three weapons on touch", function()
		expect(WeaponBarModel.small(Enum.PreferredInput.Touch, RANGE)).toBe(true)
		expect(WeaponBarModel.small(Enum.PreferredInput.Touch, MATCH)).toBe(false)
		expect(WeaponBarModel.small(Enum.PreferredInput.KeyboardAndMouse, RANGE)).toBe(false)
	end)

	it("draws the agreed small sizes on a phone: 58x40 held, 44x32 not", function()
		local held = WeaponBarModel.slotSize(true, true) * HudModel.MIN_SCALE
		local other = WeaponBarModel.slotSize(false, true) * HudModel.MIN_SCALE
		expect(held.X).toBeCloseTo(58, 1)
		expect(held.Y).toBeCloseTo(40, 1)
		expect(other.X).toBeCloseTo(44, 1)
		expect(other.Y).toBeCloseTo(32, 1)
	end)

	it("shows the whole weapon in every slot: a slot too narrow for its height gets a lower picture", function()
		for _, held in { true, false } do
			local size = WeaponBarModel.slotSize(held, true)
			local height = WeaponBarModel.pictureHeight(size, 76 / 46)
			expect(size.X / (size.Y * height)).toBeCloseTo(76 / 46, 3)
			expect(WeaponBarModel.pictureHeight(WeaponBarModel.slotSize(held, false), 76 / 46)).toBeCloseTo(1, 5)
		end
	end)

	it("starts right of Roblox's thumbstick, which takes the left 40% of the screen", function()
		expect(WeaponBarModel.TOUCH_LEFT).toBeGreaterThanOrEqual(0.4)
	end)

	it("ends left of the hand on the gun on the Galaxy A06, about 66% across", function()
		expect(rightEdge(A06, MATCH) / A06.X).toBeLessThan(0.64)
		expect(rightEdge(A06, RANGE) / A06.X).toBeLessThan(0.64)
	end)

	it("keeps 8 px between two slots, in the whole px a UDim offset holds", function()
		for _, safeArea in { PHONE, A06, TABLET } do
			local drawn = UDim.new(0, WeaponBarModel.gap(TOUCH)).Offset * HudModel.scale(safeArea)
			expect(drawn).toBeGreaterThanOrEqual(8)
		end
		expect(WeaponBarModel.gap(Enum.PreferredInput.KeyboardAndMouse)).toBe(8)
	end)

	it("keeps 8 px between the raised card and the slots under it on a phone, however many cards", function()
		for _, safeArea in { PHONE, A06 } do
			local scale = HudModel.scale(safeArea)
			for _, small in { true, false } do
				local tap = WeaponBarModel.tapSize(true, small, TOUCH).Y
				local top = safeArea.Y - (HudModel.Sizes.Margin + WeaponBarModel.BOTTOM + tap) * scale
				for count = 1, CardBarModel.MAX_SHOWN do
					local _, _, raised = CardBarModel.layout(count, count, safeArea)
					expect(top - (raised.position.Y + raised.size.Y)).toBeGreaterThanOrEqual(8)
				end
			end
		end
	end)

	it("draws the reload box 104 x 48 on a phone (#347): a thumb's size, with room for two digits", function()
		local drawn = WeaponBarModel.RELOAD * HudModel.MIN_SCALE
		expect(drawn.X).toBeGreaterThanOrEqual(104)
		expect(drawn.Y).toBeGreaterThanOrEqual(48)
		expect(drawn.Y).toBeGreaterThanOrEqual(UiStyle.MinTouch)
	end)

	it("keeps 8 px between the reload box and what a tap on a slot may miss it by (#347)", function()
		for _, safeArea in { PHONE, A06, TABLET } do
			for _, small in { true, false } do
				local taps = WeaponBarModel.BOTTOM + WeaponBarModel.tapSize(true, small, TOUCH).Y
				local gap = (WeaponBarModel.RELOAD_UP - taps) * HudModel.scale(safeArea)
				expect(gap).toBeGreaterThanOrEqual(8)
			end
		end
	end)

	it("keeps the reload box off the area where the left thumb walks (#347)", function()
		for _, safeArea in { PHONE, A06, TABLET } do
			local left = WeaponBarModel.reloadLeft(safeArea.X, HudModel.scale(safeArea))
			expect(left - WeaponBarModel.TOUCH_LEFT * safeArea.X).toBeGreaterThan(30)
			local wide = WeaponBarModel.RELOAD.X * HudModel.scale(safeArea)
			expect(left + wide).toBeCloseTo(rightEdge(safeArea, MATCH), 0) -- it ends where the last slot does
		end
	end)

	it("has room for your Butter Fingers icon between the walking area and the reload box (#347)", function()
		for _, safeArea in { PHONE, A06, Vector2.new(667, 317), Vector2.new(748, 332), TABLET } do
			local scale = HudModel.scale(safeArea)
			local outline = 3 * scale
			local right = WeaponBarModel.reloadLeft(safeArea.X, scale) - WeaponBarModel.CURSE_GAP * scale
			local left = right - WeaponBarModel.CURSE_ICON * scale
			expect(left - outline).toBeGreaterThan(WeaponBarModel.TOUCH_LEFT * safeArea.X)
			expect(right + outline).toBeLessThan(WeaponBarModel.reloadLeft(safeArea.X, scale))
		end
	end)

	it("starts the reload box right of the raised card, however many cards (#347)", function()
		for _, safeArea in { PHONE, A06, Vector2.new(667, 317), Vector2.new(748, 332) } do
			local left = WeaponBarModel.reloadLeft(safeArea.X, HudModel.scale(safeArea))
			for count = 1, CardBarModel.MAX_SHOWN + 1 do
				local _, _, raised = CardBarModel.layout(count, count, safeArea)
				expect(CardBarModel.MARGIN + raised.position.X + raised.size.X).toBeLessThan(left)
			end
		end
	end)

	it("ends the reload box 8 px before the sniper's aim button, with any number of weapons (#347)", function()
		for _, safeArea in { PHONE, A06, Vector2.new(667, 317), Vector2.new(748, 332), TABLET } do
			local aim = TouchLayout.compute(safeArea, { left = 0, top = 0, right = 0, bottom = 0 }).Aim
			local wide = (WeaponBarModel.RELOAD_LEFT + WeaponBarModel.RELOAD.X) * HudModel.scale(safeArea)
			local right = WeaponBarModel.TOUCH_LEFT * safeArea.X + wide
			expect(aim.center.X - aim.size / 2 - right).toBeGreaterThanOrEqual(8)
		end
	end)

	it("keeps the reload box under a pop-up line on a phone", function()
		for _, safeArea in { PHONE, A06 } do
			local _, box = CalloutRules.place(safeArea, crosshair(safeArea))
			expect(stripTop(safeArea)).toBeGreaterThanOrEqual((box :: Rect).Max.Y)
		end
	end)

	it("stays clear of the jump button and under the crosshair", function()
		for _, safeArea in { PHONE, A06, TABLET } do
			local jump = TouchLayout.compute(safeArea, { left = 0, top = 0, right = 0, bottom = 0 }).Jump
			for _, heldList in { MATCH, RANGE } do
				expect(rightEdge(safeArea, heldList)).toBeLessThan(jump.center.X - jump.size / 2)
			end
			expect(stripTop(safeArea) - crosshair(safeArea)).toBeGreaterThan(CalloutRules.CROSSHAIR_CLEAR)
		end
	end)
end)

describe("WeaponBarModel.emptySlot", function()
	it("shows slot 2 as empty until a weapon card fills it", function()
		expect(WeaponBarModel.emptySlot({ "StarterPistol" })).toBe(true)
		expect(WeaponBarModel.emptySlot({ "StarterPistol", "NoodleSniper" })).toBe(false)
		expect(WeaponBarModel.emptySlot(WeaponConfig.Order)).toBe(false)
	end)
end)

describe("WeaponBarModel.arrival", function()
	it("flies in a card weapon the bar has not shown yet, once", function()
		local fly, seen = WeaponBarModel.arrival("", "NoodleSniper", false)
		expect(fly).toBe("NoodleSniper")
		fly, seen = WeaponBarModel.arrival(seen, "NoodleSniper", false)
		expect(fly).toBeNil()
	end)

	it("flies in the weapon that replaces another", function()
		expect((WeaponBarModel.arrival("NoodleSniper", "ChickenBlaster", false))).toBe("ChickenBlaster")
	end)

	it("forgets the weapon when the slot empties, so the next match flies it in again", function()
		local fly, seen = WeaponBarModel.arrival("NoodleSniper", "", false)
		expect(fly).toBeNil()
		expect((WeaponBarModel.arrival(seen, "NoodleSniper", false))).toBe("NoodleSniper")
	end)

	it("flies nothing in the Practice Range or for a weapon that isn't one", function()
		expect((WeaponBarModel.arrival("", "NoodleSniper", true))).toBeNil()
		expect((WeaponBarModel.arrival("", "Nope", false))).toBeNil()
		expect((WeaponBarModel.arrival("", nil, false))).toBeNil()
	end)
end)

describe("WeaponBarModel.swapTo", function()
	it("is the weapon the swap button would pick", function()
		expect(WeaponBarModel.swapTo("StarterPistol", { "StarterPistol", "NoodleSniper" })).toBe("NoodleSniper")
		expect(WeaponBarModel.swapTo("NoodleSniper", { "StarterPistol", "NoodleSniper" })).toBe("StarterPistol")
	end)

	it("is nothing with one weapon, so the button hides", function()
		expect(WeaponBarModel.swapTo("StarterPistol", { "StarterPistol" })).toBeNil()
	end)
end)

describe("WeaponBarModel.ammo", function()
	it("splits the count and the magazine size", function()
		local count, mag = WeaponBarModel.ammo(7, 12)
		expect(count).toBe("7")
		expect(mag).toBe("12")
	end)

	it("shows dashes before the server sends ammo", function()
		local count, mag = WeaponBarModel.ammo(nil, nil)
		expect(count).toBe("-")
		expect(mag).toBe("-")
	end)

	it("rounds and floors odd values to whole rounds", function()
		local count, mag = WeaponBarModel.ammo(3.7, 6.2)
		expect(count).toBe("3")
		expect(mag).toBe("6")
		expect((WeaponBarModel.ammo(-2, 6))).toBe("0")
	end)
end)

describe("WeaponBarModel.name", function()
	it("uses the weapon's display name, and nothing for an unknown id", function()
		expect(WeaponBarModel.name("NoodleSniper")).toBe(WeaponConfig.Weapons.NoodleSniper.displayName)
		expect(WeaponBarModel.name("Nope")).toBe("")
		expect(WeaponBarModel.name(nil)).toBe("")
	end)
end)

describe("WeaponBarModel.reloadState (#347)", function()
	it("is full, or has shots missing that a reload brings back", function()
		expect(WeaponBarModel.reloadState(12, 12, 0)).toBe("Full")
		expect(WeaponBarModel.reloadState(11, 12, 0)).toBe("Missing")
		expect(WeaponBarModel.reloadState(0, 12, 0)).toBe("Missing")
	end)

	it("is reloading until the server ends it, also with shots left", function()
		expect(WeaponBarModel.reloadState(7, 12, 5000)).toBe("Reloading")
		expect(WeaponBarModel.reloadState(0, 12, 5000)).toBe("Reloading")
	end)

	it("offers no reload before the server sends ammo, or with more shots than the magazine holds", function()
		expect(WeaponBarModel.reloadState(nil, nil, nil)).toBe("Full")
		expect(WeaponBarModel.reloadState(12, 8, 0)).toBe("Full")
	end)
end)

describe("WeaponBarModel.pairGap (#347)", function()
	it("moves two wide numbers closer together instead of making them smaller", function()
		expect(WeaponBarModel.pairGap("7", "12")).toBeGreaterThan(0)
		expect(WeaponBarModel.pairGap("28", "32")).toBeLessThan(WeaponBarModel.pairGap("7", "12"))
	end)
end)

describe("WeaponBarModel.lowAmmo", function()
	it("warns on the last quarter of the magazine and when empty", function()
		expect(WeaponBarModel.lowAmmo(12, 12)).toBe(false)
		expect(WeaponBarModel.lowAmmo(3, 12)).toBe(true)
		expect(WeaponBarModel.lowAmmo(0, 12)).toBe(true)
		expect(WeaponBarModel.lowAmmo(1, 4)).toBe(true)
		expect(WeaponBarModel.lowAmmo(2, 4)).toBe(false)
		expect(WeaponBarModel.lowAmmo(nil, nil)).toBe(false)
	end)
end)

describe("WeaponBarModel.showsKeys", function()
	it("hides the number keys on touch, where you tap the weapon instead", function()
		expect(WeaponBarModel.showsKeys(Enum.PreferredInput.Touch)).toBe(false)
		expect(WeaponBarModel.showsKeys(Enum.PreferredInput.KeyboardAndMouse)).toBe(true)
	end)

	it("puts each slot at the bottom of its tap area on touch, and over its key elsewhere", function()
		local touch, keys = Enum.PreferredInput.Touch, Enum.PreferredInput.KeyboardAndMouse
		for _, small in { true, false } do
			for _, held in { true, false } do
				local slot = WeaponBarModel.slotSize(held, small).Y
				local room = WeaponBarModel.tapSize(held, small, touch).Y - slot
				expect(WeaponBarModel.drop(held, small, touch)).toBeCloseTo(room)
				expect(WeaponBarModel.drop(held, small, keys)).toBe(0)
				expect(WeaponBarModel.tapSize(held, small, keys).Y - slot).toBeCloseTo(22)
			end
		end
	end)
end)
