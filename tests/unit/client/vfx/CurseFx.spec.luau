--!strict
-- Curse visuals (#23): finding the target's body, a player's character or a bot's model.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")
local Workspace = game:GetService("Workspace")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local describe, it, expect, afterEach = JestGlobals.describe, JestGlobals.it, JestGlobals.expect, JestGlobals.afterEach

local CurseFx = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CurseFx)
local CurseModel = require(StarterPlayer.StarterPlayerScripts.Client.vfx.CurseModel)
local CardIconsModel = require(StarterPlayer.StarterPlayerScripts.Client.ui.CardIcons.CardIconsModel)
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

describe("CurseFx.hangBeside (#266)", function()
	it("moves the curse card next to its target's icons, and back over the head without them", function()
		local screens = Instance.new("Folder")
		local icon = Instance.new("BillboardGui")
		icon.Size = UDim2.fromOffset(44, 58)
		CurseFx.hangBeside(icon, screens, -5)
		expect(icon.SizeOffset).toEqual(Vector2.zero)
		local icons = Instance.new("BillboardGui")
		icons.Name = CardIconsModel.guiName(-5)
		icons.Size = UDim2.fromOffset(116, 108)
		icons.Parent = screens
		CurseFx.hangBeside(icon, screens, -4) -- someone else's
		expect(icon.SizeOffset).toEqual(Vector2.zero)
		CurseFx.hangBeside(icon, screens, -5)
		expect(icon.SizeOffset.X).toBeCloseTo(CurseModel.beside(116, 44), 4)
		icons.Enabled = false
		CurseFx.hangBeside(icon, screens, -5)
		expect(icon.SizeOffset).toEqual(Vector2.zero)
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
