--!strict
-- Hit feedback on screen and on the victim (#23), driven by HitFeel's plan for each HitLanded:
--   hitmarker: an ink-outlined sticker X on the crosshair that squashes in and pops (shooter only; gold on the 2x
--              last noodle), so a hit reads with sound off (Zoey) and the marker size says which weapon hit (Vee);
--              a headshot (#115) turns the X orange-red and shoots sparks off the head (HeadshotFx)
--   flash:     the victim goes white for a moment when you hit it (one reused Highlight; never red), at most three
--              times a second
--   hit-stop:  the victim's animation tracks hold their pose for plan.stop seconds, then carry on
--   shake:     camera roll for the player who took a heavy hit; roll only, so the aim point never moves
-- Flash, hit-stop and shake are off under Reduced Motion (HitFeel.plan). Nothing here touches gameplay or the network.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local CurseFx = require(script.Parent.CurseFx)
local HeadshotFx = require(script.Parent.HeadshotFx)
local HitFeel = require(script.Parent.HitFeel)

local HitFeedback = {}

HitFeedback.GUI_NAME = "BonkHitMarker"
HitFeedback.BADGE_GUI_NAME = "BonkHeadshotBadge"
HitFeedback.FLASH_NAME = "BonkHitFlash"
HitFeedback.SHAKE_BIND = "BonkHitShake"
HitFeedback.MARKER_SIZE = 34 -- px, the X at rest
HitFeedback.SHORT_MARKER = 0.7 -- times that on a phone, where the full X hides more of a far target
-- Uploaded hitmarker.png id (white spikes, ink outline; tinted gold on the finisher). Empty: four drawn bars.
HitFeedback.MARKER_IMAGE = ""
HitFeedback.MARKER_HOLD = 0.16 -- s before the marker fades
-- The victim's badge after a headshot (#115): headshot_badge.png. Empty: no badge.
HitFeedback.BADGE_IMAGE = "rbxassetid://100382756355525"
HitFeedback.MAX_ROLL = math.rad(3.5) -- camera roll at full trauma
HitFeedback.TRAUMA_DECAY = 1.8 -- per second
HitFeedback.guiParent = nil :: Instance? -- set by the spec, which has no LocalPlayer; nil: the player's PlayerGui
HitFeedback.SHAKE_HZ = 18 -- under 0.4 x a 60 fps frame rate (vault: shake frequency cap)

-- The hitmarker's layer. It covers the whole screen, notch included, so its centre is where the camera looks and the
-- shots go (ShotAim.ray).
function HitFeedback.newScreen(): ScreenGui
	local screen = Instance.new("ScreenGui")
	screen.Name = HitFeedback.GUI_NAME
	screen.ScreenInsets = Enum.ScreenInsets.None
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 12
	return screen
end

local budget = HitFeel.newBudget()
local gui: ScreenGui? = nil
local marker: Frame? = nil
local markerScale: UIScale? = nil
local bars: { Frame } = {}
local markerImage: ImageLabel? = nil
local badgeGui: ScreenGui? = nil
local badge: ImageLabel? = nil
local badgeToken = 0
local markerToken = 0
local markerFades: { Tween } = {}
local flash: Highlight? = nil
local flashTween: Tween? = nil
local trauma = 0
local shaking = false
local holds: { [AnimationTrack]: { speed: number, token: number } } = {}
local holdToken = 0

local S, D = Enum.EasingStyle, Enum.EasingDirection

local function buildMarker(): (Frame, UIScale)
	-- First: a hit or stop() can come while it yields.
	local playerGui = HitFeedback.guiParent or Players.LocalPlayer:WaitForChild("PlayerGui")
	local m, s = marker, markerScale
	if gui and gui.Parent and m and s then
		return m, s
	end
	local screen = HitFeedback.newScreen()
	local frame = Instance.new("Frame")
	frame.Name = "Marker"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromOffset(HitFeedback.MARKER_SIZE, HitFeedback.MARKER_SIZE)
	frame.BackgroundTransparency = 1
	frame.Visible = false
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	table.clear(bars)
	markerImage = nil
	if HitFeedback.MARKER_IMAGE ~= "" then
		local image = Instance.new("ImageLabel")
		image.Name = "Spikes"
		image.BackgroundTransparency = 1
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.Position = UDim2.fromScale(0.5, 0.5)
		image.Size = UDim2.fromScale(1.3, 1.3) -- the drawing leaves a margin round its spikes
		image.Image = HitFeedback.MARKER_IMAGE
		image.Parent = frame
		markerImage = image
	end
	-- Four short bars at 45 degrees with a gap in the middle, so the crosshair itself stays visible.
	for i = 0, if markerImage then -1 else 3 do
		local angle = math.rad(45 + 90 * i)
		local bar = Instance.new("Frame")
		bar.Name = `Bar{i}`
		bar.AnchorPoint = Vector2.new(0.5, 0.5)
		bar.Size = UDim2.fromOffset(12, 5)
		bar.Position = UDim2.new(0.5, math.cos(angle) * 14, 0.5, math.sin(angle) * 14)
		bar.Rotation = 45 + 90 * i
		bar.BackgroundColor3 = UiStyle.Colors.Text
		bar.BorderSizePixel = 0
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0, 2)
		corner.Parent = bar
		local stroke = Instance.new("UIStroke")
		stroke.Color = UiStyle.Colors.Ink
		stroke.Thickness = 2
		stroke.Parent = bar
		bar.Parent = frame
		table.insert(bars, bar)
	end
	-- The victim's badge (#115): small and high on their own screen, clear of the crosshair. Its own layer, inside a
	-- phone's safe area, as the round timer it sits beside is: the marker's runs on under the notch.
	local badgeScreen = HitFeedback.newScreen()
	badgeScreen.Name = HitFeedback.BADGE_GUI_NAME
	badgeScreen.ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets
	local badgeImage = Instance.new("ImageLabel")
	badgeImage.Name = "Badge"
	badgeImage.BackgroundTransparency = 1
	badgeImage.Image = HitFeedback.BADGE_IMAGE
	badgeImage.AnchorPoint = Vector2.new(0.5, 0.5)
	badgeImage.Visible = false
	badgeImage.Parent = badgeScreen
	badgeScreen.Parent = playerGui
	badgeGui, badge = badgeScreen, badgeImage
	frame.Parent = screen
	screen.Parent = playerGui
	gui, marker, markerScale = screen, frame, scale
	return frame, scale
end

local function fadeMarker(instance: Instance, info: TweenInfo, goal: { [string]: any })
	local tween = TweenService:Create(instance, info, goal)
	table.insert(markerFades, tween)
	tween:Play()
end

-- The X's size at rest on a view this many px tall.
function HitFeedback.markerScale(viewportY: number): number
	return if viewportY < HeadshotFx.SHORT_SCREEN then HitFeedback.SHORT_MARKER else 1
end

function HitFeedback.showMarker(tier: HitFeel.Tier, headshot: boolean?)
	local frame, scale = buildMarker()
	-- The Chicken Blaster hits every 0.25 s and a marker lasts 0.26 s: a running fade would hide the new one.
	for _, tween in markerFades do
		tween:Cancel()
	end
	table.clear(markerFades)
	local look = HitFeel.markerLook(tier.name == "Finisher", headshot == true)
	local tint = if look == "Gold"
		then UiStyle.World.ButterWall
		elseif look == "Headshot" then UiStyle.Colors.Danger
		else UiStyle.Colors.Text
	for _, bar in bars do
		bar.BackgroundColor3 = tint
		bar.BackgroundTransparency = 0
		local stroke = bar:FindFirstChildOfClass("UIStroke")
		if stroke then
			stroke.Transparency = 0
		end
	end
	local image = markerImage
	if image then
		image.ImageColor3 = tint
		image.ImageTransparency = 0
	end
	frame.Visible = true
	markerToken += 1
	local token = markerToken
	local camera = Workspace.CurrentCamera -- not the gui: it has no size yet on the first hit
	local rest = HitFeedback.markerScale(if camera then camera.ViewportSize.Y else HeadshotFx.SHORT_SCREEN)
	if GuiService.ReducedMotionEnabled then
		scale.Scale = rest
	else
		-- Squash in big, then pop back to rest (Back ease overshoots a touch: the sticker "slap").
		scale.Scale = tier.marker * rest
		local pop = TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		TweenService:Create(scale, pop, { Scale = rest }):Play()
	end
	task.delay(HitFeedback.MARKER_HOLD, function()
		if token ~= markerToken then
			return
		end
		for _, bar in bars do
			fadeMarker(bar, TweenInfo.new(0.1), { BackgroundTransparency = 1 })
			local stroke = bar:FindFirstChildOfClass("UIStroke")
			if stroke then
				fadeMarker(stroke, TweenInfo.new(0.1), { Transparency = 1 })
			end
		end
		if image then
			fadeMarker(image, TweenInfo.new(0.1), { ImageTransparency = 1 })
		end
		task.delay(0.1, function()
			if token == markerToken then
				frame.Visible = false
			end
		end)
	end)
end

-- Takes the X off early, because something else marks this hit, unless a newer hit shows its own by then.
function HitFeedback.hideMarker(after: number)
	local token = markerToken
	task.delay(after, function()
		if token == markerToken and marker then
			marker.Visible = false
		end
	end)
end

local function flashCharacter(character: Model)
	local h = flash
	if h == nil or h.Parent == nil then
		local made = Instance.new("Highlight")
		made.Name = HitFeedback.FLASH_NAME
		made.FillColor = UiStyle.Colors.Text
		made.OutlineColor = UiStyle.Colors.Ink
		made.DepthMode = Enum.HighlightDepthMode.Occluded
		made.Parent = Workspace
		flash = made
		h = made
	end
	local highlight = h :: Highlight
	local running = flashTween
	if running then
		running:Cancel()
	end
	highlight.Adornee = character
	highlight.Enabled = true
	highlight.FillTransparency = 0.15
	highlight.OutlineTransparency = 0.3
	local tween = TweenService:Create(highlight, TweenInfo.new(0.14), { FillTransparency = 1, OutlineTransparency = 1 })
	tween.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then
			highlight.Enabled = false
		end
	end)
	flashTween = tween
	tween:Play()
end

-- Holds every playing track on the character; overlapping holds keep the speed from before the first one.
local function holdPose(character: Model, seconds: number)
	local animator = character:FindFirstChildWhichIsA("Animator", true)
	if animator == nil then
		return
	end
	holdToken += 1
	local token = holdToken
	for _, track in (animator :: Animator):GetPlayingAnimationTracks() do
		local held = holds[track]
		holds[track] = { speed = if held then held.speed else track.Speed, token = token }
		track:AdjustSpeed(0)
	end
	task.delay(seconds, function()
		for track, held in holds do
			if held.token == token then
				holds[track] = nil
				track:AdjustSpeed(held.speed)
			end
		end
	end)
end

local function onShakeStep(dt: number)
	trauma = math.max(0, trauma - HitFeedback.TRAUMA_DECAY * dt)
	local camera = Workspace.CurrentCamera
	if camera and trauma > 0 then
		local t = os.clock() * HitFeedback.SHAKE_HZ
		local roll = HitFeedback.MAX_ROLL * trauma * trauma * math.noise(t, 7.3)
		camera.CFrame *= CFrame.Angles(0, 0, roll)
	end
	if trauma <= 0 then
		RunService:UnbindFromRenderStep(HitFeedback.SHAKE_BIND)
		shaking = false
	end
end

function HitFeedback.shake(amount: number)
	if amount <= 0 then
		return
	end
	trauma = math.min(1, trauma + amount)
	if not shaking then
		shaking = true
		-- After the camera scripts (BonkAim + 1, DodgeLean + 2), so the roll applies to this frame's camera and never
		-- builds up, and before the viewmodel (+ 4, the full order is listed there), so the gun rolls with the view.
		RunService:BindToRenderStep(HitFeedback.SHAKE_BIND, Enum.RenderPriority.Camera.Value + 3, onShakeStep)
	end
end

-- The victim's headshot badge (#115): shows at once, holds, fades by 0.4 s; no shake, nothing on the crosshair.
-- Its height follows the screen: 10 % of the safe height, 40 to 64 px.
function HitFeedback.showBadge()
	buildMarker()
	local b = badge
	local screen = badgeGui
	if b == nil or screen == nil or HitFeedback.BADGE_IMAGE == "" then
		return
	end
	local height = math.clamp(math.floor(0.1 * screen.AbsoluteSize.Y + 0.5), 40, 64)
	b.Size = UDim2.fromOffset(2 * height, height)
	-- Beside the round timer, never under it: the player row and the pop-up words are there. Left of it, clear of the
	-- kill feed; right of it on a phone, where the menu buttons and the health bar are on the left.
	b.Position = if screen.AbsoluteSize.Y < HeadshotFx.SHORT_SCREEN
		then UDim2.fromScale(0.68, 0.23)
		else UDim2.fromScale(0.3, 0.18) -- above the words: their longest lines reach this far left
	b.ImageTransparency = 0.65
	b.Visible = true
	badgeToken += 1
	local token = badgeToken
	TweenService:Create(b, TweenInfo.new(0.04, S.Quad, D.Out), { ImageTransparency = 0.08 }):Play()
	task.delay(0.26, function()
		if token == badgeToken then
			TweenService:Create(b, TweenInfo.new(0.14, S.Sine, D.In), { ImageTransparency = 1 }):Play()
			task.delay(0.14, function()
				if token == badgeToken then
					b.Visible = false
				end
			end)
		end
	end)
end

-- Plays everything HitFeel planned for one HitLanded. Returns the plan (the sound and specs read it) and whether a
-- headshot's sparks played (CombatFx.playHit leaves its own burst out then).
function HitFeedback.onHit(payload: any): (HitFeel.Plan, boolean)
	local localPlayer = Players.LocalPlayer
	local plan = HitFeel.plan(payload, localPlayer.UserId, budget, os.clock(), GuiService.ReducedMotionEnabled)
	if plan.marker then
		HitFeedback.showMarker(plan.tier, plan.headshot)
	end
	if plan.badge then
		HitFeedback.showBadge()
	end
	local character = CurseFx.characterOf(payload.victim)
	local sparked = false
	if character and plan.sparks then
		sparked = HeadshotFx.sparks(character, plan.marker)
	end
	if character and plan.number then
		HeadshotFx.number(character, plan.number, not plan.headshot, payload.position)
	end
	if character and character ~= localPlayer.Character then
		if plan.flash then
			flashCharacter(character)
		end
		if plan.stop > 0 then
			holdPose(character, plan.stop)
		end
	end
	HitFeedback.shake(plan.shake)
	return plan, sparked
end

function HitFeedback.stop()
	if shaking then
		RunService:UnbindFromRenderStep(HitFeedback.SHAKE_BIND)
		shaking = false
	end
	trauma = 0
	for track, held in holds do
		track:AdjustSpeed(held.speed)
	end
	table.clear(holds)
	for _, instance in { gui :: Instance?, badgeGui :: Instance?, flash :: Instance? } do
		if instance then
			instance:Destroy()
		end
	end
	gui, marker, markerScale, flash, flashTween = nil, nil, nil, nil, nil
	badgeGui, badge = nil, nil
	HeadshotFx.reset()
	table.clear(bars)
	markerImage = nil
	budget = HitFeel.newBudget()
end

return HitFeedback
