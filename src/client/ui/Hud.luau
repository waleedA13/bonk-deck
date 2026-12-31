--!strict
-- The HUD shell (#7), built only from UiKit pieces and the style sheet. Phone first: everything sits in
-- CoreUISafeInsets, clear of the top bar, and out of the bottom corners where the touch thumbstick (left) and
-- jump and fire buttons (right) live. Nothing here takes a tap, so touches reach the controls and the camera.
--   top-centre    round timer sticker: ROUND x/7, the phase countdown, win stars, the storm tag, players left
--   top-left      fan of owned-card icons (style sheet: top-left on every device, clear of the move stick)
--   corner        HP number and bar bottom-left, no panel behind them; on touch top-left under the owned cards
--                 (the thumbstick is bottom-left). Ammo is #82's weapon strip, not this HUD.
--   beside centre card pop: one big card right of the crosshair for about a second (a Curse hit, #17)
--   screen edge   a soft red glow while you stand in the storm (own gui over the whole screen, notch included)
-- One UIScale fits the design sizes to the screen (HudModel.scale). Setters only write when given new values;
-- HudController decides when to call them. Spec: tests/unit/client/ui/Hud.spec.luau
-- On a phone the card pop goes top right instead, clear of the timer and the weapon strip (HudModel.popBox).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Fighters = require(script.Parent.Parent.Fighters)
local Cards = require(ReplicatedStorage.Shared.Cards)
local CardArt = require(script.Parent.CardIcons.CardArt)
local DraftModel = require(script.Parent.Draft.DraftModel)
local DraftScreen = require(script.Parent.Draft.DraftScreen)
local HudModel = require(script.Parent.HudModel)
local UiKit = require(script.Parent.UiKit)

local Hud = {}

export type Options = {
	memeMode: boolean, -- tier words on cards (#18's toggle; on by default)
	reducedMotion: boolean, -- no pop scaling or rainbow spin
	hands: boolean?, -- hands are on (#109): the fan is a straight row of the cards played this round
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
	hpFill: Frame, -- its width is the share of health left
	hpTrack: number, -- px, how long the bar's coloured part is
	health: number, -- the last health shown
	hpTag: Frame, -- the heart and the number, riding the end of the fill
	hpBurst: ImageLabel, -- the star that pops past the number on a hit
	hpJolt: UIScale,
	heartBeat: Tween?, -- runs while health is low
	hpChip: Frame, -- white damage chunk behind the fill: shows what a hit took, then catches up
	chipTween: Tween?,
	fan: Frame,
	fanCards: { Frame },
	safeArea: Vector2, -- the last one fitted to
	glass: number?, -- where a scope's glass starts (applyScale)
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
-- The bar's pictures, drawn by tools/art/hud/hit_art.py.
Hud.HP_HEART = "rbxassetid://89238625069368"
Hud.HP_BURST = "rbxassetid://82479458159057"
Hud.CHIP_SECONDS = 0.6 -- hold, then slide: the damage chunk's whole catch-up
local CHIP = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, Hud.CHIP_SECONDS - 0.35)
local CHIP_FOLLOW = TweenInfo.new(0.35, Enum.EasingStyle.Quad, Enum.EasingDirection.Out) -- a hit while it moves: no new hold
local BURST = TweenInfo.new(0.16, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
local JOLT = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
local BEAT = TweenInfo.new(0.4, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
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
-- hanging off its bottom edge, and under it one face per player in the round (greyed once knocked out). placePill puts
-- the pieces in their places.
-- Everything sits inside RoundPill, so CardIcons' fade (it looks the pill up by that name) covers all of it.
local function buildPill(root: Frame): (Frame, TextLabel, TextLabel, TextLabel, { TextLabel }, { ImageLabel })
	local pill = empty("RoundPill", root)
	pill.AnchorPoint = Vector2.new(0.5, 0)
	pill.Position = UDim2.new(0.5, 0, 0, Sizes.Margin)
	pill.Size = UDim2.fromOffset(Sizes.Pill.X, Sizes.Pill.Y)

	local face, sticker = UiKit.sticker("Timer", pill, Colors.Action, UDim.new(0, 12))
	sticker.AnchorPoint = Vector2.new(0.5, 0)
	sticker.Position = UDim2.new(0.5, 0, 0, 14)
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
	row.AnchorPoint = Vector2.new(0.5, 0.5)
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

local function placePill(hud: Hud, layout: HudModel.PillLayout)
	local function put(piece: GuiObject, at: Vector2)
		piece.Position = UDim2.new(0.5, at.X, 0, at.Y)
	end
	local timer = hud.pill:FindFirstChild("Timer") :: Frame
	timer.Size = UDim2.fromOffset(150, layout.timer.height)
	timer.Rotation = layout.timer.tilt
	hud.clock.Position = UDim2.fromOffset(0, layout.timer.digits)
	put(hud.storm, layout.storm)
	put(hud.pill:FindFirstChild("Wins") :: Frame, layout.wins)
	put(hud.pill:FindFirstChild("Players") :: Frame, layout.faces)
	for _, face in hud.faces do
		face.Size = UDim2.fromOffset(layout.face, layout.face)
	end
end

local function roundOff(parent: Instance)
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = parent
end

local function picture(name: string, image: string, parent: Instance): ImageLabel
	local label = Instance.new("ImageLabel")
	label.Name = name
	label.BackgroundTransparency = 1
	label.Image = image
	label.Active = false
	label.Interactable = false
	label.Parent = parent
	return label
end

-- The bar: RIVALS' long bar with the heart and number riding the end of the fill, in the die-cut sticker frame of our
-- phone buttons. The fill slides from green to red over ink, with a white damage chunk behind it.
local function buildVitals(root: Frame)
	local vitals = empty("Vitals", root)
	local function pill(name: string, inset: number, color: Color3): Frame
		local frame = empty(name, vitals)
		frame.Position = UDim2.fromOffset(inset, inset)
		frame.Size = UDim2.new(1, -HudModel.HP_SHADOW - 2 * inset, 1, -HudModel.HP_SHADOW - 2 * inset)
		frame.BackgroundTransparency = 0
		frame.BackgroundColor3 = color
		roundOff(frame)
		return frame
	end
	local shadow = pill("Shadow", 0, Colors.Ink)
	shadow.Position = UDim2.fromOffset(HudModel.HP_SHADOW, HudModel.HP_SHADOW)
	pill("Outline", 0, Colors.Ink).ZIndex = 2
	pill("Border", 2, Color3.new(1, 1, 1)).ZIndex = 3
	pill("Rim", 5, Colors.Ink).ZIndex = 4
	local track = pill("HpTrack", HudModel.HP_BORDER, Colors.Ink)
	track.ZIndex = 5

	-- A window onto a pill as long as the track: narrowing it cuts the pill, so its round end never pokes out.
	local function part(name: string, zIndex: number): (Frame, Frame)
		local window = empty(name, track)
		window.ClipsDescendants = true
		window.Size = UDim2.fromScale(1, 1)
		window.ZIndex = zIndex
		local face = empty("Face", window)
		face.BackgroundTransparency = 0
		face.BackgroundColor3 = Color3.new(1, 1, 1)
		roundOff(face)
		return window, face
	end
	local chip = part("HpChip", 1)
	local fill, face = part("HpFill", 2)
	local cel = Instance.new("UIGradient") -- colours the fill (Hud.setHealth)
	cel.Rotation = 90
	cel.Parent = face

	local burst = picture("Burst", Hud.HP_BURST, track)
	burst.AnchorPoint = Vector2.new(0.5, 0.5)
	burst.ImageColor3 = Colors.Action
	burst.Rotation = -8
	burst.ZIndex = 3
	burst.Visible = false

	local tag = empty("HpTag", track)
	tag.AnchorPoint = Vector2.new(1, 0.5)
	tag.Size = UDim2.new(0, 110, 1, 0)
	tag.ZIndex = 4
	local jolt = Instance.new("UIScale")
	jolt.Parent = tag
	local row = Instance.new("UIListLayout")
	row.FillDirection = Enum.FillDirection.Horizontal
	row.HorizontalAlignment = Enum.HorizontalAlignment.Right
	row.VerticalAlignment = Enum.VerticalAlignment.Center
	row.Padding = UDim.new(0, 2)
	row.SortOrder = Enum.SortOrder.LayoutOrder
	row.Parent = tag
	local heart = picture("Heart", Hud.HP_HEART, tag)
	heart.Size = UDim2.fromOffset(25, 25)
	heart.LayoutOrder = 1
	local beat = Instance.new("UIScale")
	beat.Parent = heart
	local hp = UiKit.number("Hp", tag, Text.Hp)
	hp.AutomaticSize = Enum.AutomaticSize.X
	hp.Size = UDim2.fromScale(0, 1)
	hp.TextXAlignment = Enum.TextXAlignment.Left
	hp.LayoutOrder = 2
	local twoDigits = Instance.new("UISizeConstraint") -- so the heart doesn't jump when 10 becomes 9
	twoDigits.MinSize = Vector2.new(36, 0)
	twoDigits.Parent = hp

	return { vitals = vitals, fill = fill, chip = chip, burst = burst, jolt = jolt, tag = tag, hp = hp }
end

local function placeTag(hud: Hud)
	hud.hpTag.Position = UDim2.new(0, HudModel.hpRight(hud.hpFill.Size.X.Scale, hud.hpTrack), 0.5, 0)
end

local function fitBar(hud: Hud, width: number)
	local track = HudModel.trackSize(width)
	hud.hpTrack = track.X
	hud.vitals.Size = UDim2.fromOffset(width, Sizes.Vitals.Y)
	for _, window in { hud.hpFill, hud.hpChip } do
		(window:FindFirstChild("Face") :: Frame).Size = UDim2.fromOffset(track.X, track.Y)
	end
	placeTag(hud)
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
	local bar = buildVitals(root)

	local fan = empty("OwnedCards", root)
	fan.AnchorPoint = Vector2.new(0, 0)
	fan.Position = UDim2.fromOffset(Sizes.Margin, Sizes.Margin)
	fan.Size = UDim2.fromOffset(Sizes.Fan.X, Sizes.Fan.Y)

	local pop = empty("CardPop", root)
	pop.AnchorPoint = Vector2.new(0, 0.5)
	pop.Position = UDim2.fromScale(0.5 + Sizes.PopSide, 0.5)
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
		vitals = bar.vitals,
		hp = bar.hp,
		hpFill = bar.fill,
		hpTrack = 0,
		health = 0,
		hpTag = bar.tag,
		hpBurst = bar.burst,
		hpJolt = bar.jolt,
		heartBeat = nil,
		hpChip = bar.chip,
		fan = fan,
		fanCards = {},
		safeArea = Vector2.new(1280, HudModel.DESIGN_SHORT_SIDE),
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
	placePill(hud, HudModel.pillLayout(math.huge, 1))
	fitBar(hud, Sizes.Vitals.X)
	Hud.setHealth(hud, 100, 100)
	return hud
end

-- On touch HP moves top-left under the owned cards, out of the thumbstick's way; otherwise it sits bottom-left.
function Hud.setTouch(hud: Hud, touch: boolean)
	local m = Sizes.Margin
	if hud.options.hands then -- health on top, the played cards right under it, then the hand
		hud.fan.Position = UDim2.fromOffset(m, if touch then m + Sizes.Vitals.Y + HudModel.PLAYED_GAP else m)
	end
	if touch and hud.options.hands then
		hud.vitals.AnchorPoint = Vector2.zero
		hud.vitals.Position = UDim2.fromOffset(m, m)
	elseif touch then
		hud.vitals.AnchorPoint = Vector2.new(0, 0)
		hud.vitals.Position = UDim2.fromOffset(m, m + Sizes.Fan.Y + m)
	else
		hud.vitals.AnchorPoint = Vector2.new(0, 1)
		hud.vitals.Position = UDim2.new(0, m, 1, -m)
	end
end

-- The owned cards: a tilted fan, or with hands on the straight row of played ones, which follows the screen. Both end
-- before a scope's glass on every phone and tablet (HudModel.beside).
local function layoutFan(hud: Hud)
	local beside = if hud.glass then HudModel.beside(hud.safeArea, hud.glass) else nil
	if hud.options.hands then
		local size, step = HudModel.playedRow(hud.safeArea)
		if beside and #hud.fanCards > 1 then
			step = math.min(step, (beside - size.X) / (#hud.fanCards - 1))
		end
		hud.fan.Size = UDim2.fromOffset(math.ceil(size.X + step * (HudModel.PLAYED_MAX - 1)), size.Y)
		for i, card in hud.fanCards do
			card.Size = UDim2.fromOffset(size.X, size.Y)
			card.Position = UDim2.fromOffset(math.round((i - 1) * step), 0)
			card.ZIndex = i
		end
		return
	end
	local slots = HudModel.fan(#hud.fanCards, beside)
	for i, card in hud.fanCards do
		card.Position = UDim2.fromOffset(slots[i].x, 0)
		card.Rotation = slots[i].rotation
		card.ZIndex = i
	end
end

-- `middle`: where the crosshair is, in px from the safe area's top. Left out: far below the round timer.
-- `glass`: where a scope's glass starts, in px from the left, while you look through one on touch (ScopedHud).
function Hud.applyScale(hud: Hud, safeArea: Vector2, middle: number?, glass: number?)
	local s = HudModel.scale(safeArea)
	placePill(hud, HudModel.pillLayout(middle or math.huge, s))
	hud.scale.Scale = s
	hud.root.Size = UDim2.fromScale(1 / s, 1 / s)
	local box = HudModel.popBox(safeArea)
	hud.pop.Position = UDim2.fromOffset(math.round(box.Min.X / s), math.round((box.Min.Y + box.Max.Y) / 2 / s))
	hud.pop.Size = UDim2.fromOffset(math.round(box.Width / s), math.round(box.Height / s))
	fitBar(hud, HudModel.vitalsWidth(safeArea, hud.options.hands, glass))
	hud.pill.Visible = glass == nil
	hud.safeArea, hud.glass = safeArea, glass
	layoutFan(hud)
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

-- A low heart beats (#7). The tween is dropped, not paused, so the heart is always back at rest size.
local function setBeating(hud: Hud, on: boolean)
	local scale = (hud.hpTag:FindFirstChild("Heart") :: Instance):FindFirstChildOfClass("UIScale") :: UIScale
	if on and not hud.heartBeat then
		local tween = TweenService:Create(scale, BEAT, { Scale = 1.18 })
		hud.heartBeat = tween
		tween:Play()
	elseif not on and hud.heartBeat then
		hud.heartBeat:Cancel()
		hud.heartBeat = nil
		scale.Scale = 1
	end
end

-- The moment of a hit: the number pops, and a star breaks out past it and the fill, if the lost part is wide enough.
local BURST_SIZE = 26 -- px
local function burst(hud: Hud, share: number, lost: number)
	hud.hpJolt.Scale = 1.18
	TweenService:Create(hud.hpJolt, JOLT, { Scale = 1 }):Play()
	if lost * hud.hpTrack < BURST_SIZE then
		return
	end
	local star = hud.hpBurst
	local past = math.max(share * hud.hpTrack, HudModel.hpRight(share, hud.hpTrack))
	star.Position = UDim2.new(0, past + BURST_SIZE / 2 + 2, 0.5, 0)
	star.Size = UDim2.fromOffset(BURST_SIZE, BURST_SIZE)
	star.ImageTransparency = 0
	star.Visible = true
	local shrink = TweenService:Create(star, BURST, { Size = UDim2.fromOffset(18, 18), ImageTransparency = 1 })
	shrink.Completed:Once(function(state)
		if state == Enum.PlaybackState.Completed then -- not when a newer burst took over
			star.Visible = false
		end
	end)
	shrink:Play()
end

function Hud.setHealth(hud: Hud, current: number, max: number)
	local share, low = HudModel.health(current, max)
	local hit = current < hud.health -- a raised max HP shrinks the share too, but nothing hurt
	hud.health = current
	hud.hp.Text = HudModel.hpText(current)
	hud.hpFill.Size = UDim2.fromScale(share, 1)
	hud.hpFill.Visible = share > 0
	placeTag(hud);
	(hud.hpTag:FindFirstChild("Heart") :: ImageLabel).Visible = share > 0
	local color = HudModel.healthColor(share)
	local face = hud.hpFill:FindFirstChild("Face") :: Frame
	local shine = color:Lerp(Color3.new(1, 1, 1), 0.35);
	(face:FindFirstChildOfClass("UIGradient") :: UIGradient).Color = ColorSequence.new({ -- one hard band, no blend
		ColorSequenceKeypoint.new(0, shine),
		ColorSequenceKeypoint.new(0.3, shine),
		ColorSequenceKeypoint.new(0.31, color),
		ColorSequenceKeypoint.new(1, color),
	})
	setBeating(hud, low and share > 0 and not hud.options.reducedMotion)
	local state = hud.chipTween and hud.chipTween.PlaybackState
	local moving = state == Enum.PlaybackState.Playing or state == Enum.PlaybackState.Delayed
	if hud.chipTween then
		hud.chipTween:Cancel()
		hud.chipTween = nil
	end
	-- A heal or Reduced Motion snaps the chunk; a hit leaves it showing the loss, then it slides down. Under steady
	-- fire each hit retargets the moving chunk with no new hold, so it never freezes until the shooting stops.
	local lost = hud.hpChip.Size.X.Scale - share
	if hud.options.reducedMotion or lost <= 0 then
		hud.hpChip.Size = UDim2.fromScale(share, 1)
	else
		local tween =
			TweenService:Create(hud.hpChip, if moving then CHIP_FOLLOW else CHIP, { Size = UDim2.fromScale(share, 1) })
		hud.chipTween = tween
		tween:Play()
		if hit and not moving then
			burst(hud, share, lost) -- once per burst of fire, so it never flashes more than 3 times a second
		end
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

local function drawArt(card: Frame, cardId: string?)
	local art = card:FindFirstChild("ArtWindow")
	if cardId and art and art:IsA("GuiObject") then
		CardArt.apply(art, cardId)
	end
end

-- A card the local player now owns joins the fan. Fan icons don't spin (cost); the pop does. The fan holds at
-- most the cards one match can deal; past that (a missed new-match signal) the oldest goes.
function Hud.addCard(hud: Hud, info: UiKit.CardInfo, cardId: string?)
	local most = if hud.options.hands then HudModel.PLAYED_MAX else HudModel.FAN_MAX_CARDS
	while #hud.fanCards >= most do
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
	local own = if cardId then Cards.get(cardId) else nil
	if cardId and own and own.type == "Curse" then -- the green card it was thrown as
		DraftScreen.card(hud.pop, cardId, DraftModel.cardInfo(cardId, {}), true)
	else
		local card = UiKit.card("Card", hud.pop, info, { memeMode = hud.options.memeMode })
		card.Size = UDim2.fromScale(1, 1)
		drawArt(card, cardId)
		spin(hud, card)
	end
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
		setBeating(hud, false)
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
	setBeating(hud, false)
	hud.gui:Destroy()
	hud.edgeGui:Destroy()
end

return Hud
