--!strict
-- Curse visuals (#23), driven by the server's CurseState for the draft's Curses on the Leader, and by its AimedCurse for
-- those thrown from the hand (#109), which can be on several players at once (rules in CurseModel):
--   Sauce Trail:    flat curse-green splats with an Ink ring (#145: they read by brightness on any floor) every few
--                   steps behind them (pooled, fading over 3 s) plus a drip off their body, so everyone can
--                   follow them while it lasts
--   Butter Fingers: a curse-green card icon with one pip per slowed reload, beside the Leader's icons for everyone,
--                   and on the Leader's own screen beside the ammo, with a butter-yellow bar while a slowed reload
--                   runs. The card icon says which card caused it (Vee) and reads without words (Lucas). With hands
--                   on the skull over their head says it for everyone (CardIcons), so only your own icon is left
--   Both:           the sauce or the butter on their body itself (CardWearLook.CURSES), where a thrown card hits (CardFx)
-- A Curse that takes another's place takes all of its looks off, the puddles too.
-- Splats and drips are cosmetic: anchored, no collision, no queries, no shadows. Nothing changes gameplay here.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Curses = require(script.Parent.Parent.Curses)
local Fighters = require(script.Parent.Parent.Fighters)
local CardIconsModel = require(script.Parent.Parent.ui.CardIcons.CardIconsModel)
local CardPieceFx = require(script.Parent.CardPieceFx)
local WeaponBarModel = require(script.Parent.Parent.ui.WeaponBarModel)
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
CurseFx.HIT = Curses.HIT -- s, also from a pick
-- Your own icon, design px, in the ammo count's row: as high as the count, so what stays clear of that is clear of it.
local SELF_CARD, SELF_BAR = WeaponBarModel.CURSE_ICON, 38 -- wide; a longer bar would run into the raised card's frame on an iPad (#109)
local SELF_GAP = 8 -- between the icon and the bar

-- What one player has on them
type Victim = {
	id: number,
	state: CurseModel.State,
	thrown: boolean, -- from a hand, not the draft
	lastDrop: CurseModel.Drop?,
	drip: ParticleEmitter?,
	headIcon: BillboardGui?,
	spentAt: number, -- a Butter Fingers use, and the end of the slow reload it went on
	slowUntil: number,
}
local victims: { [number]: Victim } = {}
local drafted: number? = nil -- the one the draft's Curses are on
-- shortcut: one pool of puddles for everybody, so with three sauced players running the oldest go before their 3 s
local folder: Folder? = nil
local splats: { BasePart } = {}
local leftBy: { [BasePart]: Model } = {} -- the body that dripped each puddle
local nextSplat = 1
local HEAD_CARD = 44 -- px, the width of the card over the cursed Leader
local selfIcon: GuiObject? = nil
local selfGui: ScreenGui? = nil
local reloadBar: Frame? = nil
local stepConnection: RBXScriptConnection? = nil
local rng = Random.new()
-- A puddle spreads as it lands, a little past its size and back
local LANDS_FROM = 0.25
local LANDS = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local DRIES = TweenInfo.new(0.2)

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
	table.clear(leftBy)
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

local function isMe(id: number): boolean
	local me = Players.LocalPlayer
	return me ~= nil and id == me.UserId
end

local function knockedOut(body: Model?): boolean
	local humanoid = body and body:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health <= 0
end

-- The root of the body of `id`, for a card to hit: nil when they have none here or are out.
function CurseFx.body(id: number): BasePart?
	local body = CurseFx.characterOf(id)
	local found = body and body:FindFirstChild("HumanoidRootPart")
	return if found and found:IsA("BasePart") and not knockedOut(body) then found else nil
end

-- The root of the body the draft's `cardId` is on, if a card thrown from `from` can reach it: in range, and nothing solid but
-- `thrower`'s own body in the way. Nil otherwise, so a throw never seems to hit when it can't (nobody sees through walls).
function CurseFx.inReach(cardId: string, from: Vector3, thrower: Model?): BasePart?
	local v = if drafted then victims[drafted] else nil
	local running = if v == nil then nil elseif cardId == CurseModel.SAUCE then v.state.sauce else v.state.butter
	local found = if v and CurseModel.active(running, now()) then CurseFx.body(v.id) else nil
	if found == nil then
		return nil
	end
	local body = found.Parent :: Instance
	local way = found.Position - from
	if way.Magnitude > Config.Hands.CurseRange then
		return nil
	end
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = if thrower then { body, thrower } else { body }
	params.RespectCanCollide = true
	return if Workspace:Raycast(from, way, params) then nil else found
end

-- Puts a Curse's look on `id`, or takes it off.
local function wear(id: number, cardId: string, on: boolean, delay: number?)
	if not on then
		CardPieceFx.unwear(id, cardId)
	elseif not CardPieceFx.wearing(id, cardId) then
		CardPieceFx.wear(id, cardId, isMe(id), delay or 0, id == drafted)
	end
end

-- Fades a puddle's picture out from how it is now.
local function fadeOut(part: BasePart, info: TweenInfo)
	for _, piece in part:GetDescendants() do
		local fade = if piece:IsA("ImageLabel")
			then "ImageTransparency"
			elseif piece:IsA("Frame") then "BackgroundTransparency"
			elseif piece:IsA("UIStroke") then "Transparency"
			else nil
		if fade then
			TweenService:Create(piece, info, { [fade] = 1 }):Play()
		end
	end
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
	leftBy[part] = character
	local size = rng:NextNumber(CurseFx.SPLAT_SIZE.Min, CurseFx.SPLAT_SIZE.Max)
	local full = Vector3.new(0.08, size, size * rng:NextNumber(0.75, 1))
	part.Size = full
	if not GuiService.ReducedMotionEnabled then
		part.Size = full * Vector3.new(1, LANDS_FROM, LANDS_FROM)
		TweenService:Create(part, LANDS, { Size = full }):Play()
	end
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
		if piece:IsA("ImageLabel") then
			piece.ImageRectOffset = Vector2.new(rng:NextInteger(0, 1) * 256, rng:NextInteger(0, 1) * 256)
			piece.ImageTransparency = 0
		elseif piece:IsA("Frame") then
			piece.BackgroundTransparency = 0
		elseif piece:IsA("UIStroke") then
			piece.Transparency = 0
		end
	end
	fadeOut(part, tweenInfo)
end

local function dryUp(character: Model?)
	for part, from in leftBy do
		if from == character then
			leftBy[part] = nil
			fadeOut(part, DRIES)
		end
	end
end

local function setDrip(v: Victim, character: Model?)
	local current = v.drip
	local rootPart = character and character:FindFirstChild("HumanoidRootPart")
	if current and (rootPart == nil or current.Parent ~= rootPart) then
		current:Destroy()
		v.drip = nil
	end
	if rootPart and v.drip == nil then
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
		v.drip = emitter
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

local function clearButter(v: Victim)
	if v.headIcon then
		v.headIcon:Destroy()
		v.headIcon = nil
	end
	if isMe(v.id) then
		for _, instance in { selfIcon :: Instance?, selfGui :: Instance? } do
			if instance then
				instance:Destroy()
			end
		end
		selfIcon, selfGui, reloadBar = nil, nil, nil
	end
end

-- Your own icon and the slowed reload's bar left of it, ending in the bottom right corner of `parent`. Returns the
-- holder of both, and the bar.
function CurseFx.selfIcon(parent: Instance): (Frame, Frame)
	local holder = Instance.new("Frame")
	holder.Name = CurseFx.ICON_NAME
	holder.BackgroundTransparency = 1
	holder.AnchorPoint = Vector2.new(1, 1)
	holder.Size = UDim2.fromOffset(SELF_CARD + SELF_GAP + SELF_BAR, SELF_CARD * 1.3)
	local cardFrame = card(holder, SELF_CARD)
	cardFrame.AnchorPoint = Vector2.new(1, 1)
	cardFrame.Position = UDim2.fromScale(1, 1)
	local track = Instance.new("Frame")
	track.Name = "SlowReload"
	track.AnchorPoint = Vector2.new(1, 1)
	track.Position = UDim2.new(1, -SELF_CARD - SELF_GAP, 1, -4)
	track.Size = UDim2.fromOffset(SELF_BAR, 12)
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
	holder.Parent = parent
	return holder, track
end

-- WeaponBar's spot for the icon, beside the ammo on every device; a small own ScreenGui without a strip.
function CurseFx.selfParent(playerGui: Instance?): Instance
	local weapons = playerGui and playerGui:FindFirstChild("WeaponBar")
	local spot = weapons and weapons:FindFirstChild("CurseSpot", true)
	if spot then
		return spot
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

-- Puts the card next to the icons and name over its target, which hang from the same spot (#266), and hides it like
-- them while a wall hides the head (CardIcons.hideBehindWalls).
function CurseFx.hangBeside(icon: BillboardGui, screens: Instance?, target: number?)
	local icons = if screens and target then screens:FindFirstChild(CardIconsModel.guiName(target)) else nil
	local width = if icons and icons:IsA("BillboardGui") and icons.Enabled then icons.Size.X.Offset else 0
	icon.SizeOffset = Vector2.new(CurseModel.beside(width, HEAD_CARD), 0)
	local head, camera = icon.Adornee, Workspace.CurrentCamera
	if camera and head and head:IsA("BasePart") then
		local from = camera.CFrame.Position
		icon.Enabled = Workspace:Raycast(from, head.Position - from, Fighters.sight()) == nil
	end
end

local function showButter(v: Victim, character: Model?, usesLeft: number)
	local pips = CurseModel.pips(usesLeft)
	local head = character and character:FindFirstChild("Head")
	local mine = isMe(v.id)
	if head and not mine and not v.thrown then
		local billboard = v.headIcon
		if billboard == nil or billboard.Adornee ~= head then
			if billboard then
				billboard:Destroy()
			end
			local made = Instance.new("BillboardGui")
			made.Name = CurseFx.ICON_NAME
			made.Size = UDim2.fromOffset(HEAD_CARD, 58)
			made.StudsOffsetWorldSpace = CardIconsModel.HEAD_OFFSET
			made.MaxDistance = CardIconsModel.MAX_DISTANCE
			made.AlwaysOnTop = false -- no wallhack: see hangBeside too
			made.ResetOnSpawn = false
			card(made, HEAD_CARD)
			made.Adornee = head
			made.Parent = Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")
			v.headIcon = made
			billboard = made
		end
		local icon = billboard :: BillboardGui
		CurseFx.hangBeside(icon, icon.Parent, v.id)
		setPips(icon, pips)
	elseif v.headIcon then
		v.headIcon:Destroy()
		v.headIcon = nil
	end
	if mine then
		local icon = selfIcon
		if icon == nil or icon.Parent == nil then
			local holder, track =
				CurseFx.selfIcon(CurseFx.selfParent(Players.LocalPlayer:FindFirstChildOfClass("PlayerGui")))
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
	track.Visible = UserInputService.PreferredInput ~= Enum.PreferredInput.Touch -- there the reload box's ring shows it
	-- lihfolk-ignore: findfirstchild-chain (typed Frame? and nil-checked on the next line)
	local fill = track:FindFirstChild("Fill") :: Frame?
	if fill then
		fill.Size = UDim2.fromScale(math.clamp((t - s.from) / length, 0, 1), 1)
	end
end

-- A slowed reload runs, in their hands or put away.
local function reloading(v: Victim, t: number): boolean
	local player = Players:GetPlayerByUserId(v.id)
	local endsAt = player and player:GetAttribute("ReloadEndsAt")
	if typeof(endsAt) == "number" then
		v.slowUntil = CurseModel.slowUntil(v.slowUntil, t - v.spentAt, endsAt)
	end
	return t < v.slowUntil or t - v.spentAt < CurseModel.SPENT -- the use can get here before its ReloadEndsAt
end

-- What a Curse leaves on its target's body: from its card's hit (`set`) until they are knocked out.
-- shortcut: a bot's reloads never reach the client, so a hand of a bot comes clean as its slow reload starts, not after
-- it. Sending ReloadEndsAt for bots too (BotBody) would fix it.
local function stepLooks(v: Victim, t: number, body: Model?)
	local id, up = v.id, not knockedOut(body)
	local slow = reloading(v, t) and CardPieceFx.wearing(id, CurseModel.BUTTER)
	local hands = CurseModel.buttered(v.state.butter, t, slow)
	local on: { [string]: boolean } = {
		[CurseModel.SAUCE] = CurseModel.active(v.state.sauce, t),
		[CurseModel.BUTTER] = hands > 0,
		[CurseModel.MELON] = CurseModel.active(v.state.melon, t),
	}
	-- The card of a Curse that took another's place is still in the air: the first one's look stays until it hits, or
	-- that of an older card would show in between
	local coming = false
	for cardId, runs in on do
		coming = coming or (runs and CardPieceFx.waiting(id, cardId))
	end
	for cardId, runs in on do
		if runs or not (up and coming) then
			wear(id, cardId, up and runs)
		end
	end
	if hands > 0 then
		CardPieceFx.setLeft(id, CurseModel.BUTTER, hands)
	end
end

-- The card of the Curse just put on `id` has to wait its turn in the thrower's hand: it hits in `delay` seconds.
function CurseFx.arrives(id: number, cardId: string, delay: number)
	if CardPieceFx.waiting(id, cardId) then
		CardPieceFx.wear(id, cardId, isMe(id), delay)
	end
end

-- A thrown card hits this body in `delay` seconds: the splash, and what is on them lands again.
function CurseFx.land(cardId: string, body: BasePart, delay: number)
	local id = Fighters.of(body)
	local onYou = id ~= nil and isMe(id)
	CardPieceFx.moment(cardId, body, onYou, delay)
	if id and CardPieceFx.wearing(id, cardId) then
		CardPieceFx.wear(id, cardId, onYou, delay)
	end
end

-- Whether a Curse's puddles or its icon show: from its card's hit on.
local function shows(v: Victim, cardId: string, curse: CurseModel.Timed?, t: number): boolean
	return CurseModel.active(curse, t) and not CardPieceFx.waiting(v.id, cardId)
end

-- False once nothing of it is left to show.
local function stepVictim(v: Victim, t: number): boolean
	local state = v.state
	local body = CurseFx.characterOf(v.id)
	local character = if knockedOut(body) then nil else body
	local sauceOn = shows(v, CurseModel.SAUCE, state.sauce, t)
	setDrip(v, if sauceOn then character else nil)
	stepLooks(v, t, body)
	if sauceOn and character then
		local rootPart = character:FindFirstChild("HumanoidRootPart")
		if rootPart and rootPart:IsA("BasePart") then
			local position = rootPart.Position
			if CurseModel.shouldDrop(v.lastDrop, position, os.clock()) then
				v.lastDrop = { position = position, at = os.clock() }
				CurseFx.dropSplat(position, character)
			end
		end
	else
		v.lastDrop = nil
	end
	local butter = state.butter
	local icon = v.headIcon or (if isMe(v.id) then selfIcon else nil)
	if butter and shows(v, CurseModel.BUTTER, butter, t) then
		showButter(v, character, butter.usesLeft)
		stepReloadBar()
	elseif icon and reloading(v, t) then
		-- the server drops the curse as the last slowed reload starts: show it until that reload ends
		showButter(v, character, 0)
		stepReloadBar()
	elseif icon then
		clearButter(v)
	end
	return CurseModel.active(state.sauce, t)
		or CurseModel.active(butter, t)
		or CurseModel.active(state.melon, t)
		or icon ~= nil -- cleared in this step or not: the next one looks again
		or CardPieceFx.wearing(v.id, CurseModel.BUTTER) -- the last slow reload still runs
end

local function drop(v: Victim)
	clearButter(v)
	wear(v.id, CurseModel.SAUCE, false)
	wear(v.id, CurseModel.BUTTER, false)
	wear(v.id, CurseModel.MELON, false)
	setDrip(v, nil)
	victims[v.id] = nil
end

local function step()
	local t = now()
	for _, v in table.clone(victims) do
		if not stepVictim(v, t) then
			drop(v)
		end
	end
	if next(victims) == nil and stepConnection then
		stepConnection:Disconnect()
		stepConnection = nil
	end
end

-- What is on `id` now. `fresh`: a throw that landed just now. Returns the Curses that are new on them.
local function set(id: number, state: CurseModel.State, thrown: boolean, fresh: boolean): { string }
	local v = victims[id]
	if v == nil then
		if not CurseModel.any(state) then
			return {}
		end
		v = { id = id, state = {}, thrown = thrown, spentAt = -math.huge, slowUntil = 0 } :: Victim
		victims[id] = v
	end
	local added = CurseModel.added(v.state, state)
	if fresh then -- a throw that takes a Curse's place spends no use of it
		v.spentAt, v.slowUntil = -math.huge, 0
		if v.state.sauce and not state.sauce then
			dryUp(CurseFx.characterOf(id))
		end
	elseif CurseModel.uses(state) == CurseModel.uses(v.state) - 1 then -- more at once: the server took the Curse off
		v.spentAt = now()
	end
	v.state, v.thrown = state, thrown
	for _, cardId in added do
		wear(id, cardId, true, CurseFx.HIT) -- a card played now and what it does land together
	end
	if stepConnection == nil then
		stepConnection = RunService.Heartbeat:Connect(step)
	end
	stepLooks(v, now(), CurseFx.characterOf(id))
	return added
end

-- Applies a CurseState payload, the draft's Curses on the Leader. Returns the curses that are new (FxController shows the
-- "LeaderCursed" callout for them). With none it leaves whoever it had none on alone: a thrown one may be on them.
function CurseFx.onCurseState(payload: any): { string }
	local state = CurseModel.read(payload)
	local before = if drafted then victims[drafted] else nil
	if before and drafted ~= state.target then
		drop(before)
		before = nil
	end
	if state.target == nil or (before == nil and not CurseModel.any(state)) then
		drafted = nil
		return {}
	end
	drafted = state.target
	return set(state.target, state, false, false)
end

-- Applies an AimedCurse payload, the Curse a card from somebody's hand put on one player (#109).
function CurseFx.onAimed(payload: any): { string }
	local state = CurseModel.readAimed(payload)
	return if state.target then set(state.target, state, true, payload.by ~= nil) else {}
end

function CurseFx.stop()
	local c = stepConnection
	if c then
		c:Disconnect()
		stepConnection = nil
	end
	for _, v in table.clone(victims) do
		drop(v)
	end
	drafted = nil
	local f = folder
	if f then
		f:Destroy()
		folder = nil
	end
	table.clear(splats)
	table.clear(leftBy)
	reloadStart = nil
end

return CurseFx
