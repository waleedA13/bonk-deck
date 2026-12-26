--!strict
-- The phone crosshair (#254): four short white ticks with an ink outline round an open middle, where the next shot goes.
-- On PC the mouse cursor does this job. A drawing only: ShotAim aims, and the server decides every hit.
-- It never grows, kicks or changes colour: the weapons have no spread, so that would show something that isn't true.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CombatInput = require(script.Parent.Parent.Weapons.CombatInput)
local Viewmodel = require(script.Parent.Parent.vfx.Viewmodel.Viewmodel)

local Crosshair = {}

-- Screen px. 25 across in all: a chest 60 studs away is about 9 px wide on a small phone and stays in the open middle.
local GAP = 6 -- from the middle to where a tick's white starts
local LENGTH = 5
local WIDTH = 2.5
local OUTLINE = 1.5
local MARK = 2 * (GAP + LENGTH)

-- Touch only. With a gamepad Roblox draws its own white dot in the middle once a button is pressed (seen in Studio).
function Crosshair.shows(input: Enum.PreferredInput, weaponShown: boolean, shooting: boolean, voting: boolean): boolean
	return input == Enum.PreferredInput.Touch and weaponShown and shooting and not voting
end

-- The map vote's winner stays up for 3 s of the next warm-up, when the weapon already shows again behind its dim.
function Crosshair.voting(playerGui: Instance): boolean
	local vote = playerGui:FindFirstChild("MapVote")
	return vote ~= nil and vote:IsA("ScreenGui") and vote.Enabled
end

function Crosshair.build(): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "BonkCrosshair"
	-- The whole screen, notch included, so its centre is where the camera looks and the shots go (#259).
	gui.ScreenInsets = Enum.ScreenInsets.None
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 11 -- under the hitmarker (12)
	gui.Enabled = false

	local mark = Instance.new("Frame")
	mark.Name = "Mark"
	mark.AnchorPoint = Vector2.new(0.5, 0.5)
	mark.Position = UDim2.fromScale(0.5, 0.5)
	mark.Size = UDim2.fromOffset(MARK, MARK)
	mark.BackgroundTransparency = 1
	mark.Parent = gui

	for _, side in { Vector2.new(1, 0), Vector2.new(0, 1), Vector2.new(-1, 0), Vector2.new(0, -1) } do
		-- Shares of the mark: an offset is whole px only. A 1x screen still draws whole px, so judge 2.5 on a phone.
		local middle = side * (GAP + LENGTH / 2) / MARK
		local size = if side.X ~= 0 then Vector2.new(LENGTH, WIDTH) else Vector2.new(WIDTH, LENGTH)
		local bar = Instance.new("Frame")
		bar.Name = "Tick"
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Position = UDim2.fromScale(0.5 + middle.X, 0.5 + middle.Y)
		bar.Size = UDim2.fromScale(size.X / MARK, size.Y / MARK)
		bar.BackgroundColor3 = UiStyle.Colors.Text
		bar.BorderSizePixel = 0
		local stroke = Instance.new("UIStroke")
		stroke.Color = UiStyle.Colors.Ink
		stroke.Thickness = OUTLINE
		stroke.Parent = bar
		bar.Parent = mark
	end
	return gui
end

function Crosshair.start()
	local gui = Crosshair.build()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui.Parent = playerGui
	-- Off behind the main menu, Settings and LEAVE THE MATCH?.
	local combat = CombatInput.get().Fire.Parent :: InputContext
	RunService.Heartbeat:Connect(function()
		local on = Crosshair.shows(
			UserInputService.PreferredInput,
			Viewmodel.isShown(),
			combat.Enabled,
			Crosshair.voting(playerGui)
		)
		if gui.Enabled ~= on then
			gui.Enabled = on
		end
	end)
end

return Crosshair
