--!strict
-- Leader Curse visuals (#23), driven by the server's CurseState (rules in CurseModel):
--   Sauce Trail:    flat curse-green splats with an Ink ring (#145: they read by brightness on any floor) every few
--                   steps behind the Leader (pooled, fading over 3 s) plus a drip off their body, so everyone can
--                   follow them while it lasts
--   Butter Fingers: a curse-green card icon with one pip per slowed reload, beside the Leader's icons for everyone,
--                   and on the Leader's own screen beside the ammo, with a butter-yellow bar while a slowed reload
--                   runs. The card icon says which card caused it (Vee) and reads without words (Lucas).
-- Splats and drips are cosmetic: anchored, no collision, no queries, no shadows. Nothing changes gameplay here.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Fighters = require(script.Parent.Parent.Fighters)
local CardIconsModel = require(script.Parent.Parent.ui.CardIcons.CardIconsModel)
local CurseModel = require(script.Parent.CurseModel)

local CurseFx = {}

CurseFx.FOLDER_NAME = "BonkCurseFx"
CurseFx.ICON_NAME = "BonkButterIcon"
CurseFx.BUTTER_GLYPH = "🧈" -- shown until Images.ButterIcon has an id
-- Uploaded texture ids (Astra textures in the vault note, uploaded to the group). Empty: the built-in look
-- (ringed discs, the emoji) is used instead, so nothing breaks before the upload.
CurseFx.Images = {
	SplatSheet = "", -- sauce_splat_sheet.png: 2x2 sheet of 256 px splats, white with their own Ink outline, tinted here
	ButterIcon = "", -- butter_slow_icon.png
}
CurseFx.SPLAT_SIZE = NumberRange.new(1.8, 2.8) -- studs across
CurseFx.DRIP_RATE = 6 -- per second (about 3 alive)

local state: CurseModel.State = {}
local folder: Folder? = nil
local splats: { BasePart } = {}
local nextSplat = 1
local lastDrop: CurseModel.Drop? = nil
local drip: ParticleEmitter? = nil
local HEAD_CARD = 44 -- px, the width of the card over the cursed Leader
local headIcon: BillboardGui? = nil
local selfIcon: GuiObject? = nil
local selfGui: ScreenGui? = nil
local reloadBar: Frame? = nil
local stepConnection: RBXScriptConnection? = nil
local rng = Random.new()

local function now(): number
	return Workspace:GetServerTimeNow()
end

local function root(): Folder
	local f = folder
	if f and f.Parent then
		return f
	end
	local created = Instance.new("Folder")
	created.Name = CurseFx.FOLDER_NAME
	table.clear(splats)
	for i = 1, CurseModel.SPLAT_POOL do
		local part = Instance.new("Part")
		part.Name = `Splat{i}`
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Transparency = 1 -- the part only carries the picture on its top face
		part.Size = Vector3.new(0.08, 2, 2)
		local surface = Instance.new("SurfaceGui")
		surface.Face = Enum.NormalId.Right -- the part's X axis is laid along the floor normal
		surface.LightInfluence = 1
		surface.CanvasSize = Vector2.new(256, 256)
		if CurseFx.Images.SplatSheet ~= "" then
			local image = Instance.new("ImageLabel")
			image.Name = "Splat"
			image.BackgroundTransparency = 1
			image.Size = UDim2.fromScale(1, 1)
			image.Image = CurseFx.Images.SplatSheet
			image.ImageRectSize = Vector2.new(256, 256)
			image.ImageColor3 = UiStyle.Colors.Curse
			image.ImageTransparency = 1
			image.Parent = surface
		else
			-- A curse-green disc with an Ink stroke round it: the ring rides on the same pooled part (#145), and
			-- the two never overlap, so they fade evenly.
			local fill = Instance.new("Frame")
			fill.Name = "Fill"
			fill.BorderSizePixel = 0
			fill.BackgroundColor3 = UiStyle.Colors.Curse
			fill.BackgroundTransparency = 1
			fill.AnchorPoint = Vector2.new(0.5, 0.5)
			fill.Position = UDim2.fromScale(0.5, 0.5)
			fill.Size = UDim2.fromScale(1 - CurseModel.SPLAT_EDGE, 1 - CurseModel.SPLAT_EDGE)
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(0.5, 0)
			round.Parent = fill
			local edge = Instance.new("UIStroke")
			edge.Name = "Edge"
			edge.Color = UiStyle.Colors.Ink
			edge.Thickness = surface.CanvasSize.X * CurseModel.SPLAT_EDGE / 2 -- out to the canvas edge
			edge.Transparency = 1
			edge.Parent = fill
			fill.Parent = surface
		end
		surface.Parent = part
		part.Parent = created
		splats[i] = part
	end
	created.Parent = Workspace
	folder = created
	return created
end

-- A player's character, or a #22 bot's body (a Model in workspace.Bots with that BotId; bots have no Player).
function CurseFx.characterOf(id: number?): Model?
	if id == nil then
		return nil
	end
	return Fighters.find(id)
end

local function targetCharacter(): Model?
	return CurseFx.characterOf(state.target)
end

-- Lays the next pooled splat on the floor under `position`. Called from the step; public for the spec.
function CurseFx.dropSplat(position: Vector3, character: Model)
	root()
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, folder :: Folder }
	local hit = Workspace:Raycast(position, Vector3.new(0, -8, 0), params)
	if hit == nil then
		return
	end
	local part = splats[nextSplat]
	nextSplat = nextSplat % #splats + 1
	local size = rng:NextNumber(CurseFx.SPLAT_SIZE.Min, CurseFx.SPLAT_SIZE.Max)
	part.Size = Vector3.new(0.08, size, size * rng:NextNumber(0.75, 1))
	-- The part's X axis carries the picture: lay it along the floor normal, spun at random so the blobs don't line up.
	local up = hit.Normal
	part.CFrame = CFrame.lookAt(hit.Position + up * 0.05, hit.Position + up * 1.05)
		* CFrame.Angles(0, math.rad(90), 0)
		* CFrame.Angles(rng:NextNumber(0, math.pi * 2), 0, 0)
	local tweenInfo = TweenInfo.new(
		CurseModel.SPLAT_LIFE * 0.5,
		Enum.EasingStyle.Quad,
		Enum.EasingDirection.In,
		0,
		false,
		CurseModel.SPLAT_LIFE * 0.5
	)
	for _, piece in part:GetDescendants() do
		local fade: string
		if piece:IsA("ImageLabel") then
			piece.ImageRectOffset = Vector2.new(rng:NextInteger(0, 1) * 256, rng:NextInteger(0, 1) * 256)
			piece.ImageTransparency = 0
			fade = "ImageTransparency"
		elseif piece:IsA("Frame") then
			piece.BackgroundTransparency = 0
			fade = "BackgroundTransparency"
		elseif piece:IsA("UIStroke") then
			piece.Transparency = 0
			fade = "Transparency"
		else
			continue
		end
		TweenService:Create(piece, tweenInfo, { [fade] = 1 }):Play()
	end
end

local function setDrip(character: Model?)
	local current = drip
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if current and (rootPart == nil or current.Parent ~= rootPart) then
		current:Destroy()
		drip = nil
	end
	if rootPart and drip == nil then
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "SauceDrip"
		emitter.Rate = CurseFx.DRIP_RATE
		emitter.Lifetime = NumberRange.new(0.4, 0.6)
		emitter.Color = ColorSequence.new(UiStyle.Colors.Curse)
		emitter.LightInfluence = 0.5
		emitter.Size = NumberSequence.new(0.35, 0.15)
		emitter.Speed = NumberRange.new(1, 3)
		emitter.SpreadAngle = Vector2.new(40, 40)
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.Acceleration = Vector3.new(0, -40, 0)
		emitter.Parent = rootPart
		drip = emitter
	end
end

-- A curse-green card with the butter glyph and its pips: one builder for the head icon and the HUD icon.
local function card(parent: Instance, size: number): Frame
	local frame = Instance.new("Frame")
	frame.Name = "ButterCard"
	frame.Size = UDim2.fromOffset(size, size * 1.3)
	frame.BackgroundColor3 = UiStyle.Colors.Curse
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, math.floor(size * 0.18))
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = UiStyle.Colors.Ink
	stroke.Thickness = 3
	stroke.Parent = frame
	local glyph: GuiObject
	if CurseFx.Images.ButterIcon ~= "" then
		local image = Instance.new("ImageLabel")
		image.Image = CurseFx.Images.ButterIcon
		image.ScaleType = Enum.ScaleType.Fit
		image.ImageColor3 = UiStyle.World.ButterWall -- the art is white for tinting: butter yellow, not grey metal
		glyph = image
	else
		local text = Instance.new("TextLabel")
		text.Text = CurseFx.BUTTER_GLYPH
		text.TextScaled = true
		glyph = text
	end
	glyph.Name = "Glyph"
	glyph.BackgroundTransparency = 1
	glyph.Size = UDim2.fromScale(1, 0.7)
	glyph.Parent = frame
	local pips = Instance.new("Frame")
	pips.Name = "Pips"
	pips.BackgroundTransparency = 1
	pips.AnchorPoint = Vector2.new(0.5, 1)
	pips.Position = UDim2.new(0.5, 0, 1, -size * 0.08)
	pips.Size = UDim2.fromScale(1, 0.2)
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Center
	layout.Padding = UDim.new(0, math.max(2, math.floor(size * 0.08)))
	layout.Parent = pips
	for i = 1, CurseModel.MAX_PIPS do
		local pip = Instance.new("Frame")
		pip.Name = `Pip{i}`
		pip.Size = UDim2.fromOffset(size * 0.2, size * 0.2)
		pip.BackgroundColor3 = UiStyle.World.ButterWall
		local round = Instance.new("UICorner")
		round.CornerRadius = UDim.new(1, 0)
		round.Parent = pip
		local pipStroke = Instance.new("UIStroke")
		pipStroke.Color = UiStyle.Colors.Ink
		pipStroke.Thickness = 1.5
		pipStroke.Parent = pip
		pip.Parent = pips
	end
	pips.Parent = frame
	frame.Parent = parent
	return frame
end

local function setPips(frame: Instance, count: number)
	local pips = frame:FindFirstChild("Pips", true)
	if pips == nil then
		return
	end
	for i = 1, CurseModel.MAX_PIPS do
		local pip = pips:FindFirstChild(`Pip{i}`)
		if pip and pip:IsA("Frame") then
			pip.BackgroundTransparency = if i <= count then 0 else 0.75
		end
	end
end

local function clearButter()
	for _, instance in { headIcon :: Instance?, selfIcon :: Instance?, selfGui :: Instance? } do
		if instance then
			instance:Destroy()
		end
	end
	headIcon, selfIcon, selfGui, reloadBar = nil, nil, nil, nil
end

-- The HUD's vitals panel (Hud.luau, #7), so the icon scales with the HUD; a small own ScreenGui if it isn't built.
local function selfParent(): Instance
	local playerGui = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
	local hud = playerGui and playerGui:FindFirstChild("Hud")
	local vitals = hud and hud:FindFirstChild("Vitals", true)
	if vitals then
		return vitals
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = CurseFx.ICON_NAME
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.Parent = playerGui
	selfGui = screen
	local anchor = Instance.new("Frame")
	anchor.BackgroundTransparency = 1
	anchor.AnchorPoint = Vector2.new(0.5, 1)
	anchor.Position = UDim2.new(0.5, 0, 1, -8)
	anchor.Size = UDim2.fromOffset(300, 56)
	anchor.Parent = screen
	return anchor
end

-- Puts the card next to the icons and name over its target, which hang from the same spot (#266).
function CurseFx.hangBeside(icon: BillboardGui, screens: Instance?, target: number?)
	local icons = if screens and target then screens:FindFirstChild(CardIconsModel.guiName(target)) else nil
	local width = if icons and icons:IsA("BillboardGui") and icons.Enabled then icons.Size.X.Offset else 0
	icon.SizeOffset = Vector2.new(CurseModel.beside(width, HEAD_CARD), 0)
end

local function showButter(character: Model?, usesLeft: number)
	local pips = CurseModel.pips(usesLeft)
	local head = character and character:FindFirstChild("Head")
	local isMe = state.target == Players.LocalPlayer.UserId
	if head and not isMe then
		local billboard = headIcon
		if billboard == nil or billboard.Adornee ~= head then
			if billboard then
				billboard:Destroy()
			end
			local made = Instance.new("BillboardGui")
			made.Name = CurseFx.ICON_NAME
			made.Size = UDim2.fromOffset(HEAD_CARD, 58)
			made.StudsOffsetWorldSpace = Vector3.new(0, 2.6, 0) -- as CardIcons' rows, which it hangs next to
			made.MaxDistance = CardIconsModel.MAX_DISTANCE
			made.AlwaysOnTop = false -- no wallhack: the icon shows only where the Leader can be seen
			made.ResetOnSpawn = false
			card(made, HEAD_CARD)
			made.Adornee = head
			made.Parent = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
			headIcon = made
			billboard = made
		end
		local icon = billboard :: BillboardGui
		CurseFx.hangBeside(icon, icon.Parent, state.target)
		setPips(icon, pips)
	end
	if isMe then
		local icon = selfIcon
		if icon == nil or icon.Parent == nil then
			local holder = Instance.new("Frame")
			holder.Name = CurseFx.ICON_NAME
			holder.BackgroundTransparency = 1
			holder.AnchorPoint = Vector2.new(1, 1)
			holder.Position = UDim2.new(1, 0, 0, -6) -- just above the vitals' right end, over the ammo count
			holder.Size = UDim2.fromOffset(110, 52)
			local cardFrame = card(holder, 36)
			cardFrame.AnchorPoint = Vector2.new(1, 1)
			cardFrame.Position = UDim2.fromScale(1, 1)
			local track = Instance.new("Frame")
			track.Name = "SlowReload"
			track.AnchorPoint = Vector2.new(1, 1)
			track.Position = UDim2.new(1, -44, 1, -4)
			track.Size = UDim2.fromOffset(62, 12)
			track.BackgroundColor3 = UiStyle.Colors.Ink
			track.Visible = false
			local round = Instance.new("UICorner")
			round.CornerRadius = UDim.new(1, 0)
			round.Parent = track
			local fill = Instance.new("Frame")
			fill.Name = "Fill"
			fill.Size = UDim2.fromScale(0, 1)
			fill.BackgroundColor3 = UiStyle.World.ButterWall
			local fillRound = Instance.new("UICorner")
			fillRound.CornerRadius = UDim.new(1, 0)
			fillRound.Parent = fill
			fill.Parent = track
			track.Parent = holder
			holder.Parent = selfParent()
			selfIcon, reloadBar = holder, track
			icon = holder
		end
		setPips(icon :: GuiObject, pips)
	end
end

local reloadStart: { endsAt: number, from: number }? = nil

local function stepReloadBar()
	local track = reloadBar
	if track == nil then
		return
	end
	local endsAt = Players.LocalPlayer:GetAttribute("ReloadEndsAt")
	local t = now()
	if typeof(endsAt) ~= "number" or endsAt <= t then
		track.Visible = false
		reloadStart = nil
		return
	end
	local start = reloadStart
	if start == nil or start.endsAt ~= endsAt then
		start = { endsAt = endsAt, from = t }
		reloadStart = start
	end
	local s = start :: { endsAt: number, from: number }
	local length = math.max(s.endsAt - s.from, 1e-3)
	track.Visible = true
	-- lihfolk-ignore: findfirstchild-chain (typed Frame? and nil-checked on the next line)
	local fill = track:FindFirstChild("Fill") :: Frame?
	if fill then
		fill.Size = UDim2.fromScale(math.clamp((t - s.from) / length, 0, 1), 1)
	end
end

local function lastReloadRunning(t: number): boolean
	local id = state.target
	local player = if id then Players:GetPlayerByUserId(id) else nil
	local endsAt = player and player:GetAttribute("ReloadEndsAt")
	return typeof(endsAt) == "number" and endsAt > t
end

local function step()
	local t = now()
	local character = targetCharacter()
	local sauceOn = CurseModel.active(state.sauce, t)
	setDrip(if sauceOn then character else nil)
	if sauceOn and character then
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		if rootPart and rootPart:IsA("BasePart") then
			local position = rootPart.Position
			if CurseModel.shouldDrop(lastDrop, position, os.clock()) then
				lastDrop = { position = position, at = os.clock() }
				CurseFx.dropSplat(position, character)
			end
		end
	else
		lastDrop = nil
	end
	local butter = state.butter
	if butter and CurseModel.active(butter, t) then
		showButter(character, butter.usesLeft)
		stepReloadBar()
	elseif (headIcon or selfIcon) and lastReloadRunning(t) then
		-- the server drops the curse as the last slowed reload starts: show it until that reload ends
		showButter(character, 0)
		stepReloadBar()
	elseif headIcon or selfIcon then
		clearButter()
	end
	if
		not sauceOn
		and not (butter and CurseModel.active(butter, t))
		and drip == nil
		and headIcon == nil
		and selfIcon == nil
	then
		local c = stepConnection
		if c then
			c:Disconnect()
			stepConnection = nil
		end
	end
end

-- Applies a CurseState payload. Returns the curses that are new (FxController shows the "LeaderCursed" callout for them).
function CurseFx.onCurseState(payload: any): { string }
	local nextState = CurseModel.read(payload)
	local added = CurseModel.added(state, nextState)
	if nextState.target ~= state.target then
		clearButter()
		lastDrop = nil
	end
	state = nextState
	if stepConnection == nil and (nextState.sauce or nextState.butter) then
		stepConnection = RunService.Heartbeat:Connect(step)
	end
	return added
end

function CurseFx.stop()
	local c = stepConnection
	if c then
		c:Disconnect()
		stepConnection = nil
	end
	clearButter()
	setDrip(nil)
	local f = folder
	if f then
		f:Destroy()
		folder = nil
	end
	table.clear(splats)
	state = {}
	lastDrop = nil
	reloadStart = nil
end

return CurseFx
