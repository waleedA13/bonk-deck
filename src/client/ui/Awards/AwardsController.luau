--!strict
-- The awards screen (#25) on this client: frees the mouse for CONTINUE and stays out of the main menu's way.
-- Not started from init.client.luau yet: it waits for the server's MatchSummary. Until then only AwardsPreview uses it.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local CombatInput = require(script.Parent.Parent.Parent.Weapons.CombatInput)
local AwardRules = require(script.Parent.AwardRules)
local AwardsScreen = require(script.Parent.AwardsScreen)

local FREE_MOUSE = "AwardsFreeMouse"

local AwardsController = {}

local screen: AwardsScreen.AwardsScreen? = nil

local function menuOpen(playerGui: Instance): boolean
	local menu = playerGui:FindFirstChild("MainMenu")
	return menu ~= nil and menu:IsA("ScreenGui") and menu.Enabled
end

local function build(playerGui: Instance): AwardsScreen.AwardsScreen
	local s = AwardsScreen.new(playerGui, false)
	local free = false
	s.gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if s.gui.Enabled == free then
			return
		end
		free = s.gui.Enabled
		if free then -- first person's camera locks the mouse again every frame, so it is freed after the camera
			RunService:BindToRenderStep(FREE_MOUSE, Enum.RenderPriority.Camera.Value + 10, function()
				UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			end)
		else
			RunService:UnbindFromRenderStep(FREE_MOUSE)
		end
	end)
	return s
end

-- Shows a match summary until the awards end (`endsAt`, server time), CONTINUE, or the main menu opens. Yields until
-- then. A player in the main menu is not in the match and sees nothing.
function AwardsController.show(summary: AwardRules.Summary, endsAt: number)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	if menuOpen(playerGui) then
		return
	end
	local s = screen or build(playerGui)
	screen = s
	s.reducedMotion = GuiService.ReducedMotionEnabled
	s:show(summary, player.UserId, endsAt)
	while s.gui.Enabled and not menuOpen(playerGui) do
		-- Settings and LEAVE THE MATCH? turn combat off while they are open, and clear the selection as they close.
		if (CombatInput.get().Fire.Parent :: InputContext).Enabled then
			s:select()
		end
		task.wait(0.2)
	end
	s:hide()
end

return AwardsController
