--!strict
-- Mewing Streak's glow (#15). A purple glow under the feet that adds a ring every 2 steps (6 steps to the max), and a
-- small HUD pill for the player with the card: an icon with a ring that fills over the 3 s to the next step, and the
-- exact bonus beside it, so the stack reads with the sound off and without the card's name.
-- Each step up plays a gain: a thin wave runs out along the ground, a few tapered streaks sweep up round the body and
-- diamond sparkles rise. It grows with the stack (tiers: steps 1-2, 3-4, 5, and the max as its own milestone). A hit
-- that resets it pulls the glow inward and breaks it into a few fragments.
-- Display only: call StreakGlowFx.set(character, bonus, maxBonus, chipParent?, since?) whenever the server's streak
-- bonus or start changes (CardBuild.streakMultiplier - 1, the card's maxBonus, and the server time of the last hit taken,
-- which a hit moves even when the bonus stays 0). Pass chipParent (the PlayerGui) for your own character only.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Cards = require(ReplicatedStorage.Shared.Cards)
local BuffRow = require(script.Parent.BuffRow)

local StreakGlowFx = {}

-- Everything to tune is here.
local CONFIG = {
	colours = {
		primary = Color3.fromRGB(168, 85, 247), -- #A855F7
		violet = Color3.fromRGB(139, 92, 246), -- #8B5CF6
		lavender = Color3.fromRGB(192, 132, 252), -- #C084FC
		highlight = Color3.fromRGB(233, 213, 255), -- #E9D5FF
	},
	-- Per tier (steps 1-2, 3-4, 5, max): how much a gain shows.
	waves = { 1, 1, 2, 3 }, -- ground rings that run out
	wisps = { 2, 3, 4, 6 }, -- streaks that sweep up round the body; phones get 60%
	sparkles = { 3, 5, 7, 12 },
	waveSeconds = 0.4,
	waveReach = 0.9, -- studs past the ring: a gain stays about a body width wide, off the next player
	ringRadius = 1.9, -- the one ground ring; the stack shows in its thickness and glow, not in more rings
	wispSeconds = 0.5,
	wispHeight = 5.6, -- studs from the feet to where a streak ends
	wispRadius = 2.3, -- starts wide of the body and closes in, so the streaks wrap round it, not through it
	wispTurns = 0.8, -- times round the body on the way up
	lossSeconds = 0.22,
	stepSeconds = 3, -- the card's everySeconds: how long the HUD ring takes to fill
	timeScale = 1, -- 10 plays everything in slow motion, for tuning
	icon = "", -- the chip's picture; empty = the card's own `image` (#10), and a drawn disc until it has one
}
StreakGlowFx.CONFIG = CONFIG
local COLOURS = CONFIG.colours

-- Style sheet ink, panel and HUD yellow (vault "Bonk Deck Art Direction", Chosen); yellow only on the number.
local INK = Color3.fromRGB(26, 26, 46)
local PANEL = Color3.fromRGB(25, 25, 40)
local PURPLE = COLOURS.primary
local LILAC = COLOURS.lavender
local TRACK = Color3.fromRGB(90, 90, 120)
local WHITE = Color3.fromRGB(255, 255, 255)
local HUD_YELLOW = Color3.fromRGB(255, 220, 90)

-- White sprite from the LihFolk Asset Pack (licensed), uploaded 2026-12-13; tinted here.
local GLINT = "rbxassetid://131000957970527" -- glint_star4

local STEPS = 6
local TAG_DISTANCE = 160
local CHIP_WIDTH, CHIP_HEIGHT = 84, 30
local SPARKLE_RATE = 6

type Ring = { ink: CylinderHandleAdornment, glow: CylinderHandleAdornment, radius: number }
type Chip = {
	gui: ScreenGui,
	pop: UIScale,
	label: TextLabel,
	frame: Frame,
	icon: Frame,
	sweep: NumberValue, -- 0 to 1: how far the ring round the icon has filled toward the next step
	ring: { UIStroke },
	track: UIStroke, -- the dim full circle under the ring
	shown: NumberValue,
	exact: string, -- the label once the number has stopped counting
	steps: number,
}
-- One streak of energy sweeping up round the body: two attachments carrying a tapered Trail.
type Wisp = {
	low: Attachment,
	high: Attachment,
	trail: Trail,
	started: number,
	phase: number,
	turns: number,
	radius: number,
	width: number,
	feetY: number,
}
type State = {
	folder: Folder,
	disc: CylinderHandleAdornment,
	root: BasePart,
	feet: CFrame,
	feetY: number,
	generation: number, -- bumps on every change, so a loss that is still playing does not undo a new gain
	ring: Ring,
	sparkles: ParticleEmitter,
	shatter: ParticleEmitter,
	attachment: Attachment,
	tag: BillboardGui,
	tagLabel: TextLabel,
	chip: Chip?,
	steps: number,
	label: string,
	destroying: RBXScriptConnection,
}

local states: { [Model]: State } = {}
local wisps: { Wisp } = {}
local stepping: RBXScriptConnection? = nil
local random = Random.new()

function StreakGlowFx.stepsFor(bonus: number, maxBonus: number): number
	if maxBonus <= 0 or bonus <= 0 then
		return 0
	end
	return math.clamp(math.round(bonus / maxBonus * STEPS), 0, STEPS)
end

function StreakGlowFx.labelFor(bonus: number): string
	-- One decimal at most (3 copies step by 12.5%), and "15" not "15.000000000000002".
	local tenths = math.round(math.max(bonus, 0) * 1000)
	local text = if tenths % 10 == 0 then tostring(tenths // 10) else string.format("%.1f", tenths / 10)
	return `+{text}%`
end

-- How thick the ground ring is (studs) at this many steps; 0 hides it.
function StreakGlowFx.bandFor(steps: number): number
	return if steps > 0 then 0.08 + math.min(steps, STEPS) * 0.05 else 0
end

-- How strong a gain looks: 0 none, 1 steps 1-2, 2 steps 3-4, 3 step 5, 4 the max.
function StreakGlowFx.tierFor(steps: number): number
	return if steps >= STEPS then 4 elseif steps >= 5 then 3 elseif steps >= 3 then 2 elseif steps >= 1 then 1 else 0
end

local function quality(): number
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch then 0.6 else 1
end

local function tween(
	instance: Instance,
	seconds: number,
	goal: { [string]: any },
	style: Enum.EasingStyle?,
	direction: Enum.EasingDirection?
)
	TweenService:Create(
		instance,
		TweenInfo.new(seconds * CONFIG.timeScale, style or Enum.EasingStyle.Quad, direction or Enum.EasingDirection.Out),
		goal
	):Play()
end

local function after(seconds: number, fn: () -> ())
	task.delay(seconds * CONFIG.timeScale, fn)
end

local function flatRing(root: BasePart, parent: Instance, feet: CFrame, props: { [string]: any }): any
	local a = Instance.new("CylinderHandleAdornment") :: any
	a.Adornee = root
	a.CFrame = feet
	a.Height = 0.06
	for key, value in props do
		a[key] = value
	end
	a.Parent = parent
	return a
end

local function emitter(parent: Attachment, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter") :: any
	e.Enabled = false
	e.Rate = 0
	e.LightEmission = 0.2
	for key, value in props do
		e[key] = value
	end
	e.Parent = parent
	return e
end

local function corner(parent: Instance, radius: UDim)
	local c = Instance.new("UICorner")
	c.CornerRadius = radius
	c.Parent = parent
end

local function stroke(parent: Instance, thickness: number)
	local s = Instance.new("UIStroke")
	s.Color = INK
	s.Thickness = thickness
	s.LineJoinMode = Enum.LineJoinMode.Round -- Bevel squares off a pill's round ends
	s.Parent = parent
end

local function makeTag(root: BasePart): (BillboardGui, TextLabel)
	local tag = Instance.new("BillboardGui")
	tag.Name = "StreakTag"
	tag.Adornee = root
	tag.StudsOffsetWorldSpace = Vector3.new(0, root.Size.Y / 2 + 2.4, 0)
	tag.Size = UDim2.fromOffset(52, 22)
	tag.LightInfluence = 0
	tag.MaxDistance = TAG_DISTANCE
	tag.Enabled = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = PANEL
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 15
	label.TextColor3 = HUD_YELLOW
	corner(label, UDim.new(0.5, 0))
	stroke(label, 2)
	Instance.new("UIScale").Parent = label
	label.Parent = tag
	tag.Parent = root
	return tag, label
end

-- A ring round the icon that fills clockwise from the top: two clipped halves, each showing the ring cut by a
-- hard-edged gradient that turns with the progress.
local function sweepRing(parent: Frame, thickness: number): (NumberValue, { UIStroke })
	local gradients: { UIGradient } = {}
	local strokes: { UIStroke } = {}
	for half = 0, 1 do
		local clip = Instance.new("Frame")
		clip.Name = if half == 0 then "SweepRight" else "SweepLeft"
		clip.BackgroundTransparency = 1
		clip.ClipsDescendants = true
		clip.Position = UDim2.fromScale(if half == 0 then 0.5 else 0, 0)
		clip.Size = UDim2.fromScale(0.5, 1)
		local circle = Instance.new("Frame")
		circle.BackgroundTransparency = 1
		-- Inset by the stroke, which draws outside the frame.
		circle.Position = UDim2.new(if half == 0 then -1 else 0, thickness, 0, thickness)
		circle.Size = UDim2.new(2, -thickness * 2, 1, -thickness * 2)
		corner(circle, UDim.new(0.5, 0))
		local s = Instance.new("UIStroke")
		s.Color = PURPLE
		s.Thickness = thickness
		local g = Instance.new("UIGradient")
		g.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 0),
			NumberSequenceKeypoint.new(0.501, 1),
			NumberSequenceKeypoint.new(1, 1),
		})
		g.Parent = s
		s.Parent = circle
		circle.Parent = clip
		clip.Parent = parent
		gradients[half + 1] = g
		strokes[half + 1] = s
	end
	local progress = Instance.new("NumberValue")
	progress.Name = "Sweep"
	local function draw(value: number)
		local angle = 360 * math.clamp(value, 0, 1)
		gradients[1].Rotation = math.min(angle, 180)
		gradients[2].Rotation = math.max(angle, 180)
	end
	progress.Changed:Connect(draw)
	draw(0)
	progress.Parent = parent
	return progress, strokes
end

local function makeChip(parent: Instance): Chip
	local gui = Instance.new("ScreenGui")
	gui.Name = "StreakChip"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 5

	-- An icon and its number by the health bar, first in the row (BuffRow). The holder carries the device scale, kept
	-- small: clamp(short side / 720, 0.85, 1).
	local holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.BackgroundTransparency = 1
	holder.Size = UDim2.fromOffset(CHIP_WIDTH, CHIP_HEIGHT)
	local deviceScale = Instance.new("UIScale")
	deviceScale.Parent = holder
	local function rescale()
		local size = gui.AbsoluteSize
		local short = math.min(size.X, size.Y)
		deviceScale.Scale = if short > 0 then math.clamp(short / 720, 0.85, 1) else 1
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
	rescale()
	holder.Parent = gui

	local frame = Instance.new("Frame")
	frame.Name = "Chip"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1 -- no box: the ringed icon and the outlined number read on their own
	local pop = Instance.new("UIScale")
	pop.Parent = frame
	frame.Parent = holder

	-- Icon slot: a dim track, the sweep ring over it, and the card's picture in a purple disc (a white jaw chevron
	-- until the card has a picture; no words).
	local slot = Instance.new("Frame")
	slot.Name = "IconSlot"
	slot.BackgroundTransparency = 1
	slot.Position = UDim2.fromOffset(2, 2)
	slot.Size = UDim2.fromOffset(CHIP_HEIGHT - 4, CHIP_HEIGHT - 4)
	slot.Parent = frame
	local track = Instance.new("Frame")
	track.Name = "Track"
	track.BackgroundTransparency = 1
	track.Position = UDim2.fromOffset(3, 3)
	track.Size = UDim2.new(1, -6, 1, -6)
	corner(track, UDim.new(0.5, 0))
	local trackStroke = Instance.new("UIStroke")
	trackStroke.Color = TRACK
	trackStroke.Thickness = 3
	trackStroke.Parent = track
	track.Parent = slot
	local sweep, ring = sweepRing(slot, 3)

	local icon = Instance.new("Frame")
	icon.Name = "Icon"
	icon.AnchorPoint = Vector2.new(0.5, 0.5)
	icon.Position = UDim2.fromScale(0.5, 0.5)
	icon.Size = UDim2.fromOffset(16, 16)
	icon.BackgroundColor3 = PURPLE
	corner(icon, UDim.new(0.5, 0))
	local card = Cards.get("MewingStreak")
	local image = if CONFIG.icon ~= "" then CONFIG.icon else card and card.image
	if image then
		local art = Instance.new("ImageLabel")
		art.Name = "Art"
		art.BackgroundTransparency = 1
		art.Size = UDim2.fromScale(1, 1)
		art.Image = image
		art.ScaleType = Enum.ScaleType.Fit
		corner(art, UDim.new(0.5, 0))
		art.Parent = icon
	end
	for _, side in (if image then {} else { -1, 1 }) :: { number } do
		local stick = Instance.new("Frame")
		stick.AnchorPoint = Vector2.new(0.5, 0.5)
		stick.Position = UDim2.fromOffset(8 + side * 2, 8)
		stick.Size = UDim2.fromOffset(2, 8)
		stick.Rotation = side * 35
		stick.BackgroundColor3 = WHITE
		stick.BorderSizePixel = 0
		corner(stick, UDim.new(0.5, 0))
		stick.Parent = icon
	end
	icon.Parent = slot

	local label = Instance.new("TextLabel")
	label.Name = "Bonus"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(CHIP_HEIGHT + 2, 0)
	label.Size = UDim2.new(1, -(CHIP_HEIGHT + 6), 1, 0)
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 18
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = WHITE
	stroke(label, 1.5)
	label.Parent = frame

	-- The number counts to its new value: whole percents on the way, the exact text once it stops.
	local shown = Instance.new("NumberValue")
	shown.Name = "Shown"
	shown.Parent = gui
	local chip: Chip = {
		gui = gui,
		pop = pop,
		label = label,
		frame = frame,
		icon = icon,
		sweep = sweep,
		ring = ring,
		track = trackStroke,
		shown = shown,
		exact = "",
		steps = 0,
	}
	shown.Changed:Connect(function(value)
		label.Text = StreakGlowFx.labelFor(math.round(value * 100) / 100)
	end)

	gui.Parent = parent
	BuffRow.attach(gui, holder, parent, "StreakChip")
	return chip
end

-- How far toward the next step the streak is (0 to 1), from the server time of the last hit; full at the max.
-- Exact, not a modulo: a step that arrives a moment early reads empty, a late one waits full.
function StreakGlowFx.sweepFor(steps: number, since: number?, now: number): number
	if steps >= STEPS then
		return 1
	elseif not since then
		return 0
	end
	return math.clamp((now - since) / CONFIG.stepSeconds - steps, 0, 1)
end

local function updateChip(chip: Chip, steps: number, bonus: number, label: string, previous: number, since: number?)
	chip.steps, chip.exact = steps, label
	chip.label.TextColor3 = if steps > 0 then HUD_YELLOW else WHITE
	tween(chip.shown, 0.25, { Value = bonus })
	after(0.27, function()
		chip.label.Text = chip.exact
	end)

	-- The ring fills toward the next step like a cooldown; full and bright at the max.
	local filled = StreakGlowFx.sweepFor(steps, since, Workspace:GetServerTimeNow())
	chip.sweep.Value = filled
	-- Always play one (0 s at the max): a new tween on the value replaces the fill still running from the last step.
	TweenService
		:Create(chip.sweep, TweenInfo.new((1 - filled) * CONFIG.stepSeconds, Enum.EasingStyle.Linear), { Value = 1 })
		:Play()
	for _, s in chip.ring do
		s.Color = if steps >= STEPS then COLOURS.highlight else PURPLE
	end

	if steps > previous then
		-- The pill settles like something landed on it: 1 -> 1.15 -> 0.98 -> 1, and the icon flashes.
		tween(chip.pop, 0.07, { Scale = 1.15 })
		after(0.07, function()
			tween(chip.pop, 0.1, { Scale = 0.98 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		end)
		after(0.17, function()
			tween(chip.pop, 0.1, { Scale = 1 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		end)
		chip.icon.BackgroundColor3 = COLOURS.highlight
		tween(chip.icon, 0.3, { BackgroundColor3 = PURPLE })
		-- The card's picture covers the disc and the ring has just emptied, so the track round it flashes too.
		chip.track.Color = WHITE
		tween(chip.track, 0.3, { Color = TRACK })
	elseif steps < previous then
		-- Lost it: one short shake.
		chip.frame.Position = UDim2.new(0.5, 5, 0.5, 0)
		tween(chip.frame, 0.25, { Position = UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Elastic)
	end
end

-- A thin ring that runs along the ground from one radius to another and fades.
local function wave(state: State, wait: number, from: number, to: number, colour: Color3)
	after(wait, function()
		if not state.folder.Parent then
			return
		end
		local ring = flatRing(state.root, state.folder, state.feet * CFrame.new(0, 0, -0.03), {
			Name = "Wave",
			Radius = from,
			InnerRadius = math.max(from - 0.07, 0),
			Color3 = colour,
			Transparency = 0.05,
		})
		tween(ring, CONFIG.waveSeconds, { Radius = to, InnerRadius = math.max(to - 0.07, 0) }, Enum.EasingStyle.Quint)
		tween(ring, CONFIG.waveSeconds, { Transparency = 1 }, Enum.EasingStyle.Sine, Enum.EasingDirection.In)
		after(CONFIG.waveSeconds, function()
			ring:Destroy()
		end)
	end)
end

-- Moves every streak along its curve from the elapsed time (same motion at any frame rate).
local function step()
	for i = #wisps, 1, -1 do
		local wisp = wisps[i]
		local u = (os.clock() - wisp.started) / (CONFIG.wispSeconds * CONFIG.timeScale)
		if u >= 1 then
			-- The streak has arrived: let its tail run out, then remove it.
			wisp.trail.Enabled = false
			table.remove(wisps, i)
			after(wisp.trail.Lifetime / CONFIG.timeScale, function()
				wisp.low:Destroy()
				wisp.high:Destroy()
			end)
		elseif u >= 0 then
			local eased = 1 - (1 - u) ^ 3 -- fast off the ground, slowing at the top
			local angle = wisp.phase + wisp.turns * math.pi * 2 * eased
			local radius = wisp.radius * (1 - 0.4 * eased)
			local position =
				Vector3.new(math.cos(angle) * radius, wisp.feetY + CONFIG.wispHeight * eased, math.sin(angle) * radius)
			wisp.low.Position = position
			wisp.high.Position = position + Vector3.new(0, wisp.width, 0)
			wisp.trail.Enabled = true
		end
	end
	if #wisps == 0 and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

-- Tapered streaks of energy that start at the ground and wrap up round the body, each a little different.
local function sweep(state: State, amount: number)
	for i = 1, amount do
		local low = Instance.new("Attachment")
		low.Name = "StreakWisp"
		local high = Instance.new("Attachment")
		high.Name = "StreakWisp"
		low.Position = Vector3.new(0, state.feetY, 0)
		high.Position = low.Position
		local trail = Instance.new("Trail")
		trail.Attachment0, trail.Attachment1 = low, high
		trail.Enabled = false
		trail.FaceCamera = true
		trail.LightEmission = 0.35
		trail.LightInfluence = 0
		trail.Lifetime = random:NextNumber(0.14, 0.3) * CONFIG.timeScale -- different lengths
		trail.MinLength = 0.02
		trail.Color = ColorSequence.new(COLOURS.lavender, COLOURS.violet)
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.05),
			NumberSequenceKeypoint.new(0.5, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.WidthScale = NumberSequence.new(1, 0) -- tapers to a point
		low.Parent, high.Parent = state.root, state.root
		trail.Parent = low
		table.insert(wisps, {
			low = low,
			high = high,
			trail = trail,
			started = os.clock() + (i - 1) * 0.045 * CONFIG.timeScale,
			phase = (i - 1) / amount * math.pi * 2 + random:NextNumber(-0.4, 0.4),
			turns = CONFIG.wispTurns * random:NextNumber(0.8, 1.2) * (if i % 2 == 0 then -1 else 1),
			radius = CONFIG.wispRadius * random:NextNumber(0.85, 1.1),
			width = random:NextNumber(0.1, 0.2),
			feetY = state.feetY,
		})
	end
	if amount > 0 and not stepping then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

-- A step up. Stronger at each tier; the max gets its own milestone.
local function gain(state: State, steps: number)
	local tier = StreakGlowFx.tierFor(steps)
	local edge = state.ring.radius
	-- The ground pulses brighter for a moment, then settles (the tween in set() brings it back).
	state.disc.Transparency = 0.35
	for i = 1, CONFIG.waves[tier] do
		local colour = if tier == 4 and i == 1 then COLOURS.highlight else LILAC
		wave(state, (i - 1) * 0.09, edge * 0.6, edge + CONFIG.waveReach * (0.7 + i * 0.3), colour)
	end
	sweep(state, math.max(1, math.round(CONFIG.wisps[tier] * quality())))
	state.sparkles.TimeScale = 1 / CONFIG.timeScale
	state.sparkles:Emit(math.max(1, math.round(CONFIG.sparkles[tier] * quality())))
	if tier == 4 then
		-- Milestone: the tag lands with a bounce.
		local scale = state.tagLabel:FindFirstChildOfClass("UIScale")
		if scale then
			scale.Scale = 1.5
			tween(scale, 0.35, { Scale = 1 }, Enum.EasingStyle.Back)
		end
	end
end

-- A hit ended it: the glow pulls inward and dims, then breaks into a few fragments.
local function lose(state: State)
	local generation = state.generation
	local seconds = CONFIG.lossSeconds
	local ring = state.ring
	wave(state, 0, ring.radius, 0.3, LILAC)
	do
		ring.ink.Visible, ring.glow.Visible = true, true
		for _, part in { ring.ink, ring.glow } do
			tween(
				part,
				seconds,
				{ Radius = 0.4, InnerRadius = 0.3, Transparency = 1 },
				Enum.EasingStyle.Quad,
				Enum.EasingDirection.In
			)
		end
	end
	tween(state.disc, seconds, { Radius = 0.3, Transparency = 1 }, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	after(seconds, function()
		if state.generation ~= generation then
			return
		end
		ring.ink.Visible, ring.glow.Visible = false, false
		state.shatter.TimeScale = 1 / CONFIG.timeScale
		state.shatter:Emit(math.max(1, math.round(8 * quality())))
	end)
end

local function removeState(character: Model)
	local state = states[character]
	if state then
		states[character] = nil
		state.generation += 1 -- a loss still playing out must not burst after this
		state.sparkles.Enabled = false
		state.destroying:Disconnect()
		state.folder:Destroy()
		state.tag:Destroy()
		if state.chip then
			state.chip.gui:Destroy()
		end
		local attachment = state.attachment
		task.delay(1, function()
			attachment:Destroy()
		end)
	end
end

local function create(character: Model, root: BasePart): State
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local hip = if humanoid then humanoid.HipHeight else 0
	local feetY = -(root.Size.Y / 2 + hip) + 0.04
	local feet = CFrame.new(0, feetY, 0) * CFrame.Angles(math.rad(90), 0, 0)

	local folder = Instance.new("Folder")
	folder.Name = "StreakGlowFx"
	folder.Parent = root
	local disc = flatRing(root, folder, feet, { Name = "Disc", Radius = 1.6, Color3 = PURPLE, Transparency = 1 })
	local ring: Ring
	do
		local radius = CONFIG.ringRadius
		local ink = flatRing(root, folder, feet, {
			Name = "RingInk",
			Radius = radius + 0.1,
			InnerRadius = radius - 0.16,
			Color3 = INK,
			Visible = false,
		})
		local glow = flatRing(root, folder, feet * CFrame.new(0, 0, -0.02), {
			Name = "Ring",
			Radius = radius,
			InnerRadius = radius - 0.08,
			Height = 0.08,
			Color3 = LILAC,
			Visible = false,
		})
		ring = { ink = ink, glow = glow, radius = radius }
	end
	local attachment = Instance.new("Attachment")
	attachment.Name = "StreakGlowFxFeet"
	attachment.Position = Vector3.new(0, feetY, 0)
	attachment.Parent = root
	local sparkles = emitter(attachment, {
		Name = "Sparkles",
		Texture = GLINT,
		LightEmission = 0.6,
		Color = ColorSequence.new(COLOURS.highlight, LILAC),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.2, 0.6),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Lifetime = NumberRange.new(0.7, 1.1),
		Speed = NumberRange.new(4, 7),
		Drag = 1.5,
		SpreadAngle = Vector2.new(30, 30),
		EmissionDirection = Enum.NormalId.Top,
		Rotation = NumberRange.new(45, 45), -- diamonds
	})
	local shatter = emitter(attachment, {
		Name = "Shatter",
		Color = ColorSequence.new(LILAC, PURPLE),
		Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.4), NumberSequenceKeypoint.new(1, 0) }),
		Lifetime = NumberRange.new(0.3, 0.45),
		Speed = NumberRange.new(5, 9),
		SpreadAngle = Vector2.new(80, 10),
		EmissionDirection = Enum.NormalId.Top,
		Drag = 5,
		Acceleration = Vector3.new(0, -25, 0),
	})
	local tag, tagLabel = makeTag(root)

	local state: State = {
		folder = folder,
		disc = disc,
		root = root,
		feet = feet,
		feetY = feetY,
		generation = 0,
		ring = ring,
		sparkles = sparkles,
		shatter = shatter,
		attachment = attachment,
		tag = tag,
		tagLabel = tagLabel,
		chip = nil,
		steps = 0,
		label = StreakGlowFx.labelFor(0),
		destroying = character.Destroying:Connect(function()
			removeState(character)
		end),
	}
	states[character] = state
	return state
end

-- The one entry point: this character's streak bonus now (0.15 = +15%), out of the card's max.
function StreakGlowFx.set(character: Model, bonus: number, maxBonus: number, chipParent: Instance?, since: number?)
	local state = states[character]
	if not state then
		if bonus <= 0 and not chipParent then
			return -- no streak and no HUD to show it on: build nothing
		end
		local root = character:FindFirstChild("HumanoidRootPart")
		if not (root and root:IsA("BasePart")) then
			return
		end
		state = create(character, root)
	end
	assert(state, "streak state missing")
	local previous = state.steps
	local steps = StreakGlowFx.stepsFor(bonus, maxBonus)
	local label = StreakGlowFx.labelFor(bonus)
	local band = StreakGlowFx.bandFor(steps)
	local atMax = steps == STEPS
	state.steps, state.label = steps, label

	state.generation += 1
	state.sparkles.Rate = SPARKLE_RATE * quality()
	state.sparkles.Enabled = atMax
	state.tag.Enabled = atMax
	state.tagLabel.Text = label

	if steps == 0 and previous > 0 then
		lose(state)
	else
		local ring = state.ring
		local on = band > 0
		local new = on and not ring.glow.Visible
		ring.ink.Visible, ring.glow.Visible = on, on
		if on then
			-- Thicker and brighter with each step; a new ring draws outward into place.
			local r = ring.radius
			if new then
				ring.ink.Radius, ring.ink.InnerRadius = r * 0.6, r * 0.5
				ring.glow.Radius, ring.glow.InnerRadius = r * 0.6, r * 0.55
			end
			-- Opaque: a see-through glow sorts under the ink and vanishes, so the stack brightens by colour.
			ring.ink.Transparency, ring.glow.Transparency = 0, 0
			tween(ring.ink, 0.3, { Radius = r + 0.1, InnerRadius = r - band - 0.08 }, Enum.EasingStyle.Back)
			tween(ring.glow, 0.3, {
				Radius = r,
				InnerRadius = r - band,
				Color3 = COLOURS.violet:Lerp(COLOURS.highlight, (math.min(steps, STEPS) - 1) / (STEPS - 1)),
			}, Enum.EasingStyle.Back)
		end
		if steps > previous then
			gain(state, steps)
		end
		tween(state.disc, 0.35, {
			Radius = 1.2 + steps * 0.1, -- stays inside the ring
			Transparency = if steps > 0 then 0.8 - steps * 0.05 else 1,
		})
	end

	if chipParent then
		if not state.chip then
			state.chip = makeChip(chipParent)
		end
		updateChip(state.chip :: Chip, steps, bonus, label, previous, since)
	end
end

-- Round end, respawn or no card: remove the glow, the tag and the chip.
function StreakGlowFx.clear(character: Model)
	removeState(character)
end

function StreakGlowFx.state(character: Model): { steps: number, band: number, atMax: boolean, label: string }?
	local state = states[character]
	if not state then
		return nil
	end
	return {
		steps = state.steps,
		band = StreakGlowFx.bandFor(state.steps),
		atMax = state.steps == STEPS,
		label = state.label,
	}
end

local function findChip(parent: Instance): Frame?
	local gui = parent:FindFirstChild("StreakChip", true) -- the shield chip's frame is named "Chip" too
	local chip = gui and gui:FindFirstChild("Chip", true)
	return if chip and chip:IsA("Frame") then chip else nil
end

function StreakGlowFx.chipText(parent: Instance): string?
	local chip = findChip(parent)
	local label = chip and chip:FindFirstChild("Bonus")
	return if label and label:IsA("TextLabel") then label.Text else nil
end

function StreakGlowFx.chipSweep(parent: Instance): number?
	local gui = parent:FindFirstChild("StreakChip", true)
	local fill = gui and gui:FindFirstChild("Sweep", true)
	return if fill and fill:IsA("NumberValue") then fill.Value else nil
end

return StreakGlowFx
