--!strict
-- Spectator camera (#19), first person through the watched player's eyes (owner decision 2026-12-14).
-- Starts once you are out of the round (InRound false during a Round, #13), cycles next and previous through the
-- players still standing, moves on when the watched player is knocked out or leaves, keeps the last view through
-- the Draft and hands the camera back when your next round starts. Rules in SpectateRules (spec).
--   Input: one InputContext "Spectate" (E and gamepad R1 next, Q and gamepad L1 previous), on only while
--          watching; touch and mouse use the two arrow buttons. Prompts are icons and key glyphs, no sentences.
--   View:  a Scriptable camera at the watched head, turning with their body (the engine sends no look pitch for
--          another player, so the view is level); their own body is hidden locally like your own in first person,
--          and SpectateHands draws their arms and gun (#265).
--   Streaming: every switch and every few seconds asks the server to stream around the watched player
--          (Player:RequestStreamAroundAsync, client side, no remote).
--          shortcut: that needs a loaded body for its position, so a player far outside the streaming radius holds
--          the last view. Fine for Cafeteria Clash; for a bigger streamed map the server must keep characters loaded.
--   Cards: the watched player's row above the bar, drawn by CardIcons (#17), so CardIcons.start() runs first.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Fighters = require(script.Parent.Parent.Fighters)
local Knockouts = require(script.Parent.Parent.ui.Knockouts.Knockouts)
local UiKit = require(script.Parent.Parent.ui.UiKit)
local CardIcons = require(script.Parent.Parent.ui.CardIcons.CardIcons)
local CardIconsModel = require(script.Parent.Parent.ui.CardIcons.CardIconsModel)
local SpectateHands = require(script.Parent.SpectateHands)
local SpectateRules = require(script.Parent.SpectateRules)

local Spectate = {}

Spectate.TURN_RATE = 12 -- higher follows the watched player's turns faster
Spectate.REACT_SECONDS = 0.5
Spectate.STREAM_EVERY = 3 -- seconds between stream requests while watching
local RENDER_STEP = "BonkSpectate"
local HANDS_STEP = "BonkSpectateHands"
local HEAD_HEIGHT = 1.5 -- studs above the root when the head isn't loaded

local localPlayer = Players.LocalPlayer
local phase: any = nil
local active = false
local played = false -- you have been in a round since you pressed PLAY
local target: number? = nil
local hidden: { [BasePart | Decal]: number } = {}
local hiddenFor: Model? = nil
local hideLate: RBXScriptConnection? = nil
local mouseIcon = true -- what to put back when spectating ends
local lastStream = -math.huge
local connections: { RBXScriptConnection } = {}
local watchers: { [Player]: RBXScriptConnection } = {}

local gui: ScreenGui? = nil
local bar: Frame
local nameLabel: TextLabel
local userLabel: TextLabel
local headshot: ImageLabel
local cards: Frame
local tag: Frame
local tagText: TextLabel
local hints: { TextLabel } = {}
local KEYS = { { Enum.KeyCode.Q, Enum.KeyCode.ButtonL1 }, { Enum.KeyCode.E, Enum.KeyCode.ButtonR1 } } -- previous, next
local context: InputContext? = nil

local function playerOf(id: number?): Player?
	return if id then Players:GetPlayerByUserId(id) else nil
end

-- Who can be watched and how to find them: the match's players and bots by default. A Studio check swaps in
-- stand-in bodies, because one Studio client has no other real players.
export type Source = {
	entries: () -> { SpectateRules.Entry },
	character: (id: number) -> Model?,
	name: (id: number) -> string,
	user: (id: number) -> string, -- @username, "" if unknown
}
Spectate.source = {
	entries = function()
		local entries = {}
		for _, player in Players:GetPlayers() do
			table.insert(entries, { id = player.UserId, inRound = player:GetAttribute("InRound") == true })
		end
		for id, body in Fighters.bots() do
			table.insert(entries, { id = id, inRound = body:GetAttribute("InRound") == true })
		end
		return entries
	end,
	character = Fighters.find,
	name = function(id: number): string
		return Fighters.name(id) or ""
	end,
	user = function(id: number): string
		local player = playerOf(id)
		return if player then "@" .. player.Name else ""
	end,
} :: Source

local function options(): { number }
	return SpectateRules.targets(Spectate.source.entries(), localPlayer.UserId)
end

local function unhide()
	if hideLate then
		hideLate:Disconnect()
		hideLate = nil
	end
	for item, value in hidden do
		if item.Parent then
			local shown: any = item -- BasePart or Decal; the type checker rejects a write through the union
			shown.LocalTransparencyModifier = value
		end
	end
	table.clear(hidden)
end

local function hidePart(item: Instance)
	if (item:IsA("BasePart") or item:IsA("Decal")) and hidden[item] == nil then
		local shown: any = item
		hidden[item] = shown.LocalTransparencyModifier
		shown.LocalTransparencyModifier = 1
	end
end

-- Hides the watched body on this screen only, so the camera inside their head shows the room, not their face.
local function hide(character: Model?)
	unhide()
	hiddenFor = character
	if character == nil then
		return
	end
	for _, item in character:GetDescendants() do
		hidePart(item)
	end
	hideLate = character.DescendantAdded:Connect(hidePart) -- hats and weapons that load or appear later
end

local function streamAround(position: Vector3)
	lastStream = os.clock()
	task.spawn(function()
		pcall(function()
			localPlayer:RequestStreamAroundAsync(position, 2)
		end)
	end)
end

local function showName()
	nameLabel.Text = if target then Spectate.source.name(target) else ""
	userLabel.Text = if target then Spectate.source.user(target) else ""
	if target then
		Fighters.headshot(headshot, target, 150)
	else
		headshot.Image = ""
	end
end

local function watch(id: number?)
	target = id
	local character = if id then Spectate.source.character(id) else nil
	hide(character)
	showName()
	CardIcons.drawInto(cards, id)
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		streamAround(root.Position)
	end
end

function Spectate.cycle(step: number)
	local id = if active then SpectateRules.cycle(options(), target, step) else nil
	if id then
		watch(id) -- nobody left (the draft): the view stays
	end
end

-- The UserId being watched, or nil (for #58's card row and specs).
function Spectate.watched(): number?
	return if active then target else nil
end

function Spectate.isActive(): boolean
	return active
end

local function renderStep(dt: number)
	local camera = Workspace.CurrentCamera
	local character = if target then Spectate.source.character(target) else nil
	if camera == nil or character == nil then
		return -- hold the last view (nobody left, or the body isn't loaded yet)
	end
	local root = character:FindFirstChild("HumanoidRootPart")
	if root == nil or not root:IsA("BasePart") then
		return
	end
	if os.clock() - lastStream > Spectate.STREAM_EVERY then
		streamAround(root.Position)
	end
	if hiddenFor ~= character then
		hide(character) -- the body streamed in (or was replaced) after the switch
	end
	local head = character:FindFirstChild("Head")
	local eyeAt = if head and head:IsA("BasePart") then head.Position else root.Position + Vector3.yAxis * HEAD_HEIGHT
	local goal = SpectateRules.eye(eyeAt, root.CFrame.LookVector)
	camera.CameraType = Enum.CameraType.Scriptable
	local turned = camera.CFrame.Rotation:Lerp(goal.Rotation, SpectateRules.smoothing(dt, Spectate.TURN_RATE))
	camera.CFrame = CFrame.new(goal.Position) * turned
	-- The first-person lock keeps the mouse captured; free it so the arrows can be clicked.
	UserInputService.MouseBehavior = Enum.MouseBehavior.Default
end

local function handsStep()
	local camera = Workspace.CurrentCamera
	if camera then
		local body = if target then Spectate.source.character(target) else nil
		SpectateHands.draw(camera, os.clock(), body, playerOf(target) or body)
	end
end

-- The key on the keyboard, the engine's button picture on a gamepad, nothing on touch (the arrows are the buttons).
local function showHints()
	local input = UserInputService.PreferredInput
	for i, hint in hints do
		local keys = KEYS[i]
		local picture = hint:FindFirstChildOfClass("ImageLabel")
		hint.Text = if input == Enum.PreferredInput.KeyboardAndMouse
			then UserInputService:GetStringForKeyCode(keys[1])
			else ""
		if picture then
			picture.Image = if input == Enum.PreferredInput.Gamepad
				then UserInputService:GetImageForKeyCode(keys[2])
				else ""
		end
	end
end

local function setActive(on: boolean)
	if on == active then
		return
	end
	active = on
	localPlayer:SetAttribute("Spectating", on) -- this client only: the touch buttons and the health bar hide meanwhile
	local g = gui
	if g then
		g.Enabled = on
	end
	local c = context
	if c then
		c.Enabled = on
	end
	if on then
		watch(SpectateRules.keep(options(), target))
		mouseIcon = UserInputService.MouseIconEnabled
		UserInputService.MouseIconEnabled = true
		showHints()
		RunService:BindToRenderStep(RENDER_STEP, Enum.RenderPriority.Camera.Value + 1, renderStep)
		-- With the viewmodel, after the hit shake (its list of binds is in Viewmodel.start)
		RunService:BindToRenderStep(HANDS_STEP, Enum.RenderPriority.Camera.Value + 4, handsStep)
		return
	end
	RunService:UnbindFromRenderStep(RENDER_STEP)
	RunService:UnbindFromRenderStep(HANDS_STEP)
	SpectateHands.clear()
	UserInputService.MouseIconEnabled = mouseIcon
	unhide()
	hiddenFor = nil
	target = nil
	local camera = Workspace.CurrentCamera
	if camera and localPlayer:GetAttribute("InMatch") == true then -- #135: out of the match, the menu has it
		camera.CameraType = Enum.CameraType.Custom
		local humanoid = localPlayer.Character and localPlayer.Character:FindFirstChildOfClass("Humanoid")
		if humanoid then
			camera.CameraSubject = humanoid
		end
	end
end

local function showTag()
	local bots, waiting = 0, 0
	for _ in Fighters.bots() do
		bots += 1
	end
	for _, player in Players:GetPlayers() do
		if player:GetAttribute("MatchQueued") == true then
			waiting += 1
		end
	end
	local comes = SpectateRules.seatComes(bots, Workspace:GetAttribute("Round") or 1, waiting)
	local shown = SpectateRules.tag(localPlayer:GetAttribute("MatchQueued"), played, comes)
	tagText.Text = shown.text
	tag.Size = UDim2.fromOffset(shown.width, 22)
end

-- The round phase from RoundState (the Studio check calls it directly).
function Spectate.setPhase(next: any)
	phase = next
	Spectate.refresh()
end

-- Re-reads the state; called on every change that matters.
function Spectate.refresh()
	if gui == nil then
		return -- not started, or stopped while a delayed refresh was waiting
	end
	played = localPlayer:GetAttribute("InMatch") == true and (played or localPlayer:GetAttribute("InRound") == true)
	showTag()
	setActive(SpectateRules.active(
		phase,
		localPlayer:GetAttribute("InRound") == true,
		active,
		#options() > 0,
		localPlayer:GetAttribute("InMatch") == true -- #135: never over the main menu
	))
	-- In a round, move on when the watched player is out or gone. In the draft nobody is in a round, so the view
	-- stays where it was.
	if active and phase == "Round" then
		local keep = SpectateRules.keep(options(), target)
		if keep and keep ~= target then
			watch(keep)
		end
	end
end

local function arrow(name: string, x: number, step: number): TextButton
	local button = UiKit.button(name, bar, "", "Primary", function()
		Spectate.cycle(step)
	end)
	button.AnchorPoint = Vector2.new(x, 0.5)
	button.Position = UDim2.fromScale(x, 0.5)
	button.Size = UDim2.fromScale(1, 0.9)
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = button
	local head = UiKit.arrow("Arrow", button, UiStyle.Colors.Text)
	head.Position = UDim2.fromScale(0.5, 0.5)
	head.Size = UDim2.fromScale(0.62, 0.62)
	head.Rotation = if step < 0 then 180 else 0
	local hint = UiKit.label("KeyHint", button, 16)
	hint.AnchorPoint = Vector2.new(0.5, 1)
	hint.Position = UDim2.new(0.5, 0, 0, -8)
	hint.Size = UDim2.new(1, 0, 0, 20)
	local picture = Instance.new("ImageLabel")
	picture.Name = "Button"
	picture.BackgroundTransparency = 1
	picture.ScaleType = Enum.ScaleType.Fit
	picture.Size = UDim2.fromScale(1, 1)
	picture.Parent = hint
	table.insert(hints, hint)
	return button
end

local function build()
	local g = Instance.new("ScreenGui")
	g.Name = "Spectate"
	g.ResetOnSpawn = false
	g.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	g.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	g.DisplayOrder = 11 -- over the HUD (10)
	g.Enabled = false

	-- Bottom centre (left of the watched one's hands on a phone), above the HUD's HP and ammo. Comic sticker look,
	-- like the round timer: a tilted white plate between two HUD-yellow arrows.
	bar = Instance.new("Frame")
	bar.Name = "Bar"
	bar.BackgroundTransparency = 1
	bar.AnchorPoint = Vector2.new(0.5, 1)
	bar.Position = UDim2.new(0.5, 0, 1, -74) -- placed by fit() below, just above the HUD vitals
	bar.Size = UDim2.fromScale(SpectateRules.BAR_WIDTH.share, SpectateRules.BAR_SHARE)
	local size = Instance.new("UISizeConstraint")
	size.MinSize = Vector2.new(SpectateRules.BAR_WIDTH.min, UiStyle.MinTouch + 6)
	size.MaxSize = Vector2.new(SpectateRules.BAR_WIDTH.max, SpectateRules.BAR_MAX)
	size.Parent = bar
	bar.Parent = g

	table.clear(hints)
	arrow("Previous", 0, -1)
	arrow("Next", 1, 1)

	local plate, holder = UiKit.sticker("Plate", bar, UiStyle.Colors.Text, UDim.new(0, 12))
	holder.AnchorPoint = Vector2.new(0.5, 0.5)
	holder.Position = UDim2.fromScale(0.52, 0.5)
	holder.Size = UDim2.fromScale(0.6, 0.9)
	holder.Rotation = -2
	local tagFace
	tagFace, tag = UiKit.sticker("Tag", holder, UiStyle.World.BerryMilk, UDim.new(0, 6))
	tag.AnchorPoint = Vector2.new(1, 0.5)
	tag.Position = UDim2.new(1, -6, 0, -12) -- wholly above the plate, so it never covers the name
	tag.Rotation = -4
	tag.ZIndex = 3 -- over the headshot: on a phone the longest words reach it
	tagText = UiKit.label("Spectating", tagFace, 15)
	tagText.Size = UDim2.fromScale(1, 1)
	table.insert(connections, localPlayer:GetAttributeChangedSignal("MatchQueued"):Connect(showTag))

	-- Who you are watching, like any spectate bar: their avatar headshot bursting out of the plate's left edge,
	-- display name and @username in ink.
	headshot = Instance.new("ImageLabel")
	headshot.Name = "Headshot"
	headshot.BackgroundColor3 = UiStyle.World.SkyTable
	headshot.AnchorPoint = Vector2.new(0.5, 0.5)
	headshot.Position = UDim2.fromScale(0, 0.5)
	headshot.Size = UDim2.fromScale(1.2, 1.2)
	headshot.Active = false
	headshot.ZIndex = 2
	local square = Instance.new("UIAspectRatioConstraint")
	square.Parent = headshot
	local round = Instance.new("UICorner")
	round.CornerRadius = UDim.new(1, 0)
	round.Parent = headshot
	local ring = Instance.new("UIStroke")
	ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	ring.Color = UiStyle.Colors.Ink
	ring.Thickness = UiStyle.Outline.Ui
	ring.Parent = headshot
	headshot.Parent = holder
	local function inked(label: TextLabel, color: Color3)
		label.TextColor3 = color
		local outline = label:FindFirstChildOfClass("UIStroke")
		if outline then
			outline.Enabled = false -- dark text on the white plate needs no outline
		end
	end
	nameLabel = UiKit.label("Watching", plate, 28)
	nameLabel.AnchorPoint = Vector2.new(0, 0)
	nameLabel.Position = UDim2.fromScale(0.26, 0.1)
	nameLabel.Size = UDim2.fromScale(0.7, 0.5)
	nameLabel.TextXAlignment = Enum.TextXAlignment.Left
	nameLabel.TextTruncate = Enum.TextTruncate.AtEnd
	inked(nameLabel, UiStyle.Colors.Ink)
	userLabel = UiKit.label("User", plate, 18)
	userLabel.AnchorPoint = Vector2.new(0, 1)
	userLabel.Position = UDim2.fromScale(0.26, 0.92)
	userLabel.Size = UDim2.fromScale(0.7, 0.34)
	userLabel.TextXAlignment = Enum.TextXAlignment.Left
	userLabel.TextTruncate = Enum.TextTruncate.AtEnd
	inked(userLabel, UiStyle.Colors.PanelLight)

	-- Their cards, above the plate and its tag.
	cards = Instance.new("Frame")
	cards.Name = "Cards"
	cards.BackgroundTransparency = 1
	cards.AnchorPoint = Vector2.new(0.5, 1)
	cards.Position = UDim2.new(0.5, 0, 0, -SpectateRules.CARD_GAP) -- above the SPECTATING tag
	cards.Size = UDim2.new(1, 0, 0, CardIconsModel.ICON.Y)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Center
	list.VerticalAlignment = Enum.VerticalAlignment.Bottom
	list.Padding = UDim.new(0, CardIconsModel.GAP)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = cards
	cards.Parent = bar

	local cardScale = Instance.new("UIScale")
	cardScale.Parent = cards

	-- Short phone screens have no room to spare between the round timer and the HUD vitals (SpectateRules.layout).
	local bonkedBy = false
	local function fit()
		local layout = SpectateRules.layout(g.AbsoluteSize, bonkedBy)
		bar.Position = UDim2.new(0.5, layout.barShift, 1, -layout.barOffset)
		cardScale.Scale = math.max(layout.cardScale, 0.01)
		cards.Visible = layout.cardScale > 0
	end
	g:GetPropertyChangedSignal("AbsoluteSize"):Connect(fit) -- dies with the gui
	Knockouts.onCover.Spectate = function(_, card)
		bonkedBy = card == true
		fit()
	end
	g.Parent = localPlayer:WaitForChild("PlayerGui")
	fit()
	gui = g
end

local function buildInput()
	local c = Instance.new("InputContext")
	c.Name = "Spectate"
	c.Enabled = false
	local binds: { [string]: { Enum.KeyCode } } = { Previous = KEYS[1], Next = KEYS[2] }
	for name, keys in binds do
		local action = Instance.new("InputAction")
		action.Name = name
		action.Type = Enum.InputActionType.Bool
		for _, key in keys do
			local binding = Instance.new("InputBinding")
			binding.KeyCode = key
			binding.Parent = action
		end
		action.Parent = c
		local step = if name == "Next" then 1 else -1
		table.insert(
			connections,
			action.Pressed:Connect(function()
				Spectate.cycle(step)
			end)
		)
	end
	c.Parent = localPlayer:WaitForChild("PlayerScripts")
	context = c
end

-- A beat before reacting: you see the knockout before the view moves, and at a round's end the next phase
-- arrives first, so nobody starts or switches while InRound clears player by player.
local function refreshSoon()
	task.delay(Spectate.REACT_SECONDS, Spectate.refresh)
end

local function watchPlayer(player: Player)
	watchers[player] = player:GetAttributeChangedSignal("InRound"):Connect(refreshSoon)
end

function Spectate.start()
	if gui then
		return
	end
	build()
	buildInput()
	-- The server's catch-up RoundState for a late joiner goes to the first listener (the HUD), so read the phase
	-- the server mirrors on Workspace too.
	phase = Workspace:GetAttribute("RoundPhase")
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	table.insert(
		connections,
		Remotes.RoundState.OnClientEvent:Connect(function(payload: any)
			if typeof(payload) == "table" then
				Spectate.setPhase(payload.phase)
			end
		end)
	)
	table.insert(
		connections,
		Remotes.ShotFired.OnClientEvent:Connect(function(shot: Types.ShotFiredPayload)
			if shot.attacker ~= localPlayer.UserId then
				SpectateHands.shot(shot, Spectate.source.character(shot.attacker), os.clock())
			end
		end)
	)
	for _, player in Players:GetPlayers() do
		watchPlayer(player)
	end
	table.insert(connections, Players.PlayerAdded:Connect(watchPlayer))
	Fighters.watchBots(connections, function(_, body)
		body:GetAttributeChangedSignal("InRound"):Connect(refreshSoon) -- goes with the body
		refreshSoon()
	end)
	table.insert(
		connections,
		Players.PlayerRemoving:Connect(function(player: Player)
			local watcher = watchers[player]
			if watcher then
				watcher:Disconnect()
				watchers[player] = nil
			end
			task.defer(Spectate.refresh) -- after the player is gone from GetPlayers
		end)
	)
	table.insert(connections, UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(showHints))
	table.insert(
		connections,
		localPlayer.CharacterAdded:Connect(function()
			task.defer(Spectate.refresh)
		end)
	)
	-- #135: MENU hands the camera back at once, PLAY lets a late entrant watch the round
	table.insert(connections, localPlayer:GetAttributeChangedSignal("InMatch"):Connect(Spectate.refresh))
	Spectate.refresh()
end

-- Hands the camera back and removes the bar and input (a full teardown).
function Spectate.stop()
	setActive(false)
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	for _, c in watchers do
		c:Disconnect()
	end
	table.clear(watchers)
	if context then
		context:Destroy()
		context = nil
	end
	if gui then
		gui:Destroy()
		gui = nil
	end
end

return Spectate
