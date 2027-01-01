--!strict
-- The toaster on the "bonked by" card (#451). How it looks is checked by eye in Studio on PC and in the phone emulator.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local ShopItems = require(ReplicatedStorage.Shared.Shop.ShopItems)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local KnockoutRules = require(StarterPlayer.StarterPlayerScripts.Client.ui.Knockouts.KnockoutRules)
local KnockoutToast = require(StarterPlayer.StarterPlayerScripts.Client.ui.Knockouts.KnockoutToast)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local BIG = Vector2.new(320, 215) -- a small laptop's card
local LOW = Vector2.new(34, 34) -- the smallest phone's
local TRAY_UP = 0.1 -- of the front picture's height: the tray's underside, over the feet

local holder: Folder
local across: number

beforeEach(function()
	holder = Instance.new("Folder")
end)
afterEach(function()
	holder:Destroy()
end)

local function draw(size: Vector2, named: boolean): Frame
	return KnockoutToast.draw(holder, Vector2.new(3, 5), size, named, function(parent, px)
		across = px
		local face = Instance.new("ImageLabel")
		face.Name = "Face1"
		face.Parent = parent
	end)
end

local function piece(frame: Frame, name: string): GuiObject
	return frame:FindFirstChild(name) :: GuiObject
end

describe("KnockoutToast.pose", function()
	it(
		"keeps the slice in the toaster until the lever springs up, and is at rest before you can read the name",
		function()
			expect(KnockoutToast.pose(0).out).toBe(0)
			expect(KnockoutToast.pose(KnockoutToast.POP - 0.02).out).toBeCloseTo(0)
			expect(KnockoutToast.pose(KnockoutToast.POP - 0.02).lever).toBeCloseTo(1)
			expect(KnockoutToast.pose(0.37).out).toBeCloseTo(1.5)
			local rest = { lever = 0, squash = 1, out = 0.97, tilt = 8, goggles = 1, laugh = 1 }
			expect(KnockoutToast.pose(0.62)).toEqual(rest)
			expect(KnockoutToast.pose(math.huge)).toEqual(rest)
			expect(0.62).toBeLessThan(KnockoutRules.CARD_SECONDS / 3)
		end
	)

	it("never jumps", function()
		local before = KnockoutToast.pose(0)
		for i = 1, 140 do
			local now = KnockoutToast.pose(i / 200)
			expect(math.abs(now.out - before.out)).toBeLessThan(0.12)
			expect(math.abs(now.squash - before.squash)).toBeLessThan(0.06)
			before = now
		end
	end)
end)

describe("KnockoutToast.draw", function()
	it("names an item of the shop, in the slot the card reads", function()
		local item = assert(ShopItems.get(KnockoutToast.ITEM), "the shop has it")
		expect(item.slot).toBe("KnockoutCard")
	end)

	it("stands at rest as drawn, for Reduced Motion: slice out, piece in its mouth, nothing in the air", function()
		local frame = draw(BIG, true)
		expect(frame.Name).toBe("Toaster")
		local visible: { [string]: boolean } =
			{ Slice = true, Bite = true, You = true, Crumb1 = false, Crumb3 = false, Puff1 = false }
		for name, shown in visible do
			expect(`{name} {piece(frame, name).Visible}`).toBe(`{name} {shown}`)
		end
		expect(piece(frame, "Slice").Rotation).toBe(8)
		expect((frame:FindFirstChild("Face1", true) :: GuiObject).Rotation).toBe(0)
	end)

	it("covers the slice's foot with the toaster's front, never its face", function()
		local frame = draw(BIG, true)
		local front, slice = piece(frame, "Front"), piece(frame, "Slice")
		local foot = slice.Position.Y.Scale + slice.Size.Y.Scale / 2
		local top = front.Position.Y.Scale - front.Size.Y.Scale / 2
		expect(foot).toBeGreaterThan(top)
		local face = frame:FindFirstChild("Sky", true) :: GuiObject
		local low = (face.Position.Y.Scale + face.Size.Y.Scale / 2 - 0.5) * slice.Size.Y.Scale + slice.Position.Y.Scale
		expect(low - top).toBeLessThan(0.1 * face.Size.Y.Scale * slice.Size.Y.Scale) -- the crust hides that much of it anyway
	end)

	it("gives a phone's low strip the slice alone, without the tag, and the face most of its height", function()
		local frame = draw(LOW, false)
		expect(frame.Name).toBe("Toast")
		for _, name in { "Front", "Goggles", "Bite", "You", "Crumb1", "Puff1" } do
			expect(frame:FindFirstChild(name)).toBeNil()
		end
		expect(across).toBeGreaterThan(LOW.Y * 0.6)
		draw(Vector2.new(77, 77), false) -- a normal phone's: room for the toaster, not for the word
		expect(holder:FindFirstChild("You", true)).toBeNil()
		expect(holder:FindFirstChild("Front", true)).never.toBeNil()
	end)

	it("keeps the tag's word readable", function()
		local word = draw(BIG, true):FindFirstChild("YouWord", true) :: TextLabel
		expect(word.Text).toBe("YOU")
		expect(word.TextSize).toBeGreaterThanOrEqual(UiStyle.MinText)
	end)
end)

describe("KnockoutToast.animate", function()
	it("throws the slice out of a toaster that hid it, then lets everything in the air go", function()
		local frame = draw(BIG, true)
		local rest = piece(frame, "Slice").Position
		local move = KnockoutToast.animate(frame)
		move(0.1)
		local visible: { [string]: boolean } =
			{ Slice = false, Bite = false, You = false, Crumb1 = false, Puff1 = false }
		for name, shown in visible do
			expect(`{name} {piece(frame, name).Visible}`).toBe(`{name} {shown}`)
		end
		move(0.37)
		expect(piece(frame, "Slice").Position.Y.Scale).toBeLessThan(rest.Y.Scale - 0.15)
		expect(piece(frame, "Bite").Visible and piece(frame, "Crumb1").Visible).toBe(true)
		move(2)
		expect(piece(frame, "Slice").Position).toEqual(rest)
		for _, name in { "Crumb1", "Crumb2", "Crumb3", "Puff1", "Puff2" } do
			expect(`{name} {piece(frame, name).Visible}`).toBe(`{name} false`)
		end
	end)

	it("never lets the slice hang out between the toaster's feet (seen in Studio, for a frame or two)", function()
		local frame = draw(BIG, true)
		local slice, front = piece(frame, "Slice"), piece(frame, "Front")
		local move = KnockoutToast.animate(frame)
		for i = 0, 200 do
			move(i / 200)
			if slice.Visible then
				local foot = slice.Position.Y.Scale + slice.Size.Y.Scale / 2
				local tray = front.Position.Y.Scale + front.Size.Y.Scale / 2 - TRAY_UP * front.Size.Y.Scale
				expect(foot).toBeLessThan(tray)
			end
		end
	end)

	it("hops alone without leaving a phone's strip by more than a few pixels", function()
		local frame = draw(LOW, false)
		local slice = piece(frame, "Slice")
		local rest = slice.Position.Y.Scale
		local move = KnockoutToast.animate(frame)
		for i = 0, 40 do
			move(i / 40)
			expect(slice.Visible).toBe(true)
			expect(math.abs(slice.Position.Y.Scale - rest) * LOW.Y).toBeLessThan(8)
		end
	end)
end)
