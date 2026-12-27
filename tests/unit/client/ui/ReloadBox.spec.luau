--!strict
-- The phone's reload box (#347): what it shows in each state, when it takes a tap, and that its ring follows the server.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local ReloadBox = require(StarterPlayer.StarterPlayerScripts.Client.ui.ReloadBox)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterEach = JestGlobals.afterEach
local beforeEach = JestGlobals.beforeEach

local Colors = UiStyle.Colors
local FADED = 0.3 -- s: longer than its longest fade

describe("ReloadBox", function()
	local folder: Folder
	local player: Folder -- stands in for the Player: only its attributes are read
	local action: InputAction

	local function gun(ammo: number, magSize: number, reloadEndsAt: number)
		player:SetAttribute("Ammo", ammo)
		player:SetAttribute("MagSize", magSize)
		player:SetAttribute("ReloadEndsAt", reloadEndsAt)
	end

	beforeEach(function()
		folder = Instance.new("Folder")
		folder.Parent = ReplicatedStorage
		player = Instance.new("Folder")
		action = Instance.new("InputAction")
		gun(12, 12, 0)
	end)
	afterEach(function()
		folder:Destroy()
		player:Destroy()
		action:Destroy()
	end)

	local function part(box: TextButton, name: string): any
		return box:FindFirstChild(name, true)
	end

	-- How far the ring is, 0 to 1.
	local function ring(box: TextButton): number
		return part(box, "Sweep").Color.Keypoints[2].Time
	end

	it("takes a tap only while a reload would start, so a finger on a full gun still turns the camera", function()
		local box = ReloadBox.new(folder, player, action)
		expect(box.Active).toBe(false)
		gun(7, 12, 0)
		task.wait()
		expect(box.Active).toBe(true)
		gun(7, 12, Workspace:GetServerTimeNow() + 5)
		task.wait()
		expect(box.Active).toBe(false)
	end)

	it("presses the action it is given, with the whole box, until it is gone", function()
		local box = ReloadBox.new(folder, player, action)
		local binding = action:FindFirstChildOfClass("InputBinding") :: InputBinding
		expect(binding.UIButton).toBe(box)
		box:Destroy()
		expect(action:FindFirstChildOfClass("InputBinding")).toBeNil()
	end)

	it("shows the white edge and the magazine only while a tap would reload", function()
		local box = ReloadBox.new(folder, player, action)
		local function shown(): (number, number)
			task.wait(FADED)
			return part(box, "Edge").Transparency, part(box, "Magazine").BackgroundTransparency
		end
		local edge, magazine = shown()
		expect({ edge, magazine }).toEqual({ 1, 1 })
		gun(7, 12, 0)
		edge, magazine = shown()
		expect({ edge, magazine }).toEqual({ 0, 0 })
		gun(7, 12, Workspace:GetServerTimeNow() + 5)
		edge, magazine = shown()
		expect({ edge, magazine }).toEqual({ 1, 1 })
	end)

	it("is faint with a full gun and solid otherwise", function()
		local box = ReloadBox.new(folder, player, action)
		expect(box.BackgroundTransparency).toBeCloseTo(0.6)
		gun(7, 12, 0)
		task.wait(FADED)
		expect(box.BackgroundTransparency).toBe(0)
	end)

	it("shows the shots white, red when almost empty, and both numbers grey during a reload", function()
		local box = ReloadBox.new(folder, player, action)
		local count, mag = part(box, "Count"), part(box, "Mag")
		expect({ count.Text, mag.Text }).toEqual({ "12", "12" })
		expect(count.TextColor3).toEqual(Colors.Text)
		gun(3, 12, 0)
		task.wait()
		expect(count.Text).toBe("3")
		expect(count.TextColor3).toEqual(Colors.Danger)
		gun(3, 12, Workspace:GetServerTimeNow() + 5)
		task.wait()
		expect(count.TextColor3).toEqual(Colors.DisabledText)
		expect(mag.TextColor3).toEqual(Colors.DisabledText)
	end)

	it("fills its ring until the server's reload ends, then puts it away", function()
		local box = ReloadBox.new(folder, player, action)
		expect(part(box, "Ring").Visible).toBe(false)
		gun(7, 12, Workspace:GetServerTimeNow() + 1)
		task.wait(0.4)
		expect(part(box, "Ring").Visible).toBe(true)
		expect(ring(box)).toBeGreaterThan(0.2)
		expect(ring(box)).toBeLessThan(0.8)
		gun(12, 12, 0)
		task.wait()
		expect(part(box, "Ring").Visible).toBe(false)
	end)

	it("goes on where it was when you put the gun away and draw it again", function()
		local box = ReloadBox.new(folder, player, action)
		local endsAt = Workspace:GetServerTimeNow() + 1
		gun(7, 12, endsAt)
		task.wait(0.4)
		gun(8, 8, 0) -- the other gun
		task.wait()
		gun(7, 12, endsAt)
		task.wait()
		expect(ring(box)).toBeGreaterThan(0.3)
	end)
end)
