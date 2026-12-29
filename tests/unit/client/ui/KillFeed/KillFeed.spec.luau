--!strict
-- What the kill feed draws for a weapon. How it looks is checked by eye in Studio on PC and in the phone emulator.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local KillFeed = require(StarterPlayer.StarterPlayerScripts.Client.ui.KillFeed.KillFeed)
local KillFeedModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.KillFeed.KillFeedModel)
local Knockouts = require(StarterPlayer.StarterPlayerScripts.Client.ui.Knockouts.Knockouts)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local holder: Folder

beforeEach(function()
	holder = Instance.new("Folder")
end)

afterEach(function()
	holder:Destroy()
end)

-- One line on the smallest phone, between two of the longest names Roblox allows.
local function line(streak: number?): Frame
	local feed = KillFeedModel.new()
	local payload = { victim = 1, attacker = 2, weaponId = "StarterPistol", streak = streak }
	KillFeedModel.push(feed, payload, 2, 0)
	return KillFeed.line(holder, feed.lines[1], KillFeedModel.layout(Vector2.new(568, 262)), function(id)
		return if id == 1 then "SauceBossSupreme2026" else "GravyGoblinTheGreat2"
	end)
end

-- How wide its pieces are side by side, with the padding and the gaps.
local function width(pill: Frame): number
	local pad = pill:FindFirstChildOfClass("UIPadding") :: UIPadding
	local gap = (pill:FindFirstChildOfClass("UIListLayout") :: UIListLayout).Padding.Offset
	local total = pad.PaddingLeft.Offset + pad.PaddingRight.Offset - gap
	for _, child in pill:GetChildren() do
		if child:IsA("GuiObject") then
			total += child.Size.X.Offset + gap
		end
	end
	return total
end

describe("KillFeed.line", function()
	it("puts how many in a row on the line, on the pop-up's burst (#315)", function()
		local pill = line(3)
		local number = pill:FindFirstChild("Streak", true) :: TextLabel
		expect(number.Text).toBe("3")
		expect((number.Parent :: ImageLabel).Image).never.toBe("")
		expect(line(nil):FindFirstChild("Streak", true)).toBeNil()
	end)

	it("gives the number a bigger burst from 5 in a row", function()
		local function burst(streak: number): string
			return ((line(streak):FindFirstChild("Streak", true) :: TextLabel).Parent :: ImageLabel).Image
		end
		expect(burst(4)).toBe(Knockouts.Images.Bonk)
		expect(burst(5)).toBe(Knockouts.Images.Five)
	end)

	it("keeps a tagged line with two 20 letter names as wide as the others", function()
		expect(width(line(12))).toBeLessThanOrEqual(width(line(nil)))
	end)
end)

describe("KillFeed.show", function()
	it("keeps a line's gun picture when another line comes or goes: a new one takes two frames to show", function()
		local feed = KillFeedModel.new()
		local function knockout()
			KillFeedModel.push(feed, { victim = 1, attacker = 2, weaponId = "StarterPistol" }, 2, 0)
		end
		local drawn = {}
		local function show()
			drawn = KillFeed.show(holder, feed.lines, KillFeedModel.layout(Vector2.new(1920, 1080)), function()
				return "Al"
			end, drawn)
		end
		knockout()
		show()
		local first = drawn[feed.lines[1]]
		local gun = first:FindFirstChild("Picture", true) :: Instance
		knockout()
		show()
		expect(gun:IsDescendantOf(holder)).toBe(true)
		expect(first.LayoutOrder).toBe(2)
		expect(#holder:GetChildren()).toBe(2)
		table.remove(feed.lines)
		show()
		expect(first.Parent).toBeNil()
		expect(#holder:GetChildren()).toBe(1)
	end)

	it("hides the older lines while a phone's corner is needed, and gives the same ones back (#315, #347)", function()
		local feed = KillFeedModel.new()
		for victim = 1, 3 do
			KillFeedModel.push(feed, { victim = victim, attacker = 4, weaponId = "StarterPistol" }, 4, 0)
		end
		local drawn: { [KillFeedModel.Line]: Frame } = {}
		local function seen(most: number?): number
			local before, count = drawn, 0
			drawn = KillFeed.show(holder, feed.lines, KillFeedModel.layout(Vector2.new(1920, 1080)), function()
				return "Al"
			end, before, most)
			for shown, pill in drawn do
				if before[shown] then
					expect(pill).toBe(before[shown])
				end
				count += if pill.Visible then 1 else 0
			end
			return count
		end
		expect(seen(nil)).toBe(3)
		expect(seen(1)).toBe(1) -- the pop-up
		expect(drawn[feed.lines[1]].Visible).toBe(true)
		expect(seen(2)).toBe(2) -- its words
		expect(seen(nil)).toBe(3)
	end)

	it("draws the newest lines that fit, and clears them all for a new size", function()
		local feed = KillFeedModel.new()
		KillFeedModel.push(feed, { victim = 1, attacker = 2, weaponId = "StarterPistol" }, 2, 0)
		KillFeedModel.push(feed, { victim = 2, attacker = 1, weaponId = "StarterPistol" }, 2, 0)
		local layout = table.clone(KillFeedModel.layout(Vector2.new(568, 262)))
		layout.lines = 1
		local function name()
			return "Al"
		end
		local drawn = KillFeed.show(holder, feed.lines, layout, name, {})
		expect(#holder:GetChildren()).toBe(1)
		expect(drawn[feed.lines[1]]).never.toBeNil()
		KillFeed.show(holder, {}, layout, name, drawn)
		expect(#holder:GetChildren()).toBe(0)
	end)
end)

describe("KillFeed.icon", function()
	it("shows the gun's real model, and no badge behind it", function()
		KillFeed.icon(holder, "StarterPistol")
		local picture = holder:FindFirstChild("Picture", true) :: Instance
		expect(picture.ClassName).toBe("ViewportFrame")
		expect(picture:FindFirstChild("Mesh", true)).never.toBeNil()
		expect(holder:FindFirstChild("Body", true)).toBeNil()
	end)

	it("keeps the launcher's uploaded picture", function()
		KillFeed.icon(holder, "FoodLauncher")
		expect((holder:FindFirstChild("Picture", true) :: Instance).ClassName).toBe("ImageLabel")
	end)

	it("keeps a badge for the storm and for a gun without a model", function()
		for _, kind in { "Storm", "Generic" } do
			KillFeed.icon(holder, kind)
			local icon = holder:FindFirstChild(`Icon{kind}`) :: Instance
			expect(icon:FindFirstChild("Body")).never.toBeNil()
			expect(icon:FindFirstChild("Picture")).toBeNil()
		end
	end)
end)
