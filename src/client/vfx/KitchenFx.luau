--!strict
-- The Kitchen pieces' warnings and effects (#102). Draws only: every time and shape is the server's, nothing is sent.
--   `Tray`         -> the toaster's tray pulses while it works, is dim while it waits and dark when it is off
--   `PopsAt`       -> someone stands on the tray: the rods heat up, a square closes on its middle by the pop and a band
--                     rises round it; if `PopsFor` says it is you, a frame closes in on your screen too
--   ToasterFired   -> the tray flashes, hoops fly the way of the throw and a slice of toast jumps out of the slot; a ring
--                     closes on the spot where the player comes down
--   FridgeBlast    -> frost creeps out of the fridge behind a wall of ice and reaches the edge at the blast, then ice
--                     stands round the zone for as long as feet are frozen; in the zone, ice creeps into the corners
--                     of your own screen
--   `FrozenUntil`  -> a block of ice round that character's feet until the server lets go; yours fills the corners of your
--                     screen too
-- The spinning plate gets nothing: it never stops, so its own arrows say it all.
-- Blue throws, ice blue freezes, nothing here hurts. HazardFx draws the shapes and plays the acts.
-- The art is found by the names of its parts, anywhere on the map (HANDOFF §6), and may come later or be missing.
-- Idle costs next to nothing: a ready tray's pulse is one tween.
-- Specs: tests/unit/client/vfx/KitchenFx.spec.luau, KitchenFxModel.spec.luau

local CollectionService = game:GetService("CollectionService")
local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local UiStyle = require(ReplicatedStorage.Shared.UiStyle)
local PushRules = require(ReplicatedStorage.Shared.Movement.PushRules)
local Fighters = require(script.Parent.Parent.Fighters)
local HazardFx = require(script.Parent.HazardFx)
local HazardFxModel = require(script.Parent.HazardFxModel)
local KitchenFxModel = require(script.Parent.KitchenFxModel)
local ScreenEdge = require(script.Parent.ScreenEdge)

local bar, chunk, clearFloor, flat, lump, solid =
	HazardFx.bar, HazardFx.chunk, HazardFx.clearFloor, HazardFx.flat, HazardFx.lump, HazardFx.solid
local progress = HazardFxModel.progress

local KitchenFx = {}

local WHITE = Color3.new(1, 1, 1)
local INK = UiStyle.Colors.Ink
local TRAY = Config.Toaster.TraySize
local LEAN = 14 -- degrees the blast's ice leans out over the zone's edge

KitchenFx.FOLDER_NAME = "KitchenFx"
KitchenFx.ART = table.freeze({
	Tray = "ToasterTray",
	Rods = "ToasterGlow",
	Lamp = "FridgeLight",
})
KitchenFx.THROW = UiStyle.World.SkyTable
KitchenFx.ICE = Color3.fromRGB(150, 218, 250)
KitchenFx.DEEP = Color3.fromRGB(104, 188, 240) -- the stronger ice: on feet and their splinters, the short teeth, a third of the shards
KitchenFx.HOT = Color3.fromRGB(228, 156, 92) -- the rods at the pop: Neon shows far brighter than it is stored
KitchenFx.LIT = Color3.fromRGB(176, 200, 220) -- the fridge's lamp at the blast
KitchenFx.CRUST = Color3.fromRGB(178, 112, 62)
KitchenFx.CRUMB = Color3.fromRGB(240, 206, 150)
KitchenFx.SPOT = 3 -- studs round the spot the toaster throws to
KitchenFx.SLOT = 0.49 -- where the slice comes out, as a share of the way from the toaster's middle to its front
KitchenFx.HIDDEN = 4 -- studs its middle rests under the toaster's top
KitchenFx.THAW_SECONDS = 1.3 -- after the freeze, for clients that hear of the thaw late
KitchenFx.MOMENT = 0.3 -- seconds in which everyone's ice breaks with one sound

local PALE = KitchenFx.ICE:Lerp(WHITE, 0.6)
-- The frost on the floor: what came first, next to the fridge, is the deepest; its front is pale, behind the white line.
-- The tall teeth of its wall are the deepest blue too.
local OLD, MID, NEW =
	Color3.fromRGB(72, 150, 214), KitchenFx.ICE:Lerp(KitchenFx.DEEP, 0.6), KitchenFx.ICE:Lerp(WHITE, 0.25)
local SHARDS = { PALE, KitchenFx.DEEP, KitchenFx.ICE } -- in turn, so they stand out from each other and from the fridge

type Art = { part: BasePart, color: Color3 }
type Piece = { art: { [string]: Art }, pulse: Tween?, state: string?, connections: { RBXScriptConnection } }
type Ice = { model: Model, since: number, thawed: number?, splinters: number }

local connections: { RBXScriptConnection } = {}
local pieces: { [Instance]: Piece } = {}
local stands: { [string]: HazardFx.Act } = {} -- the act of whoever stands on a tray
local ices: { [number]: Ice } = {}
local lastBreak = -math.huge

-- Reduced Motion. A field, so the spec can switch it on.
function KitchenFx.still(): boolean
	return GuiService.ReducedMotionEnabled
end

local set = HazardFx.new(KitchenFx.FOLDER_NAME, function()
	return KitchenFx.still()
end)
-- Draws every piece at server time `now`. Public for the spec.
KitchenFx.step = set.step
KitchenFx.onRoundState = set.onRoundState

local function nothing() end

-- You: your id among the fighters. A field, like the next one, so the spec can be someone.
function KitchenFx.me(): number?
	return if RunService:IsClient() then Players.LocalPlayer.UserId else nil
end

-- Where your own screen's edges are drawn.
function KitchenFx.screen(): Instance?
	return if RunService:IsClient() then Players.LocalPlayer:FindFirstChildOfClass("PlayerGui") else nil
end

local function isMe(id: number): boolean
	return id == KitchenFx.me()
end

-- Everyone's body, by id.
local function bodies(): { [number]: Model }
	local found = Fighters.bots()
	for _, player in Players:GetPlayers() do
		if player.Character then
			found[player.UserId] = player.Character
		end
	end
	return found
end

-- A knocked-out body stays where it fell until the next round, and keeps what the server gave it.
local function knockedOut(body: Model): boolean
	local humanoid = body:FindFirstChildOfClass("Humanoid")
	return humanoid ~= nil and humanoid.Health <= 0
end

-- Whether a body stands on this tray, as the server asks it.
local function standsOn(tray: CFrame, body: Model): boolean
	local root = body:FindFirstChild("HumanoidRootPart")
	return root ~= nil
		and root:IsA("BasePart")
		and not knockedOut(body)
		and PushRules.standsOn(tray, TRAY, root.Position)
end

local function attachment(instance: Instance, name: string): Attachment?
	local found = instance:FindFirstChild(name)
	return if found and found:IsA("Attachment") then found else nil
end

-- The map's own parts -----------------------------------------------------------------------------------------------

-- The tray and the rods in the state the server gave them.
local function paint(piece: Piece)
	if piece.pulse then
		piece.pulse:Cancel()
		piece.pulse = nil
	end
	local state = KitchenFxModel.tray(piece.state)
	local tray, rods = piece.art.Tray, piece.art.Rods
	if tray then
		tray.part.Color = if state == "Ready"
			then tray.color
			else tray.color:Lerp(INK, if state == "Wait" then 0.5 else 0.8)
		if state == "Ready" then
			local calm = if KitchenFx.still() then 0.25 else 1
			local info =
				TweenInfo.new(HazardFx.PULSE_SECONDS, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true)
			local pulse = TweenService:Create(tray.part, info, { Color = tray.color:Lerp(INK, 0.3 * calm) })
			piece.pulse = pulse
			pulse:Play()
		end
	end
	if rods then
		rods.part.Color = if state == "Ready"
			then rods.color
			else rods.color:Lerp(INK, if state == "Wait" then 0.35 else 0.75)
	end
end

local WANTED: { [string]: { string } } = { Toaster = { "Tray", "Rods" }, FridgeDoor = { "Lamp" } }

-- Takes over the colours of a piece's art, and follows its attributes. Public for the spec.
function KitchenFx.attach(instance: Instance)
	local kind = instance:GetAttribute("Kind")
	local wanted = if type(kind) == "string" then WANTED[kind] else nil
	if pieces[instance] or not wanted then
		return
	end
	local map = instance -- the model right under Workspace
	while map.Parent and map.Parent ~= Workspace do
		map = map.Parent
	end
	local piece: Piece = { art = {}, connections = {} }
	pieces[instance] = piece
	local function take(part: Instance?): boolean
		for _, key in wanted do
			if part and part:IsA("BasePart") and part.Name == (KitchenFx.ART :: { [string]: string })[key] then
				local known = piece.art[key]
				if not known or known.part ~= part then -- streamed back in, it can still wear our colour
					piece.art[key] = { part = part, color = part.Color }
				end
				return true
			end
		end
		return false
	end
	for _, key in wanted do
		take(map:FindFirstChild((KitchenFx.ART :: { [string]: string })[key], true))
	end
	table.insert(
		piece.connections,
		map.DescendantAdded:Connect(function(part) -- the map arrives part by part, and streaming can bring one back
			if take(part) then
				paint(piece)
			end
		end)
	)
	if kind == "Toaster" then
		piece.state = instance:GetAttribute("Tray") :: any
		table.insert(
			piece.connections,
			instance:GetAttributeChangedSignal("Tray"):Connect(function()
				piece.state = instance:GetAttribute("Tray") :: any
				paint(piece)
			end)
		)
		local function stand()
			KitchenFx.onStand(instance, instance:GetAttribute("PopsAt"), Workspace:GetServerTimeNow())
		end
		table.insert(piece.connections, instance:GetAttributeChangedSignal("PopsAt"):Connect(stand))
		stand()
	end
	paint(piece)
end

-- Ends a warning, or an act that is going on.
local function quit(act: HazardFx.Act)
	set.drop(act)
	if not act.acted then
		HazardFx.silence(act)
	end
end

-- Whoever stood on this toaster's tray doesn't any more, or the toaster is gone.
local function endStand(id: string)
	local stand = stands[id]
	if stand and set.acts[id] == stand then -- else the throw has taken its place
		quit(stand)
	end
	stands[id] = nil
end

-- Lets go of a piece and gives its art the map's colours back. Public for the spec.
function KitchenFx.detach(instance: Instance)
	local piece = pieces[instance]
	if piece == nil then
		return
	end
	endStand(instance.Name) -- or its next frame heats the rods again
	local act = set.acts[instance.Name]
	if act and not act.acted and instance:GetAttribute("Kind") == "FridgeDoor" then
		quit(act) -- after the blast it goes on: it draws the ice on feet that are still held
	end
	pieces[instance] = nil
	for _, connection in piece.connections do
		connection:Disconnect()
	end
	if piece.pulse then
		piece.pulse:Cancel()
	end
	for _, art in piece.art do
		art.part.Color = art.color
	end
end

-- Reduced Motion was switched: a running pulse would keep its old strength, so start it again. Public for the spec.
function KitchenFx.refresh()
	for instance, piece in pieces do
		if instance:GetAttribute("Kind") == "Toaster" then
			piece.state = instance:GetAttribute("Tray") :: any
		end
		paint(piece)
	end
end

-- The toaster ---------------------------------------------------------------------------------------------------------

-- A square frame on the tray, its outer edge `half` studs from the middle, as the server checks it.
local function square(
	rig: HazardFx.Rig,
	name: string,
	layer: number,
	color: Color3,
	onTop: boolean,
	half: number,
	wide: number
)
	local inner = math.max(half - wide, 0)
	local aside = (half + inner) / 2
	bar(rig, `{name}Front`, layer, color, onTop, 2 * half, 0, inner, half, 0)
	bar(rig, `{name}Back`, layer, color, onTop, 2 * half, 0, -half, -inner, 0)
	bar(rig, `{name}Left`, layer, color, onTop, half - inner, 0, -half, half, -aside)
	bar(rig, `{name}Right`, layer, color, onTop, half - inner, 0, -half, half, aside)
end

-- The toaster's `PopsAt`: someone stands on the tray until then, or nobody (0). Public for the spec.
function KitchenFx.onStand(instance: Instance, popsAt: any, now: number)
	local id = instance.Name
	if stands[id] and popsAt ~= stands[id].at then
		endStand(id)
	end
	local plate = attachment(instance, "Plate")
	if type(popsAt) ~= "number" or popsAt <= now or not plate then
		return
	end
	local rig = set.rigOf(id, plate.WorldCFrame)
	local from = popsAt - Config.Toaster.StandSeconds
	local piece = pieces[instance]
	local rods = piece and piece.art.Rods
	local half = TRAY / 2
	local framed = false -- your own screen
	local act: HazardFx.Act = {
		id = id,
		at = popsAt,
		ends = popsAt + HazardFx.LATE_SECONDS, -- by then the pop's own event is here, or it didn't throw
		acted = false,
		committed = false,
		warning = "ToasterCoils",
		draw = function(t)
			local k = progress(from, popsAt, t)
			if rods then
				rods.part.Color = rods.color:Lerp(KitchenFx.HOT, k)
			end
			clearFloor(rig)
			local left = half * (1 - k)
			square(rig, "Fill", 0, KitchenFx.THROW, false, half, half - left)
			square(rig, "Rim", 1, INK, true, half, HazardFx.RIM)
			square(rig, "Line", 2, WHITE, true, left, HazardFx.LINE)
			HazardFx.wall(rig, "Hoop", 0.1 + KitchenFxModel.CHARGE * k, half, 0.2, 0.7, KitchenFx.THROW, WHITE)
			-- Only if it is you whom the server names, and you still stand there as far as you can see.
			local me = KitchenFx.me()
			local body = if me and instance:GetAttribute("PopsFor") == me then Fighters.find(me) else nil
			local charge = if k < 1 and body and standsOn(plate.WorldCFrame, body) then k else 0
			if framed or charge > 0 then
				ScreenEdge.charge(KitchenFx.screen(), charge, KitchenFx.THROW)
				framed = charge > 0
			end
		end,
		burst = nothing,
		finish = function()
			if framed then
				ScreenEdge.charge(nil, 0, KitchenFx.THROW)
			end
			if piece and pieces[instance] == piece then -- else the toaster is gone, and its art has its colours back
				paint(piece)
			end
		end,
	}
	stands[id] = act
	set.begin(act, now)
	HazardFx.sound("ToasterCoils", plate.WorldPosition)
end

-- The slice of toast: an ink edge, the crust and the pale bread, each a block with two round shoulders.
local TOAST = table.freeze({
	{ color = INK, grow = 0.3, thick = 0.9 },
	{ color = KitchenFx.CRUST, grow = 0, thick = 1.2 },
	{ color = KitchenFx.CRUMB, grow = -0.65, thick = 1.35 },
})

local function slice(rig: HazardFx.Rig, cframe: CFrame?)
	for i, layer in TOAST do
		local at = cframe or CFrame.identity
		local size = if cframe then Vector3.new(7 + 2 * layer.grow, 4.7 + 2 * layer.grow, layer.thick) else Vector3.zero
		solid(rig, `Toast{3 * i - 2}`, "Block", layer.color, at * CFrame.new(0, -1.15, 0), size)
		local round = if cframe then 2 * (2.1 + layer.grow) else 0
		for j, side in { -1, 1 } do
			local shoulder = at * CFrame.new(1.9 * side, 1.4, 0) * CFrame.Angles(0, math.pi / 2, 0)
			solid(
				rig,
				`Toast{3 * i - 2 + j}`,
				"Cylinder",
				layer.color,
				shoulder,
				Vector3.new(layer.thick, round, round)
			)
		end
	end
end

-- Where the slice hides: in the slot on the tray's side, looking the tray's way.
local function slotOf(toaster: BasePart, tray: Vector3): CFrame
	local box = toaster.CFrame
	local way = tray - box.Position
	local front, deep = box.LookVector, toaster.Size.Z
	if math.abs(box.RightVector:Dot(way)) > math.abs(front:Dot(way)) then
		front, deep = box.RightVector, toaster.Size.X
	end
	front *= if front:Dot(way) < 0 then -1 else 1
	local top = box.Position + box.UpVector * (toaster.Size.Y / 2 - KitchenFx.HIDDEN)
	return CFrame.lookAlong(top + front * deep / 2 * KitchenFx.SLOT, front, box.UpVector)
end

-- The ring of cloud that rolls out from under someone who is thrown, or lands.
local function ring(rig: HazardFx.Rig, floor: CFrame, clouds: number, radius: number, since: number)
	for i = 1, clouds do
		local place, size = KitchenFxModel.ring(i, clouds, radius, since)
		lump(rig, i, if i % 3 == 0 then KitchenFx.THROW:Lerp(WHITE, 0.35) else WHITE, floor * place, size)
	end
end

local function throw(instance: Instance, payload: Types.ToasterFiredPayload, now: number)
	local plate = attachment(instance, "Plate")
	if not plate then
		return
	end
	local id, tray = instance.Name, plate.WorldCFrame
	local rig = set.rigOf(id, tray)
	local late = now - payload.firedAt > HazardFx.LATE_SECONDS
	-- Its news travels a moment, and so does the throw itself: from then on, or the flash would be over already.
	local at = if late then payload.firedAt else math.max(payload.firedAt, now)
	local rises = not late and set.flies(tray.Position, isMe(payload.combatantId))
	local slot = if rises and instance:IsA("BasePart") then slotOf(instance, tray.Position) else nil
	local counts = KitchenFxModel.counts(HazardFx.touch())
	local over, air = tray:PointToObjectSpace(payload.target), payload.landsAt - payload.firedAt
	set.begin({
		id = id,
		at = at,
		ends = at + KitchenFxModel.TOAST_SECONDS,
		acted = false,
		committed = true,
		draw = function(t)
			clearFloor(rig)
			local since = t - at
			local flash = since >= 0 and since < HazardFxModel.FLASH_SECONDS
			if flash then
				bar(rig, "Flash", 0, WHITE, false, TRAY, 0, -TRAY / 2, TRAY / 2, 0)
				square(rig, "Rim", 1, INK, true, TRAY / 2, HazardFx.RIM)
			end
			for i = 1, if rises then HazardFxModel.HOOPS else 0 do
				local where, share, tall = KitchenFxModel.hoop(i, over, Config.Toaster.Rise, air, since)
				local color = if flash then WHITE else KitchenFx.THROW:Lerp(WHITE, if i == 2 then 0.35 else 0)
				HazardFx.wall(rig, `Hoop{i}`, 0, TRAY / 2 * share, 0.2, tall, color, INK, where)
			end
			if rises then
				ring(rig, tray, counts.Clouds, TRAY / 2, since)
			end
			local after = at + HazardFxModel.FLASH_SECONDS -- or they are a dark knot in the white flash
			for i = 1, if rises and t >= after then counts.Chunks else 0 do
				local offset, size = HazardFxModel.drop(i, counts.Chunks, TRAY, progress(after, after + 0.52, t))
				local color = if i % 2 == 0 then KitchenFx.CRUMB else KitchenFx.CRUST
				local turned = CFrame.Angles(i + 7 * since, 2 * i + 4 * since, 0)
				chunk(rig, `Chunk{i}`, color, tray * CFrame.new(offset) * turned, Vector3.new(1.5, 1.1, 0.7) * size)
			end
			if slot then
				local up, turned = KitchenFxModel.toast(since)
				slice(rig, if up then slot * CFrame.new(0, up, 0) * CFrame.Angles(turned, 0, 0) else nil)
			end
		end,
		burst = function()
			HazardFx.sound("ToasterPop", tray.Position)
		end,
		finish = nothing,
	}, now)
end

-- The spot on the plate, as high as the floor there is: the disc stands a little over the counter.
local function floorAt(spot: Vector3): Vector3
	local hit = Workspace:Raycast(spot + Vector3.yAxis * 2, Vector3.yAxis * -4, set.solidOnly())
	return if hit then hit.Position else spot
end

-- How high a body's root stands over its feet. Avatars differ: 2.4 to 3.3 studs on the ones we have.
local function standing(root: BasePart): number
	local humanoid = root.Parent and root.Parent:FindFirstChildOfClass("Humanoid")
	return if humanoid then humanoid.HipHeight + root.Size.Y / 2 else Config.Push.StandHeight
end

local function cameDown(combatantId: number, spot: Vector3): boolean
	local body = Fighters.find(combatantId)
	local root = body and body:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then
		return false
	end
	local from = root.Position - spot
	return Vector3.new(from.X, 0, from.Z).Magnitude <= Config.Toaster.SpotClearRadius and from.Y <= standing(root) + 1
end

local function landing(payload: Types.ToasterFiredPayload, now: number)
	local from, at, spot, radius = payload.firedAt, payload.landsAt, floorAt(payload.target), KitchenFx.SPOT
	local rig = set.rigOf(`{payload.pieceId}Spot`, CFrame.new(spot))
	local clouds, down = 0, nil :: number?
	set.begin({
		id = `{payload.pieceId}Spot`,
		at = at,
		ends = at + HazardFx.LATE_SECONDS + HazardFxModel.PUFF_SECONDS + 0.04,
		acted = false,
		committed = true, -- they are in the air: a round that ends doesn't stop that
		draw = function(t)
			clearFloor(rig)
			if t < at then
				local left = radius * (1 - progress(from, at, t))
				flat(rig, "Base", 0, KitchenFx.THROW:Lerp(WHITE, 0.6), false, radius, 0)
				flat(rig, "Fill", 1, KitchenFx.THROW, false, radius, left)
				flat(rig, "Rim", 2, INK, true, radius, radius - HazardFx.RIM)
				flat(rig, "Line", 3, WHITE, true, left, left - HazardFx.LINE)
			elseif not down and t <= at + HazardFx.LATE_SECONDS and cameDown(payload.combatantId, spot) then
				-- Their throw begins when they hear of it, so they come down as late as that. With lag they can also
				-- have left the tray in time after all: then nobody comes down.
				down = t
				if set.flies(spot, isMe(payload.combatantId)) then
					clouds = KitchenFxModel.counts(HazardFx.touch()).Clouds
				end
			end
			ring(rig, CFrame.new(spot), clouds, radius * 0.9, t - (down or t))
		end,
		burst = nothing,
		finish = nothing,
	}, now)
end

function KitchenFx.onToaster(payload: Types.ToasterFiredPayload, now: number)
	local instance = HazardFx.find("Toaster", payload.pieceId)
	if instance then
		throw(instance, payload, now)
	end
	landing(payload, now)
end

-- The fridge ----------------------------------------------------------------------------------------------------------

local function breakIce(id: number, ice: Ice, now: number)
	local n = 0
	for _ in ices do
		n += 1
	end
	ice.thawed, ice.splinters = now, KitchenFxModel.splinters(HazardFx.touch(), n)
	local root = ice.model:FindFirstChild("HumanoidRootPart")
	if (isMe(id) or now - lastBreak > KitchenFx.MOMENT) and root and root:IsA("BasePart") then
		lastBreak = now
		HazardFx.sound(
			"IceBreak",
			if isMe(id) then (Workspace.CurrentCamera :: Camera).CFrame.Position else root.Position
		)
	end
end

-- The block of ice round a character's feet, or its splinters once the server let go.
local function drawIce(id: number, ice: Ice, root: BasePart, now: number)
	local feet = root.Position - Vector3.yAxis * standing(root)
	local rig = set.rigOf(`Ice{id}`, CFrame.new(feet))
	local thawed = ice.thawed
	local grown = 0.6 + 0.4 * math.clamp((now - ice.since) / 0.08, 0, 1)
	local size = if thawed then Vector3.zero else Vector3.new(3.4, 2.1, 2.8) * grown
	local _, yaw = root.CFrame:ToOrientation()
	local place = CFrame.new(feet + Vector3.yAxis * size.Y / 2) * CFrame.Angles(0, yaw, 0)
	chunk(rig, "Lump1", KitchenFx.DEEP, place, size, 0.2) -- the feet show in it
	if thawed and not KitchenFx.still() then
		for i = 1, ice.splinters do
			local offset, wide = KitchenFxModel.splinter(i, ice.splinters, now - thawed)
			local color = if i % 3 == 0 then WHITE else KitchenFx.DEEP
			local turned = CFrame.Angles(i + 9 * (now - thawed), 2 * i, 0)
			chunk(rig, `Lump{i + 1}`, color, turned + feet + offset, Vector3.new(1.5, 1.1, 0.8) * wide)
		end
	end
end

local function clearIce(id: number)
	ices[id] = nil
	set.forget(`Ice{id}`) -- bots get new ids all the time
end

-- Everyone the server has frozen, from the blast until the last ice is off the floor. Returns how much of it is on your own
-- screen.
local function drawFrozen(now: number): number
	local mine = 0
	for id, model in bodies() do
		local held = model:GetAttribute("FrozenUntil") ~= nil and not knockedOut(model)
		local ice = ices[id]
		if held and (ice == nil or ice.thawed ~= nil or ice.model ~= model) then
			ices[id] = { model = model, since = now, splinters = 0 }
		elseif not held and ice and not ice.thawed then
			breakIce(id, ice, now)
		end
	end
	for id, ice in table.clone(ices) do
		local root = ice.model:FindFirstChild("HumanoidRootPart")
		local thawed = if ice.thawed then now - ice.thawed else nil
		if
			not ice.model:IsDescendantOf(Workspace)
			or not root
			or not root:IsA("BasePart")
			or (thawed and thawed >= KitchenFxModel.BREAK_SECONDS)
		then
			clearIce(id)
			continue
		end
		drawIce(id, ice, root, now)
		if isMe(id) then
			mine = KitchenFxModel.edge(now - ice.since, thawed)
		end
	end
	return mine
end

-- Whether you stand in the cold zone, as the server asks it at the blast.
local function inCold(zone: BasePart): boolean
	local id = KitchenFx.me()
	local body = if id then Fighters.find(id) else nil
	local root = body and body:FindFirstChild("HumanoidRootPart")
	if not body or not root or not root:IsA("BasePart") or knockedOut(body) then
		return false
	end
	local at, half = zone.CFrame:PointToObjectSpace(root.Position):Abs(), zone.Size / 2
	return at.X <= half.X and at.Y <= half.Y and at.Z <= half.Z
end

function KitchenFx.onFridge(payload: Types.FridgeBlastPayload, now: number)
	local instance = HazardFx.find("FridgeDoor", payload.pieceId)
	if not instance or not instance:IsA("BasePart") then
		return
	end
	local from, at, hold = payload.warnedAt, payload.blastsAt, payload.freezeSeconds
	local out = attachment(instance, "Blast")
	local way = if out then out.WorldCFrame.LookVector else instance.CFrame.LookVector
	local zone, length, width = KitchenFxModel.zone(instance.CFrame, instance.Size, way)
	local rig = set.rigOf(payload.pieceId, zone)
	local middle = zone * Vector3.new(0, 0, -length / 2)
	local piece = pieces[instance]
	local lamp = piece and piece.art.Lamp
	local strips = KitchenFxModel.STRIPS
	local strip = width / strips
	local counts = KitchenFxModel.counts(HazardFx.touch())
	local teeth = if set.flies(middle, false) then strips else 0 -- up to the blast
	local shards = 0 -- from the blast on
	local caught = false -- whether you stood in it, the last time it mattered
	set.begin({
		id = payload.pieceId,
		at = at,
		ends = at + hold + KitchenFx.THAW_SECONDS,
		acted = false,
		committed = false,
		warning = "FridgeFans",
		draw = function(t)
			local k, since = progress(from, at, t), t - at
			local flash = since >= 0 and since < HazardFxModel.FLASH_SECONDS
			if lamp and pieces[instance] == piece then -- else the fridge is gone, and its lamp has its colour back
				lamp.part.Color =
					lamp.color:Lerp(KitchenFx.LIT, if since < 0 then k else 1 - progress(at, at + hold, t))
			end
			clearFloor(rig)
			local melted = KitchenFxModel.melted(since, hold)
			for i = 1, if melted < 1 then strips else 0 do
				local aside = (i - 0.5) * strip - width / 2
				local far = length * KitchenFxModel.frost(i, k)
				local near = length * melted
				local deep, mid = KitchenFxModel.bands(i)
				-- One over the other: the strips overlap a little, and two blues at one height flicker.
				local function band(name: string, layer: number, color: Color3, share: number)
					if far * share > near then
						color = if flash then WHITE else color
						bar(rig, `{name}{i}`, layer, color, false, strip + 0.04, 0, near, far * share, aside)
					end
				end
				band("Frost", 0, NEW, 1)
				band("Mid", 1, MID, mid)
				band("Deep", 2, OLD, deep)
				if since < 0 then
					bar(
						rig,
						`Line{i}`,
						4,
						WHITE,
						true,
						strip + 0.04,
						0,
						math.max(far - 2.5 * HazardFx.LINE, 0),
						far,
						aside
					)
				end
			end
			if since < HazardFxModel.FLASH_SECONDS then
				local rim = HazardFx.RIM
				bar(rig, "RimFront", 3, INK, true, width, 0, length - rim, length, 0)
				bar(rig, "RimLeft", 3, INK, true, rim, 0, 0, length, (rim - width) / 2)
				bar(rig, "RimRight", 3, INK, true, rim, 0, 0, length, (width - rim) / 2)
			end
			for i = 1, math.max(teeth, shards) do
				local foot, tall, wide = CFrame.identity, 0, 0
				if since < 0 then
					foot, tall, wide = KitchenFxModel.tooth(i, strips, width, k, length * KitchenFxModel.frost(i, k))
				elseif i <= shards then
					foot, tall, wide = KitchenFxModel.shard(i, shards, length, width, since, hold)
				end
				local lean = CFrame.Angles(-math.rad(LEAN), math.pi / 4, 0) -- the tip leans out
				local size = Vector3.new(wide, tall, wide)
				local color = SHARDS[i % 3 + 1]
				if flash then
					color = WHITE
				elseif since < 0 then
					color = if i % 2 == 1 then OLD else KitchenFx.DEEP -- strong blues: behind them is the pale fridge
				end
				HazardFx.shard(rig, i, color, zone * foot * lean * CFrame.new(0, tall / 2, 0), size)
			end
			if since < 0 then
				caught = inCold(instance)
			end
			local frozen = if since >= 0 then drawFrozen(t) else 0
			local chill = if caught then KitchenFxModel.chill(k, since) else 0
			ScreenEdge.frost(KitchenFx.screen(), math.max(frozen, chill))
		end,
		burst = function()
			HazardFx.sound("FridgeBlast", middle)
			if set.flies(middle, false) then
				shards = counts.Shards
			end
		end,
		finish = function()
			if lamp then
				lamp.part.Color = lamp.color
			end
			for id in table.clone(ices) do
				clearIce(id)
			end
			ScreenEdge.frost(nil, 0)
		end,
	}, now)
	if now < at then
		HazardFx.sound("FridgeFans", middle)
	end
end

function KitchenFx.start()
	if #connections > 0 then
		return
	end
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	connections = {
		Remotes.ToasterFired.OnClientEvent:Connect(function(payload)
			KitchenFx.onToaster(payload, Workspace:GetServerTimeNow())
		end),
		Remotes.FridgeBlast.OnClientEvent:Connect(function(payload)
			KitchenFx.onFridge(payload, Workspace:GetServerTimeNow())
		end),
		Remotes.RoundState.OnClientEvent:Connect(function(payload)
			KitchenFx.onRoundState(payload, Workspace:GetServerTimeNow())
		end),
		CollectionService:GetInstanceAddedSignal("Interactive"):Connect(KitchenFx.attach),
		CollectionService:GetInstanceRemovedSignal("Interactive"):Connect(KitchenFx.detach),
		GuiService:GetPropertyChangedSignal("ReducedMotionEnabled"):Connect(KitchenFx.refresh),
	}
	for _, instance in CollectionService:GetTagged("Interactive") do
		KitchenFx.attach(instance)
	end
end

function KitchenFx.stop()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	set.stop()
	for instance in table.clone(pieces) do
		KitchenFx.detach(instance)
	end
	table.clear(stands)
	table.clear(ices)
	lastBreak = -math.huge
	ScreenEdge.clear()
end

return KitchenFx
