--!strict
-- The HUD shell (#7), built only from UiKit pieces and the style sheet. Phone first: everything sits in
-- CoreUISafeInsets, clear of the top bar, and out of the bottom corners where the touch thumbstick (left) and
-- jump and fire buttons (right) live. Nothing here takes a tap, so touches reach the controls and the camera.
--   top-centre    round pill: ROUND x/7, the phase countdown, round-win pips, the storm countdown
--   top-left      fan of owned-card icons (style sheet: top-left on every device, clear of the move stick)
--   bottom-centre vitals: HP number and bar, ammo
--   beside centre card pop: one big card right of the crosshair for about a second (draft pick, Curse hit)
--   screen edge   storm warning: a danger-colour frame and an arrow toward the safe zone (own gui, viewport
--                 coordinates, so the arrow lines up with Camera:WorldToViewportPoint)
-- One UIScale fits the design sizes to the screen (HudModel.scale). Setters only write when given new values;
-- HudController decides when to call them. Spec: tests/unit/client/ui/Hud.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local HudModel = require(script.Parent.HudModel)
local UiKit = require(script.Parent.UiKit)

local Hud = {}

export type Options = {
	memeMode: boolean, -- tier words on cards (#18's toggle; on by default)
	reducedMotion: boolean, -- no pop scaling or rainbow spin
}

export type Hud = {
	gui: ScreenGui,
	edgeGui: ScreenGui,
	root: Frame, -- counter-sized by 1/scale so it stays exactly the safe area (Hud.applyScale)
	scale: UIScale,
	pill: Frame,
	round: TextLabel,
	clock: TextLabel,
	storm: TextLabel,
	winPips: { Frame },
	vitals: Frame,
	hp: TextLabel,
	hpFill: Frame,
	ammo: TextLabel,
	fan: Frame,
	fanCards: { Frame },
	pop: Frame,
	popScale: UIScale,
	popToken: number,
	warning: Frame,
	warningArrow: TextLabel,
	options: Options,
	popSpin: Tween?, -- the pop's Brainrot rainbow spin, cancelled with the pop
	popTween: Tween?, -- the pop's scale tween in or out
}

local Colors = UiStyle.Colors
local Sizes = HudModel.Sizes
local Text = HudModel.TextSizes
local POP_IN = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
Hud.POP_OUT_SECONDS = 0.12
local POP_OUT = TweenInfo.new(Hud.POP_OUT_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local SPIN = TweenInfo.new(UiStyle.BrainrotSpinSeconds, Enum.EasingStyle.Linear, Enum.EasingDirection.In, -1)

local function screenGui(name: string, insets: Enum.ScreenInsets, order: number, parent: Instance): ScreenGui
	local gui = Instance.new("ScreenGui")
	gui.Name = name
	gui.ResetOnSpawn = false
	gui.ScreenInsets = insets
	gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
	gui.DisplayOrder = order
	gui.Parent = parent
	return gui
end

local function empty(name: string, parent: Instance): Frame
	local frame = Instance.new("Frame")
	frame.Name = name
	frame.BackgroundTransparency = 1
	frame.Active = false
	frame.Interactable = false
	frame.Parent = parent
	return frame
end

local function buildPill(root: Frame): (Frame, TextLabel, TextLabel, TextLabel, { Frame })
	local pill = UiKit.panel("RoundPill", root)
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, Sizes.Margin)
	pill.Size = UDim2.fromOffset(Sizes.Pill.X, Sizes.Pill.Y)

	local round = UiKit.number("Round", pill, Text.Round)
	round.Position = UDim2.fromOffset(0, 6)
	round.Size = UDim2.new(1, 0, 0, Text.Round + 4)
	round.Text = HudModel.roundText(1)

	local clock = UiKit.number("Clock", pill, Text.Clock)
	clock.TextColor3 = Colors.Action -- the timer is HUD yellow, as in the RMP pill
	clock.AnchorPoint = Vector2.new(0.5, 0)
	clock.Position = UDim2.new(0.5, 0, 0, Text.Round + 8)
	clock.Size = UDim2.fromOffset(96, Text.Clock + 2) -- fixed width: "0:00" to "9:59" never moves the pill
	clock.Text = "0:00"

	-- Round-win pips: hollow until won, then HUD yellow (rewards colour).
	local pipRow = empty("Wins", pill)
	pipRow.AnchorPoint = Vector2.new(0.5, 1)
	pipRow.Position = UDim2.new(0.5, 0, 1, -6)
	pipRow.Size = UDim2.fromOffset(Sizes.Pill.X - 16, Text.Storm)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.HorizontalAlignment = Enum.HorizontalAlignment.Left
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 4)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = pipRow
	local pips: { Frame } = {}
	for i, _ in HudModel.wins(0) do
		local pip = Instance.new("Frame")
		pip.Name = `Win{i}`
		pip.LayoutOrder = i
		pip.Size = UDim2.fromOffset(14, 14)
		pip.BackgroundColor3 = Colors.Panel
		pip.Active = false
		pip.Interactable = false
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = pip
		local ring = Instance.new("UIStroke")
		ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ring.Color = Colors.Text
		ring.Thickness = 2
		ring.Parent = pip
		pip.Parent = pipRow
		table.insert(pips, pip)
	end

	-- A word plus a countdown: scaled (down to the phone minimum) so a translation about a third longer still
	-- fits beside the win pips (persona Lucas).
	local storm = UiKit.label("Storm", pill, Text.Storm)
	storm.AnchorPoint = Vector2.new(1, 1)
	storm.Position = UDim2.new(1, -8, 1, -4)
	storm.Size = UDim2.fromOffset(Sizes.Pill.X - 90, Text.Storm + 2)
	storm.TextXAlignment = Enum.TextXAlignment.Right
	storm.Visible = false
	return pill, round, clock, storm, pips
end

local function buildVitals(root: Frame): (Frame, TextLabel, Frame, TextLabel)
	local vitals = UiKit.panel("Vitals", root)
	vitals.AnchorPoint = Vector2.new(0.5, 1)
	vitals.Position = UDim2.new(0.5, 0, 1, -Sizes.Margin)
	vitals.Size = UDim2.fromOffset(Sizes.Vitals.X, Sizes.Vitals.Y)

	local hp = UiKit.number("Hp", vitals, Text.Hp)
	hp.Position = UDim2.fromOffset(10, 0)
	hp.Size = UDim2.new(0, 64, 1, 0) -- fixed width for "100"
	hp.TextXAlignment = Enum.TextXAlignment.Right
	hp.Text = "100"

	-- The bar: a white fill on an ink track with an ink outline, danger red-orange when low. No new colour.
	local track = empty("HpTrack", vitals)
	track.AnchorPoint = Vector2.new(0, 0.5)
	track.Position = UDim2.new(0, 82, 0.5, 0)
	track.Size = UDim2.fromOffset(110, 16)
	track.BackgroundColor3 = Colors.Ink
	track.BackgroundTransparency = 0.2
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0.5, 0)
	trackCorner.Parent = track
	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Color = Colors.Ink
	outline.Thickness = 2
	outline.Parent = track
	local fill = empty("HpFill", track)
	fill.BackgroundTransparency = 0
	fill.BackgroundColor3 = Colors.Text
	fill.Size = UDim2.fromScale(1, 1)
	local fillCorner = Instance.new("UICorner")
	fillCorner.CornerRadius = UDim.new(0.5, 0)
	fillCorner.Parent = fill

	local ammo = UiKit.number("Ammo", vitals, Text.Ammo)
	ammo.AnchorPoint = Vector2.new(1, 0)
	ammo.Position = UDim2.new(1, -10, 0, 0)
	ammo.Size = UDim2.new(0, 92, 1, 0) -- fixed width for "12/12"
	ammo.TextXAlignment = Enum.TextXAlignment.Right
	ammo.Text = HudModel.ammoText(nil, nil)
	return vitals, hp, fill, ammo
end

function Hud.new(parent: Instance, options: Options): Hud
	local gui = screenGui("Hud", Enum.ScreenInsets.CoreUISafeInsets, 10, parent)
	-- A UIScale scales the object it sits on too, from that object's anchor, so the root is counter-sized
	-- (1 / scale) in applyScale: drawn, it stays exactly the safe area while everything inside scales.
	local root = empty("Root", gui)
	root.AnchorPoint = Vector2.zero
	root.Position = UDim2.fromScale(0, 0)
	root.Size = UDim2.fromScale(1, 1)
	local scale = Instance.new("UIScale")
	scale.Parent = root

	local pill, round, clock, storm, winPips = buildPill(root)
	local vitals, hp, hpFill, ammo = buildVitals(root)

	local fan = empty("OwnedCards", root)
	fan.AnchorPoint = Vector2.new(0, 0)
	fan.Position = UDim2.fromOffset(Sizes.Margin, Sizes.Margin)
	fan.Size = UDim2.fromOffset(Sizes.Fan.X, Sizes.Fan.Y)

	local pop = empty("CardPop", root)
	pop.AnchorPoint = Vector2.new(0, 0.5)
	pop.Position = UDim2.new(0.5, Sizes.PopGap, 0.5, 0)
	pop.Size = UDim2.fromOffset(Sizes.Pop.X, Sizes.Pop.Y)
	pop.Visible = false
	local popScale = Instance.new("UIScale")
	popScale.Parent = pop

	-- Edge-to-edge storm warning: its own gui with no insets, so positions are camera viewport pixels.
	local edgeGui = screenGui("HudEdge", Enum.ScreenInsets.None, 9, parent)
	edgeGui.IgnoreGuiInset = true
	local warning = empty("StormWarning", edgeGui)
	warning.Size = UDim2.fromScale(1, 1)
	warning.Visible = false
	local edge = Instance.new("UIStroke")
	edge.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	edge.BorderStrokePosition = Enum.BorderStrokePosition.Inner -- the whole band on screen, not half off the edge
	edge.Color = Colors.Danger
	edge.Thickness = 10
	edge.Transparency = 0.35
	edge.Parent = warning
	local arrow = UiKit.number("Arrow", warning, 48)
	arrow.Text = ">"
	arrow.TextColor3 = Colors.Danger
	arrow.AnchorPoint = Vector2.new(0.5, 0.5)
	arrow.Size = UDim2.fromOffset(56, 56)

	return {
		gui = gui,
		edgeGui = edgeGui,
		root = root,
		scale = scale,
		pill = pill,
		round = round,
		clock = clock,
		storm = storm,
		winPips = winPips,
		vitals = vitals,
		hp = hp,
		hpFill = hpFill,
		ammo = ammo,
		fan = fan,
		fanCards = {},
		pop = pop,
		popScale = popScale,
		popToken = 0,
		warning = warning,
		warningArrow = arrow,
		options = options,
		popSpin = nil,
		popTween = nil,
	}
end

function Hud.applyScale(hud: Hud, safeArea: Vector2)
	local s = HudModel.scale(safeArea)
	hud.scale.Scale = s
	hud.root.Size = UDim2.fromScale(1 / s, 1 / s)
end

function Hud.setRound(hud: Hud, round: number)
	hud.round.Text = HudModel.roundText(round)
end

function Hud.setClock(hud: Hud, seconds: number)
	local text = HudModel.clock(seconds)
	if hud.clock.Text ~= text then
		hud.clock.Text = text
	end
end

-- Seconds until the storm shrinks; zero or less: it's shrinking; nil: no storm this phase.
function Hud.setStorm(hud: Hud, secondsUntil: number?)
	local label = hud.storm
	if secondsUntil == nil then
		label.Visible = false
		return
	end
	label.Visible = true
	if secondsUntil > 0 then
		label.Text = `STORM {HudModel.clock(secondsUntil)}`
		label.TextColor3 = Colors.Text
	else
		label.Text = "STORM!"
		label.TextColor3 = Colors.Danger
	end
end

function Hud.setWins(hud: Hud, wins: number)
	for i, won in HudModel.wins(wins) do
		hud.winPips[i].BackgroundColor3 = if won then Colors.Action else Colors.Panel
	end
end

function Hud.setHealth(hud: Hud, current: number, max: number)
	local share, low = HudModel.health(current, max)
	hud.hp.Text = HudModel.hpText(current)
	hud.hp.TextColor3 = if low then Colors.Danger else Colors.Text
	hud.hpFill.Size = UDim2.fromScale(share, 1)
	hud.hpFill.BackgroundColor3 = if low then Colors.Danger else Colors.Text
end

function Hud.setAmmo(hud: Hud, current: number?, max: number?)
	hud.ammo.Text = HudModel.ammoText(current, max)
	hud.ammo.TextColor3 = if current == 0 then Colors.Danger else Colors.Text
end

local function spin(hud: Hud, card: Frame)
	local rainbow = card:FindFirstChild("Rainbow")
	if hud.options.reducedMotion or not (rainbow and rainbow:IsA("UIGradient")) then
		return
	end
	local tween = TweenService:Create(rainbow, SPIN, { Rotation = rainbow.Rotation + 360 })
	tween:Play()
	hud.popSpin = tween
end

local function layoutFan(hud: Hud)
	local slots = HudModel.fan(#hud.fanCards)
	for i, card in hud.fanCards do
		card.Position = UDim2.fromOffset(slots[i].x, 0)
		card.Rotation = slots[i].rotation
		card.ZIndex = i
	end
end

-- A card the local player now owns joins the fan. Fan icons don't spin (cost); the pop does. The fan holds at
-- most the cards one match can deal; past that (a missed new-match signal) the oldest goes.
function Hud.addCard(hud: Hud, info: UiKit.CardInfo)
	while #hud.fanCards >= HudModel.FAN_MAX_CARDS do
		local oldest = table.remove(hud.fanCards, 1)
		if oldest then
			oldest:Destroy()
		end
	end
	local card = UiKit.card(`Card{#hud.fanCards + 1}`, hud.fan, info, { compact = true })
	card.Size = UDim2.fromOffset(Sizes.FanCard.X, Sizes.FanCard.Y)
	table.insert(hud.fanCards, card)
	layoutFan(hud)
end

function Hud.clearCards(hud: Hud)
	for _, card in hud.fanCards do
		card:Destroy()
	end
	table.clear(hud.fanCards)
end

local function stopPopMotion(hud: Hud)
	local spinning = hud.popSpin
	if spinning then
		spinning:Cancel()
		hud.popSpin = nil
	end
	local scaling = hud.popTween
	if scaling then
		scaling:Cancel()
		hud.popTween = nil
	end
end

function Hud.hidePop(hud: Hud)
	hud.popToken += 1
	hud.pop.Visible = false
	stopPopMotion(hud)
	for _, child in hud.pop:GetChildren() do
		if child:IsA("Frame") then
			child:Destroy()
		end
	end
end

-- One big card beside the crosshair for about a second. A new pop replaces the one showing. The hide is timed,
-- not tied to the shrink tween finishing, so it always happens.
function Hud.popCard(hud: Hud, info: UiKit.CardInfo)
	Hud.hidePop(hud)
	local token = hud.popToken
	local card = UiKit.card("Card", hud.pop, info, { memeMode = hud.options.memeMode })
	card.Size = UDim2.fromScale(1, 1)
	spin(hud, card)
	hud.pop.Visible = true
	if hud.options.reducedMotion then
		hud.popScale.Scale = 1
	else
		hud.popScale.Scale = 0.6
		local grow = TweenService:Create(hud.popScale, POP_IN, { Scale = 1 })
		hud.popTween = grow
		grow:Play()
	end
	task.delay(HudModel.POP_SECONDS, function()
		if hud.popToken ~= token or hud.pop.Parent == nil then
			return -- replaced or torn down
		end
		if hud.options.reducedMotion then
			Hud.hidePop(hud)
			return
		end
		local shrink = TweenService:Create(hud.popScale, POP_OUT, { Scale = 0 })
		hud.popTween = shrink
		shrink:Play()
		task.delay(Hud.POP_OUT_SECONDS, function()
			if hud.popToken == token then
				Hud.hidePop(hud)
			end
		end)
	end)
end

-- Reduced Motion changed (GuiService setting): stop the pop's spin and scaling now, and skip them from here on.
function Hud.setReducedMotion(hud: Hud, reduced: boolean)
	hud.options.reducedMotion = reduced
	if reduced then
		stopPopMotion(hud)
		hud.popScale.Scale = 1
	end
end

-- The off-screen storm warning. `at` is in viewport pixels, `angle` in degrees (0 = right).
function Hud.setStormWarning(hud: Hud, visible: boolean, at: Vector2?, angle: number?)
	hud.warning.Visible = visible
	-- No point: the safe zone is on screen, so the band stays and the arrow goes (it would point nowhere).
	hud.warningArrow.Visible = at ~= nil and angle ~= nil
	if visible and at and angle then
		hud.warningArrow.Position = UDim2.fromOffset(at.X, at.Y)
		hud.warningArrow.Rotation = angle
	end
end

function Hud.destroy(hud: Hud)
	Hud.hidePop(hud)
	hud.gui:Destroy()
	hud.edgeGui:Destroy()
end

return Hud
