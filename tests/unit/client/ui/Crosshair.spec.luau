--!strict
-- The crosshair (#254, on PC since #28): when it shows, when it hides the mouse cursor, its shape, and that it sits under the hitmarker in the middle of the whole
-- screen. Where that lands on a phone with a notch can only be seen in Studio's emulator or on a phone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
local Crosshair = require(Client.ui.Crosshair)
local HitFeedback = require(Client.vfx.HitFeedback)
local ScopeRing = require(Client.vfx.Viewmodel.ScopeRing)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local Input = Enum.PreferredInput

describe("Crosshair.shows", function()
	it("shows on touch while the held weapon shows and shooting is on", function()
		expect(Crosshair.shows(Input.Touch, true, true, false, false)).toBe(true)
	end)

	it("shows on mouse and keyboard while first person holds the mouse in the middle", function()
		expect(Crosshair.shows(Input.KeyboardAndMouse, true, true, false, true)).toBe(true)
	end)

	it("hides while the mouse is free: Alt held, a menu, Studio's third person, where the cursor aims", function()
		expect(Crosshair.shows(Input.KeyboardAndMouse, true, true, false, false)).toBe(false)
	end)

	it("hides with the held weapon: knocked out, ragdolled, draft, match end, spectating", function()
		expect(Crosshair.shows(Input.Touch, false, true, false, false)).toBe(false)
		expect(Crosshair.shows(Input.KeyboardAndMouse, false, true, false, true)).toBe(false)
	end)

	it("hides while shooting is off: main menu, Settings, LEAVE THE MATCH?", function()
		expect(Crosshair.shows(Input.Touch, true, false, false, false)).toBe(false)
		expect(Crosshair.shows(Input.KeyboardAndMouse, true, false, false, true)).toBe(false)
	end)

	it("hides behind the map vote, whose winner stays up after the next warm-up has begun", function()
		expect(Crosshair.shows(Input.Touch, true, true, true, false)).toBe(false)
		expect(Crosshair.shows(Input.KeyboardAndMouse, true, true, true, true)).toBe(false)
	end)

	it("stays off on gamepad, where Roblox draws its own white dot", function()
		expect(Crosshair.shows(Input.Gamepad, true, true, false, true)).toBe(false)
	end)
end)

describe("Crosshair.draw", function()
	local gui: ScreenGui
	local mouse: { MouseIcon: string }

	beforeEach(function()
		gui = Instance.new("ScreenGui")
		gui.Enabled = false
		mouse = { MouseIcon = "" }
	end)

	afterEach(function()
		gui:Destroy()
	end)

	it("takes the cursor's place on mouse and keyboard, and gives it back", function()
		Crosshair.draw(gui, mouse, Input.KeyboardAndMouse, true, false)
		expect(gui.Enabled).toBe(true)
		expect(mouse.MouseIcon).toBe(Crosshair.NO_CURSOR)
		Crosshair.draw(gui, mouse, Input.KeyboardAndMouse, false, false)
		expect(gui.Enabled).toBe(false)
		expect(mouse.MouseIcon).toBe("")
	end)

	it("leaves only the sniper scope's own cross on mouse and keyboard, still without a cursor", function()
		Crosshair.draw(gui, mouse, Input.KeyboardAndMouse, true, true)
		expect(gui.Enabled).toBe(false)
		expect(mouse.MouseIcon).toBe(Crosshair.NO_CURSOR)
	end)

	it("stays through the scope on touch, which has no cross there", function()
		Crosshair.draw(gui, mouse, Input.Touch, true, true)
		expect(gui.Enabled).toBe(true)
	end)

	it("leaves the cursor alone on touch, for a mouse on a touch laptop", function()
		Crosshair.draw(gui, mouse, Input.Touch, true, false)
		expect(mouse.MouseIcon).toBe("")
	end)

	it("keeps a gamepad's dot out of the scope, and nowhere else", function()
		Crosshair.draw(gui, mouse, Input.Gamepad, false, true)
		expect(gui.Enabled).toBe(false)
		expect(mouse.MouseIcon).toBe(Crosshair.NO_CURSOR)
		Crosshair.draw(gui, mouse, Input.Gamepad, false, false)
		expect(mouse.MouseIcon).toBe("")
	end)

	it("gives the cursor back in a menu opened while scoped, whatever the scope puts back", function()
		Crosshair.draw(gui, mouse, Input.KeyboardAndMouse, true, true)
		Crosshair.draw(gui, mouse, Input.KeyboardAndMouse, false, true) -- the menu is up, the ring still closing
		expect(mouse.MouseIcon).toBe("")
		mouse.MouseIcon = Crosshair.NO_CURSOR -- the ring is gone: the scope saved ours when it came up, and restores that
		Crosshair.draw(gui, mouse, Input.KeyboardAndMouse, false, false)
		expect(mouse.MouseIcon).toBe("")
	end)
end)

describe("Crosshair.covered", function()
	it("is true only while that screen is up", function()
		local playerGui = Instance.new("Folder")
		expect(Crosshair.covered(playerGui, "MapVote")).toBe(false)
		-- A stand-in with MapVoteScreen's name: the real one needs a LocalPlayer, which a test server doesn't have.
		local vote = Instance.new("ScreenGui")
		vote.Name = "MapVote"
		vote.Enabled = false
		vote.Parent = playerGui
		expect(Crosshair.covered(playerGui, "MapVote")).toBe(false)
		vote.Enabled = true
		expect(Crosshair.covered(playerGui, "MapVote")).toBe(true)
		playerGui:Destroy()
	end)
end)

it("knows the sniper scope's screen by its name", function()
	local ring = ScopeRing.build()
	expect(ring.gui.Name).toBe(Crosshair.SCOPE)
	ring.gui:Destroy()
end)

describe("Crosshair.build", function()
	local gui: ScreenGui
	local mark: Frame

	beforeEach(function()
		gui = Crosshair.build()
		mark = gui:FindFirstChild("Mark") :: Frame
	end)

	afterEach(function()
		gui:Destroy()
	end)

	-- Each tick's white part in px from the middle of the mark: left, top, right, bottom.
	local function rects(): { { number } }
		local list = {}
		for _, child in mark:GetChildren() do
			if child:IsA("Frame") then
				local width = child.Size.X.Scale * mark.Size.X.Offset + child.Size.X.Offset
				local height = child.Size.Y.Scale * mark.Size.Y.Offset + child.Size.Y.Offset
				local x = (child.Position.X.Scale - 0.5) * mark.Size.X.Offset + child.Position.X.Offset
				local y = (child.Position.Y.Scale - 0.5) * mark.Size.Y.Offset + child.Position.Y.Offset
				local left = x - child.AnchorPoint.X * width
				local top = y - child.AnchorPoint.Y * height
				table.insert(list, { left, top, left + width, top + height })
			end
		end
		return list
	end

	it("sits in the middle of the whole screen, notch included, where the camera looks", function()
		expect(gui.ScreenInsets).toBe(Enum.ScreenInsets.None)
		expect(mark.AnchorPoint).toEqual(Vector2.new(0.5, 0.5))
		expect(mark.Position).toEqual(UDim2.fromScale(0.5, 0.5))
	end)

	it("draws under the hitmarker", function()
		local hitmarker = HitFeedback.newScreen()
		expect(gui.DisplayOrder).toBe(hitmarker.DisplayOrder - 1)
		hitmarker:Destroy()
	end)

	it("starts hidden and survives a respawn", function()
		expect(gui.Enabled).toBe(false)
		expect(gui.ResetOnSpawn).toBe(false)
	end)

	it("has four ticks of 5 x 2.5 px, 6 px from an open middle, one to each side", function()
		local sides = {}
		for _, r in rects() do
			local left, top, right, bottom = r[1], r[2], r[3], r[4]
			expect(math.max(right - left, bottom - top)).toBeCloseTo(5)
			expect(math.min(right - left, bottom - top)).toBeCloseTo(2.5)
			expect(math.max(left, -right, top, -bottom)).toBeCloseTo(6)
			local x, y = math.round((left + right) / 2), math.round((top + bottom) / 2)
			sides[`{math.sign(x)},{math.sign(y)}`] = true
		end
		expect(sides).toEqual({ ["1,0"] = true, ["-1,0"] = true, ["0,1"] = true, ["0,-1"] = true })
	end)

	it("is white with a 1.5 px ink outline, so it reads on bright and dark ground", function()
		local ticks = 0
		for _, child in mark:GetChildren() do
			if child:IsA("Frame") then
				ticks += 1
				local stroke = child:FindFirstChildOfClass("UIStroke") :: UIStroke
				expect(child.BackgroundColor3).toEqual(UiStyle.Colors.Text)
				expect(child.BackgroundTransparency).toBe(0)
				expect(child.BorderSizePixel).toBe(0)
				expect(stroke.Color).toEqual(UiStyle.Colors.Ink)
				expect(stroke.Thickness).toBeCloseTo(1.5)
			end
		end
		expect(ticks).toBe(4)
		expect(mark.BackgroundTransparency).toBe(1)
	end)

	it("takes no touches and stays cheap: five plain frames, no pictures", function()
		local frames = 0
		for _, item in gui:GetDescendants() do
			if item:IsA("GuiObject") then
				expect(item.ClassName).toBe("Frame")
				expect(item.Active).toBe(false)
				frames += 1
			end
		end
		expect(frames).toBe(5)
	end)
end)
