--!strict
-- The dodge charges you have left (#12, #23), as two pips: white is ready, yellow is filling, slate is spent. From the
-- Player attributes `DodgeCharges` and `DodgeRechargeAt`. The caller places the frame: on the DODGE button on touch, by
-- the weapon strip on a computer.
-- Spec: tests/unit/client/ui/DodgePips.spec.luau

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
local HitSheet = require(script.Parent.Parent.vfx.HitSheet)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local DodgePips = {}

DodgePips.PIP = Vector2.new(16, 9) -- px
DodgePips.GAP = 2
DodgePips.ALMOST = 0.99 -- a pip is only full once the server gives the charge back

local MAX = DodgeRules.Config.MaxCharges
local READY, FILLING, EMPTY = UiStyle.Colors.Text, UiStyle.Colors.Action, Color3.fromHex("#546187")
-- The picture's sides lean 3 px over its 9 px height, and its white part covers this much of a gradient turned that way.
local SLANT = math.deg(math.atan(3 / 9))
local FROM, TO = 0.275, 0.725
local HOP = TweenInfo.new(0.07, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, true) -- up and back when one is ready

-- How full each pip is, 0 to 1. One charge comes back at a time.
function DodgePips.levels(charges: number, rechargeAt: number, now: number): { number }
	local levels = {}
	for i = 1, MAX do
		local level = if i <= charges then 1 else 0
		if i == charges + 1 and rechargeAt > 0 then
			level = math.clamp(1 - (rechargeAt - now) / DodgeRules.Config.RechargeSeconds, 0, DodgePips.ALMOST)
		end
		table.insert(levels, level)
	end
	return levels
end

-- A pip's colours when it is `level` full, from left to right. The edge between them slants like the pip.
function DodgePips.tint(level: number): ColorSequence
	if level <= 0 or level >= 1 then
		return ColorSequence.new(if level >= 1 then READY else EMPTY)
	end
	local at = FROM + (TO - FROM) * level
	return ColorSequence.new({
		ColorSequenceKeypoint.new(0, FILLING),
		ColorSequenceKeypoint.new(at, FILLING),
		ColorSequenceKeypoint.new(at + 0.001, EMPTY),
		ColorSequenceKeypoint.new(1, EMPTY),
	})
end

type Pip = { image: ImageLabel, home: UDim2, tint: UIGradient, level: number }

local function newPip(holder: Frame, i: number): Pip
	local image = Instance.new("ImageLabel")
	image.Name = `Pip{i}`
	image.Position = UDim2.fromOffset((i - 1) * (DodgePips.PIP.X + DodgePips.GAP), 0)
	image.Size = UDim2.fromOffset(DodgePips.PIP.X, DodgePips.PIP.Y)
	image.BackgroundTransparency = 1
	image.Image = HitSheet.IMAGE
	image.ImageRectOffset = HitSheet.Pip.offset
	image.ImageRectSize = HitSheet.Pip.size
	local tint = Instance.new("UIGradient")
	tint.Rotation = SLANT
	tint.Parent = image
	image.Parent = holder
	return { image = image, home = image.Position, tint = tint, level = 1 }
end

-- `player` holds the two attributes. Destroying the frame ends it.
function DodgePips.new(parent: Instance, player: Instance): Frame
	local holder = Instance.new("Frame")
	holder.Name = "DodgePips"
	holder.Size = UDim2.fromOffset(MAX * DodgePips.PIP.X + (MAX - 1) * DodgePips.GAP, DodgePips.PIP.Y)
	holder.BackgroundTransparency = 1
	holder.Active = false
	holder.Interactable = false
	local pips: { Pip } = {}
	for i = 1, MAX do
		table.insert(pips, newPip(holder, i))
	end

	local filling: RBXScriptConnection? = nil
	local function draw()
		local charges, rechargeAt = player:GetAttribute("DodgeCharges"), player:GetAttribute("DodgeRechargeAt")
		charges = if type(charges) == "number" then charges else MAX -- full until the server says
		rechargeAt = if type(rechargeAt) == "number" then rechargeAt else 0
		local now = Workspace:GetServerTimeNow()
		for i, level in DodgePips.levels(charges :: number, rechargeAt :: number, now) do
			local pip = pips[i]
			pip.tint.Color = DodgePips.tint(level)
			if level == 1 and pip.level < 1 and not GuiService.ReducedMotionEnabled then
				pip.image.Position = pip.home
				TweenService:Create(pip.image, HOP, { Position = pip.home - UDim2.fromOffset(0, 2) }):Play()
			end
			pip.level = level
		end
		local due = (rechargeAt :: number) <= now -- 0 while nothing recharges
		if due and filling then
			filling:Disconnect()
			filling = nil
		elseif not due and not filling then
			filling = RunService.Heartbeat:Connect(draw)
		end
	end
	local changed = {
		player:GetAttributeChangedSignal("DodgeCharges"):Connect(draw),
		player:GetAttributeChangedSignal("DodgeRechargeAt"):Connect(draw),
	}
	holder.Destroying:Connect(function()
		for _, c in changed do
			c:Disconnect()
		end
		if filling then
			filling:Disconnect()
		end
	end)
	draw()
	holder.Parent = parent
	return holder
end

return DodgePips
