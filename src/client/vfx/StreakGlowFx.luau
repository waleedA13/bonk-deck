--!strict
-- Mewing Streak's glow (#15). A purple glow under the feet that adds a ring every 2 steps (6 steps to the max), and a
-- HUD chip with an icon, the exact bonus and 6 pips for the player with the card, so the stack reads with the sound
-- off and without the card's name.
-- Each step up plays a gain: a thin wave runs out along the ground, a few tapered streaks sweep up round the body and
-- diamond sparkles rise. It grows with the stack (tiers: steps 1-2, 3-4, 5, and the max as its own milestone). A hit
-- that resets it pulls the glow inward and breaks it into a few fragments.
-- Display only: call StreakGlowFx.set(character, bonus, maxBonus, chipParent?) whenever the server's streak bonus
-- changes (CardBuild.streakMultiplier - 1, and the card's maxBonus). Pass chipParent (the PlayerGui) for your own
-- character only.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")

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
	waveReach = 2.2, -- studs past the glow's edge
	wispSeconds = 0.5,
	wispHeight = 5.6, -- studs from the feet to where a streak ends
	wispRadius = 2.3, -- starts wide of the body and closes in, so the streaks wrap round it, not through it
	wispTurns = 0.8, -- times round the body on the way up
	lossSeconds = 0.22,
	timeScale = 1, -- 10 plays everything in slow motion, for tuning
}
StreakGlowFx.CONFIG = CONFIG
local COLOURS = CONFIG.colours

-- Style sheet ink, panel and HUD yellow (vault "Bonk Deck Art Direction", Chosen); yellow only on the number.
local INK = Color3.fromRGB(26, 26, 46)
local PANEL = Color3.fromRGB(25, 25, 40)
local PURPLE = COLOURS.primary
local LILAC = COLOURS.lavender
local PIP_OFF = Color3.fromRGB(90, 90, 120)
local WHITE = Color3.fromRGB(255, 255, 255)
local HUD_YELLOW = Color3.fromRGB(255, 220, 90)

-- White sprite from the LihFolk Asset Pack (licensed), uploaded 2026-12-13; tinted here.
local GLINT = "rbxassetid://131000957970527" -- glint_star4

local STEPS = 6
local RINGS = 3
local TAG_DISTANCE = 160
local SPARKLE_RATE = 6

type Ring = { ink: CylinderHandleAdornment, glow: CylinderHandleAdornment, radius: number }
type Chip = {
	gui: ScreenGui,
	pop: UIScale,
	label: TextLabel,
	pips: { Frame },
	frame: Frame,
	icon: Frame,
	shown: NumberValue,
	exact: string, -- the label once the number has stopped counting
	steps: number, -- what the pips should show; late animations check it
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
	rings: { Ring },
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

function StreakGlowFx.ringsFor(steps: number): number
	return math.clamp(math.ceil(steps / 2), 0, RINGS)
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
	s.LineJoinMode = Enum.LineJoinMode.Bevel
	s.Parent = parent
end

local function makeTag(root: BasePart): (BillboardGui, TextLabel)
	local tag = Instance.new("BillboardGui")
	tag.Name = "StreakTag"
	tag.Adornee = root
	tag.StudsOffsetWorldSpace = Vector3.new(0, root.Size.Y / 2 + 2.4, 0)
	tag.Size = UDim2.fromOffset(72, 30)
	tag.LightInfluence = 0
	tag.MaxDistance = TAG_DISTANCE
	tag.Enabled = false
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundColor3 = PANEL
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 20
	label.TextColor3 = HUD_YELLOW
	corner(label, UDim.new(0.5, 0))
	stroke(label, 2)
	Instance.new("UIScale").Parent = label
	label.Parent = tag
	tag.Parent = root
	return tag, label
end

local function makeChip(parent: Instance): Chip
	local gui = Instance.new("ScreenGui")
	gui.Name = "StreakChip"
	gui.ResetOnSpawn = false
	gui.ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets
	gui.DisplayOrder = 5

	-- Holder carries the device scale (same rule as #7's HUD: clamp(short side / 720, 0.75, 1.3)).
	local holder = Instance.new("Frame")
	holder.Name = "Holder"
	holder.BackgroundTransparency = 1
	-- Left edge under #7's owned-card fan, clear of the centre (your own shield's POP! and the crosshair) and of the
	-- move stick at the bottom left.
	holder.Position = UDim2.fromOffset(12, 110)
	holder.Size = UDim2.fromOffset(156, 56)
	local deviceScale = Instance.new("UIScale")
	deviceScale.Parent = holder
	local function rescale()
		local size = gui.AbsoluteSize
		local short = math.min(size.X, size.Y)
		deviceScale.Scale = if short > 0 then math.clamp(short / 720, 0.75, 1.3) else 1
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
	rescale()
	holder.Parent = gui

	local frame = Instance.new("Frame")
	frame.Name = "Chip"
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Position = UDim2.fromScale(0.5, 0.5)
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundColor3 = PANEL
	frame.BackgroundTransparency = 0.25
	corner(frame, UDim.new(0.3, 0))
	stroke(frame, 3)
	local pop = Instance.new("UIScale")
	pop.Parent = frame
	frame.Parent = holder

	-- Icon: a purple disc with a white jaw chevron, drawn from frames (no upload, no words).
	local icon = Instance.new("Frame")
	icon.Name = "Icon"
	icon.Position = UDim2.fromOffset(8, 8)
	icon.Size = UDim2.fromOffset(40, 40)
	icon.BackgroundColor3 = PURPLE
	corner(icon, UDim.new(0.5, 0))
	stroke(icon, 3)
	for _, side in { -1, 1 } do
		local stick = Instance.new("Frame")
		stick.AnchorPoint = Vector2.new(0.5, 0.5)
		stick.Position = UDim2.fromOffset(20 + side * 5, 21)
		stick.Size = UDim2.fromOffset(5, 18)
		stick.Rotation = side * 35
		stick.BackgroundColor3 = WHITE
		stick.BorderSizePixel = 0
		corner(stick, UDim.new(0.5, 0))
		stick.Parent = icon
	end
	icon.Parent = frame

	local label = Instance.new("TextLabel")
	label.Name = "Bonus"
	label.BackgroundTransparency = 1
	label.Position = UDim2.fromOffset(56, 4)
	label.Size = UDim2.fromOffset(94, 30)
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 26
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.TextColor3 = WHITE
	stroke(label, 2.5)
	label.Parent = frame

	local pips = {}
	for i = 1, STEPS do
		local pip = Instance.new("Frame")
		pip.Name = `Pip{i}`
		pip.Position = UDim2.fromOffset(58 + (i - 1) * 14, 38)
		pip.Size = UDim2.fromOffset(10, 10)
		pip.BackgroundColor3 = PIP_OFF
		corner(pip, UDim.new(0.5, 0))
		stroke(pip, 1.5)
		pip.Parent = frame
		pips[i] = pip
	end

	-- The number counts to its new value: whole percents on the way, the exact text once it stops.
	local shown = Instance.new("NumberValue")
	shown.Name = "Shown"
	shown.Parent = gui
	local chip: Chip = {
		gui = gui,
		pop = pop,
		label = label,
		pips = pips,
		frame = frame,
		icon = icon,
		shown = shown,
		exact = "",
		steps = 0,
	}
	shown.Changed:Connect(function(value)
		label.Text = StreakGlowFx.labelFor(math.round(value * 100) / 100)
	end)

	gui.Parent = parent
	return chip
end

local function updateChip(chip: Chip, steps: number, bonus: number, label: string, previous: number)
	chip.steps, chip.exact = steps, label
	chip.label.TextColor3 = if steps > 0 then HUD_YELLOW else WHITE
	tween(chip.shown, 0.25, { Value = bonus })
	after(0.27, function()
		chip.label.Text = chip.exact
	end)
	if steps > previous then
		-- The chip settles like something landed on it: 1 -> 1.12 -> 0.98 -> 1.
		tween(chip.pop, 0.07, { Scale = 1.12 })
		after(0.07, function()
			tween(chip.pop, 0.1, { Scale = 0.98 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		end)
		after(0.17, function()
			tween(chip.pop, 0.1, { Scale = 1 }, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		end)
		chip.icon.BackgroundColor3 = COLOURS.highlight
		tween(chip.icon, 0.3, { BackgroundColor3 = PURPLE })
		-- Each new pip is lit by a small glow that travels to it from the icon, one after the other.
		for i = previous + 1, steps do
			local pip = chip.pips[i]
			after((i - previous - 1) * 0.07, function()
				local glow = Instance.new("Frame")
				glow.AnchorPoint = Vector2.new(0.5, 0.5)
				glow.Position = UDim2.fromOffset(28, 28)
				glow.Size = UDim2.fromOffset(9, 9)
				glow.BackgroundColor3 = COLOURS.highlight
				glow.BorderSizePixel = 0
				glow.ZIndex = 3
				corner(glow, UDim.new(0.5, 0))
				glow.Parent = chip.frame
				tween(glow, 0.18, { Position = pip.Position + UDim2.fromOffset(5, 5) })
				after(0.18, function()
					if chip.steps >= i then
						pip.BackgroundColor3 = PURPLE
						pip.Size = UDim2.fromOffset(15, 15)
						tween(pip, 0.2, { Size = UDim2.fromOffset(10, 10) }, Enum.EasingStyle.Back)
					end
					tween(glow, 0.12, { BackgroundTransparency = 1, Size = UDim2.fromOffset(18, 18) })
					after(0.12, function()
						glow:Destroy()
					end)
				end)
			end)
		end
	elseif steps < previous then
		-- Lost it: a short shake, and the pips go out from the right.
		chip.frame.Position = UDim2.new(0.5, 6, 0.5, 0)
		tween(chip.frame, 0.25, { Position = UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Elastic)
		for i = previous, steps + 1, -1 do
			after((previous - i) * 0.03, function()
				if chip.steps < i then
					tween(chip.pips[i], 0.12, { BackgroundColor3 = PIP_OFF })
				end
			end)
		end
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
	local edge = 1.4 + steps * 0.3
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
local function lose(state: State, rings: number)
	local generation = state.generation
	local seconds = CONFIG.lossSeconds
	wave(state, 0, 1.6 + rings * 0.6, 0.3, LILAC)
	for i = 1, rings do
		local ring = state.rings[i]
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
		for _, ring in state.rings do
			ring.ink.Visible, ring.glow.Visible = false, false
		end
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
	local rings = {}
	for i = 1, RINGS do
		local radius = 1 + i * 0.6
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
		rings[i] = { ink = ink, glow = glow, radius = radius }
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
		rings = rings,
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
function StreakGlowFx.set(character: Model, bonus: number, maxBonus: number, chipParent: Instance?)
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
	local rings = StreakGlowFx.ringsFor(steps)
	local atMax = steps == STEPS
	state.steps, state.label = steps, label

	state.generation += 1
	state.sparkles.Rate = SPARKLE_RATE * quality()
	state.sparkles.Enabled = atMax
	state.tag.Enabled = atMax
	state.tagLabel.Text = label

	if steps == 0 and previous > 0 then
		lose(state, StreakGlowFx.ringsFor(previous))
	else
		for i, ring in state.rings do
			local on = i <= rings
			local new = on and not ring.glow.Visible
			ring.ink.Visible, ring.glow.Visible = on, on
			-- At rest size (a loss may have left it small); a ring that is new draws outward into place.
			local from = if new then 0.6 else 1
			ring.ink.Radius, ring.ink.InnerRadius = (ring.radius + 0.1) * from, (ring.radius - 0.16) * from
			ring.glow.Radius, ring.glow.InnerRadius = ring.radius * from, (ring.radius - 0.08) * from
			ring.ink.Transparency, ring.glow.Transparency = 0, 0
			if new then
				tween(
					ring.ink,
					0.3,
					{ Radius = ring.radius + 0.1, InnerRadius = ring.radius - 0.16 },
					Enum.EasingStyle.Back
				)
				tween(ring.glow, 0.3, { Radius = ring.radius, InnerRadius = ring.radius - 0.08 }, Enum.EasingStyle.Back)
			end
		end
		if steps > previous then
			gain(state, steps)
		end
		tween(state.disc, 0.35, {
			Radius = 1.4 + steps * 0.3,
			Transparency = if steps > 0 then 0.8 - steps * 0.05 else 1,
		})
	end

	if chipParent then
		if not state.chip then
			state.chip = makeChip(chipParent)
		end
		updateChip(state.chip :: Chip, steps, bonus, label, previous)
	end
end

-- Round end, respawn or no card: remove the glow, the tag and the chip.
function StreakGlowFx.clear(character: Model)
	removeState(character)
end

function StreakGlowFx.state(character: Model): { steps: number, rings: number, atMax: boolean, label: string }?
	local state = states[character]
	if not state then
		return nil
	end
	return {
		steps = state.steps,
		rings = StreakGlowFx.ringsFor(state.steps),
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

function StreakGlowFx.chipPips(parent: Instance): number
	local chip = findChip(parent)
	local count = 0
	for i = 1, STEPS do
		local pip = chip and chip:FindFirstChild(`Pip{i}`)
		if pip and pip:IsA("Frame") and pip.BackgroundColor3 == PURPLE then
			count += 1
		end
	end
	return count
end

return StreakGlowFx
