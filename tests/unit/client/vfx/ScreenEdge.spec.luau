--!strict
-- What the Kitchen draws on the edge of your own screen (#102): ice while the fridge holds your feet, a closing frame
-- while the toaster's tray is about to throw you.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, beforeEach, afterEach =
	JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.beforeEach, JestGlobals.afterEach

local ScreenEdge = require(StarterPlayer.StarterPlayerScripts.Client.vfx.ScreenEdge)

local BLUE = Color3.new(0, 0.5, 1)

describe("ScreenEdge", function()
	local parent: Folder

	beforeEach(function()
		parent = Instance.new("Folder")
	end)
	afterEach(function()
		ScreenEdge.clear()
		parent:Destroy()
	end)

	local function frames(name: string): { Frame }
		local found = {}
		local gui = parent:FindFirstChild(name)
		assert(gui, `no {name}`)
		for _, frame in gui:GetDescendants() do
			if frame:IsA("Frame") then
				table.insert(found, frame)
			end
		end
		return found
	end

	it("grows ice out of all four corners, with ink edges, and takes no taps", function()
		ScreenEdge.frost(parent, 1)
		local corners, shards = {}, 0
		for _, frame in frames("BonkFrostEdge") do
			expect(frame.Active).toBe(false)
			if frame:FindFirstChildOfClass("UIStroke") then
				shards += 1
			else
				corners[`{frame.AnchorPoint.X} {frame.AnchorPoint.Y}`] = true
			end
		end
		expect(shards).toBeGreaterThan(8)
		for _, corner in { "0 0", "1 0", "0 1", "1 1" } do
			expect(corners[corner]).toBe(true)
		end
	end)

	it("grows the same ice out of every corner, mirrored", function()
		ScreenEdge.frost(parent, 1)
		local inward: { [string]: string } = {}
		for _, frame in frames("BonkFrostEdge") do
			if frame:FindFirstChildOfClass("UIStroke") then
				local from = (frame.Parent :: Frame).AnchorPoint
				local x = (frame.Position.X.Scale - from.X) * (1 - 2 * from.X)
				local y = (frame.Position.Y.Scale - from.Y) * (1 - 2 * from.Y)
				local place = string.format("%.3f %.3f", x + 0, y + 0):gsub("-0%.000", "0.000")
				expect(inward[frame.Name] or place).toBe(place)
				inward[frame.Name] = place
			end
		end
	end)

	it("keeps its ink edge and its two blues while it is small, so it shows on pale walls", function()
		for _, level in { 0.35, 1 } do
			ScreenEdge.frost(parent, level)
			local colors: { [string]: boolean } = {}
			for _, frame in frames("BonkFrostEdge") do
				local ink = frame:FindFirstChildOfClass("UIStroke")
				if ink then
					expect(ink.Thickness).toBe(3)
					colors[`{frame.Name} {frame.BackgroundColor3:ToHex()}`] = true
				else
					expect(frame.Size.Y.Scale).toBeCloseTo(ScreenEdge.CORNER * level)
				end
				expect(frame:FindFirstChildOfClass("UIScale")).toBe(nil) -- it would thin the ink as well
			end
			local kinds, hexes = 0, {}
			for name in colors do
				kinds += 1
				hexes[name:split(" ")[2]] = true
			end
			expect(kinds).toBe(5) -- the same in every corner
			local count = 0
			for _ in hexes do
				count += 1
			end
			expect(count).toBe(2)
		end
	end)

	it("leaves the middle of the screen clear: a frozen player can still shoot", function()
		ScreenEdge.frost(parent, 1)
		for _, frame in frames("BonkFrostEdge") do
			if frame:FindFirstChildOfClass("UIStroke") then
				-- Its tip reaches in from the edge it sits on by less than a fifth of the screen's height.
				local corner = frame.Parent :: Frame
				local along = math.abs(frame.Position.X.Scale - corner.AnchorPoint.X)
				local down = math.abs(frame.Position.Y.Scale - corner.AnchorPoint.Y)
				local reach = math.min(along, down) + frame.Size.X.Scale * 0.71
				expect(reach * corner.Size.Y.Scale).toBeLessThan(0.2)
			end
		end
	end)

	it("shrinks into the corners with the thaw and leaves nothing behind", function()
		local function widest(): number
			local most = 0
			for _, frame in frames("BonkFrostEdge") do
				if not frame:FindFirstChildOfClass("UIStroke") then
					most = math.max(most, frame.Size.X.Scale)
				end
			end
			return most
		end
		ScreenEdge.frost(parent, 1)
		local all = widest()
		expect(all).toBeGreaterThan(0.3)
		ScreenEdge.frost(parent, 0.4)
		expect(widest()).toBeLessThan(all * 0.7)
		expect(#parent:GetChildren()).toBe(1)
		ScreenEdge.frost(parent, 0)
		expect(#parent:GetChildren()).toBe(0)
	end)

	it("closes a frame in from all four sides with the time that is left, and never far", function()
		local function thickest(): number
			local most = 0
			local gui = parent:FindFirstChild("BonkThrowEdge")
			assert(gui, "no frame")
			expect(#gui:GetChildren()).toBe(4)
			for _, bar in gui:GetChildren() :: any do
				most = math.max(most, math.min(bar.Size.X.Scale, bar.Size.Y.Scale))
			end
			return most
		end
		ScreenEdge.charge(parent, 0.3, BLUE)
		local early = thickest()
		expect(early).toBeGreaterThan(0)
		ScreenEdge.charge(parent, 1, BLUE)
		expect(thickest()).toBeGreaterThan(early * 2)
		expect(thickest()).toBeLessThan(0.08)
		expect(#parent:GetChildren()).toBe(1)
		ScreenEdge.charge(parent, 0, BLUE)
		expect(#parent:GetChildren()).toBe(0)
	end)

	it("keeps the two apart, and clears both at once", function()
		ScreenEdge.frost(parent, 1)
		ScreenEdge.charge(parent, 1, BLUE)
		expect(#parent:GetChildren()).toBe(2)
		ScreenEdge.charge(parent, 0, BLUE)
		expect(parent:FindFirstChild("BonkFrostEdge")).never.toBe(nil)
		ScreenEdge.charge(parent, 1, BLUE)
		ScreenEdge.clear()
		expect(#parent:GetChildren()).toBe(0)
	end)

	it("glows on all four sides, strongest at the glass and gone well before the middle (#207)", function()
		ScreenEdge.glow(parent, 0.5, BLUE)
		local gui = parent:FindFirstChild("BonkHealEdge")
		assert(gui, "no glow")
		expect(#gui:GetChildren()).toBe(4)
		for _, bar in gui:GetChildren() :: any do
			expect(math.min(bar.Size.X.Scale, bar.Size.Y.Scale)).toBeLessThanOrEqual(0.15)
			expect(bar.Active).toBe(false)
			local fade = bar:FindFirstChildOfClass("UIGradient").Transparency.Keypoints
			expect(fade[1].Value).toBeCloseTo(0.5)
			expect(fade[#fade].Value).toBe(1)
		end
		ScreenEdge.glow(parent, 0, BLUE)
		expect(#parent:GetChildren()).toBe(0)
	end)

	it("does nothing without a screen to draw on", function()
		ScreenEdge.frost(nil, 1)
		ScreenEdge.glow(nil, 1, BLUE)
		ScreenEdge.charge(nil, 1, BLUE)
		expect(#parent:GetChildren()).toBe(0)
	end)
end)
