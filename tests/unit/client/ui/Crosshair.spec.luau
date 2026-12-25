--!strict
-- The phone crosshair (#254): when it shows, its shape, and that it sits under the hitmarker in the middle of the whole
-- screen. Where that lands on a phone with a notch can only be seen in Studio's emulator or on a phone.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Client = StarterPlayer.StarterPlayerScripts.Client
local Crosshair = require(Client.ui.Crosshair)
local HitFeedback = require(Client.vfx.HitFeedback)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local beforeEach = JestGlobals.beforeEach
local afterEach = JestGlobals.afterEach

local Input = Enum.PreferredInput

describe("Crosshair.shows", function()
	it("shows on touch while the held weapon shows and shooting is on", function()
		expect(Crosshair.shows(Input.Touch, true, true, false)).toBe(true)
	end)

	it("hides with the held weapon: knocked out, ragdolled, draft, match end, spectating", function()
		expect(Crosshair.shows(Input.Touch, false, true, false)).toBe(false)
	end)

	it("hides while shooting is off: main menu, Settings, LEAVE THE MATCH?", function()
		expect(Crosshair.shows(Input.Touch, true, false, false)).toBe(false)
	end)

	it("hides behind the map vote, whose winner stays up after the next warm-up has begun", function()
		expect(Crosshair.shows(Input.Touch, true, true, true)).toBe(false)
	end)

	it("never shows on mouse and keyboard, where the cursor does this job", function()
		expect(Crosshair.shows(Input.KeyboardAndMouse, true, true, false)).toBe(false)
	end)

	it("stays off on gamepad until Studio shows whether Roblox draws its own dot there", function()
		expect(Crosshair.shows(Input.Gamepad, true, true, false)).toBe(false)
	end)
end)

describe("Crosshair.voting", function()
	it("is true only while the map vote screen is up", function()
		local playerGui = Instance.new("Folder")
		expect(Crosshair.voting(playerGui)).toBe(false)
		-- A stand-in with MapVoteScreen's name: the real one needs a LocalPlayer, which a test server doesn't have.
		local vote = Instance.new("ScreenGui")
		vote.Name = "MapVote"
		vote.Enabled = false
		vote.Parent = playerGui
		expect(Crosshair.voting(playerGui)).toBe(false)
		vote.Enabled = true
		expect(Crosshair.voting(playerGui)).toBe(true)
		playerGui:Destroy()
	end)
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
