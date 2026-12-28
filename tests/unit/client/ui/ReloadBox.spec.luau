--!strict
-- The phone's reload box (#347): what it shows in each state, what counts as a tap, and that its ring follows the server.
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

	local function part(box: Frame, name: string): any
		return box:FindFirstChild(name, true)
	end

	-- How far the ring is, 0 to 1.
	local function ring(box: Frame): number
		return part(box, "Sweep").Color.Keypoints[2].Time
	end

	it("leaves every finger to the camera, whatever it shows", function()
		local box = ReloadBox.new(folder, player, action)
		expect(box.Active).toBe(false)
		gun(7, 12, 0)
		task.wait()
		expect(box.Active).toBe(false)
		gun(7, 12, Workspace:GetServerTimeNow() + 5)
		task.wait()
		expect(box.Active).toBe(false)
	end)

	it("presses the action it is given, and leaves nothing on it once it is gone", function()
		local context = Instance.new("InputContext")
		context.Parent = folder
		action.Parent = context
		local pressed = 0
		action.Pressed:Connect(function()
			pressed += 1
		end)
		local box = ReloadBox.new(folder, player, action)
		local binding = action:FindFirstChildOfClass("InputBinding") :: InputBinding
		for tap = 1, 3 do -- each one counts: no tap leaves the action pressed
			ReloadBox.press(binding)
			task.wait()
			expect(pressed).toBe(tap)
			expect(action:GetState()).toBe(false)
		end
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

	it("hides every piece of the magazine and its arrow with a full gun", function()
		local box = ReloadBox.new(folder, player, action)
		local function seen(): number
			task.wait(FADED)
			local count = 0
			for _, frame in part(box, "Icon"):GetDescendants() do
				if frame:IsA("Frame") and frame.BackgroundTransparency < 1 then
					count += 1
				end
			end
			return count
		end
		gun(7, 12, 0)
		expect(seen()).toBe(14) -- the ink lines too
		gun(12, 12, 0)
		expect(seen()).toBe(0)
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
		expect(mag.TextColor3.G).toBeGreaterThan(Colors.DisabledText.G) -- grey on the dark box was hard to read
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

	it("shows how much of the ring is still to go, lighter than the box", function()
		local box = ReloadBox.new(folder, player, action)
		gun(7, 12, Workspace:GetServerTimeNow() + 5)
		task.wait()
		local colors = part(box, "Sweep").Color.Keypoints
		expect(colors[1].Value).toEqual(Colors.Action)
		expect(colors[#colors].Value.G).toBeGreaterThan(Colors.PanelLight.G)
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

describe("ReloadBox.follow", function()
	local Phase = Enum.UserInputState
	local taps: number
	local down: boolean
	local missing: boolean -- shots, so a tap would reload
	local follow: (finger: any, at: Vector3, phase: Enum.UserInputState) -> ()

	beforeEach(function()
		taps, down, missing = 0, false, true
		follow = ReloadBox.follow(function()
			return missing
		end, function()
			taps += 1
		end, function(sunk: boolean)
			down = sunk
		end)
	end)

	it("taps when the finger lifts, not when it lands", function()
		follow("thumb", Vector3.new(300, 150), Phase.Begin)
		expect({ taps = taps, down = down }).toEqual({ taps = 0, down = true })
		follow("thumb", Vector3.new(304, 153), Phase.Change) -- a thumb always slips a little
		follow("thumb", Vector3.new(304, 153), Phase.End)
		expect({ taps = taps, down = down }).toEqual({ taps = 1, down = false })
	end)

	it("never taps for a finger that turned the camera, also when it comes back", function()
		follow("thumb", Vector3.new(300, 150), Phase.Begin)
		follow("thumb", Vector3.new(330, 150), Phase.Change)
		expect(down).toBe(false)
		follow("thumb", Vector3.new(300, 150), Phase.Change)
		follow("thumb", Vector3.new(300, 150), Phase.End)
		expect(taps).toBe(0)
	end)

	it("never taps with a full gun, also when a shot goes off while the thumb rests there", function()
		missing = false
		follow("thumb", Vector3.new(300, 150), Phase.Begin)
		expect(down).toBe(false)
		missing = true -- auto-fire shot
		follow("thumb", Vector3.new(300, 150), Phase.End)
		expect(taps).toBe(0)
	end)

	it("never taps once a reload began under the thumb", function()
		follow("thumb", Vector3.new(300, 150), Phase.Begin)
		missing = false
		follow("thumb", Vector3.new(300, 150), Phase.End)
		expect({ taps = taps, down = down }).toEqual({ taps = 0, down = false })
	end)

	it("never taps for a quick swipe the game only hears the end of", function()
		follow("thumb", Vector3.new(300, 150), Phase.Begin)
		follow("thumb", Vector3.new(340, 150), Phase.End)
		expect(taps).toBe(0)
	end)

	it("minds only the finger that landed on it, not one on FIRE or the thumbstick", function()
		follow("fire", Vector3.new(500, 200), Phase.Change)
		follow("fire", Vector3.new(500, 200), Phase.End)
		expect(taps).toBe(0)
		follow("thumb", Vector3.new(300, 150), Phase.Begin)
		follow("fire", Vector3.new(400, 200), Phase.Change)
		follow("fire", Vector3.new(400, 200), Phase.End)
		expect({ taps = taps, down = down }).toEqual({ taps = 0, down = true })
		follow("thumb", Vector3.new(300, 150), Phase.End)
		expect(taps).toBe(1)
	end)

	it("forgets a finger the game lost, and the next one taps as always", function()
		follow("thumb", Vector3.new(300, 150), Phase.Begin)
		follow(nil, Vector3.zero, Phase.Cancel)
		expect({ taps = taps, down = down }).toEqual({ taps = 0, down = false })
		follow("next", Vector3.new(300, 150), Phase.Begin)
		follow("next", Vector3.new(300, 150), Phase.End)
		expect(taps).toBe(1)
	end)
end)
