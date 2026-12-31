--!strict
-- A played card changes the gun for as long as it works (#138): Extra Crispy fries it (crust, cooling cracks, a flame on
-- top), Bigger Mag bolts a fat magazine under it. Only your own gun changes for now: no weapon shows on other
-- bodies (#158), and CardFx asks for theirs once one does. The flame is solid pieces, so it has a front, a side and a
-- back. CardGunLook has the times; the kick is the Viewmodel's.
--   * Models come from ReplicatedStorage.CardModels: `<weapon>Fried` and `BigMag` (a part `Mesh`, and `Bolt1`...
--     with +Y out of the socket), each with its pivot on the gun's grip; `Flame` (`Core`, `Tongue1` to `3` round it from
--     +Z, `Tip1`, `Tip2`), its pivot at the root. Off (`ready`) without them or their pictures.
--   * As the card hits, the gun's rim lights up, the gun squashes back and the view nudges (none with Reduce Motion).
--   * Every other slammed card does only that here; what six of them leave on it is CardPieceFx's (CardWearLook).
--   * One card's look at a time: a change goes off while a newer card's shows (CardPieceFx.newest).
--   * Nothing here moves or blocks the gun: it follows `gun()`, asked every frame, through swaps and respawns. Players
--     and bots go by combatant id (Fighters), so a change outlives the body.
--   * Phones get no smoke, steam or light and fewer bits. Reduce Motion: no rim, squash or bits, a calm flame.
-- Spec: tests/unit/client/vfx/CardGunFx.spec.luau
local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local CardGunLook = require(script.Parent.CardGunLook)
local CardPieceFx = require(script.Parent.CardPieceFx)
local HitFeedback = require(script.Parent.HitFeedback)
local VfxBudget = require(script.Parent.VfxBudget)

local CardGunFx = {}

-- Our own drawings, in the Risotto Games group. A card with an empty picture stays off.
CardGunFx.Images = {
	puff = "rbxassetid://85425761781391", -- puff_256.png
	crumb = "rbxassetid://137660735709972", -- crumb_128.png
	spark = "rbxassetid://80960142772525", -- spark_128.png
}

local STEP = "CardGunFx"
local WORLD_FLAME = 1.1 -- on another player's gun, next to the model's size, so both read across the map
local WORLD_MAGAZINE = 0.95
-- Your own arm hides a magazine that hangs straight down (58% of it shows). In your own view it leans out to the left
-- with its star towards you (88%), and stays under the crosshair.
local OWN_FORWARD = 0.25
local OWN_LEAN = CFrame.Angles(0, 0, math.rad(-35)) * CFrame.Angles(0, math.rad(30), 0)
local EMBERS_UP = 1.4 -- the embers and the smoke leave the flame this many of its model's studs above its root
local HOTTEST = 6 -- the cracks' EmissiveStrength at full heat
local BOLT_OUT = 0.4 -- studs a bolt starts out of its socket
local TIP_RISE = 0.75 -- studs a loose tip flies up, and to the side, away from the crosshair
local TIP_SIDE = { 0.42, 0.2 }
local SWAY = math.rad(22) -- how far the flame turns from its good side and back
local NUDGE = 0.32 -- the camera shake's strength, about a heavy hit's
local TRAIL = math.rad(16) -- the furthest the flame hangs back when the gun moves
local WARM = Color3.fromHex("FF9A3C")

-- Most live particles at once. `phone` 0: not on phones.
type Layer = { name: string, pc: number, phone: number }
local LAYERS: { [string]: { Layer } } = {
	ExtraCrispy = {
		{ name = "embers", pc = 4, phone = 3 },
		{ name = "smoke", pc = 5, phone = 0 },
		{ name = "crumbs", pc = 12, phone = 6 },
		{ name = "steam", pc = 3, phone = 0 },
	},
	BiggerMag = {
		{ name = "sparks", pc = 16, phone = 8 },
		{ name = "dust", pc = 4, phone = 3 },
	},
}
local NEEDS = { ExtraCrispy = { "puff", "crumb", "spark" }, BiggerMag = { "puff", "spark" } }
-- One-shot layers and when they go off
local BURSTS: { [string]: { [string]: number } } = {
	ExtraCrispy = {
		crumbs = CardGunLook.CONTACT + 0.1,
		steam = CardGunLook.CONTACT + 0.25,
	},
	BiggerMag = { sparks = CardGunLook.LOCK, dust = CardGunLook.CONTACT + 0.25 },
}
-- Layers that burn on, and from when
local BURNS: { [string]: number } = { embers = CardGunLook.REVEAL, smoke = CardGunLook.REVEAL + 0.25 }

type Change = {
	cardId: string,
	tint: string,
	own: boolean,
	calm: boolean,
	from: number, -- os.clock() of the look's zero
	again: number?, -- another copy of the card is on its way: its own zero, in seconds after `from`
	gun: () -> Model?,
	on: Model?, -- the gun it is on now
	plain: BasePart?, -- one of that gun's own parts, to read its fade from
	shape: { [BasePart]: { cframe: CFrame, size: Vector3 } }, -- the plain gun's parts while it is squashed, in its pivot's space
	hidden: { [BasePart]: number }, -- the plain gun's parts under the fried one, and their own transparency
	model: Model?,
	drawn: number, -- frames the model has been on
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
-- Frames the plain gun stays under the fried one: a new mesh misses its first on a phone, and the hand would be empty
-- shortcut: a guess from an emulator, raise it if the gun still blinks on a real phone
local OVERLAP = 3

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

-- Whether this card's hit shows on the gun: always for a card that leaves nothing on it.
function CardGunFx.hits(cardId: string): boolean
	return NEEDS[cardId] == nil or CardGunFx.ready(cardId)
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
	if name == "embers" then
		e.Texture = CardGunFx.Images.spark
		e.Color = ColorSequence.new(Color3.fromHex("FFD24A"), Color3.fromHex("E8741C"))
		e.LightEmission = 0.2 -- added light washes them out against a pale wall
		e.Lifetime = NumberRange.new(0.5, 0.9)
		e.Speed = NumberRange.new(1.6 * s, 3.2 * s)
		e.SpreadAngle = Vector2.new(28, 28)
		e.Drag = 1.5
		e.Orientation = Enum.ParticleOrientation.VelocityParallel
		size({ 0, 0.2 }, { 1, 0 })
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

-- A part that sits at `rest` on the gun, `k` longer along the barrel and half that thinner.
local function squashed(rest: { cframe: CFrame, size: Vector3 }, k: number): (CFrame, Vector3)
	local along = rest.cframe:VectorToObjectSpace(Vector3.zAxis)
	local share = along * along
	local size = rest.size * (Vector3.one * (1 - k / 2) + share * 1.5 * k)
	local p = rest.cframe.Position
	return rest.cframe.Rotation + Vector3.new(p.X * (1 - k / 2), p.Y * (1 - k / 2), p.Z * (1 + k)), size
end

-- Squashes the plain gun; 0 gives it its own shape back, to the last digit.
local function squash(change: Change, gun: Model, k: number)
	local pivot = gun:GetPivot()
	if k ~= 0 and next(change.shape) == nil then
		local first: Change? = nil -- another card has it squashed already: that one knows the gun's own shape
		for _, held in changes do
			for _, other in held do
				if other.on == gun and next(other.shape) ~= nil then
					first = other
				end
			end
		end
		if first then
			change.shape = table.clone(first.shape)
		else
			for _, part in plainParts(gun) do
				change.shape[part] = { cframe = pivot:ToObjectSpace(part.CFrame), size = part.Size }
			end
		end
	end
	for part, rest in change.shape do
		local at, size = squashed(rest, k)
		part.Size = size
		-- The gun's own pivot hangs on this part: moving it would push the arms off the gun a little every frame
		part.CFrame = pivot * (if part == gun.PrimaryPart then rest.cframe else at)
	end
	if k == 0 then
		table.clear(change.shape)
	end
end

-- Takes the change off the gun it is on; the next frame puts it on again if there is a gun.
local function takeOff(change: Change)
	for part, transparency in change.hidden do
		part.Transparency = transparency
	end
	table.clear(change.hidden)
	if change.on then
		squash(change, change.on, 0)
		if change.on:GetAttribute("CardChanged") == change.cardId then
			change.on:SetAttribute("CardChanged", nil)
		end
	end
	for _, made in { change.model :: Instance?, change.rig :: Instance?, change.highlight :: Instance? } do
		if made then
			made:Destroy()
		end
	end
	change.model, change.rig, change.highlight, change.light, change.on, change.plain = nil, nil, nil, nil, nil, nil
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
		if count > 0 and not change.calm then
			-- Your own flame is smaller, and so are its embers and smoke
			local size = if change.own and BURNS[layer.name] then s * CardGunLook.OWN_FLAME.size else s
			local e = emitter(layer.name, size, count, change)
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

-- The bright line round the gun as the card hits it. Never a fill: a gun in one flat colour looks like a missing texture.
local function drawRim(change: Change, gun: Model, rim: number)
	local highlight = change.highlight
	if rim == 0 then
		if highlight then
			highlight:Destroy()
			change.highlight = nil
		end
		return
	end
	if highlight == nil then
		local made = Instance.new("Highlight")
		made.Name = "CardGunFlash"
		made.OutlineColor = Color3.fromHex(change.tint):Lerp(Color3.new(1, 1, 1), 0.5)
		made.FillTransparency = 1
		made.DepthMode = Enum.HighlightDepthMode.Occluded
		made.Adornee = gun
		made.Parent = gun
		change.highlight = made
		highlight = made
	end
	(highlight :: Highlight).OutlineTransparency = 1 - rim
end

-- The solid flame on `root`: the tongues lick out of step, and the whole flame turns with the gun, so you see its good
-- side, and hangs back when the gun moves. `right` is the gun's right, `fade` 1 hides it.
local function placeFlame(change: Change, root: Vector3, right: Vector3, elapsed: number, scale: number, fade: number)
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
	local flat = right * Vector3.new(1, 0, 1)
	if flat.Magnitude > 0.01 then
		whole *= CFrame.fromMatrix(Vector3.zero, flat.Unit, Vector3.yAxis)
	end
	whole *= CFrame.Angles(0, if change.calm then 0 else SWAY * math.sin(2.1 * elapsed), 0)
	local size = scale * CardGunLook.flare(elapsed, change.calm)
	local tops: { CFrame } = {}
	for i = 0, 3 do
		local piece = change.flame[if i == 0 then "Core" else `Tongue{i}`]
		if piece then
			local height, lean = CardGunLook.tongue(elapsed, math.max(i, 1), change.calm)
			height *= CardGunLook.rises(elapsed, math.max(i, 1), change.calm)
			local at = whole
			if i > 0 then
				local round = (i - 1) * 2 * math.pi / 3
				at *= CFrame.Angles(0, round, 0) * CFrame.Angles(lean, 0, 0) * CFrame.Angles(0, -round, 0)
			else
				height = math.min(1, height) -- never out of the tongues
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
				piece.part.CFrame = tops[i] * CFrame.new(TIP_SIDE[i] * up * size, (up * TIP_RISE - 0.08) * size, 0)
			end
		end
	end
end

local function placeModel(change: Change, model: Model, pivot: CFrame, elapsed: number, fade: number, k: number)
	if change.cardId == "ExtraCrispy" then
		local heat = CardGunLook.heat(elapsed) * HOTTEST
		for part, rest in change.rest do
			local at, size = squashed(rest, k)
			part.Size = size
			part.CFrame = pivot * at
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

-- `newest`: the card whose look shows on this player, nil if none was told to CardPieceFx.
local function stepChange(change: Change, elapsed: number, newest: string?)
	local again = change.again
	if again and elapsed >= again + CardGunLook.CONTACT then
		-- What the first copy left stays on until this one's burst covers the gun
		takeOff(change)
		table.clear(change.done)
		change.from += again
		change.again = nil
		elapsed -= again
	end
	local gun = change.gun()
	if gun and gun.Parent == nil then
		gun = nil
	end
	if change.on and change.on ~= gun then
		takeOff(change)
	end
	if gun == nil then
		return
	elseif change.on == nil then
		change.on = gun
		change.plain = plainParts(gun)[1]
	end
	local look = CardGunLook.at(elapsed, change.calm)
	local missed = change.done.missed == true
	drawRim(change, gun, if missed then 0 else look.rim)
	local k = if missed then 0 else CardGunLook.squash(elapsed, change.calm)
	if k ~= 0 or next(change.shape) ~= nil then
		squash(change, gun, k)
	end
	if elapsed >= CardGunLook.CONTACT and not change.done.nudge then
		change.done.nudge = true
		if change.own and not change.calm and not missed and elapsed < CardGunLook.DONE then
			HitFeedback.shake(NUDGE)
		end
	end
	if look.skin ~= "changed" or LAYERS[change.cardId] == nil then
		return
	elseif newest and newest ~= change.cardId then
		if change.rig then
			takeOff(change)
		end
		return
	end
	if change.rig == nil then
		putOn(change, gun)
		makeRig(change, gun)
		gun:SetAttribute("CardChanged", change.cardId) -- the Viewmodel's reload leaves out the toss then
		change.drawn = 0
	end
	change.drawn += 1
	if change.cardId == "ExtraCrispy" and change.model and next(change.hidden) == nil and change.drawn > OVERLAP then
		for _, part in plainParts(gun) do
			change.hidden[part] = part.Transparency
			part.Transparency = 1
		end
	end
	local pivot = gun:GetPivot()
	local plain = change.plain
	local fade = if plain then plain.LocalTransparencyModifier else 0
	local model = change.model
	if model then
		placeModel(change, model, pivot, elapsed, fade, k)
	end

	local rig = change.rig :: Part
	local s = gun:GetScale()
	local flame = s * (if change.own then CardGunLook.OWN_FLAME.size else WORLD_FLAME)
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
		if change.own then
			local own = CardGunLook.OWN_FLAME
			local back = CardGunLook.flameBack(-pivot:PointToObjectSpace(at).Z / s)
			at += pivot:VectorToWorldSpace(Vector3.new(0, own.up, back) * s)
		end
		root = at
		at += Vector3.yAxis * EMBERS_UP * flame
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
		placeFlame(change, root, pivot.RightVector, elapsed, flame, if plays then fade else 1)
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
			if plays and not missed and elapsed < burst + 0.5 then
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
			stepChange(change, elapsed, CardPieceFx.newest(id))
		end
	end
end

local function step()
	local now = os.clock()
	for id, held in changes do
		local newest = CardPieceFx.newest(id)
		for cardId, change in held do
			change.calm = GuiService.ReducedMotionEnabled -- it can be switched during the match
			stepChange(change, now - change.from, newest)
			-- A card that leaves nothing on the gun here is finished
			if LAYERS[cardId] == nil and change.again == nil and now - change.from > CardGunLook.DONE then
				takeOff(change)
				held[cardId] = nil
			end
		end
		if next(held) == nil then
			CardGunFx.cancel(id)
		end
	end
end

-- Changes the gun of player or bot `id` until it is cancelled, the look's zero `delay` seconds from now. `own`: your own
-- gun, drawn close to the camera. `gun` says which gun is up this frame (nil: none). `tint`: for a card with no TINT.
function CardGunFx.play(cardId: string, id: number, own: boolean, delay: number, gun: () -> Model?, tint: string?)
	local held = changes[id]
	if held == nil then
		held = {}
		if next(changes) == nil then
			-- After CardFx's face (Camera + 5), which calls the hit off when a swap or the scope takes the card away
			RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 6, step)
		end
		changes[id] = held
	end
	local before = held[cardId]
	if before then
		before.again = os.clock() + delay - before.from
		before.gun = gun
		return
	end
	held[cardId] = {
		cardId = cardId,
		tint = tint or CardGunLook.TINT[cardId] or "FFFFFF",
		own = own,
		calm = GuiService.ReducedMotionEnabled,
		from = os.clock() + delay,
		again = nil,
		gun = gun,
		on = nil,
		plain = nil,
		shape = {},
		hidden = {},
		model = nil,
		drawn = 0,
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

-- Player `id`'s card that was to break at `breaksAt` (os.clock time) was taken away first: no hit, but what it leaves
-- still comes. One that broke before still hits.
function CardGunFx.miss(id: number, breaksAt: number)
	local held = changes[id]
	if held == nil then
		return
	end
	for _, change in held do
		if change.from + (change.again or 0) + CardGunLook.CONTACT > breaksAt then
			if change.again then
				change.again = nil -- the first copy's look is on already
			else
				change.done.missed = true
			end
		end
	end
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
