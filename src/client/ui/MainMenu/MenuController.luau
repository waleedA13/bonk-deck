--!strict
-- Starts the main menu (#52) and connects it to the rest of the client. Other systems plug in through setHooks:
-- `play(modeId)` for the match loop (#13) or warm-up (#24), `skins` for the picker (#30), `settings` for #18.
-- Until a hook is set, PLAY just closes the menu into the map, and SKINS and SETTINGS show "SOON".
-- Brain Cells (#21) and the last-picked card arrive through setBrainCells and setCard; the menu never guesses.
-- Preview: in Studio, set the Workspace attribute `MenuPreview = true` to see every piece filled with sample
-- values. A live server never runs it.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiKit = require(script.Parent.Parent.UiKit)
local MainMenu = require(script.Parent.MainMenu)
local MenuModel = require(script.Parent.MenuModel)
local MenuMotion = require(script.Parent.MenuMotion)
local MenuSounds = require(script.Parent.MenuSounds)
local SettingsController = require(script.Parent.Parent.Settings.SettingsController)
local SettingsModel = require(script.Parent.Parent.Settings.SettingsModel)

local MenuController = {}

export type Hooks = {
	play: ((modeId: string) -> ())?,
	skins: (() -> ())?,
	settings: (() -> ())?,
	skinPicked: ((id: string) -> ())?,
	sound: ((cue: MainMenu.Cue) -> ())?,
}

local hooks: Hooks = {}
local menu: MainMenu.Menu? = nil
local connections: { RBXScriptConnection } = {}
local skipIntro: (() -> ())? = nil
local heroWatch: RBXScriptConnection? = nil

local function selectForGamepad(m: MainMenu.Menu)
	local gamepad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	MainMenu.setHint(m, gamepad)
	if gamepad then
		GuiService.SelectedObject = MainMenu.firstButton(m)
	end
end

-- The HUD (#7) has nothing to say while the menu covers the match, and it reads as clutter through the dim.
-- Its guis are switched by name so HudController keeps running untouched. The thumbstick, jump button and the
-- touch FIRE, JUMP and DODGE (#18) go with it: they would show through the dim and take touches meant for the menu.
local function setHudVisible(visible: boolean)
	GuiService.TouchControlsEnabled = visible
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	for _, name in { "Hud", "HudEdge", "TouchControls" } do
		local gui = playerGui and playerGui:FindFirstChild(name)
		if gui and gui:IsA("ScreenGui") then
			gui.Enabled = visible
		end
	end
	-- The match's settings gear (#18) too: the menu has its own SETTINGS, and the gear sits on the tab bar.
	local gear = playerGui and playerGui:FindFirstChild("Settings") and playerGui.Settings:FindFirstChild("Gear")
	if gear and gear:IsA("GuiObject") then
		gear.Visible = visible
	end
end

-- SETTINGS opens the shared Settings window (#18), raised over the menu (its gui sits under the menu's by default).
local function openSettings(m: MainMenu.Menu)
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local gui = playerGui and playerGui:FindFirstChild("Settings")
	if gui and gui:IsA("ScreenGui") then
		gui.DisplayOrder = math.max(gui.DisplayOrder, m.gui.DisplayOrder + 1)
	end
	SettingsController.open()
end

-- While the menu is open the camera shows the map: from its fixed backdrop spot when the map is in the world,
-- else from where the player stands, looking ahead, so the map is
-- the backdrop and the player's own character (shown in the menu instead) is behind the lens.
local function aimBackdrop(open: boolean)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local character = Players.LocalPlayer.Character
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if open and Workspace:FindFirstChild(MenuModel.MAP_NAME) then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(MenuModel.BACKDROP_EYE, MenuModel.BACKDROP_TARGET)
	elseif open and root and root:IsA("BasePart") then
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = root.CFrame * CFrame.new(0, 4, -2) * CFrame.Angles(math.rad(-10), 0, 0)
	elseif not open then
		camera.CameraType = Enum.CameraType.Custom
	end
end

function MenuController.close()
	if menu then
		MainMenu.setVisible(menu, false)
		aimBackdrop(false)
		setHudVisible(true)
		GuiService.SelectedObject = nil
	end
end

-- Shows the menu on its home page (after a match, or from a "back to menu" button).
function MenuController.open()
	if menu then
		MainMenu.showHome(menu)
		MainMenu.setVisible(menu, true)
		aimBackdrop(true)
		setHudVisible(false)
		selectForGamepad(menu)
	end
end

function MenuController.setHooks(new: Hooks)
	hooks = new
end

-- The menu follows the settings SettingsController (#18) keeps as Player attributes: its sounds the
-- sound-effects and master volumes, the hero card Meme Mode.
local function followSettings(m: MainMenu.Menu)
	local player = Players.LocalPlayer
	local function get(id: string): number
		return SettingsController.get(id)
	end
	MenuSounds.setVolume(SettingsModel.volume(get("Sfx"), get("Master")))
	MainMenu.setMemeMode(m, get("MemeMode") ~= 0)
	for _, id in { "Sfx", "Master", "MemeMode" } do
		table.insert(
			connections,
			player:GetAttributeChangedSignal(SettingsModel.attribute(id)):Connect(function()
				MenuSounds.setVolume(SettingsModel.volume(get("Sfx"), get("Master")))
				MainMenu.setMemeMode(m, get("MemeMode") ~= 0)
			end)
		)
	end
end

function MenuController.setBrainCells(count: number?)
	if menu then
		MainMenu.setBrainCells(menu, count)
	end
end

-- The "What's new" panel on the home page; nil hides it.
function MenuController.setNews(title: string?, body: string?)
	if menu then
		MainMenu.setNews(menu, title, body)
	end
end

function MenuController.setCard(info: UiKit.CardInfo?)
	if menu then
		MainMenu.setCard(menu, info)
	end
end

function MenuController.start()
	if menu then
		return
	end
	local player = Players.LocalPlayer
	MenuMotion.reduced = GuiService.ReducedMotionEnabled
	local m = MainMenu.new(player:WaitForChild("PlayerGui"), MenuModel.MODES, {
		play = function(modeId: string)
			MenuController.close()
			if hooks.play then
				hooks.play(modeId)
			end
		end,
		skins = function()
			if hooks.skins then
				hooks.skins()
			end
		end,
		settings = function()
			if hooks.settings then
				hooks.settings()
			else
				openSettings(menu :: MainMenu.Menu)
			end
		end,
		skinPicked = function(id: string)
			player:SetAttribute("SettingSkin", id)
			if hooks.skinPicked then
				hooks.skinPicked(id)
			end
		end,
		sound = function(cue: MainMenu.Cue)
			if hooks.sound then
				hooks.sound(cue)
			else
				MenuSounds.play(cue)
			end
		end,
	})
	menu = m
	MenuSounds.start()
	followSettings(m)

	local function fit()
		MainMenu.applyScale(m, m.gui.AbsoluteSize)
	end
	fit()
	table.insert(connections, m.gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))

	-- The character arrives empty, then its body, then clothes and accessories, with no single "done" signal
	-- that holds on every client. So the copy is retaken shortly after the last piece lands.
	local heroToken = 0
	local function hero(character: Model)
		if heroWatch then
			heroWatch:Disconnect()
		end
		local retake: () -> ()
		function retake()
			heroToken += 1
			local token = heroToken
			task.delay(0.5, function()
				if token ~= heroToken or menu ~= m or player.Character ~= character then
					return
				end
				local humanoid = character:FindFirstChildOfClass("Humanoid")
				if humanoid and humanoid:GetState() == Enum.HumanoidStateType.Freefall then
					retake() -- still dropping in from the spawn: wait for a standing pose
				else
					MainMenu.setHero(m, character)
					if m.gui.Enabled then
						aimBackdrop(true) -- the character has landed: this is where the backdrop looks from
					end
				end
			end)
		end
		heroWatch = character.DescendantAdded:Connect(retake)
		retake()
	end
	table.insert(connections, player.CharacterAdded:Connect(hero))
	if player.Character then
		task.spawn(hero, player.Character)
	end

	table.insert(
		connections,
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
			MenuMotion.reduced = GuiService.ReducedMotionEnabled
		end)
	)
	table.insert(
		connections,
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
			if m.gui.Enabled then
				selectForGamepad(m)
				task.defer(setHudVisible, false) -- after TouchControls turns its buttons back on for the new device
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject)
			if not m.gui.Enabled then
				return
			end
			local t = input.UserInputType
			if
				skipIntro
				and (
					t == Enum.UserInputType.MouseButton1
					or t == Enum.UserInputType.Touch
					or t == Enum.UserInputType.Keyboard
					or t == Enum.UserInputType.Gamepad1
				)
			then
				skipIntro()
				skipIntro = nil
			end
			if input.KeyCode == Enum.KeyCode.ButtonB and m.page ~= "Home" then
				MainMenu.showHome(m)
				selectForGamepad(m)
			end
		end)
	)

	if RunService:IsStudio() and Workspace:GetAttribute("MenuPreview") == true then
		MenuController.setHooks({
			skins = function()
				print("[MenuPreview] skins")
			end,
			play = function(modeId: string)
				print("[MenuPreview] play", modeId)
			end,
			sound = nil,
		})
		MainMenu.setBrainCells(m, 1250)
	end

	MainMenu.setPlayer(m, player.DisplayName, nil)
	task.spawn(function()
		local ok, image = pcall(function()
			return Players:GetUserThumbnailAsync(
				player.UserId,
				Enum.ThumbnailType.HeadShot,
				Enum.ThumbnailSize.Size100x100
			)
		end)
		if ok and menu == m then
			MainMenu.setPlayer(m, player.DisplayName, image)
		end
	end)
	-- The logo's weapon is the Pool Noodle Sniper (#8), which lives in the place, not in this repo.
	local weapons = ReplicatedStorage:FindFirstChild("Weapons")
	local sniper = weapons and weapons:FindFirstChild("NoodleSniper")
	if sniper and sniper:IsA("Model") then
		MainMenu.setLogoModel(m, sniper)
	end
	MainMenu.startIdle(m)
	setHudVisible(false)
	skipIntro = MainMenu.intro(m)
	selectForGamepad(m)
end

function MenuController.stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	if heroWatch then
		heroWatch:Disconnect()
		heroWatch = nil
	end
	if menu then
		MainMenu.destroy(menu)
		menu = nil
		MenuSounds.stop()
		aimBackdrop(false)
		setHudVisible(true)
	end
	skipIntro = nil
end

return MenuController
