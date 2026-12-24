--!strict
-- The announcer (#23): speaks #11's lines (shared/Audio/AudioConfig) through AudioTextToSpeech on the Announcer fader
-- (#18's slider), and shows every call as a sticker caption with an icon, so it reads with sound off (Zoey) and
-- without English (Lucas). Calls come from AnnouncerRules (which event, which line, one voice at a time).
-- Request budget (AudioConfig notes): a line is generated on its first use only and kept, never all lines at join.
-- Speech that takes longer than SPEAK_LATE to load is skipped: a late call is worse than none. The caption always shows.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local AudioConfig = require(ReplicatedStorage.Shared.Audio.AudioConfig)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local HudModel = require(script.Parent.Parent.ui.HudModel)
local AnnouncerRules = require(script.Parent.AnnouncerRules)
local Sfx = require(script.Parent.Sfx)

local Announcer = {}

Announcer.SPEAK_LATE = 1 -- s
Announcer.RETRY_AFTER = 20 -- s before a line whose voice failed to load is asked for again
Announcer.MIN_CAPTION = 1.8 -- s a caption stays up when the speech is shorter or skipped
Announcer.GUI_NAME = "BonkAnnouncer"
Announcer.STICKER_HEIGHT = 44 -- px at HUD scale 1
Announcer.CROSSHAIR_CLEAR = 34 -- px kept free around the crosshair for the hitmarker's pop

-- Icon glyphs for the caption sticker (system emoji font: no upload, read in any language).
-- shortcut: emoji glyphs until a drawn icon sheet exists; swap for ImageLabels from one sheet then.
Announcer.GLYPHS = table.freeze({
	Bonk = "💥",
	Bonk2 = "💥💥",
	Crown = "👑",
	Go = "🔔",
	Trophy = "🏆",
	Mop = "🧽",
	Curse = "🌶️",
} :: { [string]: string })

local state = AnnouncerRules.new()
local voices: { [string]: AudioTextToSpeech } = {}
local loading: { [string]: boolean } = {}
local busyUntil = 0
local retryAt: { [string]: number } = {}
local gui: ScreenGui? = nil
local sticker: Frame? = nil
local icon: TextLabel? = nil
local caption: TextLabel? = nil
local popScale: UIScale? = nil
local hideToken = 0

local function memeMode(): boolean
	return Players.LocalPlayer:GetAttribute("SettingMemeMode") ~= 0
end

local function buildGui(): (Frame, TextLabel, TextLabel)
	local s, i, c = sticker, icon, caption
	if gui and gui.Parent and s and i and c then
		return s, i, c
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = Announcer.GUI_NAME
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	screen.DisplayOrder = 11 -- showCaption lifts MatchWin
	local frame = Instance.new("Frame")
	frame.Name = "Sticker"
	frame.AnchorPoint = Vector2.new(0.5, 0)
	frame.Position = UDim2.fromScale(0.5, 0) -- set per caption, under the HUD's round pill (showCaption)
	frame.Size = UDim2.fromOffset(0, Announcer.STICKER_HEIGHT)
	frame.AutomaticSize = Enum.AutomaticSize.X
	frame.BackgroundColor3 = UiStyle.Colors.Action
	frame.Visible = false
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 10)
	corner.Parent = frame
	local stroke = Instance.new("UIStroke")
	stroke.Color = UiStyle.Colors.Ink
	stroke.Thickness = UiStyle.Outline.Ui
	stroke.Parent = frame
	local pad = Instance.new("UIPadding")
	pad.PaddingLeft = UDim.new(0, 10)
	pad.PaddingRight = UDim.new(0, 14)
	pad.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, 8)
	layout.Parent = frame
	local scale = Instance.new("UIScale")
	popScale = scale
	scale.Parent = frame
	local function text(name: string, size: number): TextLabel
		local label = Instance.new("TextLabel")
		label.Name = name
		label.BackgroundTransparency = 1
		label.AutomaticSize = Enum.AutomaticSize.X
		label.Size = UDim2.fromOffset(0, 40)
		label.FontFace = UiStyle.Font
		label.TextSize = size
		label.TextColor3 = UiStyle.Colors.Text
		label.TextStrokeTransparency = 1
		local textStroke = Instance.new("UIStroke")
		textStroke.Color = UiStyle.Colors.Ink
		textStroke.Thickness = UiStyle.Outline.TextStroke
		textStroke.LineJoinMode = Enum.LineJoinMode.Bevel
		textStroke.Parent = label
		label.Parent = frame
		return label
	end
	local iconLabel = text("Icon", 28)
	local captionLabel = text("Caption", 22)
	frame.Parent = screen
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	gui, sticker, icon, caption = screen, frame, iconLabel, captionLabel
	return frame, iconLabel, captionLabel
end

local function showCaption(event: string, text: string, seconds: number)
	local frame, iconLabel, captionLabel = buildGui()
	iconLabel.Text = Announcer.GLYPHS[AnnouncerRules.ICONS[event] or "Bonk"] or ""
	captionLabel.Text = text
	-- Same fit as the HUD (HudModel.scale), so on a phone the sticker shrinks with the round pill and stays clear of
	-- the crosshair (Studio phone check: unscaled, it covered the hitmarker).
	local screen = frame.Parent :: ScreenGui
	local fit = HudModel.scale(screen.AbsoluteSize)
	local sizes = HudModel.Sizes
	local top = (sizes.Margin + sizes.Pill.Y + 6) * fit
	-- A short landscape phone has no room between the pill and the crosshair: the sticker goes just under the
	-- crosshair instead, never over the hitmarker.
	local camera = Workspace.CurrentCamera
	if camera then
		-- The crosshair is where the camera looks, in GUI space. Not the viewport's centre: that leaves out a phone's notch
		-- and system bars (ShotAim.ray).
		local look = camera:WorldToScreenPoint(camera.CFrame.Position + camera.CFrame.LookVector)
		local crosshair = look.Y - screen.AbsolutePosition.Y
		if top + Announcer.STICKER_HEIGHT * fit > crosshair - Announcer.CROSSHAIR_CLEAR then
			top = crosshair + Announcer.CROSSHAIR_CLEAR
		end
	end
	-- The map vote (#129) opens with MatchWin: over it (17 and 18), under the menus (20), between its countdown and VS.
	local matchWin = event == "MatchWin"
	screen.DisplayOrder = if matchWin then 19 else 11
	frame.Position = if matchWin then UDim2.fromScale(0.5, 0.27) else UDim2.new(0.5, 0, 0, top)
	frame.Visible = true
	local scale = popScale :: UIScale
	if GuiService.ReducedMotionEnabled then
		scale.Scale = fit
	else
		scale.Scale = fit * 1.35
		TweenService
			:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fit })
			:Play()
	end
	hideToken += 1
	local token = hideToken
	local function hideWhenDone()
		if token ~= hideToken then
			return
		end
		-- the voice may have loaded and run longer than the first guess
		local left = busyUntil - os.clock()
		if left > 0.01 then
			task.delay(left, hideWhenDone)
		else
			frame.Visible = false
		end
	end
	task.delay(seconds, hideWhenDone)
end

local function voice(text: string): AudioTextToSpeech
	local cached = voices[text]
	if cached then
		return cached
	end
	local tts = Instance.new("AudioTextToSpeech")
	tts.Text = text
	tts.VoiceId = AudioConfig.Announcer.voiceId
	tts.AutoLocalize = AudioConfig.Announcer.autoLocalize
	local bus = Sfx.bus("Announcer")
	tts.Parent = bus.Parent
	local w = Instance.new("Wire")
	w.SourceInstance = tts
	w.TargetInstance = bus
	w.Parent = tts
	voices[text] = tts
	return tts
end

local speakNext: () -> ()

local function speak(event: string)
	local line = AnnouncerRules.line(state, AudioConfig.Announcer.events, event, memeMode())
	if line == nil then
		return
	end
	local text: string = line.text
	local tts = voice(text)
	local now = os.clock()
	local length = if tts.IsLoaded then math.max(tts.TimeLength, Announcer.MIN_CAPTION) else Announcer.MIN_CAPTION
	busyUntil = now + length
	showCaption(event, text, length)
	local function play()
		tts.TimePosition = 0
		tts:Play()
	end
	if tts.IsLoaded then
		play()
	elseif not loading[text] and os.clock() >= (retryAt[text] or 0) then
		loading[text] = true
		task.spawn(function()
			local ok, status = pcall(tts.LoadAsync, tts)
			loading[text] = nil
			if not (ok and status == Enum.AssetFetchStatus.Success) then
				-- text to speech is rate limited per server: don't ask again at once
				retryAt[text] = os.clock() + Announcer.RETRY_AFTER
			elseif os.clock() - now <= Announcer.SPEAK_LATE then
				busyUntil = math.max(busyUntil, os.clock() + tts.TimeLength)
				play()
			end
		end)
	end
	task.delay(busyUntil - now, speakNext)
end

speakNext = function()
	local now = os.clock()
	if now < busyUntil - 0.01 then
		-- a loaded line ran longer than the caption guess: try again when it ends
		task.delay(busyUntil - now, speakNext)
		return
	end
	local event = AnnouncerRules.take(state, now)
	if event then
		speak(event)
	end
end

-- Queue a call (an AudioConfig event name); it plays now if the announcer is free.
function Announcer.call(event: string)
	AnnouncerRules.offer(state, event, os.clock())
	speakNext()
end

function Announcer.onKnockout(payload: any, leader: number?)
	local event = AnnouncerRules.knockout(state, payload, leader, os.clock())
	if event then
		Announcer.call(event)
	end
end

function Announcer.onRoundState(payload: any)
	local event = AnnouncerRules.roundState(state, payload)
	if event then
		Announcer.call(event)
	end
end

function Announcer.stop()
	for _, tts in voices do
		tts:Destroy()
	end
	table.clear(voices)
	table.clear(loading)
	local g = gui
	if g then
		g:Destroy()
	end
	gui, sticker, icon, caption, popScale = nil, nil, nil, nil, nil
	state = AnnouncerRules.new()
	busyUntil = 0
end

return Announcer
