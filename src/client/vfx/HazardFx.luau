--!strict
-- What the map pieces' effects share (#102; BackyardFx and KitchenFx): flat shapes on the floor, standing hoops, solid
-- lumps with an ink edge, and the acts that play them by the server's clock. Draws only, sends nothing.
-- `HazardFx.new(folder, still)` makes one map's set: its shapes live in that folder in Workspace, made once per piece,
-- and its one Heartbeat connection lives only while a piece acts.
-- Checked by tests/unit/client/vfx/BackyardFx.spec.luau and KitchenFx.spec.luau

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local HazardFxModel = require(script.Parent.HazardFxModel)
local VfxBudget = require(script.Parent.VfxBudget)

local HazardFx = {}

local WHITE = Color3.new(1, 1, 1)
local INK = UiStyle.Colors.Ink
local FLOOR_STUDS = 0.2 -- over the floor: a map's flat marks (paving, stones) are up to 0.16 high (HANDOFF §6)
local LAYER_STUDS = 0.02 -- one flat shape over the next: closer together, they flicker

HazardFx.ON_TOP = true -- rims, bands and lines: a bench or a bush must not hide a warning
HazardFx.RIM = 0.4 -- studs, inside the server's edge
HazardFx.LINE = 0.3
HazardFx.LATE_SECONDS = 0.4 -- an act handled later than this gets no burst
HazardFx.PULSE_SECONDS = 0.6 -- a pad that is ready, between its own colour and a deeper one

export type Rig = { anchor: Part, shapes: { [string]: HandleAdornment }, lumps: { [string]: Part } }
export type Act = {
	id: string,
	at: number, -- when the server acts
	ends: number,
	acted: boolean,
	committed: boolean, -- happens even if the round ends first
	warning: string?, -- the sound that plays until it acts. Cut by name: a map has one piece per warning sound
	draw: (now: number) -> (),
	burst: () -> (),
	finish: () -> (), -- puts the art model's own parts back
}
export type Solid = "Egg" | "Block" | "Cylinder" | "Shard" -- a cylinder lies along its X, a shard's tip is over +X -Z

function HazardFx.touch(): boolean
	return UserInputService.PreferredInput == Enum.PreferredInput.Touch
end

function HazardFx.distanceTo(position: Vector3): number
	local camera = Workspace.CurrentCamera
	return if camera then (camera.CFrame.Position - position).Magnitude else 0
end

-- Shapes ------------------------------------------------------------------------------------------------------------

-- Every other lump and hoop is nearly white.
function HazardFx.tint(i: number, color: Color3): Color3
	return if i % 2 == 0 then color:Lerp(WHITE, 0.7) else color
end

-- Shape `name` of a rig, made once. `onTop` draws it through everything, so only narrow shapes are: a filled one would
-- hide the player behind it.
function HazardFx.adorn(rig: Rig, class: string, name: string, layer: number, color: Color3, onTop: boolean): any
	local shape = rig.shapes[name] :: any
	if not shape then
		shape = Instance.new(class)
		shape.Name = name
		shape.Adornee = rig.anchor
		shape.ZIndex = layer
		shape.AlwaysOnTop = onTop and HazardFx.ON_TOP
		shape.Parent = rig.anchor
		rig.shapes[name] = shape
	end
	shape.Color3 = color
	shape.Visible = true
	return shape
end

-- How tall a flat shape of `layer` is, and its middle. Each stands on the floor, so the ink's side hides the paint under it.
local function slab(layer: number): (number, number)
	return (layer + 1) * LAYER_STUDS, FLOOR_STUDS + layer * LAYER_STUDS / 2
end

-- A flat disc, ring or sector on the rig's floor, `inner` to `outer` studs out: a solid line `onTop`, or floor colour.
-- `from` and `to` are degrees to the right of the rig's front.
function HazardFx.flat(
	rig: Rig,
	name: string,
	layer: number,
	color: Color3,
	onTop: boolean,
	outer: number,
	inner: number,
	from: number?,
	to: number?
)
	local s = HazardFx.adorn(rig, "CylinderHandleAdornment", name, layer, color, onTop)
	local tall, middle = slab(layer)
	s.Height = tall
	s.Radius = math.max(outer, 0.05)
	s.InnerRadius = math.clamp(inner, 0, s.Radius)
	s.Angle = if from and to then to - from else 360
	s.CFrame = CFrame.new(0, middle, 0)
		* CFrame.Angles(0, if to then -math.rad(to) else 0, 0)
		* CFrame.Angles(-math.pi / 2, 0, 0)
		* CFrame.Angles(0, 0, math.pi / 2)
end

-- A flat strip on the floor, `near` to `far` studs out, `degrees` to the right of the rig's front.
function HazardFx.bar(
	rig: Rig,
	name: string,
	layer: number,
	color: Color3,
	onTop: boolean,
	width: number,
	degrees: number,
	near: number,
	far: number,
	aside: number -- studs to the right
)
	local s = HazardFx.adorn(rig, "BoxHandleAdornment", name, layer, color, onTop)
	local tall, middle = slab(layer)
	s.Size = Vector3.new(width, tall, math.max(far - near, 0.05))
	s.CFrame = CFrame.Angles(0, -math.rad(degrees), 0) * CFrame.new(aside, middle, -(near + far) / 2)
end

-- A standing ring whose foot is `up` studs over the floor: a flat-coloured wall between an ink foot and a `cap`. It ends
-- inside them: two faces at one height flicker.
function HazardFx.wall(
	rig: Rig,
	name: string,
	up: number,
	radius: number,
	width: number,
	height: number,
	color: Color3,
	cap: Color3,
	base: CFrame? -- where it stands on the rig, turned with it; its floor if nil
)
	if height < 0.05 then
		return
	end
	local edge = math.min(0.16 + 0.1 * width, height / 2)
	local function part(partName: string, partColor: Color3, from: number, tall: number, lip: number)
		local s = HazardFx.adorn(rig, "CylinderHandleAdornment", partName, 0, partColor, false)
		s.Height = tall
		s.Radius = radius + lip
		s.InnerRadius = math.max(radius - width - lip, 0)
		s.CFrame = (base or CFrame.identity) * CFrame.new(0, up + from + tall / 2, 0) * CFrame.Angles(math.pi / 2, 0, 0)
	end
	part(name, color, edge / 2, height - edge, 0)
	part(`{name}Cap`, cap, height - edge, edge, edge / 2)
	part(`{name}Foot`, INK, 0, edge, edge / 2)
end

function HazardFx.clearFloor(rig: Rig)
	for _, s in rig.shapes do
		s.Visible = false
	end
end

-- A solid part of a rig, made once. A size near 0 hides it. `clear`: how far you see through it.
function HazardFx.solid(
	rig: Rig,
	name: string,
	shape: Solid,
	color: Color3,
	cframe: CFrame,
	size: Vector3,
	clear: number?
)
	local part = rig.lumps[name]
	if not part then
		local created = Instance.new("Part")
		created.Name = name
		created.Material = Enum.Material.SmoothPlastic
		created.Anchored = true
		created.CanCollide, created.CanQuery, created.CanTouch, created.CastShadow = false, false, false, false
		if shape == "Egg" then
			local mesh = Instance.new("SpecialMesh") -- on a block: a Ball part can't be stretched
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = created
		elseif shape == "Cylinder" then
			created.Shape = Enum.PartType.Cylinder
		elseif shape == "Shard" then
			created.Shape = Enum.PartType.CornerWedge
		end
		created.Parent = rig.anchor
		rig.lumps[name] = created
		part = created
	end
	if math.min(size.X, size.Y, size.Z) < 0.05 then
		part.Transparency = 1
		return
	end
	part.Transparency = clear or 0
	part.Color, part.Size, part.CFrame = color, size, cframe
end

-- A solid block of a rig (ice, a bit of toast) with ink lines along its edges, which are no parts. A size near 0 hides both.
function HazardFx.chunk(rig: Rig, name: string, color: Color3, cframe: CFrame, size: Vector3, clear: number?)
	HazardFx.solid(rig, name, "Block", color, cframe, size, clear)
	local block = rig.lumps[name]
	local lines = block:FindFirstChild("Lines") :: SelectionBox?
	if not lines then
		local created = Instance.new("SelectionBox")
		created.Name = "Lines"
		created.Adornee = block
		created.Color3 = INK
		created.Parent = block
		lines = created
	end
	local box = lines :: SelectionBox
	box.LineThickness = 0.07 * math.min(size.X, size.Y, size.Z, 1) -- thinner with the block, or a small one is all ink
	box.Visible = block.Transparency < 1
end

-- Solid lump `i` of a rig (cloud, water, foam) with its ink edge, the dark egg behind it. A size near 0 hides both.
-- For a thin one, `ink` is its edge in studs (else EDGE) and `point` how much longer that is along Z, so it ends in a point.
function HazardFx.lump(rig: Rig, i: number, color: Color3, cframe: CFrame, size: Vector3, ink: number?, point: number?)
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else cframe.Position
	HazardFx.solid(rig, `Lump{i}`, "Egg", color, cframe, size)
	local inked = size * Vector3.new(1, 1, point or 1)
	HazardFx.solid(rig, `Edge{i}`, "Egg", INK, HazardFxModel.outline(cframe, inked, eye, ink))
end

-- Shard `i` of a rig (ice) with its ink edge. A size near 0 hides both.
function HazardFx.shard(rig: Rig, i: number, color: Color3, cframe: CFrame, size: Vector3)
	local camera = Workspace.CurrentCamera
	local eye = if camera then camera.CFrame.Position else cframe.Position
	HazardFx.solid(rig, `Shard{i}`, "Shard", color, cframe, size)
	HazardFx.solid(rig, `InkShard{i}`, "Shard", INK, HazardFxModel.shardOutline(cframe, size, eye))
end

-- Pieces ------------------------------------------------------------------------------------------------------------

-- The piece `id` of `kind` on the map that plays, if this client has it.
function HazardFx.find(kind: string, id: string): Instance?
	for _, instance in CollectionService:GetTagged("Interactive") do
		if instance.Name == id and instance:GetAttribute("Kind") == kind and instance:IsDescendantOf(Workspace) then
			return instance
		end
	end
	return nil
end

function HazardFx.sound(name: string, position: Vector3)
	local volume = HazardFxModel.loudness(HazardFx.distanceTo(position))
	if volume > 0 then
		Sfx.play(name, volume)
	end
end

function HazardFx.silence(act: Act)
	if act.warning then
		Sfx.cut(act.warning)
	end
end

-- One map's set of shapes and acts. `still`: whether Reduced Motion is on.
function HazardFx.new(folderName: string, still: () -> boolean)
	local folder: Folder? = nil
	local rigs: { [string]: Rig } = {}
	local acts: { [string]: Act } = {}
	local stepping: RBXScriptConnection? = nil
	local set = { acts = acts }

	local function root(): Folder
		local current = folder
		if current and current.Parent then
			return current
		end
		local created = Instance.new("Folder")
		created.Name = folderName
		created.Parent = Workspace
		folder = created
		return created
	end

	function set.rigOf(id: string, cframe: CFrame): Rig
		local rig = rigs[id]
		if rig == nil then
			local anchor = Instance.new("Part")
			anchor.Name = id
			anchor.Anchored = true
			anchor.CanCollide, anchor.CanQuery, anchor.CanTouch, anchor.CastShadow = false, false, false, false
			anchor.Transparency = 1
			anchor.Size = Vector3.one * 0.2
			anchor.Parent = root()
			rig = { anchor = anchor, shapes = {}, lumps = {} }
			rigs[id] = rig
		end
		rig.anchor.CFrame = cframe
		return rig
	end

	function set.hide(id: string)
		local rig = rigs[id]
		if rig then
			HazardFx.clearFloor(rig)
			for _, part in rig.lumps do
				part.Transparency = 1
				local lines = part:FindFirstChild("Lines")
				if lines and lines:IsA("SelectionBox") then
					lines.Visible = false
				end
			end
		end
	end

	-- Hides it for good, for a rig that belongs to a player and not to a piece of the map.
	function set.forget(id: string)
		local rig = rigs[id]
		if rig then
			rig.anchor:Destroy()
			rigs[id] = nil
		end
	end

	-- Whether a burst at `position` is drawn. Reduced Motion keeps the flash and drops everything that flies.
	function set.flies(position: Vector3, important: boolean): boolean
		if still() then
			return false
		end
		local quality = VfxBudget.quality(HazardFx.touch())
		return (VfxBudget.decide(HazardFx.distanceTo(position), important, quality))
	end

	-- Rays that stop at the map's solid parts, as the server's do, and not at bodies or these shapes.
	function set.solidOnly(): RaycastParams
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		params.RespectCanCollide = true
		params.IgnoreWater = true
		local ignore: { Instance } = { root() }
		for _, player in Players:GetPlayers() do
			if player.Character then
				table.insert(ignore, player.Character)
			end
		end
		local bots = Workspace:FindFirstChild("Bots")
		if bots then
			table.insert(ignore, bots)
		end
		params.FilterDescendantsInstances = ignore
		return params
	end

	function set.drop(act: Act)
		act.finish()
		set.hide(act.id)
		if acts[act.id] == act then
			acts[act.id] = nil
		end
	end

	-- Draws every piece at server time `now`.
	function set.step(now: number)
		for _, act in acts do
			if not act.acted and now >= act.at then
				act.acted = true
				HazardFx.silence(act) -- it began as late as its event came, so it can still be playing
				if now - act.at <= HazardFx.LATE_SECONDS then
					act.burst()
				end
			end
			if now >= act.ends then
				set.drop(act)
			else
				act.draw(now)
			end
		end
		if next(acts) == nil and stepping then
			stepping:Disconnect()
			stepping = nil
		end
	end

	function set.begin(act: Act, now: number)
		local before = acts[act.id]
		if before then
			if not before.acted then
				if before.committed and now - before.at <= HazardFx.LATE_SECONDS then
					before.burst() -- a second player on the mat: the first still flies, so their boing comes a moment early
				end
				HazardFx.silence(before)
			end
			before.finish()
			set.hide(act.id) -- a client that froze in the splash still has its water in the air
		end
		acts[act.id] = act
		act.draw(now)
		if stepping == nil and RunService:IsClient() then
			stepping = RunService.Heartbeat:Connect(function()
				set.step(Workspace:GetServerTimeNow())
			end)
		end
	end

	-- The round is over: the server drops a warning that hasn't acted yet, so show no act. One that was due by `now`
	-- stays: it is on screen already, and it may be what ended the round.
	function set.onRoundState(payload: { phase: string }, now: number)
		if payload.phase == "Round" then
			return
		end
		for _, act in table.clone(acts) do
			if not act.committed and now < act.at then
				set.drop(act)
				HazardFx.silence(act)
			end
		end
	end

	-- Puts everything away: shapes, acts, folder and the connection.
	function set.stop()
		if stepping then
			stepping:Disconnect()
			stepping = nil
		end
		for _, act in table.clone(acts) do
			set.drop(act)
		end
		table.clear(rigs)
		if folder then
			folder:Destroy()
			folder = nil
		end
	end

	return set
end

return HazardFx
