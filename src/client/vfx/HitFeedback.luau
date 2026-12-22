--!strict
-- Hit feedback on screen and on the victim (#23), driven by HitFeel's plan for each HitLanded:
--   hitmarker: an ink-outlined sticker X on the crosshair that squashes in and pops (shooter only; gold on the 2x
--              last noodle), so a hit reads with sound off (Zoey) and the marker size says which weapon hit (Vee);
--              a headshot (#115) turns the X orange-red inside a yellow burst ring (gold X, orange-red ring on the 2x)
--   flash:     the victim goes white for a moment (one reused Highlight; never red)
--   hit-stop:  the victim's animation tracks hold their pose for plan.stop seconds, then carry on
--   shake:     camera roll for the player who took a heavy hit; roll only, so the aim point never moves
-- Hit-stop and shake are off under Reduced Motion (HitFeel.plan). Nothing here touches gameplay or the network.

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
HitFeedback.FLASH_NAME = "BonkHitFlash"
HitFeedback.SHAKE_BIND = "BonkHitShake"
HitFeedback.MARKER_SIZE = 34 -- px, the X at rest
-- Uploaded hitmarker.png id (white spikes, ink outline; tinted gold on the finisher). Empty: four drawn bars.
HitFeedback.MARKER_IMAGE = ""
HitFeedback.MARKER_HOLD = 0.16 -- s before the marker fades
-- Headshots (#115), Astra's art and timing (vault Design/Bonk Deck Headshot Feedback (I-115).md). Uploaded id of
-- headshot_ring.png (white spiky ring, hollow centre); empty: no ring, the X still turns orange-red. The victim's
-- badge is HeadshotFx's BONK! sticker, tinted berry.
HitFeedback.RING_IMAGE = "rbxassetid://83679936733707"
HitFeedback.RING_GUI_NAME = "BonkHitRing" -- its size: HeadshotFx.ringFit
HitFeedback.MAX_ROLL = math.rad(3.5) -- camera roll at full trauma
HitFeedback.TRAUMA_DECAY = 1.8 -- per second
HitFeedback.SHAKE_HZ = 18 -- under 0.4 x a 60 fps frame rate (vault: shake frequency cap)

local budget = HitFeel.newBudget()
local gui: ScreenGui? = nil
local marker: Frame? = nil
local markerScale: UIScale? = nil
local bars: { Frame } = {}
local markerImage: ImageLabel? = nil
local ringGui: ScreenGui? = nil
local ring: ImageLabel? = nil
local ringScale: UIScale? = nil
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
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui") -- first: a hit or stop() can come while it yields
	local m, s = marker, markerScale
	if gui and gui.Parent and m and s then
		return m, s
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = HitFeedback.GUI_NAME
	screen.IgnoreGuiInset = true -- centred on the screen, where the crosshair is
	screen.ResetOnSpawn = false
	screen.DisplayOrder = 12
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
	-- The headshot ring (#115): Astra's spiky burst behind the X, hollow so the crosshair stays visible.
	local ringImage = Instance.new("ImageLabel")
	ringImage.Name = "Ring"
	ringImage.BackgroundTransparency = 1
	ringImage.Image = HitFeedback.RING_IMAGE
	ringImage.AnchorPoint = Vector2.new(0.5, 0.5)
	ringImage.Position = UDim2.fromScale(0.5, 0.5)
	ringImage.Size = UDim2.fromOffset(HeadshotFx.RING_PX, HeadshotFx.RING_PX)
	ringImage.Visible = false
	local rs = Instance.new("UIScale")
	rs.Parent = ringImage
	-- Under the HUD (9 and 10): on a phone the faces under the timer hang lower than any ring can clear.
	local under = Instance.new("ScreenGui")
	under.Name = HitFeedback.RING_GUI_NAME
	under.IgnoreGuiInset = true
	under.ResetOnSpawn = false
	under.DisplayOrder = 8
	ringImage.Parent = under
	ring, ringScale, ringGui = ringImage, rs, under
	-- The victim's badge (#115): a small berry BONK! high on their own screen, clear of the crosshair.
	local badgeImage = Instance.new("ImageLabel")
	badgeImage.Name = "Badge"
	badgeImage.BackgroundTransparency = 1
	badgeImage.Image = HeadshotFx.STICKER_IMAGE
	badgeImage.ImageColor3 = UiStyle.World.BerryMilk
	badgeImage.AnchorPoint = Vector2.new(0.5, 0.5)
	badgeImage.Visible = false
	badgeImage.Parent = screen
	badge = badgeImage
	frame.Parent = screen
	under.Parent = playerGui
	screen.Parent = playerGui
	gui, marker, markerScale = screen, frame, scale
	return frame, scale
end

-- Builds the marker before the first hit, so its size on screen is known by then.
function HitFeedback.start()
	buildMarker()
end

-- Px from the crosshair up to the bottom of the round timer (its stars and storm tag, where the faces row starts).
local function timerRoom(): number
	local screen = ringGui
	local hud = Players.LocalPlayer.PlayerGui:FindFirstChild("Hud")
	local pill = hud and hud:FindFirstChild("RoundPill", true)
	local faces = pill and pill:FindFirstChild("Players")
	if screen == nil or screen.AbsoluteSize.Y <= 0 or not (faces and faces:IsA("GuiObject")) then
		return math.huge
	end
	return screen.AbsolutePosition.Y + screen.AbsoluteSize.Y / 2 - faces.AbsolutePosition.Y
end

local function fadeMarker(instance: Instance, info: TweenInfo, goal: { [string]: any })
	local tween = TweenService:Create(instance, info, goal)
	table.insert(markerFades, tween)
	tween:Play()
end

function HitFeedback.showMarker(tier: HitFeel.Tier, headshot: boolean?)
	local frame, scale = buildMarker()
	-- The Chicken Blaster hits every 0.25 s and a marker lasts 0.26 s: a running fade would hide the new one.
	for _, tween in markerFades do
		tween:Cancel()
	end
	table.clear(markerFades)
	local gold = tier.name == "Finisher"
	local look = HitFeel.markerLook(gold, headshot == true, HitFeedback.RING_IMAGE ~= "")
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
	local r, rs = ring, ringScale
	local ringEnd = 1
	local xStart, xRest = tier.marker, 1
	local showRing = headshot == true and r ~= nil and rs ~= nil and HitFeedback.RING_IMAGE ~= ""
	if r and rs then
		r.Visible = showRing
		if showRing then
			-- Yellow round a headshot, orange-red round a 2x headshot. It pops with the X where the timer leaves room.
			local size, first, last = HeadshotFx.ringFit(timerRoom(), tier.marker)
			ringEnd = last
			xRest = math.clamp(size / 81, 0.65, 1) -- the X shrinks to fit a small ring's hole, or it hides the ring
			if first < 1 then
				xStart = xRest -- and the ring does the popping
			end
			r.Size = UDim2.fromOffset(size, size)
			r.ImageColor3 = if gold then UiStyle.Colors.Danger else UiStyle.Colors.Action
			r.ImageTransparency = 0
			local still = GuiService.ReducedMotionEnabled
			rs.Scale = if still then 1 else first
			r.Rotation = if still then 0 else -13
			if not still then
				TweenService:Create(r, TweenInfo.new(0.12, S.Back, D.Out), { Rotation = 0 }):Play()
				TweenService:Create(rs, TweenInfo.new(0.12, S.Back, D.Out), { Scale = 1 }):Play()
			end
		end
	end
	if GuiService.ReducedMotionEnabled then
		scale.Scale = xRest
	else
		-- Squash in big, then pop back to rest (Back ease overshoots a touch: the sticker "slap").
		scale.Scale = xStart
		TweenService
			:Create(scale, TweenInfo.new(0.12, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = xRest })
			:Play()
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
		if showRing and r and rs then
			-- On the way out only the ring turns, and grows a little where there is room.
			local fade = TweenInfo.new(0.1, S.Quad, D.In)
			fadeMarker(r, fade, { ImageTransparency = 1 })
			if not GuiService.ReducedMotionEnabled then
				fadeMarker(r, fade, { Rotation = 5 })
				fadeMarker(rs, fade, { Scale = ringEnd })
			end
		end
		task.delay(0.1, function()
			if token == markerToken then
				frame.Visible = false
				if r then
					r.Visible = false
				end
			end
		end)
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
		-- After the camera scripts, so the roll applies to this frame's camera and never builds up.
		RunService:BindToRenderStep(HitFeedback.SHAKE_BIND, Enum.RenderPriority.Camera.Value + 3, onShakeStep) -- after BonkAim (+1) and DodgeLean (+2)
	end
end

-- The victim's headshot badge (#115): shows at once, holds, fades by 0.4 s; no shake, nothing on the crosshair.
-- Its height follows the screen: 10 % of the safe height, 40 to 64 px.
function HitFeedback.showBadge()
	buildMarker()
	local b = badge
	local screen = gui
	if b == nil or screen == nil or HeadshotFx.STICKER_IMAGE == "" then
		return
	end
	local height = math.clamp(math.floor(0.1 * screen.AbsoluteSize.Y + 0.5), 40, 64)
	b.Size = UDim2.fromOffset(2 * height, height)
	-- Under the round timer, or beside it on a phone, where nothing fits between the timer and the crosshair.
	b.Position = UDim2.fromScale(if screen.AbsoluteSize.Y < HeadshotFx.SHORT_SCREEN then 0.68 else 0.5, 0.23)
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

-- Plays everything HitFeel planned for one HitLanded. Returns the plan (the sound and specs read it).
function HitFeedback.onHit(payload: any): HitFeel.Plan
	local localPlayer = Players.LocalPlayer
	local plan = HitFeel.plan(payload, localPlayer.UserId, budget, os.clock(), GuiService.ReducedMotionEnabled)
	if plan.marker then
		HitFeedback.showMarker(plan.tier, plan.headshot)
	end
	if plan.badge then
		HitFeedback.showBadge()
	end
	if plan.sticker then
		local victim = CurseFx.characterOf(payload.victim)
		if victim then
			HeadshotFx.play(victim, plan.number, plan.marker, plan.tier.marker)
			HeadshotFx.burst(victim, plan.marker)
		end
	end
	local character = CurseFx.characterOf(payload.victim)
	if character and character ~= localPlayer.Character then
		flashCharacter(character)
		if plan.stop > 0 then
			holdPose(character, plan.stop)
		end
	end
	HitFeedback.shake(plan.shake)
	return plan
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
	for _, instance in { gui :: Instance?, ringGui :: Instance?, flash :: Instance? } do
		if instance then
			instance:Destroy()
		end
	end
	gui, marker, markerScale, flash, flashTween = nil, nil, nil, nil, nil
	ring, ringScale, ringGui, badge = nil, nil, nil, nil
	HeadshotFx.reset()
	table.clear(bars)
	markerImage = nil
	budget = HitFeel.newBudget()
end

return HitFeedback
