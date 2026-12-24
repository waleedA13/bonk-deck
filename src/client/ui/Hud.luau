--!strict
-- The HUD shell (#7), built only from UiKit pieces and the style sheet. Phone first: everything sits in
-- CoreUISafeInsets, clear of the top bar, and out of the bottom corners where the touch thumbstick (left) and
-- jump and fire buttons (right) live. Nothing here takes a tap, so touches reach the controls and the camera.
--   top-centre    round timer sticker: ROUND x/7, the phase countdown, win stars, the storm tag, players left
--   top-left      fan of owned-card icons (style sheet: top-left on every device, clear of the move stick)
--   corner        HP number and bar bottom-left, no panel behind them; on touch top-left under the owned cards
--                 (the thumbstick is bottom-left). Ammo is #82's weapon strip, not this HUD.
--   beside centre card pop: one big card right of the crosshair for about a second (draft pick, Curse hit)
--   screen edge   a soft red glow while you stand in the storm (own gui over the whole screen, notch included)
-- One UIScale fits the design sizes to the screen (HudModel.scale). Setters only write when given new values;
-- HudController decides when to call them. Spec: tests/unit/client/ui/Hud.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Fighters = require(script.Parent.Parent.Fighters)
local CardArt = require(script.Parent.CardIcons.CardArt)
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
	roundNumber: number, -- the last round set, shown again once the wait for players ends
	waiting: boolean,
	clock: TextLabel,
	storm: TextLabel,
	winPips: { TextLabel },
	faces: { ImageLabel }, -- the players-left row under the timer
	vitals: Frame,
	hp: TextLabel,
	hpFill: Frame,
	hpChip: Frame, -- white damage chunk behind the fill: shows what a hit took, then catches up
	chipTween: Tween?,
	fan: Frame,
	fanCards: { Frame },
	pop: Frame,
	popScale: UIScale,
	popToken: number,
	warning: Frame, -- the storm glow: one Frame per side of the screen
	inStorm: boolean, -- whether the glow is on or fading in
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
-- HP green: the one HUD colour outside the style sheet's reserved set, asked for so health reads at a glance. Kept
-- clear of Curse green (#8BE33B), which stays the Curse signal.
Hud.HEALTH_COLOR = Color3.fromHex("#3DDC68")
Hud.CHIP_SECONDS = 0.6 -- hold, then slide: the damage chunk's whole catch-up
local CHIP = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, Hud.CHIP_SECONDS - 0.35)
local CHIP_FOLLOW = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out) -- a hit while it moves: no new hold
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

-- The storm glow: a true red, because the storm wall's red-orange (Danger) looks orange over the pale floors. 45% red at
-- the glass and about 70% in the corners, where two sides meet, so a fighter at the edge still shows. Steady: a glow
-- that blinks would read as a hit.
Hud.STORM_RED = Color3.fromHex("#FF2A1F")
Hud.GLOW_SECONDS = 0.35
local GLOW_FADE = TweenInfo.new(Hud.GLOW_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local GLOW_DEPTH = 0.26 -- of the screen's height; the sides reach as far on a 16:9 screen
local GLOW_SOFTNESS = NumberSequence.new({
	NumberSequenceKeypoint.new(0, 0.55), -- at the glass
	NumberSequenceKeypoint.new(0.35, 0.81),
	NumberSequenceKeypoint.new(0.7, 0.955),
	NumberSequenceKeypoint.new(1, 1),
})

-- One side of the storm glow, clear until Hud.setStormWarning fades it in. `rotation` turns the gradient so it starts
-- at the glass.
local function glowSide(name: string, parent: Instance, position: UDim2, size: UDim2, rotation: number)
	local side = empty(name, parent)
	side.BackgroundColor3 = Hud.STORM_RED
	side.BorderSizePixel = 0
	side.Position = position
	side.Size = size
	local fade = Instance.new("UIGradient")
	fade.Transparency = GLOW_SOFTNESS
	fade.Rotation = rotation
	fade.Parent = side
end

-- The round timer, comic sticker style (vault Design/Bonk Deck Spectate and Knockout Confetti (I-19).md): the
-- countdown on a tilted HUD-yellow sticker, a berry ROUND x/7 ribbon on its corner, win stars and the storm tag
-- hanging off its bottom edge, and under it one face per player in the round (greyed once knocked out).
-- Everything sits inside RoundPill, so CardIcons' fade (it looks the pill up by that name) covers all of it.
local function buildPill(root: Frame): (Frame, TextLabel, TextLabel, TextLabel, { TextLabel }, { ImageLabel })
	local pill = empty("RoundPill", root)
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, Sizes.Margin)
	pill.Size = UDim2.fromOffset(Sizes.Pill.X, Sizes.Pill.Y)

	local face, sticker = UiKit.sticker("Timer", pill, Colors.Action, UDim.new(0, 12))
	sticker.AnchorPoint = Vector2.new(0.5, 0)
	sticker.Position = UDim2.new(0.5, 0, 0, 14)
	sticker.Size = UDim2.fromOffset(150, 58)
	sticker.Rotation = -3
	local clock = UiKit.number("Clock", face, Text.Clock)
	clock.TextColor3 = Colors.Ink -- ink on HUD yellow, like a printed sticker
	local clockStroke = clock:FindFirstChildOfClass("UIStroke")
	if clockStroke then
		clockStroke.Enabled = false -- an ink outline on ink digits fills in the 0s
	end
	clock.Size = UDim2.fromScale(1, 1) -- fixed box: "0:00" to "9:59" never moves anything
	clock.Text = "0:00"

	local ribbonFace, ribbon = UiKit.sticker("RoundTag", pill, UiStyle.World.BerryMilk, UDim.new(0, 8))
	ribbon.AnchorPoint = Vector2.new(0.5, 0.5)
	ribbon.Position = UDim2.new(0.5, -52, 0, 8)
	ribbon.Size = UDim2.fromOffset(112, 26)
	ribbon.Rotation = 5
	local round = UiKit.number("Round", ribbonFace, Text.Round)
	round.Size = UDim2.fromScale(1, 1)
	round.Text = HudModel.roundText(1)

	-- Round-win stars: grey until won, then HUD yellow (rewards colour). Shape, not colour alone, says "win".
	local pipRow = empty("Wins", pill)
	pipRow.AnchorPoint = Vector2.new(0, 0.5)
	pipRow.Position = UDim2.new(0.5, -78, 0, 76)
	pipRow.Size = UDim2.fromOffset(80, Text.Star + 4)
	local list = Instance.new("UIListLayout")
	list.FillDirection = Enum.FillDirection.Horizontal
	list.VerticalAlignment = Enum.VerticalAlignment.Center
	list.Padding = UDim.new(0, 0)
	list.SortOrder = Enum.SortOrder.LayoutOrder
	list.Parent = pipRow
	local pips: { TextLabel } = {}
	for i, _ in HudModel.wins(0) do
		local star = UiKit.number(`Win{i}`, pipRow, Text.Star)
		star.LayoutOrder = i
		star.Size = UDim2.fromOffset(Text.Star + 2, Text.Star + 2)
		star.Text = "\u{2605}"
		star.TextColor3 = Colors.PanelLight
		table.insert(pips, star)
	end

	-- A word plus a countdown, scaled (down to the phone minimum) so a translation about a third longer still fits
	-- (persona Lucas). Its own ink background is the tag, so hiding the label hides the tag.
	local storm = UiKit.label("Storm", pill, Text.Storm)
	storm.AnchorPoint = Vector2.new(0.5, 0.5)
	storm.Position = UDim2.new(0.5, 64, 0, 76)
	storm.Size = UDim2.fromOffset(112, 24)
	storm.Rotation = -4
	storm.BackgroundTransparency = 0
	storm.BackgroundColor3 = Colors.Ink
	local stormCorner = Instance.new("UICorner")
	stormCorner.CornerRadius = UDim.new(0, 6)
	stormCorner.Parent = storm
	local stormPad = Instance.new("UIPadding")
	stormPad.PaddingLeft = UDim.new(0, 6)
	stormPad.PaddingRight = UDim.new(0, 6)
	stormPad.Parent = storm
	storm.Visible = false

	-- Players still in the round (arena shooters' face row): one headshot each, greyed and slashed once out.
	local row = empty("Players", pill)
	row.AnchorPoint = Vector2.new(0.5, 1)
	row.Position = UDim2.fromScale(0.5, 1)
	row.Size = UDim2.new(1, 0, 0, Sizes.Face + 4)
	local rowList = Instance.new("UIListLayout")
	rowList.FillDirection = Enum.FillDirection.Horizontal
	rowList.HorizontalAlignment = Enum.HorizontalAlignment.Center
	rowList.VerticalAlignment = Enum.VerticalAlignment.Center
	rowList.Padding = UDim.new(0, 5)
	rowList.SortOrder = Enum.SortOrder.LayoutOrder
	rowList.Parent = row
	local faces: { ImageLabel } = {}
	for i = 1, Config.Match.MaxPlayers do
		local headshot = Instance.new("ImageLabel")
		headshot.Name = `Face{i}`
		headshot.LayoutOrder = i
		headshot.Size = UDim2.fromOffset(Sizes.Face, Sizes.Face)
		headshot.BackgroundColor3 = UiStyle.World.SkyTable
		headshot.Active = false
		headshot.Interactable = false
		headshot.Visible = false
		local corner = Instance.new("UICorner")
		corner.CornerRadius = UDim.new(0.5, 0)
		corner.Parent = headshot
		local ring = Instance.new("UIStroke")
		ring.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
		ring.Color = Colors.Ink
		ring.Thickness = 2
		ring.Parent = headshot
		local slash = empty("Slash", headshot)
		slash.BackgroundTransparency = 0
		slash.BackgroundColor3 = Colors.Danger -- knocked out (reserved colour)
		slash.AnchorPoint = Vector2.new(0.5, 0.5)
		slash.Position = UDim2.fromScale(0.5, 0.5)
		slash.Size = UDim2.new(1, 6, 0, 4)
		slash.Rotation = -40
		slash.Visible = false
		headshot.Parent = row
		table.insert(faces, headshot)
	end
	return pill, round, clock, storm, pips, faces
end

local HP_OUTLINE = 4 -- px, the card frame's ink weight

local function buildVitals(root: Frame): (Frame, TextLabel, Frame, Frame)
	local vitals = empty("Vitals", root)
	vitals.Size = UDim2.fromOffset(Sizes.Vitals.X, Sizes.Vitals.Y)

	-- The bar: a green fill on a solid ink track in a thick ink outline, danger red-orange when low, with a white
	-- damage chunk behind the fill, a top-lit shine on it and the HP number on top.
	local track = empty("HpTrack", vitals)
	track.AnchorPoint = Vector2.new(0.5, 0.5)
	track.Position = UDim2.fromScale(0.5, 0.5)
	track.Size = UDim2.new(1, -2 * HP_OUTLINE, 1, -2 * HP_OUTLINE)
	track.BackgroundColor3 = Colors.Ink
	track.BackgroundTransparency = 0
	local trackCorner = Instance.new("UICorner")
	trackCorner.CornerRadius = UDim.new(0.5, 0)
	trackCorner.Parent = track
	local outline = Instance.new("UIStroke")
	outline.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	outline.Color = Colors.Ink
	outline.Thickness = HP_OUTLINE
	outline.Parent = track
	local chip = empty("HpChip", track)
	chip.BackgroundTransparency = 0.1
	chip.BackgroundColor3 = Colors.Text
	chip.Size = UDim2.fromScale(1, 1)
	local fill = empty("HpFill", track)
	fill.BackgroundTransparency = 0
	fill.BackgroundColor3 = Hud.HEALTH_COLOR
	fill.Size = UDim2.fromScale(1, 1)
	fill.ZIndex = 2
	for _, bar in { chip, fill } do
		local barCorner = Instance.new("UICorner")
		barCorner.CornerRadius = UDim.new(0.5, 0)
		barCorner.Parent = bar
	end
	local shine = Instance.new("UIGradient") -- lighter top, darker bottom: the toy-plastic look of the menu icons
	shine.Rotation = 90
	shine.Color = ColorSequence.new(Color3.new(1, 1, 1), Color3.fromRGB(170, 170, 170))
	shine.Parent = fill

	local hp = UiKit.number("Hp", track, Text.Hp)
	hp.Size = UDim2.fromScale(1, 1)
	hp.ZIndex = 3 -- over the fill
	hp.Text = "100"

	return vitals, hp, fill, chip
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

	local pill, round, clock, storm, winPips, faces = buildPill(root)
	local vitals, hp, hpFill, hpChip = buildVitals(root)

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

	-- The storm glow, in its own gui with no insets, so it reaches the glass past a phone's notch. Under everything
	-- else you see in a fight (the kill feed is 4), so the red never tints a line you need to read.
	local edgeGui = screenGui("HudEdge", Enum.ScreenInsets.None, 2, parent)
	edgeGui.IgnoreGuiInset = true
	local warning = empty("StormWarning", edgeGui)
	warning.Size = UDim2.fromScale(1, 1)
	glowSide("Top", warning, UDim2.new(), UDim2.fromScale(1, GLOW_DEPTH), 90)
	glowSide("Bottom", warning, UDim2.fromScale(0, 1 - GLOW_DEPTH), UDim2.fromScale(1, GLOW_DEPTH), -90)
	local across = GLOW_DEPTH * 9 / 16
	glowSide("Left", warning, UDim2.new(), UDim2.fromScale(across, 1), 0)
	glowSide("Right", warning, UDim2.fromScale(1 - across, 0), UDim2.fromScale(across, 1), 180)

	local hud: Hud = {
		gui = gui,
		edgeGui = edgeGui,
		root = root,
		scale = scale,
		pill = pill,
		round = round,
		roundNumber = 1,
		waiting = false,
		clock = clock,
		storm = storm,
		winPips = winPips,
		faces = faces,
		vitals = vitals,
		hp = hp,
		hpFill = hpFill,
		hpChip = hpChip,
		fan = fan,
		fanCards = {},
		pop = pop,
		popScale = popScale,
		popToken = 0,
		warning = warning,
		inStorm = false,
		options = options,
		popSpin = nil,
		popTween = nil,
		chipTween = nil,
	}
	Hud.setTouch(hud, false)
	return hud
end

-- On touch HP moves top-left under the owned cards, out of the thumbstick's way; otherwise it sits bottom-left.
function Hud.setTouch(hud: Hud, touch: boolean)
	local m = Sizes.Margin
	if touch then
		hud.vitals.AnchorPoint = Vector2.new(0, 0)
		hud.vitals.Position = UDim2.fromOffset(m, m + Sizes.Fan.Y + m)
	else
		hud.vitals.AnchorPoint = Vector2.new(0, 1)
		hud.vitals.Position = UDim2.new(0, m, 1, -m)
	end
end

function Hud.applyScale(hud: Hud, safeArea: Vector2)
	local s = HudModel.scale(safeArea)
	hud.scale.Scale = s
	hud.root.Size = UDim2.fromScale(1 / s, 1 / s)
end

function Hud.setRound(hud: Hud, round: number)
	hud.roundNumber = round
	if not hud.waiting then
		hud.round.Text = HudModel.roundText(round)
	end
end

-- While the server waits for enough players (no countdown yet), the sticker says WAITING with the player count
-- (HudModel.waitingText) instead of a 0:00 that looks frozen. nil: back to the round and the countdown.
function Hud.setWaiting(hud: Hud, players: string?)
	hud.waiting = players ~= nil
	if players then
		hud.round.Text = "WAITING"
		hud.clock.Text = players
	else
		hud.round.Text = HudModel.roundText(hud.roundNumber)
	end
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
		hud.winPips[i].TextColor3 = if won then Colors.Action else Colors.PanelLight
	end
end

local OUT_TINT = Color3.fromRGB(110, 110, 120)

-- The players-left row: one face per entry (HudModel.roster), hidden slots after. Greyed by colour, not
-- transparency, because CardIcons fades the whole pill by transparency and restores what it saw.
function Hud.setRoster(hud: Hud, entries: { HudModel.RosterEntry })
	for i, face in hud.faces do
		local entry = entries[i]
		face.Visible = entry ~= nil
		if entry then
			Fighters.headshot(face, entry.id, 48)
			face.ImageColor3 = if entry.out then OUT_TINT else Color3.new(1, 1, 1)
			local slash = face:FindFirstChild("Slash") :: GuiObject
			slash.Visible = entry.out
		end
	end
end

function Hud.setHealth(hud: Hud, current: number, max: number)
	local share, low = HudModel.health(current, max)
	hud.hp.Text = HudModel.hpText(current)
	hud.hpFill.Size = UDim2.fromScale(share, 1)
	hud.hpFill.BackgroundColor3 = if low then Colors.Danger else Hud.HEALTH_COLOR
	local state = hud.chipTween and hud.chipTween.PlaybackState
	local moving = state == Enum.PlaybackState.Playing or state == Enum.PlaybackState.Delayed
	if hud.chipTween then
		hud.chipTween:Cancel()
		hud.chipTween = nil
	end
	-- A heal or Reduced Motion snaps the chunk; a hit leaves it showing the loss, then it slides down. Under steady
	-- fire each hit retargets the moving chunk with no new hold, so it never freezes until the shooting stops.
	if hud.options.reducedMotion or share >= hud.hpChip.Size.X.Scale then
		hud.hpChip.Size = UDim2.fromScale(share, 1)
	else
		local tween =
			TweenService:Create(hud.hpChip, if moving then CHIP_FOLLOW else CHIP, { Size = UDim2.fromScale(share, 1) })
		hud.chipTween = tween
		tween:Play()
	end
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

local function drawArt(card: Frame, cardId: string?)
	local art = card:FindFirstChild("ArtWindow")
	if cardId and art and art:IsA("GuiObject") then
		CardArt.apply(art, cardId)
	end
end

-- A card the local player now owns joins the fan. Fan icons don't spin (cost); the pop does. The fan holds at
-- most the cards one match can deal; past that (a missed new-match signal) the oldest goes.
function Hud.addCard(hud: Hud, info: UiKit.CardInfo, cardId: string?)
	while #hud.fanCards >= HudModel.FAN_MAX_CARDS do
		local oldest = table.remove(hud.fanCards, 1)
		if oldest then
			oldest:Destroy()
		end
	end
	local card = UiKit.card(`Card{#hud.fanCards + 1}`, hud.fan, info, { compact = true })
	card.Size = UDim2.fromOffset(Sizes.FanCard.X, Sizes.FanCard.Y)
	drawArt(card, cardId)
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
function Hud.popCard(hud: Hud, info: UiKit.CardInfo, cardId: string?)
	Hud.hidePop(hud)
	local token = hud.popToken
	local card = UiKit.card("Card", hud.pop, info, { memeMode = hud.options.memeMode })
	card.Size = UDim2.fromScale(1, 1)
	drawArt(card, cardId)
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
		if hud.chipTween then
			hud.chipTween:Cancel()
			hud.chipTween = nil
			hud.hpChip.Size = hud.hpFill.Size
		end
	end
end

-- You stand in the storm, or no longer do: the red glow fades in or out. Safe to call every frame.
function Hud.setStormWarning(hud: Hud, inStorm: boolean)
	if inStorm == hud.inStorm then
		return
	end
	hud.inStorm = inStorm
	for _, side in hud.warning:GetChildren() do
		TweenService:Create(side, GLOW_FADE, { BackgroundTransparency = if inStorm then 0 else 1 }):Play()
	end
end

function Hud.destroy(hud: Hud)
	Hud.hidePop(hud)
	hud.gui:Destroy()
	hud.edgeGui:Destroy()
end

return Hud
