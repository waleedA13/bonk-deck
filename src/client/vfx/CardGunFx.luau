--!strict
-- A played card changes the gun for as long as it works (#138): Extra Crispy fries it (crust, cooling cracks, a flame on
-- the muzzle), Bigger Mag bolts a fat magazine under it. The same change shows on your own gun and on other players', so
-- they can see what they are up against. The flame is solid pieces, so it has a front, a side and a back. CardGunLook has
-- the times; the kick is the Viewmodel's.
--   * Models come from ReplicatedStorage.CardModels: `<weapon>Fried` and `BigMag` (a part `Mesh`, and `Bolt1`...
--     with +Y out of the socket), each with its pivot on the gun's grip; `Flame` (`Core`, `Tongue1` to `3` round it from
--     +Z, `Tip1`, `Tip2`), its pivot at the root. Off (`ready`) without them or their pictures.
--   * Seven more cards only flash the gun here; what they leave on it is CardPieceFx's (CardWearLook).
--   * Nothing here moves or blocks the gun: it follows `gun()`, asked every frame, through swaps and respawns. Players
--     and bots go by combatant id (Fighters), so a change outlives the body.
--   * Phones get no smoke, steam, light or soft fire and fewer bits. Reduce Motion: no white frames, no bits, a calm flame.
-- Spec: tests/unit/client/vfx/CardGunFx.spec.luau
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CardGunLook = require(script.Parent.CardGunLook)
local CardPieceFx = require(script.Parent.CardPieceFx)
local VfxBudget = require(script.Parent.VfxBudget)

local CardGunFx = {}

-- Empty until uploaded: a card with an empty picture stays off.
CardGunFx.Images = {
	flame = "", -- 4 x 4 flipbook, one 0.8 s loop
	puff = "",
	crumb = "",
	spark = "",
}

local STEP = "CardGunFx"
local WORLD_FLAME = 1.3 -- on another player's gun, this many times yours, so both read across the map
local WORLD_MAGAZINE = 0.95
-- Your own arm hides a magazine that hangs straight down (58% of it shows). In your own view it leans out to the left
-- with its star towards you (88%), and stays under the crosshair.
local OWN_FORWARD = 0.25
local OWN_LEAN = CFrame.Angles(0, 0, math.rad(-35)) * CFrame.Angles(0, math.rad(30), 0)
local FLAME = 1.6 -- the soft fire's Size, in the gun's own studs
-- The fire's root is 0.38 of the picture under its middle, and Studio draws a particle twice its Size across (measured)
local FLAME_ROOT = 0.76
local HOTTEST = 6 -- the cracks' EmissiveStrength at full heat
local BOLT_OUT = 0.4 -- studs a bolt starts out of its socket
local TIP_RISE = 0.62 -- studs a loose tip flies
local ROLL = math.rad(60) -- the tongues' turn round the core, a second
local TRAIL = math.rad(16) -- the furthest the flame hangs back when the gun moves
local INK = Color3.fromHex("1A1A2E")
local WARM = Color3.fromHex("FF9A3C")

-- Most live particles at once. `phone` 0: not on phones.
type Layer = { name: string, pc: number, phone: number }
local LAYERS: { [string]: { Layer } } = {
	ExtraCrispy = {
		{ name = "flame", pc = 3, phone = 0 }, -- soft fire over the solid one
		{ name = "whoosh", pc = 1, phone = 0 },
		{ name = "embers", pc = 14, phone = 6 },
		{ name = "smoke", pc = 5, phone = 0 },
		{ name = "crumbs", pc = 12, phone = 6 },
		{ name = "steam", pc = 3, phone = 0 },
	},
	BiggerMag = {
		{ name = "sparks", pc = 16, phone = 8 },
		{ name = "dust", pc = 4, phone = 3 },
	},
}
local NEEDS = { ExtraCrispy = { "flame", "puff", "crumb", "spark" }, BiggerMag = { "puff", "spark" } }
-- One-shot layers and when they go off
local BURSTS: { [string]: { [string]: number } } = {
	ExtraCrispy = {
		whoosh = CardGunLook.REVEAL,
		crumbs = CardGunLook.CONTACT + 0.1,
		steam = CardGunLook.CONTACT + 0.25,
	},
	BiggerMag = { sparks = CardGunLook.LOCK, dust = CardGunLook.CONTACT + 0.25 },
}
-- Layers that burn on, and from when (the whoosh covers the start)
local BURNS: { [string]: number } =
	{ flame = CardGunLook.REVEAL + 0.25, embers = CardGunLook.REVEAL, smoke = CardGunLook.REVEAL + 0.25 }

type Change = {
	cardId: string,
	own: boolean,
	calm: boolean,
	from: number, -- os.clock() of the look's zero
	gun: () -> Model?,
	on: Model?, -- the gun it is on now
	hidden: { [BasePart]: number }, -- the plain gun's parts under the fried one, and their own transparency
	model: Model?,
	rest: { [BasePart]: { cframe: CFrame, size: Vector3 } }, -- in the grip's space, at the gun's scale
	rig: Part?,
	flame: { [string]: { part: BasePart, at: Vector3, size: Vector3 } }, -- the solid flame, from its root
	root: Vector3?, -- where the flame's root was last frame, and when
	seen: number,
	hang: Vector3, -- the way the flame leans, its length the angle
	emitters: { [string]: ParticleEmitter },
	light: PointLight?,
	highlight: Highlight?,
	done: { [string]: boolean },
}
local changes: { [number]: { [string]: Change } } = {} -- by combatant id

local function touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

local function template(name: string): Model?
	local folder = ReplicatedStorage:FindFirstChild("CardModels")
	local model = folder and folder:FindFirstChild(name)
	return if model and model:IsA("Model") then model else nil
end

function CardGunFx.ready(cardId: string): boolean
	local needs = NEEDS[cardId]
	if needs == nil then
		return CardPieceFx.hasWorn(cardId)
	end
	for _, name in needs do
		if CardGunFx.Images[name] == "" then
			return false
		end
	end
	if cardId == "BiggerMag" then
		return template("BigMag") ~= nil
	end
	return template("ChickenBlasterFried") ~= nil and template("Flame") ~= nil
end

function CardGunFx.live(cardId: string, phone: boolean): number
	local total = 0
	for _, layer in LAYERS[cardId] do
		total += if phone then layer.phone else layer.pc
	end
	return total
end

local function curve(...: { number }): NumberSequence
	local keys = {}
	for _, key in { ... } do
		table.insert(keys, NumberSequenceKeypoint.new(key[1], key[2]))
	end
	return NumberSequence.new(keys)
end

-- One layer's emitter. `s` is studs per gun stud: every size and speed is in the gun's own studs.
local function emitter(name: string, s: number, count: number, change: Change): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.Name = name
	e.Enabled = false
	e.LightInfluence = 0
	e.EmissionDirection = Enum.NormalId.Top
	e.LockedToPart = change.own -- in your hands the bits stay with the gun as you run
	local function size(...: { number })
		local keys = {}
		for i, key in { ... } do
			keys[i] = { key[1], key[2] * s }
		end
		e.Size = curve(table.unpack(keys))
	end
	if name == "flame" or name == "whoosh" then
		local whoosh = name == "whoosh"
		e.LockedToPart = true
		e.Orientation = Enum.ParticleOrientation.FacingCameraWorldUp
		e.Speed = NumberRange.new(0)
		e.LightEmission = 0.35
		e.Lifetime = NumberRange.new(0.8)
		e.Texture = CardGunFx.Images.flame
		e.FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4
		e.FlipbookMode = Enum.ParticleFlipbookMode.Loop
		e.FlipbookFramerate = NumberRange.new(20)
		local big = FLAME * (if change.own then 1 else WORLD_FLAME)
		if whoosh then
			size({ 0, big * 0.3 }, { 0.2, big * 1.3 }, { 0.5, big }, { 1, big })
			e.Transparency = curve({ 0, 0.4 }, { 0.6, 0.6 }, { 1, 1 })
		else
			size({ 0, big }, { 1, big })
			e.Transparency = curve({ 0, 1 }, { 0.3, 0.7 }, { 0.7, 0.7 }, { 1, 1 })
		end
	elseif name == "embers" then
		e.Texture = CardGunFx.Images.spark
		e.Color = ColorSequence.new(Color3.fromHex("FFE07A"), Color3.fromHex("FF5A12"))
		e.LightEmission = 1
		e.Lifetime = NumberRange.new(0.5, 0.9)
		e.Speed = NumberRange.new(1.6 * s, 3.2 * s)
		e.SpreadAngle = Vector2.new(28, 28)
		e.Drag = 1.5
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		size({ 0, 0.16 }, { 1, 0 })
	elseif name == "smoke" or name == "steam" then
		local steam = name == "steam"
		e.Texture = CardGunFx.Images.puff
		e.Color = ColorSequence.new(if steam then Color3.fromHex("F4F1EA") else Color3.fromHex("5A5048"))
		e.Lifetime = NumberRange.new(0.8, 1.1)
		e.Speed = NumberRange.new(1.4 * s, 2 * s)
		e.SpreadAngle = Vector2.new(12, 12)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-40, 40)
		e.ZOffset = -0.2 * s
		size({ 0, 0.25 }, { 1, if steam then 0.95 else 0.8 })
		e.Transparency = curve({ 0, 1 }, { 0.25, if steam then 0.45 else 0.65 }, { 1, 1 })
	elseif name == "crumbs" then
		e.Texture = CardGunFx.Images.crumb
		e.LightInfluence = 1
		e.Lifetime = NumberRange.new(0.5, 0.8)
		e.Speed = NumberRange.new(3 * s, 6 * s)
		e.SpreadAngle = Vector2.new(65, 65)
		e.Acceleration = Vector3.new(0, -14 * s, 0)
		e.Rotation = NumberRange.new(0, 360)
		e.RotSpeed = NumberRange.new(-400, 400)
		size({ 0, 0.2 }, { 0.8, 0.16 }, { 1, 0 })
	elseif name == "sparks" then
		e.Texture = CardGunFx.Images.spark
		e.Color = ColorSequence.new(Color3.fromHex("FFF3C8"), Color3.fromHex("FFB02E"))
		e.LightEmission = 1
		e.Lifetime = NumberRange.new(0.12, 0.3)
		e.Speed = NumberRange.new(6 * s, 12 * s)
		e.EmissionDirection = Enum.NormalId.Front
		e.SpreadAngle = Vector2.new(35, 35)
		e.Drag = 3
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		size({ 0, 0.5 }, { 1, 0 })
	else -- dust
		e.EmissionDirection = Enum.NormalId.Front
		e.Texture = CardGunFx.Images.puff
		e.Color = ColorSequence.new(Color3.fromHex("D9C9AE"))
		e.LightInfluence = 0.6
		e.Lifetime = NumberRange.new(0.5, 0.75)
		e.Speed = NumberRange.new(1.5 * s, 2.6 * s)
		e.SpreadAngle = Vector2.new(85, 85)
		e.Drag = 3
		e.Rotation = NumberRange.new(0, 360)
		size({ 0, 0.3 }, { 0.4, 0.8 }, { 1, 1 })
		e.Transparency = curve({ 0, 0.35 }, { 0.5, 0.55 }, { 1, 1 })
	end
	if BURNS[name] then
		e.Rate = count / e.Lifetime.Max
	end
	return e
end

-- The weapon's own parts: not the arms on it, the 2x bulb or a card's model.
local function plainParts(gun: Model): { BasePart }
	local found = {}
	for _, d in gun:GetDescendants() do
		if d:IsA("BasePart") and d.Name ~= "NoodleGlow" then
			local under = d:FindFirstAncestorWhichIsA("Model")
			if under == gun or (under and under.Name ~= "Arms" and under.Name ~= "CardChanged") then
				table.insert(found, d)
			end
		end
	end
	return found
end

-- Takes the change off the gun it is on; the next frame puts it on again if there is a gun.
local function takeOff(change: Change)
	for part, transparency in change.hidden do
		part.Transparency = transparency
	end
	table.clear(change.hidden)
	for _, made in { change.model :: Instance?, change.rig :: Instance?, change.highlight :: Instance? } do
		if made then
			made:Destroy()
		end
	end
	change.model, change.rig, change.highlight, change.light, change.on = nil, nil, nil, nil, nil
	change.emitters, change.rest, change.flame, change.root = {}, {}, {}, nil
end

local function ghost(part: BasePart, own: boolean)
	part.Anchored = true
	part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
	part.CastShadow = not own and not touch()
end

-- The card's model on `gun`, in place of its plain parts for the fried one.
local function putOn(change: Change, gun: Model)
	local fried = change.cardId == "ExtraCrispy"
	local weapon = string.gsub(gun.Name, "^Viewmodel_", "")
	local source = template(if fried then weapon .. "Fried" else "BigMag")
	if source == nil then
		return -- a weapon without a fried model still gets its flame
	end
	local plain = plainParts(gun)
	local model = source:Clone()
	model.Name = "CardChanged"
	model:ScaleTo(model:GetScale() * gun:GetScale())
	local pivot = model:GetPivot()
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			ghost(part, change.own)
			change.rest[part] = { cframe = pivot:ToObjectSpace(part.CFrame), size = part.Size }
		end
	end
	if fried then
		for _, part in plain do
			change.hidden[part] = part.Transparency
			part.Transparency = 1
		end
	end
	model.Parent = gun
	change.model = model
end

-- The invisible part the particles leave from, upright whatever the gun does, so fire always climbs.
local function makeRig(change: Change, gun: Model)
	local rig = Instance.new("Part")
	rig.Name = "CardGunFx"
	rig.Size = Vector3.one * 0.05
	rig.Transparency = 1
	rig.Anchored = true
	rig.CanCollide, rig.CanQuery, rig.CanTouch, rig.CastShadow = false, false, false, false
	local phone = touch()
	local s = gun:GetScale()
	for _, layer in LAYERS[change.cardId] do
		local count = if phone then layer.phone else layer.pc
		if count > 0 and (not change.calm or layer.name == "dust") then
			local e = emitter(layer.name, s, count, change)
			e.Parent = rig
			change.emitters[layer.name] = e
		end
	end
	if change.cardId == "ExtraCrispy" and not phone then
		local light = Instance.new("PointLight")
		light.Color = WARM
		light.Range = 7 * s
		light.Brightness = 0
		light.Parent = rig
		change.light = light
	end
	local source = if change.cardId == "ExtraCrispy" then template("Flame") else nil
	if source then
		local flame = source:Clone()
		local pivot = flame:GetPivot()
		for _, part in flame:GetChildren() do
			if part:IsA("BasePart") then
				ghost(part, true)
				change.flame[part.Name] =
					{ part = part, at = pivot:PointToObjectSpace(part.Position), size = part.Size }
			end
		end
		flame.Parent = rig
	end
	rig.Parent = Workspace
	change.rig = rig
end

local function drawHighlight(change: Change, gun: Model, look: CardGunLook.Look)
	local fill = if look.skin == "tint" or (look.skin == "white" and change.own) then 0 else 1
	if fill == 1 and look.outline == 0 then
		if change.highlight then
			change.highlight:Destroy()
			change.highlight = nil
		end
		return
	end
	local highlight = change.highlight
	if highlight == nil then
		local made = Instance.new("Highlight")
		made.Name = "CardGunFlash"
		-- A gun that changes keeps its ink line; one that only flashes glows in the card's colour
		made.OutlineColor = if LAYERS[change.cardId] then INK else Color3.fromHex(CardGunLook.TINT[change.cardId])
		made.DepthMode = Enum.HighlightDepthMode.Occluded
		made.Adornee = gun
		made.Parent = gun
		change.highlight = made
		highlight = made
	end
	local shown = highlight :: Highlight
	shown.FillColor = if look.skin == "tint"
		then Color3.fromHex(CardGunLook.TINT[change.cardId])
		else Color3.new(1, 1, 1)
	shown.FillTransparency = fill
	shown.OutlineTransparency = 1 - look.outline
end

-- The solid flame on `root`: the tongues lick out of step and roll round the core, and the whole flame hangs back when
-- the gun moves. `fade` 1 hides it.
local function placeFlame(change: Change, root: Vector3, elapsed: number, scale: number, fade: number)
	local last, dt = change.root, elapsed - change.seen
	if change.calm then
		change.hang = Vector3.zero
	elseif last and dt > 0 then
		local back = (last - root) * Vector3.new(1, 0, 1) / dt * 0.02
		if back.Magnitude > TRAIL then
			back = back.Unit * TRAIL
		end
		change.hang = change.hang:Lerp(back, math.min(1, dt / 0.1))
	end
	change.root, change.seen = root, elapsed

	local hang = change.hang
	local whole = CFrame.new(root)
	if hang.Magnitude > 0.001 then
		whole *= CFrame.fromAxisAngle(Vector3.new(0, 1, 0):Cross(hang.Unit), hang.Magnitude)
	end
	whole *= CFrame.Angles(0, if change.calm then 0 else ROLL * elapsed, 0)
	local size = scale * CardGunLook.flare(elapsed)
	local tops: { CFrame } = {}
	for i = 0, 3 do
		local piece = change.flame[if i == 0 then "Core" else `Tongue{i}`]
		if piece then
			local height, lean = CardGunLook.tongue(elapsed, math.max(i, 1), change.calm)
			local at = whole
			if i > 0 then
				local round = (i - 1) * 2 * math.pi / 3
				at *= CFrame.Angles(0, round, 0) * CFrame.Angles(lean, 0, 0) * CFrame.Angles(0, -round, 0)
			else
				height = 1 + (height - 1) * 0.5
			end
			local stretch = Vector3.new(1, height, 1) * size
			piece.part.Size = piece.size * stretch
			piece.part.CFrame = at * CFrame.new(piece.at * stretch)
			piece.part.LocalTransparencyModifier = fade
			tops[i] = at * CFrame.new(piece.at * stretch + Vector3.yAxis * piece.size.Y * stretch.Y / 2)
		end
	end
	for i = 1, 2 do
		local piece = change.flame[`Tip{i}`]
		local up = if change.calm then nil else CardGunLook.tip(elapsed, i)
		if piece then
			piece.part.LocalTransparencyModifier = if up and tops[i] then fade else 1
			if up and tops[i] then
				piece.part.Size = piece.size * math.max(0.02, 1 - up * up) * size
				piece.part.CFrame = tops[i] * CFrame.new(0, (up * TIP_RISE + 0.1) * size, 0)
			end
		end
	end
end

local function placeModel(change: Change, model: Model, pivot: CFrame, elapsed: number, fade: number)
	if change.cardId == "ExtraCrispy" then
		local heat = CardGunLook.heat(elapsed) * HOTTEST
		for part, rest in change.rest do
			part.CFrame = pivot * rest.cframe
			part.LocalTransparencyModifier = fade
			local skin = part:FindFirstChildOfClass("SurfaceAppearance")
			if skin then
				skin.EmissiveStrength = heat
			end
		end
		return
	end
	local mesh = model:FindFirstChild("Mesh") :: BasePart
	local body = change.rest[mesh]
	local socket = body.cframe * CFrame.new(0, body.size.Y / 2, 0)
	local neck = if change.own then socket * CFrame.new(0, 0, -OWN_FORWARD * model:GetScale()) * OWN_LEAN else socket
	local size = (if change.calm then 1 else CardGunLook.pop(elapsed)) * (if change.own then 1 else WORLD_MAGAZINE)
	if not change.calm then
		neck *= CFrame.new(0, -CardGunLook.rise(elapsed) * model:GetScale(), 0)
	end
	for part, rest in change.rest do
		local at = socket:ToObjectSpace(rest.cframe)
		at = at.Rotation + at.Position * size
		local index = tonumber(string.match(part.Name, "^Bolt(%d+)$"))
		if index and not change.calm then
			local out = CardGunLook.bolt(elapsed, index)
			at *= CFrame.new(0, out * BOLT_OUT * model:GetScale(), 0) * CFrame.Angles(0, out * 14, 0)
		end
		part.Size = rest.size * size
		part.CFrame = pivot * neck * at
		part.LocalTransparencyModifier = fade
	end
end

local function stepChange(change: Change, elapsed: number)
	local gun = change.gun()
	if gun == nil or gun.Parent == nil then
		takeOff(change)
		return
	elseif change.on ~= gun then
		takeOff(change)
		change.on = gun
	end
	local look = CardGunLook.at(change.cardId, elapsed, change.calm)
	drawHighlight(change, gun, look)
	if look.skin ~= "changed" or LAYERS[change.cardId] == nil then
		return
	end
	if change.rig == nil then
		putOn(change, gun)
		makeRig(change, gun)
	end
	local pivot = gun:GetPivot()
	local plain = plainParts(gun)[1]
	local fade = if plain then plain.LocalTransparencyModifier else 0
	local model = change.model
	if model then
		placeModel(change, model, pivot, elapsed, fade)
	end

	local rig = change.rig :: Part
	local s = gun:GetScale()
	local at, root = pivot.Position, pivot.Position
	if change.cardId == "BiggerMag" then
		local mesh = model and model:FindFirstChild("Mesh")
		if mesh and mesh:IsA("BasePart") then
			at = (mesh.CFrame * CFrame.new(0, mesh.Size.Y / 2, 0)).Position -- the seam under the gun
		end
	else
		local muzzle = gun:FindFirstChild("Muzzle", true)
		if muzzle and muzzle:IsA("Attachment") then
			at = muzzle.WorldPosition
		end
		root = at
		at += Vector3.yAxis * FLAME * FLAME_ROOT * s * (if change.own then 1 else WORLD_FLAME)
	end
	rig.CFrame = CFrame.new(at)
	local camera = Workspace.CurrentCamera
	if change.cardId == "BiggerMag" and camera then
		-- The sparks leave the seam on the side you can see
		local side = pivot.RightVector * (if (camera.CFrame.Position - at):Dot(pivot.RightVector) < 0 then -1 else 1)
		rig.CFrame = CFrame.lookAlong(at, side)
	end
	local distance = if camera then (camera.CFrame.Position - at).Magnitude else nil
	local plays = VfxBudget.decide(distance, change.own, 1) and fade < 0.5
	if change.cardId == "ExtraCrispy" then
		placeFlame(change, root, elapsed, s * (if change.own then 1 else WORLD_FLAME), if plays then fade else 1)
	end
	for name, e in change.emitters do
		local burns, burst = BURNS[name], BURSTS[change.cardId][name]
		if burns then
			local on = plays and elapsed >= burns
			if e.Enabled ~= on then
				e.Enabled = on
				if on then
					e:Emit(1) -- no gap before the first one
				elseif change.own then
					e:Clear() -- a scope must not leave fire on the screen
				end
			end
		elseif burst and elapsed >= burst and not change.done[name] then
			change.done[name] = true
			-- A gun put on again long after the play (a swap, a respawn) shows the change without the bang
			if plays and elapsed < burst + 0.5 then
				for _, layer in LAYERS[change.cardId] do
					if layer.name == name then
						e:Emit(if touch() then layer.phone else layer.pc)
					end
				end
			end
		end
	end
	local light = change.light
	if light then
		local flicker = if change.calm then 0 else 0.25 * math.noise(elapsed * 9, 7)
		light.Enabled = plays
		light.Brightness = 1.6 + flicker + 1.5 * CardGunLook.heat(elapsed)
	end
end

-- Draws every change on player `id`'s gun as it looks `elapsed` seconds in.
function CardGunFx.stepAt(id: number, elapsed: number)
	local held = changes[id]
	if held then
		for _, change in held do
			stepChange(change, elapsed)
		end
	end
end

local function step()
	local now = os.clock()
	for _, held in changes do
		for _, change in held do
			stepChange(change, now - change.from)
		end
	end
end

-- Changes the gun of player or bot `id` until it is cancelled, the look's zero `delay` seconds from now. `own`: your own
-- gun, drawn close to the camera. `gun` says which gun is up this frame (nil: none).
function CardGunFx.play(cardId: string, id: number, own: boolean, delay: number, gun: () -> Model?)
	local held = changes[id]
	if held == nil then
		held = {}
		if next(changes) == nil then
			-- With CardFx's face: after the viewmodel has moved this frame (it runs at Camera + 4)
			RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 5, step)
		end
		changes[id] = held
	end
	local before = held[cardId]
	if before then
		takeOff(before)
	end
	held[cardId] = {
		cardId = cardId,
		own = own,
		calm = GuiService.ReducedMotionEnabled,
		from = os.clock() + delay,
		gun = gun,
		on = nil,
		hidden = {},
		model = nil,
		rest = {},
		rig = nil,
		flame = {},
		root = nil,
		seen = 0,
		hang = Vector3.zero,
		emitters = {},
		light = nil,
		highlight = nil,
		done = {},
	}
end

-- Gives player `id` the plain gun back (they left, or the match is over).
function CardGunFx.cancel(id: number)
	local held = changes[id]
	if held == nil then
		return
	end
	for _, change in held do
		takeOff(change)
	end
	changes[id] = nil
	if next(changes) == nil then
		RunService:UnbindFromRenderStep(STEP)
	end
end

function CardGunFx.stop()
	for id in changes do
		CardGunFx.cancel(id)
	end
end

return CardGunFx
