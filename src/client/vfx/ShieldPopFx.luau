--!strict
-- Bubble Wrap Armor's shield pop (#15). A thin layer of energy round the body that is invisible while it is up,
-- ripples where a hit lands, and shatters once when it breaks:
--   0.00 impact: a cyan flash on the silhouette and a translucent shell round the body
--   0.04 fracture: angular glass fragments show on the shell's surface
--   0.08 pop: the fragments burst outward (fast, then slowing, the big ones sinking) and a ripple runs out
--   0.20 dissipation: fragments fade and shrink at their own times, a few glints go last; all done by 0.45 s
-- The player with the card gets a HUD chip with the exact number.
-- Display only: call ShieldPopFx.set(character, shieldLeft, hitPosition?, chipParent?) at round start and after every
-- hit with the server's number (CardBuild.roundStartShield, then the shieldLeft from CardBuild.absorb). Pass
-- chipParent (the PlayerGui) for your own character only.
-- No physics: fragments are anchored wedges moved by one Heartbeat loop from the elapsed time (same motion at any
-- frame rate); nothing exists on the body while the shield is idle except one disabled Highlight.
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local ShieldPopFx = {}

-- Everything to tune is here. Times are seconds from the break.
local CONFIG = {
	colours = {
		primary = Color3.fromRGB(70, 207, 255), -- #46CFFF
		bright = Color3.fromRGB(131, 234, 255), -- #83EAFF
		deep = Color3.fromRGB(37, 139, 255), -- #258BFF
		highlight = Color3.fromRGB(224, 252, 255), -- #E0FCFF
	},
	fragments = 16, -- phones get 60%
	largeFragments = 4, -- the recognizable pieces; the rest are small shards
	largeSize = NumberRange.new(1.2, 1.7), -- studs across
	smallSize = NumberRange.new(0.55, 1),
	thickness = 0.05,
	speed = NumberRange.new(15, 26), -- studs per second at the pop
	drag = 7, -- higher stops the fragments sooner
	gravity = 26, -- pulls the large fragments down as they slow
	spin = NumberRange.new(5, 14), -- radians per second at the pop
	awayFromHit = 0.6, -- how much the burst leans away from the hit side
	fractureAt = 0.04,
	burstAt = 0.08,
	burstSpread = 0.04, -- fragments leave within this window, not all at once
	fadeAt = 0.2,
	life = 0.45,
	flashStrength = 0.6, -- how strongly the silhouette lights up (1 hides the character)
	shellStrength = 0.4, -- keep it subtle: a hint of the shell, not a bubble
	rippleGrow = 1.45,
	hitRippleRadius = 1.5, -- normal damage: a small ring where the hit landed
	hitSeconds = 0.18,
	timeScale = 1, -- 10 plays everything in slow motion, for tuning
}
ShieldPopFx.CONFIG = CONFIG
local COLOURS = CONFIG.colours

-- Style sheet ink and panel for the chip (vault "Bonk Deck Art Direction", Chosen).
local INK = Color3.fromRGB(26, 26, 46)
local WHITE = Color3.fromRGB(255, 255, 255)
local PANEL = Color3.fromRGB(25, 25, 40)

-- White sprites from the LihFolk Asset Pack (licensed), uploaded 2026-12-13; tinted here.
local TEXTURES = {
	spark = "rbxassetid://78038376839634", -- spark_streak
	flash = "rbxassetid://71753601202378", -- flash_hot
	glint = "rbxassetid://131000957970527", -- glint_star4
}

local DECORATION_DISTANCE = 160 -- others' fragments and sparks skip past this (vault VFX Kit distances)
local HIDDEN = 1

type Chip = {
	gui: ScreenGui,
	label: TextLabel,
	frame: Frame,
	slot: Frame,
	icon: Frame,
	shown: NumberValue,
	bounce: UIScale,
	leave: UIScale,
}
type Emitters = { anchor: Attachment, sparks: ParticleEmitter, flash: ParticleEmitter, glints: ParticleEmitter }
type State = {
	folder: Folder,
	root: BasePart,
	flash: Highlight,
	flashes: number, -- counts body flashes, so an old one does not switch a newer one off
	size: Vector3,
	centre: Vector3,
	fx: Emitters,
	left: number,
	chip: Chip?,
	destroying: RBXScriptConnection,
}
-- One glass fragment: an irregular triangle made of two wedges.
type Fragment = {
	wedges: { WedgePart },
	offsets: { CFrame }, -- each wedge in the fragment's own space
	sizes: { Vector3 },
	home: CFrame, -- on the shell, in the root's space
	velocity: Vector3, -- in the root's space
	axis: Vector3,
	spin: number,
	sink: number, -- share of gravity (large pieces sink, small ones float)
	alpha: number, -- transparency before it fades
	showAt: number,
	burstAt: number,
	fadeAt: number,
	goneAt: number,
	from: CFrame?, -- the root's CFrame when this fragment left the body
}
type Shatter = { root: BasePart, started: number, fragments: { Fragment }, folder: Folder }

local states: { [Model]: State } = {}
local shatters: { Shatter } = {}
local stepping: RBXScriptConnection? = nil
local random = Random.new()

-- What a change in shield means on screen. nil = nothing to show.
function ShieldPopFx.eventFor(previous: number?, now: number): string?
	if now <= 0 then
		return if previous and previous > 0 then "break" else nil
	elseif previous == nil or now > previous then
		return "appear" -- also a refill mid-round (not in the card today)
	elseif now < previous then
		return "hit"
	end
	return nil
end

function ShieldPopFx.labelFor(shieldLeft: number): string
	return `+{math.max(0, math.ceil(shieldLeft - 1e-6))}`
end

local function quality(): number
	-- Phones start at 0.6 (vault VFX Kit), like CombatFx in #44.
	return if UserInputService.PreferredInput == Enum.PreferredInput.Touch then 0.6 else 1
end

local function count(n: number): number
	return math.max(1, math.round(n * quality()))
end

local function closeEnough(root: BasePart): boolean
	local camera = Workspace.CurrentCamera
	return camera == nil or (camera.CFrame.Position - root.Position).Magnitude <= DECORATION_DISTANCE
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

local function make(class: string, parent: Instance?, props: { [string]: any }): any
	local instance = Instance.new(class) :: any
	for key, value in props do
		instance[key] = value
	end
	instance.Parent = parent
	return instance
end

local function centred(props: { [string]: any }): { [string]: any }
	props.AnchorPoint = Vector2.new(0.5, 0.5)
	props.BorderSizePixel = 0
	return props
end

local function between(range: NumberRange): number
	return random:NextNumber(range.Min, range.Max)
end

-- A shield drawn from frames (flat top, pointed bottom; ink copy underneath as the outline), cracked or whole.
local function shieldIcon(parent: Instance, cracked: boolean): Frame
	local icon = make("Frame", parent, { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	make("UIAspectRatioConstraint", icon, {})
	for layer, grow in { 0.14, 0 } do
		local colour = if layer == 1 then INK else COLOURS.primary
		make(
			"Frame",
			icon,
			centred({
				Position = UDim2.fromScale(0.5, 0.36 - grow / 4),
				Size = UDim2.fromScale(0.72 + grow, 0.5 + grow / 2),
				BackgroundColor3 = colour,
				ZIndex = layer,
			})
		)
		make(
			"Frame",
			icon,
			centred({
				Position = UDim2.fromScale(0.5, 0.58),
				Size = UDim2.fromScale(0.51 + grow * 0.75, 0.51 + grow * 0.75),
				Rotation = 45,
				BackgroundColor3 = colour,
				ZIndex = layer,
			})
		)
	end
	if cracked then
		for i = 1, 3 do
			make(
				"Frame",
				icon,
				centred({
					Name = "Crack",
					Position = UDim2.fromScale(0.5, 0.04 + i * 0.22),
					Size = UDim2.fromScale(0.3, 0.08),
					Rotation = if i % 2 == 1 then 70 else -70,
					BackgroundColor3 = INK,
					ZIndex = 3,
				})
			)
		end
	end
	return icon
end

local function makeChip(parent: Instance): Chip
	local gui = make("ScreenGui", nil, {
		Name = "ShieldChip",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 5,
	})
	-- Left edge, beside the streak chip when there is one (StreakGlowFx: 12, 110, 156 x 56, scaled): below it would
	-- hit the phone move stick.
	-- Same device scale rule as #7's HUD.
	local holder = make("Frame", gui, {
		Name = "Holder",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(112, 44),
	})
	local deviceScale = make("UIScale", holder, {})
	local function rescale()
		local short = math.min(gui.AbsoluteSize.X, gui.AbsoluteSize.Y)
		deviceScale.Scale = if short > 0 then math.clamp(short / 720, 0.75, 1.3) else 1
		-- shortcut: checked when the chip is made and on resize only; a streak chip added later leaves this one
		-- at the edge until then. Upgrade when #7's HUD owns the layout of both chips.
		local beside = if parent:FindFirstChild("StreakChip") then 164 else 0
		holder.Position = UDim2.fromOffset(12 + beside * deviceScale.Scale, 110 + 6 * deviceScale.Scale)
	end
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(rescale)
	rescale()
	local frame = make(
		"Frame",
		holder,
		centred({
			Name = "Chip",
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			BackgroundColor3 = PANEL,
			BackgroundTransparency = 0.25,
		})
	)
	make("UICorner", frame, { CornerRadius = UDim.new(0.3, 0) })
	make("UIStroke", frame, { Color = INK, Thickness = 3 })
	local slot = make("Frame", frame, {
		Name = "IconSlot",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(8, 6),
		Size = UDim2.fromOffset(32, 32),
	})
	local label = make("TextLabel", frame, {
		Name = "Amount",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(46, 0),
		Size = UDim2.new(1, -52, 1, 0),
		Font = Enum.Font.FredokaOne,
		TextSize = 26,
		TextColor3 = WHITE,
		TextStrokeColor3 = INK,
		TextStrokeTransparency = 0,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	-- The number counts to its new value instead of jumping.
	local shown = make("NumberValue", gui, { Name = "Shown" }) :: NumberValue
	shown.Changed:Connect(function(value)
		label.Text = ShieldPopFx.labelFor(value)
	end)
	gui.Parent = parent
	return {
		gui = gui,
		label = label,
		frame = frame,
		slot = slot,
		icon = shieldIcon(slot, false),
		shown = shown,
		bounce = make("UIScale", slot, {}),
		leave = make("UIScale", frame, {}),
	}
end

local function shakeChip(chip: Chip)
	chip.frame.Position = UDim2.new(0.5, 6, 0.5, 0)
	tween(chip.frame, 0.25, { Position = UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Elastic)
end

-- Break: the icon takes the impact (1 -> 1.3 -> 0.92 -> 1), cracks, and the chip leaves once the number has run out.
local function breakChip(chip: Chip)
	chip.gui.Name = "ShieldChipOut"
	chip.bounce.Scale = 1.3
	tween(chip.bounce, 0.1, { Scale = 0.92 })
	after(0.1, function()
		tween(chip.bounce, 0.12, { Scale = 1 })
	end)
	after(0.05, function()
		chip.icon:Destroy()
		chip.icon = shieldIcon(chip.slot, true)
	end)
	shakeChip(chip)
	after(0.75, function()
		tween(chip.leave, 0.18, { Scale = 0 }, Enum.EasingStyle.Back, Enum.EasingDirection.In)
	end)
	after(0.95, function()
		chip.gui:Destroy()
	end)
end

-- The body's box around the root part, and its centre in the root's space.
local function bodySize(character: Model, root: BasePart): (Vector3, Vector3)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local below = root.Size.Y / 2 + (if humanoid then humanoid.HipHeight else 2)
	local above = root.Size.Y / 2 + 1.9
	local width = math.max(root.Size.X, root.Size.Z) * 1.9 -- hugs the body
	return Vector3.new(width, above + below + 0.4, width), Vector3.new(0, (above - below) / 2, 0)
end

local function makeEmitters(root: BasePart): Emitters
	local anchor = make("Attachment", root, { Name = "ShieldPopFxBurst" })
	local function emitter(texture: string, props: { [string]: any }): ParticleEmitter
		local e = make("ParticleEmitter", nil, {
			Enabled = false,
			Rate = 0,
			Texture = texture,
			LightEmission = 0.6,
			LightInfluence = 0,
			EmissionDirection = Enum.NormalId.Front,
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.6, 0.15),
				NumberSequenceKeypoint.new(1, 1),
			}),
		})
		for key, value in props do
			(e :: any)[key] = value
		end
		e.Parent = anchor
		return e
	end
	local function fade(from: number, to: number): NumberSequence
		return NumberSequence.new({ NumberSequenceKeypoint.new(0, from), NumberSequenceKeypoint.new(1, to) })
	end
	return {
		anchor = anchor,
		sparks = emitter(TEXTURES.spark, {
			Color = ColorSequence.new(COLOURS.bright, COLOURS.deep),
			Size = fade(0.9, 0.2),
			Lifetime = NumberRange.new(0.12, 0.24),
			Speed = NumberRange.new(16, 30),
			Drag = 5,
			Orientation = Enum.ParticleOrientation.VelocityParallel,
		}),
		flash = emitter(TEXTURES.flash, {
			Color = ColorSequence.new(COLOURS.bright, COLOURS.primary),
			Size = fade(2.6, 0.5),
			Lifetime = NumberRange.new(0.09),
			Speed = NumberRange.new(0),
			LockedToPart = true,
			ZOffset = 1,
		}),
		-- The last things to go: a few tiny glints.
		glints = emitter(TEXTURES.glint, {
			Color = ColorSequence.new(COLOURS.highlight, COLOURS.primary),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.25, 0.55),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Lifetime = NumberRange.new(0.26, 0.36),
			Speed = NumberRange.new(4, 9),
			SpreadAngle = Vector2.new(180, 180),
			Drag = 4,
			RotSpeed = NumberRange.new(-90, 90),
		}),
	}
end

local function emit(e: ParticleEmitter, n: number)
	e.TimeScale = 1 / CONFIG.timeScale
	e:Emit(n)
end

-- The silhouette lights up for `seconds`, then the Highlight is off again.
local function blink(state: State, colour: Color3, strength: number, seconds: number)
	local flash = state.flash
	state.flashes += 1
	local mine = state.flashes
	flash.FillColor = colour
	flash.FillTransparency = 1 - strength
	flash.OutlineTransparency = 0.1
	flash.Enabled = true
	tween(flash, seconds, { FillTransparency = HIDDEN, OutlineTransparency = HIDDEN })
	after(seconds, function()
		if state.flashes == mine then
			flash.Enabled = false
		end
	end)
end

-- Where on the body a hit landed, in the root's space, and the way out from the body there.
local function hitPoint(state: State, hitPosition: Vector3?): (Vector3, Vector3)
	local point = if hitPosition
		then state.root.CFrame:PointToObjectSpace(hitPosition)
		else state.centre + Vector3.new(0, 0.6, -state.size.Z / 2)
	local out = point - state.centre
	return point, if out.Magnitude > 0.01 then out.Unit else Vector3.new(0, 0, -1)
end

-- Round start or a refill: the outline glows once.
local function appear(state: State)
	blink(state, COLOURS.primary, 0.3, 0.3)
end

-- Normal damage: a small ring ripples out on the shield's surface where the hit landed, with a few sparks.
local function hit(state: State, hitPosition: Vector3?)
	if not closeEnough(state.root) then
		return
	end
	local point, out = hitPoint(state, hitPosition)
	local face = CFrame.lookAt(point + out * 0.25, point + out * 1.25)
	local ring = make("CylinderHandleAdornment", state.folder, {
		Name = "HitRipple",
		Adornee = state.root,
		CFrame = face,
		Height = 0.04,
		Radius = 0.3,
		InnerRadius = 0.12,
		Color3 = COLOURS.bright,
		Transparency = 0.05,
	})
	local radius = CONFIG.hitRippleRadius
	tween(ring, CONFIG.hitSeconds, { Radius = radius, InnerRadius = radius - 0.07 }, Enum.EasingStyle.Quint)
	tween(ring, CONFIG.hitSeconds, { Transparency = HIDDEN, Color3 = COLOURS.deep }, Enum.EasingStyle.Sine)
	after(CONFIG.hitSeconds, function()
		ring:Destroy()
	end)
	local fx = state.fx
	fx.anchor.CFrame = face
	fx.sparks.SpreadAngle = Vector2.new(50, 50)
	emit(fx.sparks, count(5))
	emit(fx.flash, 1)
end

-- An irregular triangle as two wedges: their places in the fragment's space, and their sizes.
local function triangle(a: Vector3, b: Vector3, c: Vector3): ({ CFrame }, { Vector3 })
	local ab, ac, bc = b - a, c - a, c - b
	local abd, acd, bcd = ab:Dot(ab), ac:Dot(ac), bc:Dot(bc)
	if abd > acd and abd > bcd then
		c, a = a, c
	elseif acd > bcd and acd > abd then
		a, b = b, a
	end
	ab, ac, bc = b - a, c - a, c - b
	local right = ac:Cross(ab).Unit
	local up = bc:Cross(right).Unit
	local back = bc.Unit
	local height = math.abs(ab:Dot(up))
	return {
		CFrame.fromMatrix((a + b) / 2, right, up, back),
		CFrame.fromMatrix((a + c) / 2, -right, up, -back),
	}, {
		Vector3.new(CONFIG.thickness, height, math.abs(ab:Dot(back))),
		Vector3.new(CONFIG.thickness, height, math.abs(ac:Dot(back))),
	}
end

-- Fragments spread over the shell (a spiral, so they cover front, sides and back), each lying on its surface.
local function makeFragments(state: State, parent: Instance, point: Vector3): { Fragment }
	local half = state.size / 2
	local n = count(CONFIG.fragments)
	local fragments: { Fragment } = {}
	for i = 1, n do
		local large = i <= math.min(CONFIG.largeFragments, n // 3)
		local y = (1 - 2 * (i - 0.5) / n) * 0.85
		local ring = math.sqrt(1 - y * y)
		local angle = i * 2.39996 + random:NextNumber(-0.3, 0.3)
		local direction = Vector3.new(ring * math.cos(angle), y, ring * math.sin(angle))
		local position = state.centre + direction * half
		local normal = (direction / half).Unit
		local size = between(if large then CONFIG.largeSize else CONFIG.smallSize)
		local turn = random:NextNumber(0, math.pi * 2)
		local corners = {}
		for corner, spread in { 0, random:NextNumber(1.7, 2.5), random:NextNumber(3.8, 4.6) } do
			local reach = size * random:NextNumber(0.45, 1) / 2
			corners[corner] = Vector3.new(math.cos(turn + spread) * reach, math.sin(turn + spread) * reach, 0)
		end
		local offsets, sizes = triangle(corners[1], corners[2], corners[3])
		local colour = if large
			then (if i % 2 == 0 then COLOURS.primary else COLOURS.deep)
			else (if i % 3 == 0 then COLOURS.primary else COLOURS.bright) -- no white: Neon blooms
		local wedges = {}
		for w = 1, 2 do
			wedges[w] = make("WedgePart", parent, {
				Name = "Fragment",
				Anchored = true,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
				CastShadow = false,
				Material = Enum.Material.Neon,
				Color = colour,
				Transparency = HIDDEN,
				Size = sizes[w],
			})
		end
		local away = position - point
		local velocity = (
			normal
			+ (if away.Magnitude > 0.01 then away.Unit else normal) * CONFIG.awayFromHit
			+ random:NextUnitVector() * 0.25
		).Unit * between(CONFIG.speed) * (if large then 0.7 else 1)
		local burstAt = CONFIG.burstAt + random:NextNumber(0, CONFIG.burstSpread)
		local fadeAt = CONFIG.fadeAt + random:NextNumber(0, 0.09)
		table.insert(fragments, {
			wedges = wedges,
			offsets = offsets,
			sizes = sizes,
			home = CFrame.lookAt(position, position + normal),
			velocity = velocity,
			axis = random:NextUnitVector(),
			spin = between(CONFIG.spin) * (if large then 0.6 else 1),
			sink = if large then 1 else 0.3,
			alpha = if large then random:NextNumber(0.35, 0.5) else random:NextNumber(0.12, 0.3),
			showAt = CONFIG.fractureAt + random:NextNumber(0, 0.025),
			burstAt = burstAt,
			fadeAt = fadeAt,
			goneAt = math.min(CONFIG.life, fadeAt + random:NextNumber(0.13, 0.2)),
		})
	end
	return fragments
end

-- Where one fragment is `t` seconds into the break: on the shell, then flying (fast, slowing, sinking, turning).
local function place(shatter: Shatter, fragment: Fragment, t: number)
	if t < fragment.showAt then
		return
	end
	local cf: CFrame
	if t < fragment.burstAt then
		cf = shatter.root.CFrame * fragment.home
	else
		local from = fragment.from or shatter.root.CFrame
		fragment.from = from
		local u = t - fragment.burstAt
		local travel = (1 - math.exp(-CONFIG.drag * u)) / CONFIG.drag
		local position = from * fragment.home.Position
			+ from:VectorToWorldSpace(fragment.velocity) * travel
			- Vector3.new(0, CONFIG.gravity * fragment.sink * u * u / 2, 0)
		local turned = fragment.spin * (1 - math.exp(-3 * u)) / 3
		cf = CFrame.new(position) * from.Rotation * fragment.home.Rotation * CFrame.fromAxisAngle(fragment.axis, turned)
	end
	local fade = math.clamp((t - fragment.fadeAt) / (fragment.goneAt - fragment.fadeAt), 0, 1)
	fade = fade * fade * (3 - 2 * fade)
	-- Snaps in a little small while it is still on the shell, shrinks as it fades.
	local grow = math.clamp((t - fragment.showAt) / 0.03, 0, 1)
	local scale = (0.8 + 0.2 * grow) * (1 - 0.65 * fade)
	for w, wedge in fragment.wedges do
		wedge.Size = fragment.sizes[w] * scale
		wedge.CFrame = cf * CFrame.new(fragment.offsets[w].Position * scale) * fragment.offsets[w].Rotation
		wedge.Transparency = fragment.alpha + (1 - fragment.alpha) * fade
	end
end

local function step()
	for i = #shatters, 1, -1 do
		local shatter = shatters[i]
		local t = (os.clock() - shatter.started) / CONFIG.timeScale
		if t >= CONFIG.life then
			shatter.folder:Destroy()
			table.remove(shatters, i)
		else
			for _, fragment in shatter.fragments do
				place(shatter, fragment, t)
			end
		end
	end
	if #shatters == 0 and stepping then
		stepping:Disconnect()
		stepping = nil
	end
end

-- breaking = the break keeps the emitters and the chip for its last beat and cleans them up itself.
local function removeState(character: Model, breaking: boolean?)
	local state = states[character]
	if state then
		states[character] = nil
		state.destroying:Disconnect()
		state.folder:Destroy()
		if not breaking then
			state.fx.anchor:Destroy()
			if state.chip then
				state.chip.gui:Destroy()
			end
		end
	end
end

local function breakShield(character: Model, state: State, hitPosition: Vector3?)
	local root, flash, chip, fx = state.root, state.flash, state.chip, state.fx
	if not root.Parent then
		removeState(character) -- the body is already gone (fell into the void): nothing to shatter on
		return
	end
	local point, out = hitPoint(state, hitPosition)
	-- What the break leaves on the body outlives the state for under a second.
	local debris = make("Folder", root, { Name = "ShieldPopFxBreak" })
	flash.Parent = debris
	fx.anchor.Parent = debris
	removeState(character, true)
	after(CONFIG.life + 0.4, function()
		debris:Destroy()
	end)

	-- Impact: the silhouette flashes cyan (the character stays readable) with a hot spot where the hit landed.
	blink(state, COLOURS.bright, CONFIG.flashStrength, 0.14)
	if chip then
		breakChip(chip)
	end
	if not closeEnough(root) then
		return
	end
	fx.anchor.CFrame = CFrame.lookAt(point + out * 0.25, point + out * 1.25)
	emit(fx.flash, 1)

	-- The thin shell shows for a moment, then runs outward as the ripple.
	local shell = make("Part", nil, {
		Name = "Shell",
		Material = Enum.Material.ForceField,
		Color = COLOURS.primary,
		Transparency = 1 - CONFIG.shellStrength,
		Size = state.size,
		CFrame = root.CFrame * CFrame.new(state.centre),
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Massless = true,
	})
	make("SpecialMesh", shell, { MeshType = Enum.MeshType.Sphere })
	make("WeldConstraint", shell, { Part0 = root, Part1 = shell })
	shell.Parent = debris
	after(CONFIG.burstAt, function()
		tween(shell, 0.2, { Size = state.size * CONFIG.rippleGrow }, Enum.EasingStyle.Quint)
		tween(shell, 0.2, { Transparency = HIDDEN }, Enum.EasingStyle.Sine)
		fx.anchor.CFrame = CFrame.lookAt(state.centre, state.centre + out)
		fx.sparks.SpreadAngle = Vector2.new(180, 180)
		emit(fx.sparks, count(8))
	end)
	after(CONFIG.fadeAt - 0.06, function()
		emit(fx.glints, count(5))
	end)

	-- Fragments live in the world (they fly free of the body), anchored, moved by the one loop.
	local folder = make("Folder", Workspace, { Name = "ShieldPopFxFragments" })
	table.insert(shatters, {
		root = root,
		started = os.clock(),
		fragments = makeFragments(state, folder, point),
		folder = folder,
	})
	if not stepping then
		stepping = RunService.Heartbeat:Connect(step)
	end
end

local function create(character: Model, root: BasePart): State
	local folder = make("Folder", root, { Name = "ShieldPopFx" })
	local size, centre = bodySize(character, root)
	local flash = make("Highlight", folder, {
		Name = "ShieldFlash",
		Adornee = character,
		DepthMode = Enum.HighlightDepthMode.Occluded, -- never through walls
		OutlineColor = COLOURS.highlight,
		Enabled = false,
	}) :: Highlight
	local state: State = {
		folder = folder,
		root = root,
		flash = flash,
		flashes = 0,
		size = size,
		centre = centre,
		fx = makeEmitters(root),
		left = 0,
		chip = nil,
		destroying = character.Destroying:Connect(function()
			removeState(character)
		end),
	}
	states[character] = state
	return state
end

-- The one entry point: the shield this character has now. hitPosition (world) is where the hit landed.
function ShieldPopFx.set(character: Model, shieldLeft: number, hitPosition: Vector3?, chipParent: Instance?)
	local state = states[character]
	local event = ShieldPopFx.eventFor(if state then state.left else nil, shieldLeft)
	if not state then
		local root = character:FindFirstChild("HumanoidRootPart")
		if event ~= "appear" or not (root and root:IsA("BasePart")) then
			return
		end
		state = create(character, root)
	end
	state.left = math.max(shieldLeft, 0)
	local chip = state.chip
	if chip then
		tween(chip.shown, 0.25, { Value = state.left })
	elseif chipParent and event ~= "break" then
		chip = makeChip(chipParent)
		chip.shown.Value = state.left
		state.chip = chip
	end
	if event == "break" then
		breakShield(character, state, hitPosition) -- once: the state is gone after it
	elseif event == "appear" then
		appear(state)
	elseif event == "hit" then
		hit(state, hitPosition)
		if chip then
			shakeChip(chip)
		end
	end
end

-- Round end or respawn: remove the flash and the chip at once, no shatter.
function ShieldPopFx.clear(character: Model)
	removeState(character)
end

function ShieldPopFx.shieldLeft(character: Model): number
	local state = states[character]
	return if state then state.left else 0
end

function ShieldPopFx.isActive(character: Model): boolean
	return states[character] ~= nil
end

function ShieldPopFx.chipText(parent: Instance): string?
	local chip = parent:FindFirstChild("ShieldChip")
	local label = chip and chip:FindFirstChild("Amount", true)
	return if label and label:IsA("TextLabel") then label.Text else nil
end

return ShieldPopFx
