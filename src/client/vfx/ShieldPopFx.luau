--!strict
-- Bubble Wrap Armor's shield pop (#15). A thin layer of energy round the body that is invisible while it is up,
-- ripples where a hit lands, and breaks once (timing from the Blender shard pass, 0.56 s):
--   0.00 impact: a cyan flash on the silhouette, the shell shows and white cracks spread from the hit
--   0.09 the shell and cracks go; 8 curved glass shards (meshes) jump out from where they sat on it
--   0.14 they tumble down under gravity, each at its own moment
--   0.36 they land in a ring 2.8 to 3.6 studs out, bounce once and settle flat
--   0.44 they darken, shrink 15% and fade; all gone at 0.56
-- The player with the card gets a HUD chip with the exact number.
-- Display only: call ShieldPopFx.set(character, shieldLeft, hitPosition?, chipParent?) at round start and after every
-- hit with the server's number (CardBuild.roundStartShield, then the shieldLeft from CardBuild.absorb). Pass
-- chipParent (the PlayerGui) for your own character only.
-- No physics: shards are anchored parts moved by one Heartbeat loop from the elapsed time (same motion at any
-- frame rate); nothing exists on the body while the shield is idle except one disabled Highlight.
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Cards = require(ReplicatedStorage.Shared.Cards)
local BuffRow = require(script.Parent.BuffRow)
local HitSheet = require(script.Parent.HitSheet)

local ShieldPopFx = {}

-- Everything to tune is here. Times are seconds from the break.
local CONFIG = {
	colours = {
		primary = Color3.fromRGB(70, 207, 255), -- #46CFFF
		bright = Color3.fromRGB(131, 234, 255), -- #83EAFF
		deep = Color3.fromRGB(37, 139, 255), -- #258BFF
		highlight = Color3.fromRGB(224, 252, 255), -- #E0FCFF
	},
	-- Group-owned uploads (Risotto Games), 2026-12-15: the crack sheet and the 8 shard meshes from the Blender pass.
	cracksImage = "rbxassetid://88122692157399",
	shardMeshes = {
		"rbxassetid://137745517288245",
		"rbxassetid://78997550191466",
		"rbxassetid://82876613169821",
		"rbxassetid://138156584957011",
		"rbxassetid://136739677805839",
		"rbxassetid://72842869510693",
		"rbxassetid://109627959242204",
		"rbxassetid://138534101640347",
	}, -- phones get 60%
	shardScale = 1.25, -- the meshes are 0.3 to 1.6 studs; this reads on a phone at play distance
	shardAlpha = 0.15,
	cracksSize = NumberRange.new(0.6, 2.8), -- studs across, from the hit outward
	burstAt = 0.09, -- shell and cracks gone, shards out
	fallAt = 0.14,
	landAt = 0.36,
	settleAt = 0.44,
	life = 0.56,
	stagger = 0.03, -- shards leave and land within this window, not all at once
	pop = 0.8, -- studs a shard jumps out from the shell before it falls
	landRadius = NumberRange.new(2.8, 3.6), -- from the body's centre
	bounce = 0.18,
	spin = NumberRange.new(6, 12), -- radians per second while it falls
	flashStrength = 0.6, -- how strongly the silhouette lights up (1 hides the character)
	shellStrength = 0.4, -- keep it subtle: a hint of the shell, not a bubble
	rippleGrow = 1.45,
	hitRippleRadius = 1.7, -- normal damage: a ring where the hit landed
	hitRippleWidth = 0.24, -- thick enough to read on a phone at play distance
	hitFlashSeconds = 0.06, -- the bright core at the hit point, before the ring runs out
	hitSeconds = 0.18,
	-- Rapid fire (up to ~10 hits a second from several shooters): hits this close together merge into one ripple, the
	-- bright core and the chip shake wait at least flashGap, and while hits keep coming the ripple is small and quick.
	hitGap = 0.12,
	flashGap = 0.25,
	sprayRippleRadius = 0.45,
	spraySeconds = 0.16,
	timeScale = 1, -- 10 plays everything in slow motion, for tuning
	icon = "", -- the chip's picture; empty = the card's own `image` (#10), and a drawn shield until it has one
}
ShieldPopFx.CONFIG = CONFIG
local COLOURS = CONFIG.colours

-- Style sheet ink and panel for the chip (vault "Bonk Deck Art Direction", Chosen).
local INK = Color3.fromRGB(26, 26, 46)
local WHITE = Color3.fromRGB(255, 255, 255)

-- White sprites from the LihFolk Asset Pack (licensed), uploaded 2026-12-13; tinted here.
local TEXTURES = {
	spark = "rbxassetid://78038376839634", -- spark_streak
	flash = "rbxassetid://71753601202378", -- flash_hot
	glint = "rbxassetid://131000957970527", -- glint_star4
}

local DECORATION_DISTANCE = 160 -- others' shards and sparks skip past this (vault VFX Kit distances)
local HIDDEN = 1

type Chip = {
	gui: ScreenGui,
	label: TextLabel,
	frame: Frame,
	slot: Frame,
	icon: Frame,
	shown: NumberValue,
	bounce: UIScale,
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
	lastHit: number, -- os.clock() of the last hit that drew a ripple
	lastFlash: number, -- os.clock() of the last bright core and chip shake
	ripple: Instance?, -- the one live ripple: a new hit replaces it
	chip: Chip?,
	destroying: RBXScriptConnection,
}
-- One shard of the shell. Its whole path is fixed at the break, in world space (it flies free of the body).
type Shard = {
	part: Part,
	mesh: SpecialMesh,
	colour: Color3,
	from: Vector3, -- where it sat on the shell
	popTo: Vector3, -- where the jump out ends and the fall starts
	landOn: Vector3, -- on the floor
	flying: CFrame, -- its rotation on the shell (lying on the surface)
	rest: CFrame, -- its rotation lying flat on the floor
	axis: Vector3,
	spin: number,
	delay: number,
}
type Shatter = { started: number, shards: { Shard }, folder: Folder }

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

-- The card's picture (greyed when cracked), or a shield drawn from frames (flat top, pointed bottom; ink copy
-- underneath as the outline) until the card has one. Cracks go over either.
local function shieldIcon(parent: Instance, cracked: boolean): Frame
	local card = Cards.get("BubbleWrapArmor")
	local image = if CONFIG.icon ~= "" then CONFIG.icon else card and card.image
	local icon = make("Frame", parent, { Name = "Icon", BackgroundTransparency = 1, Size = UDim2.fromScale(1, 1) })
	make("UIAspectRatioConstraint", icon, {})
	if image then
		-- A soft ink copy behind the picture, so it holds on a bright floor or sky without a box.
		for _, shadow in { true, false } do
			make("ImageLabel", icon, {
				Name = if shadow then "Shadow" else "Art",
				BackgroundTransparency = 1,
				Image = image,
				ImageColor3 = if shadow then INK elseif cracked then Color3.fromRGB(140, 140, 150) else WHITE,
				ImageTransparency = if shadow then 0.45 else 0,
				ScaleType = Enum.ScaleType.Fit,
				Position = if shadow then UDim2.fromOffset(1.5, 2) else UDim2.new(),
				Size = UDim2.fromScale(1, 1),
				ZIndex = if shadow then 1 else 2,
			})
		end
	end
	for layer, grow in (if image then {} else { 0.14, 0 }) :: { number } do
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
	local broken = parent:FindFirstChild("ShieldChipOut")
	if broken then
		broken:Destroy() -- a new shield came while the last one's 0 still showed
	end
	local gui = make("ScreenGui", nil, {
		Name = "ShieldChip",
		ResetOnSpawn = false,
		ScreenInsets = Enum.ScreenInsets.CoreUISafeInsets,
		DisplayOrder = 5,
	})
	-- An icon and its number by the health bar, after the streak's (BuffRow). Kept small: clamp(short side / 720,
	-- 0.85, 1).
	local holder = make("Frame", gui, {
		Name = "Holder",
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(72, 30),
	})
	local deviceScale = make("UIScale", holder, {})
	local function rescale()
		local short = math.min(gui.AbsoluteSize.X, gui.AbsoluteSize.Y)
		deviceScale.Scale = if short > 0 then math.clamp(short / 720, 0.85, 1) else 1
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
			BackgroundTransparency = 1, -- no box: the icon and the outlined number read on their own
		})
	)
	local slot = make("Frame", frame, {
		Name = "IconSlot",
		BackgroundTransparency = 1,
		Position = UDim2.fromOffset(5, 4),
		Size = UDim2.fromOffset(22, 22),
	})
	local label = make("TextLabel", frame, {
		Name = "Amount",
		BackgroundTransparency = 1,
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 31, 0.5, 0),
		Size = UDim2.new(1, -35, 1, 0),
		Font = Enum.Font.FredokaOne,
		TextSize = 18,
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
	BuffRow.attach(gui, holder, parent, "ShieldChip")
	return {
		gui = gui,
		label = label,
		frame = frame,
		slot = slot,
		icon = shieldIcon(slot, false),
		shown = shown,
		bounce = make("UIScale", slot, {}),
	}
end

local function shakeChip(chip: Chip)
	chip.frame.Position = UDim2.new(0.5, 4, 0.5, 0)
	tween(chip.frame, 0.25, { Position = UDim2.fromScale(0.5, 0.5) }, Enum.EasingStyle.Elastic)
end

-- The glass that flies off the icon on a break: in first person it is the only glass you see of your own shield.
local CHIP_SHARDS = {
	{ size = 12, way = Vector2.new(-14, -10), turn = -38, colour = COLOURS.primary },
	{ size = 10, way = Vector2.new(6, -15), turn = 46, colour = WHITE },
	{ size = 8, way = Vector2.new(-5, 12), turn = 62, colour = COLOURS.deep },
}

local function chipShards(chip: Chip)
	if GuiService.ReducedMotionEnabled then
		return
	end
	local middle = chip.slot.Position + UDim2.fromOffset(chip.slot.Size.X.Offset / 2, chip.slot.Size.Y.Offset / 2)
	for _, shard in CHIP_SHARDS do
		local image = make(
			"ImageLabel",
			chip.frame,
			centred({
				Name = "Shard",
				Position = middle,
				Size = UDim2.fromOffset(shard.size, shard.size),
				BackgroundTransparency = 1,
				Image = HitSheet.IMAGE,
				ImageRectOffset = HitSheet.Shard.offset,
				ImageRectSize = HitSheet.Shard.size,
				ImageColor3 = shard.colour,
				ZIndex = 4,
			})
		)
		local to = middle + UDim2.fromOffset(shard.way.X, shard.way.Y)
		tween(image, 0.32, { Position = to, Rotation = shard.turn }, Enum.EasingStyle.Cubic)
	end
end

-- Break: the icon takes the impact (1 -> 1.3 -> 0.92 -> 1) and cracks, the number says 0 from the first frame (a count
-- down would promise a shield you no longer have), and it all fades from 0.32 to 0.56 s.
local function breakChip(chip: Chip)
	chip.gui.Name = "ShieldChipOut"
	chip.shown:Destroy() -- with any count still running
	chip.label.Text = "0"
	local pop = make("UIScale", chip.label, {})
	tween(pop, 0.06, { Scale = 1.2 })
	after(0.06, function()
		tween(pop, 0.1, { Scale = 1 }, Enum.EasingStyle.Cubic)
	end)
	chip.bounce.Scale = 1.3
	tween(chip.bounce, 0.1, { Scale = 0.92 })
	after(0.1, function()
		tween(chip.bounce, 0.12, { Scale = 1 })
	end)
	after(0.05, function()
		chip.icon:Destroy()
		chip.icon = shieldIcon(chip.slot, true)
	end)
	chipShards(chip)
	shakeChip(chip)
	after(0.32, function()
		for _, thing in chip.frame:GetDescendants() do
			if thing:IsA("ImageLabel") then
				tween(thing, 0.24, { ImageTransparency = 1 }, Enum.EasingStyle.Linear)
			elseif thing:IsA("TextLabel") then
				tween(thing, 0.24, { TextTransparency = 1, TextStrokeTransparency = 1 }, Enum.EasingStyle.Linear)
			elseif thing:IsA("Frame") then
				tween(thing, 0.24, { BackgroundTransparency = 1 }, Enum.EasingStyle.Linear)
			end
		end
	end)
	after(0.56, function()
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

-- Normal damage: a ring ripples out on the shield's surface where the hit landed, with a bright core and a few sparks.
-- Sprayed (another hit only just before): one small, quick ripple and no core, so it never strobes or hides the body.
local function hit(state: State, hitPosition: Vector3?, sprayed: boolean, flash: boolean)
	if not closeEnough(state.root) then
		return
	end
	if state.ripple then
		state.ripple:Destroy() -- one live ripple per shield, whoever is shooting
	end
	local point, out = hitPoint(state, hitPosition)
	local face = CFrame.lookAt(point + out * 0.25, point + out * 1.25)
	local ring = make("CylinderHandleAdornment", state.folder, {
		Name = "HitRipple",
		Adornee = state.root,
		CFrame = face,
		Height = 0.04,
		Radius = 0.3,
		InnerRadius = 0.06,
		Color3 = COLOURS.highlight,
		Transparency = 0,
	})
	state.ripple = ring
	local radius = if sprayed then CONFIG.sprayRippleRadius else CONFIG.hitRippleRadius
	local seconds = if sprayed then CONFIG.spraySeconds else CONFIG.hitSeconds
	local width = math.min(CONFIG.hitRippleWidth, radius * 0.4)
	tween(ring, seconds, { Radius = radius, InnerRadius = radius - width }, Enum.EasingStyle.Quint)
	tween(ring, seconds, { Transparency = HIDDEN, Color3 = COLOURS.deep }, Enum.EasingStyle.Sine)
	after(seconds, function()
		ring:Destroy()
	end)
	local fx = state.fx
	fx.anchor.CFrame = face
	fx.sparks.SpreadAngle = Vector2.new(50, 50)
	emit(fx.sparks, count(if sprayed then 2 else 5))
	if flash then
		local core = make("SphereHandleAdornment", state.folder, {
			Name = "HitFlash",
			Adornee = state.root,
			CFrame = face,
			Radius = 0.45,
			Color3 = COLOURS.highlight,
			Transparency = 0,
		})
		tween(core, CONFIG.hitFlashSeconds, { Radius = 0.1, Transparency = 1 }, Enum.EasingStyle.Quad)
		after(CONFIG.hitFlashSeconds, function()
			core:Destroy()
		end)
		emit(fx.flash, 1)
	end
end

-- The shards start spread over the shell (a spiral, so they cover front, sides and back) and each lands on the floor
-- straight out from where it sat. One raycast per shard finds the floor; with none below, they stop at foot level.
local function makeShards(state: State, character: Model, parent: Instance): { Shard }
	local root = state.root
	local half = state.size / 2
	local feet = root.Position.Y + state.centre.Y - half.Y + 0.2
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = { character, parent }
	params.RespectCanCollide = true -- land on floors, not on trigger zones
	local n = math.min(count(#CONFIG.shardMeshes), #CONFIG.shardMeshes)
	local shards: { Shard } = {}
	for i = 1, n do
		local y = (1 - 2 * (i - 0.5) / n) * 0.7
		local ring = math.sqrt(1 - y * y)
		local angle = i * 2.39996 + random:NextNumber(-0.3, 0.3)
		local direction = Vector3.new(ring * math.cos(angle), y, ring * math.sin(angle))
		local from = root.CFrame * (state.centre + direction * half)
		local normal = root.CFrame:VectorToWorldSpace((direction / half).Unit)
		local flat = Vector3.new(normal.X, 0, normal.Z)
		flat = if flat.Magnitude > 0.05 then flat.Unit else Vector3.new(math.cos(angle), 0, math.sin(angle))
		local ground = Vector3.new(root.Position.X, 0, root.Position.Z) + flat * between(CONFIG.landRadius)
		local below =
			Workspace:Raycast(Vector3.new(ground.X, root.Position.Y + 1, ground.Z), Vector3.new(0, -40, 0), params)
		local side = normal:Cross(Vector3.yAxis)
		side = if side.Magnitude > 0.05 then side.Unit else Vector3.xAxis
		local colour = if i % 2 == 0 then COLOURS.bright else COLOURS.primary
		local part = make("Part", parent, {
			Name = "Shard",
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			CastShadow = false,
			Material = Enum.Material.Neon,
			Color = colour,
			Transparency = HIDDEN,
			Size = Vector3.new(1, 0.2, 1),
			CFrame = CFrame.new(from),
		})
		local mesh = make("SpecialMesh", part, {
			MeshType = Enum.MeshType.FileMesh,
			MeshId = CONFIG.shardMeshes[(i - 1) % #CONFIG.shardMeshes + 1],
			Scale = Vector3.one * CONFIG.shardScale,
		})
		table.insert(shards, {
			part = part,
			mesh = mesh,
			colour = colour,
			from = from,
			popTo = from + normal * CONFIG.pop,
			landOn = Vector3.new(ground.X, if below then below.Position.Y + 0.05 else feet, ground.Z),
			flying = CFrame.fromMatrix(Vector3.zero, side, normal), -- the mesh is thin along its Y
			rest = CFrame.Angles(0, random:NextNumber(0, math.pi * 2), 0),
			axis = random:NextUnitVector(),
			spin = between(CONFIG.spin) * (if random:NextNumber() < 0.5 then -1 else 1),
			delay = (i - 1) / math.max(n - 1, 1) * CONFIG.stagger,
		})
	end
	return shards
end

-- Where one shard is `t` seconds into the break: hidden, jumping out, falling, bouncing flat, then fading.
local function place(shard: Shard, t: number)
	local s = t - shard.delay
	if s < CONFIG.burstAt then
		return
	end
	local flown = math.min(s, CONFIG.landAt) - CONFIG.burstAt
	local tumble = shard.flying * CFrame.fromAxisAngle(shard.axis, shard.spin * flown)
	local position, rotation = shard.landOn, tumble
	if s < CONFIG.fallAt then
		local u = (s - CONFIG.burstAt) / (CONFIG.fallAt - CONFIG.burstAt)
		position = shard.from:Lerp(shard.popTo, 1 - (1 - u) * (1 - u))
	elseif s < CONFIG.landAt then
		local u = (s - CONFIG.fallAt) / (CONFIG.landAt - CONFIG.fallAt)
		local across = shard.popTo:Lerp(shard.landOn, u)
		position = Vector3.new(across.X, shard.popTo.Y + (shard.landOn.Y - shard.popTo.Y) * u * u, across.Z) -- gravity
	else
		local b = math.clamp((s - CONFIG.landAt) / math.max(CONFIG.settleAt - CONFIG.landAt - shard.delay, 1e-3), 0, 1)
		position = shard.landOn + Vector3.new(0, CONFIG.bounce * math.sin(math.pi * b) * (1 - b), 0)
		rotation = tumble:Lerp(shard.rest, b * b * (3 - 2 * b))
	end
	local fade = math.clamp((t - CONFIG.settleAt) / (CONFIG.life - CONFIG.settleAt), 0, 1)
	shard.part.CFrame = CFrame.new(position) * rotation
	shard.part.Transparency = CONFIG.shardAlpha + (1 - CONFIG.shardAlpha) * fade
	shard.part.Color = shard.colour:Lerp(COLOURS.deep, fade)
	shard.mesh.Scale = Vector3.one * CONFIG.shardScale * (1 - 0.15 * fade)
end

local function step()
	for i = #shatters, 1, -1 do
		local shatter = shatters[i]
		local t = (os.clock() - shatter.started) / CONFIG.timeScale
		if t >= CONFIG.life then
			shatter.folder:Destroy()
			table.remove(shatters, i)
		else
			for _, shard in shatter.shards do
				place(shard, t)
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
	flash.Parent = debris -- the emitters' Attachment stays on the root: it only emits on a part
	removeState(character, true)
	after(CONFIG.life + 0.4, function()
		debris:Destroy()
		fx.anchor:Destroy()
	end)

	-- Impact: the silhouette flashes cyan (the character stays readable) with a hot spot where the hit landed.
	blink(state, COLOURS.bright, CONFIG.flashStrength, 0.14)
	if chip then
		breakChip(chip)
	end
	if not closeEnough(root) then
		return
	end
	local face = CFrame.lookAt(point + out * 0.25, point + out * 1.25)
	fx.anchor.CFrame = face
	emit(fx.flash, 1)

	-- Cracks spread from the hit over the shell, which shows for a moment.
	local cracks = make("ImageHandleAdornment", debris, {
		Name = "Cracks",
		Adornee = root,
		CFrame = face,
		Image = CONFIG.cracksImage,
		Color3 = COLOURS.highlight,
		Size = Vector2.one * CONFIG.cracksSize.Min,
	})
	tween(cracks, CONFIG.burstAt, { Size = Vector2.one * CONFIG.cracksSize.Max }, Enum.EasingStyle.Quint)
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
	-- The shell and cracks go as the shards leave it.
	local gone = CONFIG.fallAt - CONFIG.burstAt
	after(CONFIG.burstAt, function()
		tween(shell, gone, { Size = state.size * CONFIG.rippleGrow, Transparency = HIDDEN }, Enum.EasingStyle.Quint)
		tween(cracks, gone, { Transparency = HIDDEN })
		fx.anchor.CFrame = CFrame.lookAt(state.centre, state.centre + out)
		fx.sparks.SpreadAngle = Vector2.new(180, 180)
		emit(fx.sparks, count(8))
	end)
	after(CONFIG.landAt, function()
		emit(fx.glints, count(5)) -- a few glints as the shards hit the floor
	end)

	-- Shards live in the world (they fly free of the body), anchored, moved by the one loop.
	local folder = make("Folder", Workspace, { Name = "ShieldPopFxFragments" })
	table.insert(shatters, {
		started = os.clock(),
		shards = makeShards(state, character, folder),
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
		lastHit = 0,
		lastFlash = 0,
		ripple = nil,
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
	if chip and event ~= "break" then
		tween(chip.shown, 0.25, { Value = state.left })
	elseif chipParent and event ~= "break" then
		local made = makeChip(chipParent)
		made.shown.Value = state.left
		state.chip, chip = made, made
	end
	if event == "break" then
		breakShield(character, state, hitPosition) -- once: the state is gone after it
	elseif event == "appear" then
		appear(state)
	elseif event == "hit" then
		-- Sprayed: the number keeps counting every hit; ripples merge within hitGap, cores and shakes wait flashGap.
		local now = os.clock()
		local since = (now - state.lastHit) / CONFIG.timeScale
		if since >= CONFIG.hitGap then
			local flash = (now - state.lastFlash) / CONFIG.timeScale >= CONFIG.flashGap
			state.lastHit = now
			if flash then
				state.lastFlash = now
			end
			hit(state, hitPosition, since < CONFIG.flashGap, flash)
			if chip and flash then
				shakeChip(chip)
			end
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
