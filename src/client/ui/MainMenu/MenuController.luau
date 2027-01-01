--!strict
-- Starts the main menu (#52) and connects it to the rest of the client. Other systems plug in through setHooks:
-- `play(modeId)` for the match loop (#13) or warm-up (#24), `skins` for the picker (#30), `settings` for #18.
-- Until a hook is set, PLAY just closes the menu into the map, and SKINS and SETTINGS show "SOON".
-- Brain Cells (#21) and the last-picked card arrive through setBrainCells and setCard; the menu never guesses.
-- From a match, MENU in the top bar or M opens LeaveBox, and the Settings window has BACK TO MENU: two steps each. Once
-- the match is over, MENU and M go straight to the menu.
-- Preview: in Studio, set the Workspace attribute `MenuPreview = true` to see every piece filled with sample
-- values. A live server never runs it.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local UiKit = require(script.Parent.Parent.UiKit)
local DeckBuilderController = require(script.Parent.Parent.DeckBuilder.DeckBuilderController)
local LeaveBox = require(script.Parent.LeaveBox)
local MainMenu = require(script.Parent.MainMenu)
local MenuModel = require(script.Parent.MenuModel)
local MenuMotion = require(script.Parent.MenuMotion)
local MenuIcons = require(script.Parent.MenuIcons)
local PacksController = require(script.Parent.Parent.Packs.PacksController)
local ShopController = require(script.Parent.Parent.Shop.ShopController)
local ShopModel = require(script.Parent.Parent.Shop.ShopModel)
local ShopPage = require(script.Parent.Parent.Shop.ShopPage)
local ShopStore = require(script.Parent.Parent.Shop.ShopStore)
local SettingsController = require(script.Parent.Parent.Settings.SettingsController)
local SkinPickerController = require(script.Parent.Parent.SkinPicker.SkinPickerController)
local SettingsModel = require(script.Parent.Parent.Settings.SettingsModel)
local CombatInput = require(script.Parent.Parent.Parent.Weapons.CombatInput)
local Music = require(script.Parent.Parent.Parent.sfx.Music)
local Sfx = require(script.Parent.Parent.Parent.sfx.Sfx)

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
local shop: ShopController.Shop? = nil -- only while ShopModel.ON_HOME
local connections: { RBXScriptConnection } = {}
local skipIntro: (() -> ())? = nil
local snapBack: (() -> ())? = nil -- shows the server's EquippedSkin again; set by followSkin
local lastPick: string? = nil -- only the latest pick may snap back
local SNAP_BACK_SECONDS = 2 -- how long a pick waits for the server before the page shows its answer

-- Fire, scope, dodge and jump stay off behind the menu, as they do behind Settings (#18).
local function setCombat(on: boolean)
	(CombatInput.get().Fire.Parent :: InputContext).Enabled = on
end

-- Settings, the pack screen (#111) or, on the shop page, Roblox's purchase window is open over the menu.
local function covered(): boolean
	return SettingsController.isOpen()
		or PacksController.isOpen()
		or (shop ~= nil and shop.page.shown and ShopController.asking(shop))
end

local function selectForGamepad(m: MainMenu.Menu)
	local gamepad = UserInputService.PreferredInput == Enum.PreferredInput.Gamepad
	MainMenu.setHint(m, gamepad)
	if PacksController.isOpen() then -- it covers the menu (#111)
		PacksController.refocus()
	elseif gamepad and SettingsController.isOpen() then
		return -- so does Settings: A must not press a button behind it
	elseif gamepad then
		GuiService.SelectedObject = MainMenu.firstButton(m)
	elseif GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(m.gui) then
		GuiService.SelectedObject = nil -- else its button stays lit beside the one under the mouse or finger
	end
end

-- The HUD (#7) has nothing to say while the menu covers the match, and it reads as clutter through the dim.
-- Its guis are switched by name so HudController keeps running untouched. The thumbstick, jump button and the
-- touch FIRE, JUMP and DODGE (#18) go with it: they would show through the dim and take touches meant for the menu.
local FREE_MOUSE = "BonkMenuMouse"
local LEAVE_KEY = Enum.KeyCode.M
local mouseFreed = false
local iconWas = true -- the mouse cursor's state before the menu freed it
-- the menu is open; LEAVE THE MATCH? is open; Alt is held to reach a button in first person
local freeFor = { menu = false, leave = false, alt = false }
local menuButton: ScreenGui? = nil
local leaveBox: LeaveBox.LeaveBox? = nil

-- First person locks the mouse to the centre again every frame, so while the menu or the box is up or Alt is held it is
-- freed after the camera each frame (as SettingsController does), or no button could be clicked.
local function refreshMouse()
	local want = freeFor.menu or freeFor.leave or freeFor.alt
	if want == mouseFreed then
		return
	end
	mouseFreed = want
	if want then
		iconWas = UserInputService.MouseIconEnabled
		RunService:BindToRenderStep(FREE_MOUSE, Enum.RenderPriority.Camera.Value + 10, function()
			UserInputService.MouseBehavior = Enum.MouseBehavior.Default
			UserInputService.MouseIconEnabled = true
		end)
	else
		RunService:UnbindFromRenderStep(FREE_MOUSE)
		UserInputService.MouseIconEnabled = iconWas
	end
end

-- What the match draws all the time, over the world. These exist by now: the menu starts last (init.client.luau).
function MenuController.showMatch(playerGui: Instance, visible: boolean)
	for _, name in { "Hud", "HudEdge", "TouchControls", "KillFeed", "BonkCallouts" } do
		local gui = playerGui:FindFirstChild(name)
		if gui and gui:IsA("ScreenGui") then
			gui.Enabled = visible
		end
	end
end

local function setHudVisible(visible: boolean)
	GuiService.TouchControlsEnabled = visible
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	if playerGui then
		MenuController.showMatch(playerGui, visible)
	end
	-- The match's old settings gear (#18) stays hidden: SETTINGS sits in the top bar beside MENU instead.
	local gear = playerGui and playerGui:FindFirstChild("Settings") and playerGui.Settings:FindFirstChild("Gear")
	if gear and gear:IsA("GuiObject") then
		gear.Visible = false -- SETTINGS lives in the top bar now
	end
	if menuButton then
		menuButton.Enabled = visible -- the way back to the menu shows only while the match does
	end
	freeFor.menu = not visible
	refreshMouse()
end

-- MENU and SETTINGS in Roblox's top bar, right after its chat and voice buttons, round and 44 px like them.
-- First person locks the mouse, so on a computer each wears the key that does the same (or hold Alt and click).
local function topBarButton(
	row: Frame,
	name: string,
	icon: MenuIcons.Name,
	order: number,
	key: Enum.KeyCode,
	onPress: () -> ()
)
	local button = Instance.new("ImageButton")
	button.Name = name
	button.LayoutOrder = order
	button.Size = UDim2.fromOffset(44, 44)
	button.BackgroundColor3 = Color3.new(0, 0, 0)
	button.BackgroundTransparency = 0.3
	button.AutoButtonColor = true
	button.Parent = row
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(1, 0)
	corner.Parent = button
	local image = MenuIcons.add(button, icon)
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(0.78, 0.78)
	local hint, holder = UiKit.sticker("Key", button, UiStyle.Colors.Action, UDim.new(0, 6))
	holder.AnchorPoint = Vector2.new(1, 1)
	holder.Position = UDim2.fromScale(1.08, 1.04)
	holder.Size = UDim2.fromOffset(20, 20)
	local letter = UiKit.number("Letter", hint, 14)
	letter.Size = UDim2.fromScale(1, 1)
	letter.Text = UserInputService:GetStringForKeyCode(key)
	local function show()
		holder.Visible = UserInputService.PreferredInput == Enum.PreferredInput.KeyboardAndMouse
	end
	show()
	table.insert(connections, UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(show))
	button.Activated:Connect(function()
		MenuController.cue("Press")
		onPress()
	end)
end

-- MENU or M: LEAVE THE MATCH? over whatever the match shows, or straight to the menu once the match is over. Not over
-- the menu itself.
local function askToLeave()
	if menu and leaveBox and not menu.gui.Enabled then
		SettingsController.close() -- one window at a time; before the box, because closing it turns combat on
		if MenuModel.asksToLeave(Workspace:GetAttribute("RoundPhase")) then
			leaveBox.open()
		else
			MenuController.open()
		end
	end
end

local function newMenuButton(parent: Instance): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = "MenuButton"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.TopbarSafeInsets
	gui.DisplayOrder = 21 -- over the dim of the draft (20) and the map vote (18), so it can be tapped there too
	gui.Enabled = false
	local row = Instance.new("Frame")
	row.Name = "Row"
	row.BackgroundTransparency = 1
	row.Size = UDim2.fromScale(1, 1)
	row.Parent = gui
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.Padding = UDim.new(0, 8) -- the same gap Roblox leaves between its own top bar buttons
	layout.Parent = row
	local lead = Instance.new("UIPadding")
	lead.PaddingLeft = UDim.new(0, 6) -- the inset already starts about 2 px after the chat button
	lead.Parent = row
	topBarButton(row, "Menu", "Home", 1, LEAVE_KEY, askToLeave)
	topBarButton(row, "Settings", "Settings", 2, Enum.KeyCode.P, function()
		SettingsController.open()
	end)
	gui.Parent = parent
	return gui
end

-- The Practice Range (#24) opens through that tab's Range.RangeEntry module. It ships in its own PR, so it is
-- looked up, not required. #135: a player has no body until PLAY, so until the module and the server's
-- `OpenPracticeRange` remote (`event`) are in the game, and the server says this experience has a range place
-- (`PracticeRangeOpen`), the menu leaves the mode out rather than closing onto nothing.
function MenuController.rangeEntry(event: unknown): ModuleScript?
	local client = script.Parent.Parent.Parent
	local range = client:FindFirstChild("Range")
	local entry = range and range:FindFirstChild("RangeEntry")
	local open = Workspace:GetAttribute("PracticeRangeOpen") == true
	if open and entry and entry:IsA("ModuleScript") and typeof(event) == "Instance" and event:IsA("RemoteEvent") then
		return entry
	end
	return nil
end

local function openRange()
	local entry = MenuController.rangeEntry((Remotes :: any).OpenPracticeRange)
	if entry then
		(require :: any)(entry).open()
	end
end

-- The shared Settings window (#18) is raised over the menu once (its gui sits under the menu's by default), so it
-- shows on top whether SETTINGS, P or the gamepad View button opens it.
local function raiseSettings(m: MainMenu.Menu)
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local gui = playerGui and playerGui:FindFirstChild("Settings")
	if gui and gui:IsA("ScreenGui") then
		gui.DisplayOrder = math.max(gui.DisplayOrder, m.gui.DisplayOrder + 5) -- over the pack screen (25) too
	end
end

local function openSettings(m: MainMenu.Menu)
	raiseSettings(m)
	SettingsController.open()
end

local backdrop: CFrame? = nil -- where the camera goes back to when the menu closes

-- The lunch counter covers the whole screen, so while the menu is open the camera looks straight up: a phone then
-- draws the sky, not a map nobody sees. Closing turns it to the map's backdrop spot, for the wait until you spawn.
-- (The server streams that spot in through Shared.MenuBackdrop, wherever the camera looks.)
local function aimBackdrop(open: boolean)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	if not open then
		if backdrop then
			camera.CFrame = backdrop
			backdrop = nil
		end
		camera.CameraType = Enum.CameraType.Custom
		return
	end
	local from: CFrame = MenuModel.shot(Workspace:FindFirstChild(MenuModel.mapName())) or backdrop or camera.CFrame
	backdrop = from
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.new(from.Position) * CFrame.Angles(math.rad(90), 0, 0)
end

function MenuController.close()
	if menu then
		MainMenu.setVisible(menu, false)
		aimBackdrop(false)
		setHudVisible(true)
		setCombat(true)
		GuiService.SelectedObject = nil
	end
end

-- Shows the menu on its home page (after a match, or from a "back to menu" button).
function MenuController.open()
	if menu then
		if leaveBox then
			leaveBox.close()
		end
		MainMenu.showHome(menu)
		MainMenu.setVisible(menu, true)
		Remotes.SetReady:FireServer({ ready = false }) -- #135: back in the menu is out of the match
		aimBackdrop(true)
		setHudVisible(false)
		setCombat(false)
		selectForGamepad(menu)
	end
end

function MenuController.setHooks(new: Hooks)
	hooks = new
end

-- The menu's button sounds: MenuPress and MenuHover in SoundManifest (#181), on the Sfx and Master sliders. Sound only
-- doubles what the pop and the ink splat already show, so nothing depends on it. `input` is the last one used:
-- a finger gets no hover sound, as a tap enters the button (MouseEnter) and presses it at once, so both would play (#28).
function MenuController.cue(cue: MainMenu.Cue, input: Enum.UserInputType?)
	if cue == "Hover" and input == Enum.UserInputType.Touch then
		return
	end
	Sfx.play(`Menu{cue}`)
end

-- The hero card follows Meme Mode, which SettingsController (#18) keeps as a Player attribute.
local function followMemeMode(m: MainMenu.Menu)
	local function update()
		MainMenu.setMemeMode(m, SettingsController.get("MemeMode") ~= 0)
	end
	update()
	local changed = Players.LocalPlayer:GetAttributeChangedSignal(SettingsModel.attribute("MemeMode"))
	table.insert(connections, changed:Connect(update))
end

-- LEAVE THE MATCH? closes as the match ends: it would cover the awards, and there is nothing left to lose (#28).
function MenuController.followMatchEnd(box: LeaveBox.LeaveBox)
	table.insert(
		connections,
		Workspace:GetAttributeChangedSignal("RoundPhase"):Connect(function()
			if not MenuModel.asksToLeave(Workspace:GetAttribute("RoundPhase")) then
				box.close()
			end
		end)
	)
end

-- The theme plays while the menu shows, whatever opened or closed it.
function MenuController.followTheme(gui: ScreenGui)
	local function update()
		Music.set("menu", gui.Enabled)
	end
	update()
	table.insert(connections, gui:GetPropertyChangedSignal("Enabled"):Connect(update))
end

-- The server's EquippedSkin is the truth (#30): the Characters page shows it, and a pick it turns down
-- snaps back after SNAP_BACK_SECONDS (as #30's own picker does). setSkin shows the default skin while there is none.
local function followSkin(m: MainMenu.Menu)
	local player = Players.LocalPlayer
	local function update()
		local id = player:GetAttribute("EquippedSkin")
		if menu == m then
			MainMenu.setSkin(m, if type(id) == "string" then id else nil)
		end
	end
	snapBack = update
	update()
	table.insert(connections, player:GetAttributeChangedSignal("EquippedSkin"):Connect(update))
end

-- Each mode card with `newUntil` wears NEW while that Player attribute is false (#24 sets SeenWarmup). Unset means
-- the save is still loading, so no tag yet.
function MenuController.followNewModes(m: MainMenu.Menu, player: Instance)
	for _, mode in MenuModel.MODES do
		local attribute = mode.newUntil
		if attribute then
			local function update()
				MainMenu.setModeNew(m, mode.id, player:GetAttribute(attribute) == false)
			end
			update()
			table.insert(connections, player:GetAttributeChangedSignal(attribute):Connect(update))
		end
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
	if menu or Workspace:GetAttribute("PracticeRange") == true then
		return -- #24: the Practice Range is its own place, and its exit pad leads back to the main place's menu
	end
	local player = Players.LocalPlayer
	MenuMotion.reduced = GuiService.ReducedMotionEnabled
	local event = (Remotes :: any).OpenPracticeRange
	local modes = MenuModel.openModes(MenuModel.MODES, { PracticeRange = MenuController.rangeEntry(event) == nil })
	local m = MainMenu.new(player:WaitForChild("PlayerGui"), modes, {
		play = function(modeId: string)
			DeckBuilderController.keep() -- before SetReady and the range trip: the server takes them in this order
			if modeId == "PracticeRange" then
				if MenuController.rangeEntry(event) then -- a shut mode has no card; this keeps the menu open if it ever does
					MenuController.close()
					openRange()
				end
				return
			end
			MenuController.close()
			Remotes.SetReady:FireServer({ ready = true }) -- #135: PLAY puts the player in the match
			if hooks.play then
				hooks.play(modeId)
			end
		end,
		skins = function()
			if hooks.skins then
				hooks.skins()
			end
		end,
		packs = PacksController.open,
		shop = function(on: boolean)
			if shop then
				ShopPage.idle(shop.page, on)
				if on then
					ShopController.opened(shop)
				end
			end
		end,
		settings = function()
			if hooks.settings then
				hooks.settings()
			else
				openSettings((menu :: any) :: MainMenu.Menu) -- set by the time a button can be pressed
			end
		end,
		skinPicked = function(id: string)
			SkinPickerController.equip(id)
			lastPick = id
			local snap = snapBack
			if snap then
				task.delay(SNAP_BACK_SECONDS, function()
					if lastPick == id then
						snap()
					end
				end)
			end
			if hooks.skinPicked then
				hooks.skinPicked(id)
			end
		end,
		sound = function(cue: MainMenu.Cue)
			if cue == "Hover" and covered() then
				return -- MouseEnter also fires on a button that something covers
			end
			if hooks.sound then
				hooks.sound(cue)
			else
				MenuController.cue(cue, UserInputService:GetLastInputType())
			end
		end,
	}, not Config.Hands.Enabled, ShopModel.ON_HOME) -- the draft doesn't use the deck: DECK opens by itself with hands
	menu = m
	DeckBuilderController.start(m.deckBody, m.parts)
	m.deckFirst = DeckBuilderController.firstButton
	local shopBody = m.shopBody
	if shopBody then
		local new = ShopController.start(shopBody, m.parts, ShopStore.live())
		shop = new
		m.shopFirst = function()
			return ShopPage.firstButton(new.page)
		end
	end
	menuButton = newMenuButton(m.gui.Parent :: Instance)
	local box: LeaveBox.LeaveBox
	box = LeaveBox.new(m.gui.Parent :: Instance, function(open: boolean)
		freeFor.leave = open
		refreshMouse()
		setCombat(not open)
		if open and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
			GuiService.SelectedObject = box.stay
		elseif not open and GuiService.SelectedObject and GuiService.SelectedObject:IsDescendantOf(box.gui) then
			GuiService.SelectedObject = nil
		end
	end, MenuController.open)
	leaveBox = box
	MenuController.followMatchEnd(box)
	SettingsController.setLeave(function()
		box.close()
		return not m.gui.Enabled
	end, MenuController.open)
	followMemeMode(m)
	MenuController.followTheme(m.gui)
	MenuController.followNewModes(m, player)
	followSkin(m)

	local function fit()
		local inset = m.gui.AbsolutePosition - m.edgeGui.AbsolutePosition
		MainMenu.applyScale(m, m.gui.AbsoluteSize, inset)
		if shop then
			local scale = m.scale.Scale
			local edge = math.max(inset.X, m.edgeGui.AbsoluteSize.X - m.gui.AbsoluteSize.X - inset.X, 0) / scale
			ShopPage.fit(shop.page, m.design, MenuModel.layout(m.compact == true), scale, edge)
		end
	end
	fit()
	for _, gui in { m.gui, m.edgeGui } do
		table.insert(connections, gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit))
		table.insert(connections, gui:GetPropertyChangedSignal("AbsolutePosition"):Connect(fit))
	end

	-- The engine hands the camera to a body that spawns: take it back while the menu is open.
	table.insert(
		connections,
		player.CharacterAdded:Connect(function()
			task.defer(function()
				if menu == m and m.gui.Enabled then
					aimBackdrop(true)
				end
			end)
		end)
	)
	-- #135: MENU mid-round while spectating: the spectator camera holds the view until the server answers (InMatch
	-- false), then lets go; aim at the backdrop again after it
	table.insert(
		connections,
		player:GetAttributeChangedSignal("InMatch"):Connect(function()
			if m.gui.Enabled and player:GetAttribute("InMatch") ~= true then
				task.defer(function()
					if menu == m and m.gui.Enabled then
						aimBackdrop(true)
					end
				end)
			end
		end)
	)
	-- #135: a player who joins has no character, so nothing above has aimed the camera yet: aim it now (after the default
	-- camera scripts start), and again whenever a new map arrives while the menu is open (#98)
	task.defer(function()
		if menu == m and m.gui.Enabled then
			aimBackdrop(true)
		end
	end)
	table.insert(
		connections,
		Workspace.ChildAdded:Connect(function(child: Instance)
			if child.Name == MenuModel.mapName() and m.gui.Enabled then
				task.defer(function()
					if menu == m and m.gui.Enabled then
						aimBackdrop(true)
					end
				end)
			end
		end)
	)
	-- #135: MENU removes the body, but Roblox's ControlModule keeps its old Humanoid and calls Player:Move every
	-- frame ("player currently has no character"): its controls go off as the body goes and stay off while there
	-- is none, and its move call skips while there is no character (its disable step and a controller switch, a
	-- touch after a mouse, still call it once)
	task.spawn(function()
		local scripts = player:WaitForChild("PlayerScripts")
		local module = scripts:WaitForChild("PlayerModule", 10)
		if module == nil or not module:IsA("ModuleScript") then
			return
		end
		local ok, controls = pcall(function()
			return (require :: any)(module):GetControls()
		end)
		if not ok or controls == nil or menu ~= m then
			return
		end
		local move = controls.moveFunction
		if typeof(move) == "function" then
			controls.moveFunction = function(who: Player, ...)
				if who.Character ~= nil then
					move(who, ...)
				end
			end
		end
		local function follow()
			if player.Character then
				controls:Enable()
			else
				controls:Disable()
			end
		end
		follow()
		table.insert(connections, player:GetPropertyChangedSignal("Character"):Connect(follow))
		table.insert(
			connections,
			player.CharacterRemoving:Connect(function()
				controls:Disable() -- while Character is still set
			end)
		)
	end)

	table.insert(
		connections,
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(function()
			MenuMotion.reduced = GuiService.ReducedMotionEnabled
			MainMenu.startIdle(m) -- the first time, if the menu was built with Reduced Motion on
			MainMenu.setVisible(m, m.gui.Enabled) -- starts or stops what moves by itself, now
		end)
	)
	table.insert(
		connections,
		-- MapService parents the map first, then sets MapId: by now the map is in the world.
		Workspace:GetAttributeChangedSignal("MapId"):Connect(function()
			if m.gui.Enabled then
				aimBackdrop(true)
			end
		end)
	)
	table.insert(
		connections,
		UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(function()
			if m.gui.Enabled then
				selectForGamepad(m)
				task.defer(setHudVisible, false) -- after TouchControls turns its buttons back on for the new device
			elseif box.gui.Enabled and UserInputService.PreferredInput == Enum.PreferredInput.Gamepad then
				GuiService.SelectedObject = box.stay
			end
		end)
	)
	table.insert(
		connections,
		UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
			if input.KeyCode == Enum.KeyCode.LeftAlt then
				freeFor.alt = true
				refreshMouse()
			end
			if not m.gui.Enabled then
				local leaveKey = input.KeyCode == LEAVE_KEY and not processed -- typing an M in the chat is `processed`
				if box.gui.Enabled and (leaveKey or input.KeyCode == Enum.KeyCode.ButtonB) then
					box.close()
				elseif leaveKey then
					askToLeave()
				end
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
				skipIntro() -- does nothing while the pictures load, or once the opening is over
			end
			if input.KeyCode == Enum.KeyCode.ButtonB and m.page ~= "Home" and not covered() then
				MainMenu.showHome(m)
				selectForGamepad(m)
			end
		end)
	)

	local function releaseAlt()
		freeFor.alt = false
		refreshMouse()
	end
	table.insert(
		connections,
		UserInputService.InputEnded:Connect(function(input: InputObject)
			if input.KeyCode == Enum.KeyCode.LeftAlt then
				releaseAlt()
			end
		end)
	)
	-- Alt released in another window never reaches the game.
	table.insert(connections, UserInputService.WindowFocusReleased:Connect(releaseAlt))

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

	PacksController.followCount(function(packs)
		MainMenu.setPacks(m, packs)
	end)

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
	MainMenu.startIdle(m)
	setHudVisible(false)
	raiseSettings(m)
	setCombat(false)
	-- Closing Settings over the menu turns combat back on and drops the gamepad's selection: undo both.
	local combat = CombatInput.get().Fire.Parent :: InputContext
	table.insert(
		connections,
		combat:GetPropertyChangedSignal("Enabled"):Connect(function()
			if combat.Enabled and m.gui.Enabled then
				combat.Enabled = false
				selectForGamepad(m)
			end
		end)
	)
	skipIntro = MainMenu.intro(m)
	selectForGamepad(m)
end

function MenuController.stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	snapBack = nil
	if menu then
		DeckBuilderController.stop()
		if shop then
			ShopController.stop(shop)
			shop = nil
		end
		MainMenu.destroy(menu)
		menu = nil
		Music.set("menu", false)
		aimBackdrop(false)
		setHudVisible(true)
	end
	if menuButton then
		menuButton:Destroy()
		menuButton = nil
	end
	if leaveBox then
		leaveBox.close()
		leaveBox.gui:Destroy()
		leaveBox = nil
	end
	freeFor.alt = false
	refreshMouse()
	skipIntro = nil
end

return MenuController
