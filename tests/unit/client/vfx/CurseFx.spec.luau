--!strict
-- Curse visuals (#23): finding the target's body, a player's character or a bot's model.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, afterEach = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.afterEach

local CurseFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CurseFx)
local CurseModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CurseModel)
local WeaponBarModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.WeaponBarModel)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

describe("CurseFx.characterOf", function()
	local folder: Folder? = nil

	afterEach(function()
		if folder then
			folder:Destroy()
			folder = nil
		end
	end)

	it("finds a bot's body by its BotId, since a bot has no Player", function()
		local bots = Instance.new("Folder")
		bots.Name = "Bots"
		local other = Instance.new("Model")
		other:SetAttribute("BotId", -4)
		other.Parent = bots
		local body = Instance.new("Model")
		body:SetAttribute("BotId", -5)
		body.Parent = bots
		bots.Parent = Workspace
		folder = bots
		expect(CurseFx.characterOf(-5)).toBe(body)
	end)

	it("returns nil for no target or an unknown id", function()
		expect(CurseFx.characterOf(nil)).toBeNil()
		expect(CurseFx.characterOf(-99)).toBeNil()
	end)
end)

describe("CurseFx.dropSplat (#145)", function()
	local floor: Part? = nil

	afterEach(function()
		CurseFx.stop()
		if floor then
			floor:Destroy()
			floor = nil
		end
	end)

	it("draws an Ink ring round the green on the pooled part itself, with no extra parts", function()
		local ground = Instance.new("Part")
		ground.Anchored = true
		ground.Size = Vector3.new(20, 1, 20)
		ground.Position = Vector3.new(900, 199.5, 900) -- top at y 200, away from any map
		ground.Parent = Workspace
		floor = ground

		CurseFx.dropSplat(Vector3.new(900, 203, 900), Instance.new("Model"))

		local folder = Workspace:FindFirstChild(CurseFx.FOLDER_NAME) :: Folder
		expect(folder).never.toBeNil()
		local parts, shown = 0, 0
		for _, item in folder:GetDescendants() do
			if item:IsA("BasePart") then
				parts += 1
				expect(item.Transparency).toBe(1)
				expect(item.CanCollide).toBe(false)
				expect(item.CanQuery).toBe(false)
				expect(item.CastShadow).toBe(false)
				local fill = item:FindFirstChild("Fill", true) :: Frame
				local edge = fill:FindFirstChild("Edge") :: UIStroke
				expect(fill.BackgroundColor3:ToHex()).toBe(UiStyle.Colors.Curse:ToHex())
				expect(edge.Color:ToHex()).toBe(UiStyle.Colors.Ink:ToHex())
				-- the green disc plus the stroke on both sides fills the 256 px canvas exactly
				expect(fill.Size.X.Scale).toBeCloseTo(1 - CurseModel.SPLAT_EDGE, 5)
				expect(fill.Size.Y.Scale).toBeCloseTo(1 - CurseModel.SPLAT_EDGE, 5)
				expect(edge.Thickness).toBeCloseTo(256 * CurseModel.SPLAT_EDGE / 2, 3)
				if edge.Transparency == 0 then
					shown += 1
					expect(fill.BackgroundTransparency).toBe(0)
					expect(item.Position.Y).toBeCloseTo(200.05, 2)
					expect(item.CFrame.RightVector.Y).toBeCloseTo(1, 3) -- the pictured face looks up
				end
			end
		end
		expect(parts).toBe(CurseModel.SPLAT_POOL)
		expect(shown).toBe(1)
	end)
end)

describe("CurseFx.selfIcon", function()
	it("hangs from the weapon strip's spot for it, and from a screen of its own without a strip", function()
		local playerGui = Instance.new("Folder")
		expect(CurseFx.selfParent(playerGui):FindFirstAncestorOfClass("ScreenGui")).never.toBeNil()
		local strip = Instance.new("ScreenGui")
		strip.Name = "WeaponBar"
		local count = Instance.new("TextLabel")
		count.Name = "Count"
		count.Parent = strip
		local spot = Instance.new("Frame")
		spot.Name = "CurseSpot"
		spot.Parent = count
		strip.Parent = playerGui
		expect(CurseFx.selfParent(playerGui)).toBe(spot)
	end)

	it("sits left of the ammo count's two digits, no higher or lower than the count, with its bar beside it", function()
		local count = Vector2.new(120, 46) -- WeaponBar's Count, design px, its text at the right end
		local digits = 56 -- two of them at that text size, with the outlines
		local holder, bar = CurseFx.selfIcon(Instance.new("Frame"))
		local icon = holder:FindFirstChild("ButterCard") :: Frame
		-- both hang from the holder's bottom right corner, and that is on the spot
		local spot = WeaponBarModel.curseSpot(false)
		local corner = count * Vector2.new(spot.X.Scale, spot.Y.Scale) + Vector2.new(spot.X.Offset, spot.Y.Offset)
		expect(holder.Position).toEqual(UDim2.new())
		local function place(object: Frame): Rect
			expect(object.AnchorPoint).toEqual(Vector2.one)
			local max = corner + Vector2.new(object.Position.X.Offset, object.Position.Y.Offset)
			return Rect.new(max - Vector2.new(object.Size.X.Offset, object.Size.Y.Offset), max)
		end
		expect(holder.AnchorPoint).toEqual(Vector2.one)
		local iconBox, barBox = place(icon), place(bar)
		expect(iconBox.Max.X).toBeLessThanOrEqual(count.X - digits)
		expect(barBox.Max.X).toBeLessThanOrEqual(iconBox.Min.X - 6)
		for _, box in { iconBox, barBox } do
			expect(box.Min.Y).toBeGreaterThanOrEqual(0)
			expect(box.Max.Y).toBeLessThanOrEqual(count.Y)
			expect(count.X - box.Min.X).toBeLessThanOrEqual(141) -- further left is your raised card's frame on an iPad (#109)
		end
	end)
end)
