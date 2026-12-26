--!strict
-- The dodge charges you have left (#12, #23), as two pips: white is ready, grey is filling, dark is spent. From the
-- Player attributes `DodgeCharges` and `DodgeRechargeAt`. The caller places the frame: on the DODGE button on touch, by
-- the weapon strip on a computer.
-- Spec: tests/unit/client/ui/DodgePips.spec.luau

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local DodgeRules = require(ReplicatedStorage.Shared.Weapons.DodgeRules)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)

local DodgePips = {}

DodgePips.PIP = Vector2.new(16, 9) -- px
DodgePips.GAP = 5
DodgePips.ALMOST = 0.99 -- a pip is only full once the server gives the charge back

local MAX = DodgeRules.Config.MaxCharges
local READY, FILLING = UiStyle.Colors.Text, UiStyle.World.Steel
local POP = TweenInfo.new(0.16, Enum.EasingStyle.Back)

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

type Pip = { fill: Frame, scale: UIScale, level: number }

local function newPip(holder: Frame, i: number): Pip
	local slot = Instance.new("Frame")
	slot.Name = `Pip{i}`
	slot.AnchorPoint = Vector2.new(0.5, 0.5)
	slot.Position = UDim2.new(0, (i - 0.5) * DodgePips.PIP.X + (i - 1) * DodgePips.GAP, 0.5, 0)
	slot.Size = UDim2.fromOffset(DodgePips.PIP.X, DodgePips.PIP.Y)
	slot.BackgroundColor3 = UiStyle.Colors.Ink
	slot.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.4, 0)
	corner.Parent = slot
	local edge = Instance.new("UIStroke")
	edge.Color = UiStyle.Colors.Ink
	edge.Thickness = UiStyle.Outline.Ui
	edge.Parent = slot
	local scale = Instance.new("UIScale")
	scale.Parent = slot
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	fill.Parent = slot
	corner:Clone().Parent = fill
	slot.Parent = holder
	return { fill = fill, scale = scale, level = 1 }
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
		for i, level in DodgePips.levels(charges :: number, rechargeAt :: number, Workspace:GetServerTimeNow()) do
			local pip = pips[i]
			pip.fill.Size = UDim2.fromScale(level, 1)
			pip.fill.BackgroundColor3 = if level == 1 then READY else FILLING
			if level == 1 and pip.level < 1 and not GuiService.ReducedMotionEnabled then
				pip.scale.Scale = 1.6
				TweenService:Create(pip.scale, POP, { Scale = 1 }):Play()
			end
			pip.level = level
		end
		if rechargeAt == 0 and filling then
			filling:Disconnect()
			filling = nil
		elseif rechargeAt ~= 0 and not filling then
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
