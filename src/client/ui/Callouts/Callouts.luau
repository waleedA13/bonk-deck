--!strict
-- The pop-up words (#23) for a knockout, a round's start and end, a match win and a cursed Leader: a sticker with an
-- icon, so it reads without English (Lucas). No voice (2026-12-22). CalloutRules says which event, which line, and
-- which waits: one pop-up at a time.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local HudModel = require(script.Parent.Parent.HudModel)
local CalloutRules = require(script.Parent.CalloutRules)

local Callouts = {}

Callouts.GUI_NAME = "BonkCallouts"

-- Icon glyphs for the caption sticker (system emoji font: no upload, read in any language).
-- shortcut: emoji glyphs until a drawn icon sheet exists; swap for ImageLabels from one sheet then.
Callouts.GLYPHS = table.freeze({
	Bonk = "💥",
	Bonk2 = "💥💥",
	Crown = "👑",
	Go = "🔔",
	Trophy = "🏆",
	Mop = "🧽",
	Curse = "🌶️",
} :: { [string]: string })

local state = CalloutRules.new()
local showing: string? = nil -- the event that is up
local hideTimer: thread? = nil
local gui: ScreenGui? = nil
local sticker: Frame? = nil
local icon: TextLabel? = nil
local caption: TextLabel? = nil
local popScale: UIScale? = nil
local sliding: RBXScriptConnection? = nil -- keeps a long line on the screen

local function memeMode(): boolean
	return Players.LocalPlayer:GetAttribute("SettingMemeMode") ~= 0
end

local function buildGui(): (Frame, TextLabel, TextLabel)
	local s, i, c = sticker, icon, caption
	if gui and gui.Parent and s and i and c then
		return s, i, c
	end
	local screen = Instance.new("ScreenGui")
	screen.Name = Callouts.GUI_NAME
	screen.ResetOnSpawn = false
	screen.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	local frame = Instance.new("Frame")
	frame.Name = "Sticker"
	frame.Size = UDim2.fromOffset(0, CalloutRules.STICKER_HEIGHT)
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

local function showCaption(event: string, text: string)
	local frame, iconLabel, captionLabel = buildGui()
	if sliding then -- before the sticker changes, or the last pop-up's slide could move this one
		sliding:Disconnect()
		sliding = nil
	end
	iconLabel.Text = Callouts.GLYPHS[CalloutRules.ICONS[event] or "Bonk"] or ""
	captionLabel.Text = text
	-- Same fit as the HUD (HudModel.scale), so on a phone the sticker shrinks with the round pill and stays clear of
	-- the crosshair (Studio phone check: unscaled, it covered the hitmarker).
	local screen = frame.Parent :: ScreenGui
	screen.DisplayOrder = CalloutRules.layer(event)
	local fit = HudModel.scale(screen.AbsoluteSize)
	local crosshair = math.huge
	local camera = Workspace.CurrentCamera
	if camera then
		-- GUI space starts under the top bar (GetGuiInset), the crosshair is the viewport's centre.
		crosshair = camera.ViewportSize.Y / 2 - GuiService:GetGuiInset().Y - screen.AbsolutePosition.Y
	end
	local anchor, x, top = CalloutRules.place(event, fit, crosshair)
	frame.AnchorPoint = Vector2.new(anchor, 0)
	frame.Position = UDim2.new(UDim.new(0.5, x), top)
	frame.Visible = true
	local scale = popScale :: UIScale
	if GuiService.ReducedMotionEnabled then
		scale.Scale = fit
	else
		scale.Scale = fit * CalloutRules.POP
		TweenService
			:Create(scale, TweenInfo.new(0.22, Enum.EasingStyle.Back, Enum.EasingDirection.Out), { Scale = fit })
			:Play()
	end
	if anchor == 0 then
		-- The width is only known once the text is laid out (and translated).
		local function slide()
			local width = frame.AbsoluteSize.X / scale.Scale * fit -- settled, not mid-pop
			frame.Position = UDim2.new(UDim.new(0.5, CalloutRules.slide(x, width, screen.AbsoluteSize.X / 2)), top)
		end
		sliding = frame:GetPropertyChangedSignal("AbsoluteSize"):Connect(slide)
		slide()
	end
end

-- Shows the waiting callout in place of the one that is up, then the next one, until none is waiting.
local function showNext()
	local event = CalloutRules.take(state, os.clock())
	local line = if event then CalloutRules.line(state, event, memeMode()) else nil
	if not (event and line) then
		return
	end
	local timer = hideTimer
	if timer then
		task.cancel(timer)
	end
	showing = event
	hideTimer = task.delay(CalloutRules.seconds(line.text), function()
		showing, hideTimer = nil, nil
		local frame = sticker
		if frame then
			frame.Visible = false
		end
		showNext()
	end)
	showCaption(event, line.text)
end

-- Built up front, empty, so the menu finds it to hide it (MenuController.showMatch).
function Callouts.start()
	buildGui()
end

-- Queue a callout (a CalloutRules.LINES event); it shows now if none is up, or if the one that is up gives way.
function Callouts.call(event: string)
	CalloutRules.offer(state, event, os.clock())
	if showing == nil or CalloutRules.givesWay(showing, event) then
		showNext()
	end
end

function Callouts.onKnockout(payload: any, leader: number?)
	local event = CalloutRules.knockout(state, payload, leader, os.clock())
	if event then
		Callouts.call(event)
	end
end

function Callouts.onRoundState(payload: any)
	local event = CalloutRules.roundState(state, payload)
	if event then
		Callouts.call(event)
	end
end

function Callouts.stop()
	local timer = hideTimer
	if timer then
		task.cancel(timer)
	end
	showing, hideTimer = nil, nil
	local g = gui
	if g then
		g:Destroy()
	end
	gui, sticker, icon, caption, popScale, sliding = nil, nil, nil, nil, nil, nil -- Destroy disconnected it
	state = CalloutRules.new()
end

return Callouts
