--!strict
-- The pop-up words (#23) for a round's start and end, a match win, a Leader cursed or down and your first time in the
-- storm: a sticker with an icon, so it reads without English (Lucas). No voice (2026-12-22). CalloutRules says which
-- event, which line, and which waits: one pop-up at a time. Your own knockouts have their own pop-up and card
-- (ui/Knockouts, #278).

local GuiService = game:GetService("GuiService")
local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Sfx = require(script.Parent.Parent.Parent.sfx.Sfx)
local HudModel = require(script.Parent.Parent.HudModel)
local KillFeed = require(script.Parent.Parent.KillFeed.KillFeed)
local Knockouts = require(script.Parent.Parent.Knockouts.Knockouts)
local CalloutRules = require(script.Parent.CalloutRules)

local Callouts = {}

Callouts.GUI_NAME = "BonkCallouts"

-- Icon glyphs for the caption sticker (system emoji font: no upload, read in any language).
-- shortcut: emoji glyphs until a drawn icon sheet exists; swap for ImageLabels from one sheet then.
Callouts.GLYPHS = table.freeze({
	Crown = "👑",
	Go = "🔔",
	Trophy = "🏆",
	Mop = "🧽",
	Curse = "🌶️",
	Storm = "🌪️",
} :: { [string]: string })

local state = CalloutRules.new()
local player: Instance = Players.LocalPlayer
local showing: string? = nil -- the event that is up
local inStorm = false -- the storm's line was called and you are still out there
local covered = false -- a phone's knockout pop-up is where the words go
local hideTimer: thread? = nil
local gui: ScreenGui? = nil
local sticker: Frame? = nil
local icon: TextLabel? = nil
local caption: TextLabel? = nil
local popScale: UIScale? = nil

local function memeMode(): boolean
	return player:GetAttribute("SettingMemeMode") ~= 0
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
	pad.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.FillDirection = Enum.FillDirection.Horizontal
	layout.VerticalAlignment = Enum.VerticalAlignment.Center
	layout.Padding = UDim.new(0, CalloutRules.GAP)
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
	local captionLabel = text("Caption", CalloutRules.TEXT[1])
	Instance.new("UITextSizeConstraint").Parent = captionLabel
	frame.Parent = screen
	screen.Parent = player:WaitForChild("PlayerGui")
	gui, sticker, icon, caption = screen, frame, iconLabel, captionLabel
	return frame, iconLabel, captionLabel
end

local function showCaption(event: string, text: string)
	local frame, iconLabel, captionLabel = buildGui()
	iconLabel.Text = Callouts.GLYPHS[CalloutRules.ICONS[event]] or ""
	captionLabel.Text = text
	-- Same fit as the HUD (HudModel.scale), so on a small screen the sticker shrinks with the round pill.
	local screen = frame.Parent :: ScreenGui
	local safe = screen.AbsoluteSize
	local fit = HudModel.scale(safe)
	local crosshair = math.huge
	local camera = Workspace.CurrentCamera
	if camera then
		crosshair = CalloutRules.crosshair(camera, screen.AbsolutePosition.Y)
	end
	local top, box, lines = CalloutRules.place(safe, crosshair)
	KillFeed.keep(lines)
	screen.DisplayOrder = if box then CalloutRules.PHONE_LAYER else CalloutRules.LAYER
	frame.AnchorPoint = Vector2.new(if box then 1 else 0.5, 0)
	frame.Position = if box then UDim2.fromOffset(box.Max.X, box.Min.Y) else UDim2.new(0.5, 0, 0, top)
	local pad = frame:FindFirstChildOfClass("UIPadding") :: UIPadding
	pad.PaddingLeft = UDim.new(0, if box then CalloutRules.PADDING else 10)
	pad.PaddingRight = UDim.new(0, if box then CalloutRules.PADDING else 14)
	-- In a phone's box the words wrap into two rows, and a longer translation gets smaller; elsewhere one row, as wide
	-- as it is.
	local auto = if box then Enum.AutomaticSize.None else Enum.AutomaticSize.X
	iconLabel.AutomaticSize, captionLabel.AutomaticSize = auto, auto
	iconLabel.Size = UDim2.fromOffset(if box then CalloutRules.ICON else 0, 40)
	captionLabel.TextScaled = box ~= nil
	local limit = captionLabel:FindFirstChildOfClass("UITextSizeConstraint") :: UITextSizeConstraint
	limit.MaxTextSize = if box then CalloutRules.TEXT[1] else 100 -- 100 is Roblox's own: no limit on a PC
	local width = if box
		then CalloutRules.captionWidth(text, CalloutRules.captionRoom(safe, box), LocalizationService.RobloxLocaleId)
		else 0
	captionLabel.Size = UDim2.fromOffset(width, CalloutRules.CAPTION_HEIGHT)
	frame.Visible = true
	local scale = popScale :: UIScale
	if GuiService.ReducedMotionEnabled then
		scale.Scale = fit
	else
		scale.Scale = if box then fit / CalloutRules.POP else fit * CalloutRules.POP
		local style = if box then Enum.EasingStyle.Quad else Enum.EasingStyle.Back -- Back would swing past the box
		TweenService:Create(scale, TweenInfo.new(0.22, style, Enum.EasingDirection.Out), { Scale = fit }):Play()
	end
end

local showNext: () -> ()

-- Takes down what is up; the next one, if any, comes up.
local function hide()
	showing, hideTimer = nil, nil
	local frame = sticker
	if frame then
		frame.Visible = false
	end
	KillFeed.keep(nil)
	showNext()
end

-- Shows the waiting callout if none is up, or if the one that is up gives way, then the next one, until none is waiting.
-- Not behind a pop-up: `cover` below asks again when it leaves.
function showNext()
	local pending = state.pending
	if covered or (showing and not (pending and CalloutRules.givesWay(pending.event))) then
		return
	end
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
	hideTimer = task.delay(CalloutRules.seconds(line.text), hide)
	showCaption(event, line.text)
end

-- True while your knockout's pop-up is up in a phone's top right corner (#315): it goes first. Waiting words come up when
-- it leaves, words that were up are back if their time isn't over.
local function cover(on: boolean)
	covered = on
	local frame = sticker
	if frame then
		frame.Visible = showing ~= nil and not on
	end
	showNext()
end

-- Built up front, empty, so the menu finds it to hide it (MenuController.showMatch). `standIn` is the spec's player.
function Callouts.start(standIn: Instance?)
	player = standIn or Players.LocalPlayer
	Knockouts.onCover.Callouts = cover
	-- Not from the first RoundState: the one sent to a joiner goes to the HUD, so their first round had no words.
	state.phase = Workspace:GetAttribute("RoundPhase") :: any
	buildGui()
end

-- Queue a callout (a CalloutRules.LINES event); it shows now if none is up, or if the one that is up gives way.
-- Not behind the main menu, which switches the layer off: nobody reads it there, and its line would be used up (#28).
function Callouts.call(event: string)
	if gui == nil or gui.Enabled then
		CalloutRules.offer(state, event, os.clock())
		showNext()
	end
end

-- The HUD says every frame whether you stand outside the circle, with its red glow. The line comes up once each time you
-- step out, and goes as soon as you are back or down. Behind your knockout's pop-up nobody reads it: it comes after that.
function Callouts.storm(out: boolean, alive: boolean)
	local was = inStorm
	inStorm = CalloutRules.storm(state, out, alive and not covered, os.clock())
	if inStorm and not was then
		Callouts.call("Storm")
	elseif not inStorm and showing == "Storm" then
		task.cancel(hideTimer :: thread)
		hide()
	end
end

function Callouts.onKnockout(payload: any, leader: number?)
	local event = CalloutRules.knockout(payload, leader, Players.LocalPlayer.UserId)
	if event then
		Callouts.call(event)
	end
end

-- How a round starts and ends (#28), once each, for everyone in the match. Not behind the menu, which switches the layer
-- off. The match's end has the awards' fanfare.
local function sound(event: string)
	local screen = gui
	if not (screen and screen.Enabled) then
		return
	elseif event == "RoundStart" then
		Sfx.play("RoundStart")
	elseif event == "RoundWin" or event == "RoundNoWinner" then
		task.delay(Knockouts.quietIn(), function()
			if screen == gui and screen.Enabled then
				Sfx.play("RoundEnd")
			end
		end)
	end
end

function Callouts.onRoundState(payload: any)
	local event = CalloutRules.roundState(state, payload)
	if event then
		Callouts.call(event)
		sound(event)
	end
end

function Callouts.stop()
	local timer = hideTimer
	if timer then
		task.cancel(timer)
	end
	showing, hideTimer, covered, inStorm = nil, nil, false, false
	KillFeed.keep(nil)
	local g = gui
	if g then
		g:Destroy()
	end
	gui, sticker, icon, caption, popScale = nil, nil, nil, nil, nil
	state = CalloutRules.new()
end

return Callouts
