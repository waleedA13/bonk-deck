--!strict
-- The awards screen (#25) on this client: frees the mouse for its buttons and stays out of the main menu's way.
-- Shown by the server's MatchSummary, or by AwardsPreview.

local ContentProvider = game:GetService("ContentProvider")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CombatInput = require(script.Parent.Parent.Parent.Weapons.CombatInput)
local Music = require(script.Parent.Parent.Parent.sfx.Music)
local Sfx = require(script.Parent.Parent.Parent.sfx.Sfx)
local AwardRules = require(script.Parent.AwardRules)
local AwardsScreen = require(script.Parent.AwardsScreen)
local AwardsSounds = require(script.Parent.AwardsSounds)
local PacksController = require(script.Parent.Parent.Packs.PacksController)
local Types = require(ReplicatedStorage.Shared.Types)
local VfxWarm = require(script.Parent.Parent.Parent.vfx.VfxWarm)
local WinCrown = require(script.Parent.WinCrown)

local FREE_MOUSE = "AwardsFreeMouse"

local AwardsController = {}

local screen: AwardsScreen.AwardsScreen? = nil
local stopWarm: (() -> ())? = nil

local function cool()
	if stopWarm then
		stopWarm()
		stopWarm = nil
	end
end

local function menuOpen(playerGui: Instance): boolean
	local menu = playerGui:FindFirstChild("MainMenu")
	return menu ~= nil and menu:IsA("ScreenGui") and menu.Enabled
end

local function build(playerGui: Instance): AwardsScreen.AwardsScreen
	local s = AwardsScreen.new(playerGui, false)
	s.openPack = PacksController.openInMatch
	s.covered = PacksController.coversMatch
	s.crownOf = function(id)
		return WinCrown.of(Players:GetPlayerByUserId(id))
	end
	s.play = function(name)
		Sfx.play(name)
	end
	local free = false
	s.gui:GetPropertyChangedSignal("Enabled"):Connect(function()
		if s.gui.Enabled == free then
			return
		end
		free = s.gui.Enabled
		Music.set("awards", free)
		if free then -- first person's camera locks the mouse again every frame, so it is freed after the camera
			RunService:BindToRenderStep(FREE_MOUSE, Enum.RenderPriority.Camera.Value + 10, function()
				UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			end)
		else
			RunService:UnbindFromRenderStep(FREE_MOUSE)
			for _, name in AwardsSounds.NAMES do -- none of it runs on into the map vote
				Sfx.cut(name)
			end
		end
	end)
	return s
end

local function get(playerGui: Instance): AwardsScreen.AwardsScreen
	local s = screen or build(playerGui)
	screen = s
	return s
end

-- Shows a match summary until the awards end (`endsAt`, server time) or the main menu opens. Yields until
-- then. A player in the main menu is not in the match and sees nothing.
function AwardsController.show(summary: AwardRules.Summary, endsAt: number)
	local player = Players.LocalPlayer
	local playerGui = player:WaitForChild("PlayerGui")
	if menuOpen(playerGui) then
		cool()
		return
	end
	local s = get(playerGui)
	s.reducedMotion = GuiService.ReducedMotionEnabled
	s:setPacks(PacksController.openable(endsAt)) -- before `show`: a change while it is open draws everything again
	s:show(summary, player.UserId, endsAt)
	while s.gui.Enabled and not menuOpen(playerGui) do
		-- Settings and LEAVE THE MATCH? turn combat off while they are open, and clear the selection as they close.
		if (CombatInput.get().Fire.Parent :: InputContext).Enabled then
			s:select()
		end
		task.wait(0.2)
		local packs = PacksController.openable(endsAt) -- the server may count this match's pack a moment later
		s:setPacks(packs)
		PacksController.warm(packs > 0 and s:hides()) -- its copy is a dot in the middle of the screen
	end
	PacksController.warm(false)
	s:hide()
	cool()
end

local function inMatch(): boolean
	return Players.LocalPlayer:GetAttribute("InMatch") == true -- the server's; false in the main menu
end

function AwardsController.start()
	-- Roblox fetches none of the pictures while the screen is hidden, and the awards last only six seconds. The
	-- screen's own ones show in its first moments, so they are kept drawn until then; it draws the trophies itself.
	local function loadArt()
		local round = Workspace:GetAttribute("Round")
		if type(round) == "number" and round >= 2 and inMatch() then
			local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
			if not stopWarm then
				local parts: { string } = {}
				for _, id in AwardsScreen.Parts :: { [string]: string } do
					table.insert(parts, id)
				end
				stopWarm = VfxWarm.start(playerGui, parts, {})
			end
			ContentProvider:PreloadAsync(get(playerGui):pictures())
		end
	end
	Workspace:GetAttributeChangedSignal("Round"):Connect(loadArt)
	Players.LocalPlayer:GetAttributeChangedSignal("InMatch"):Connect(loadArt) -- PLAY pressed in a late round
	task.spawn(loadArt)

	-- Remotes waits for the server's folder.
	task.spawn(function()
		local Remotes = require(ReplicatedStorage.Shared.Remotes)
		Remotes.MatchSummary.OnClientEvent:Connect(function(summary: Types.MatchSummaryPayload)
			if summary.awardsEndAt and inMatch() then
				AwardsController.show(summary, summary.awardsEndAt)
			else
				cool()
			end
		end)
	end)
end

return AwardsController
