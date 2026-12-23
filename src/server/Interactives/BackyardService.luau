--!strict
-- Grandma's Backyard's pieces (#101; design: the hatimthegoat-ui comment on #101, approved by the owner 2026-12-22).
-- A part or Model tagged `Interactive` on the loaded map, by its `Kind`:
--   "Trampoline"   stand on it: a dip, then it throws you up, the way you are moving. Players only; bots walk over it.
--   "Sprinkler"    on a timer: a warning, then everyone near it hops outwards. No damage.
--   "GnomeTurret"  someone on its `Plate` child: it locks onto the nearest one it sees, warns, then sprays a wedge
--                  for a flat Config.GnomeTurret.Damage (CombatService.hazardHits). Tall cover blocks it, low doesn't.
-- Everything is the server's: there is no client remote. It reads the positions the round loop already has, only
-- during a Round, and only runs on a map that has a piece. A push is decided here and done where the body is
-- simulated: the player's own client (Remotes.Pushed), or here for a bot (shared/Movement/PushBody).
-- Clients draw each piece from its event (TrampolineBounced, SprinklerBurst, GnomeFired; #102).
-- Round end: a warning or spray still pending is dropped. A dip already under way still throws: the client has it.
-- Rules: BackyardRules (pure). Spec: tests/integration/BackyardPieces.spec.luau
local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PushBody = require(ReplicatedStorage.Shared.Movement.PushBody)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local BotConfig = require(script.Parent.Parent.Bots.BotConfig)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local MapService = require(script.Parent.Parent.Maps.MapService)
local RoundService = require(script.Parent.Parent.Rounds.RoundService)
local BackyardRules = require(script.Parent.BackyardRules)
local LauncherRules = require(script.Parent.LauncherRules)

local T, S, G = Config.Trampoline, Config.Sprinkler, Config.GnomeTurret
local STAND = Config.Push.StandHeight
local CHECK_SECONDS = 1 / G.PlateCheckHz

type Body = LauncherRules.Body
type Trampoline = { id: string, instance: Instance, top: Vector3, mat: BackyardRules.Mat }
type Sprinkler = { id: string, instance: Instance, centre: Vector3, timer: BackyardRules.Timer }
type Gnome = { id: string, instance: Instance, base: Vector3, plate: Vector3, state: BackyardRules.Gnome }

export type EventName = "TrampolineBounced" | "SprinklerBurst" | "GnomeFired" | "Pushed"
-- `id`: the body pushed, for Pushed.
export type EventListener = (name: EventName, payload: any, id: number?) -> ()
export type BodySource = () -> { Body }

local BackyardService = {}

local trampolines: { Trampoline } = {}
local sprinklers: { Sprinkler } = {}
local gnomes: { Gnome } = {}
local nextPlateCheck = 0
local started = false
local heartbeat: RBXScriptConnection? = nil
local bodySource: BodySource? = nil
local listeners: { EventListener } = {}

local sightParams = RaycastParams.new()
sightParams.FilterType = Enum.RaycastFilterType.Exclude
sightParams.RespectCanCollide = true -- what shots pass through doesn't stop foam either
sightParams.IgnoreWater = true

local function tell(name: EventName, payload: any, id: number?)
	for _, listener in table.clone(listeners) do
		task.spawn(listener, name, payload, id)
	end
end

-- What was already said about each piece, so a wrong one says it once per map and not every round.
local warned: { [Instance]: { [string]: boolean } } = {}
local function warnOnce(instance: Instance, message: string)
	local said = warned[instance] or {}
	warned[instance] = said
	if not said[message] then
		said[message] = true
		warn(`[Backyard] {instance:GetFullName()}: {message}`)
	end
end

-- Half a part's size along the world's axes, whichever way it is turned.
local function worldHalf(part: BasePart): Vector3
	local cf, half = part.CFrame, part.Size / 2
	return cf.RightVector:Abs() * half.X + cf.UpVector:Abs() * half.Y + cf.LookVector:Abs() * half.Z
end

-- The middle of a piece's top and of its base, from its world box without the `Plate` child: a plate beside the gnome
-- would pull its middle over. nil when it has no part.
local function topAndBase(instance: Instance): (Vector3?, Vector3?)
	local parts: { Instance } = if instance:IsA("Model") then instance:GetDescendants() else { instance }
	local plate = instance:FindFirstChild("Plate")
	local low, high = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, part in parts do
		if part:IsA("BasePart") and part ~= plate and not (plate and part:IsDescendantOf(plate)) then
			local half = worldHalf(part)
			low, high = low:Min(part.Position - half), high:Max(part.Position + half)
		end
	end
	if low.X > high.X then
		return nil, nil
	end
	local middle = (low + high) / 2
	return Vector3.new(middle.X, high.Y, middle.Z), Vector3.new(middle.X, low.Y, middle.Z)
end

local function pointOf(child: Instance?): Vector3?
	if child and child:IsA("BasePart") then
		return child.Position
	elseif child and child:IsA("Attachment") then
		return child.WorldPosition
	elseif child and child:IsA("Model") then
		return child:GetPivot().Position
	end
	return nil
end

-- Finds the loaded map's pieces for a round that started at `t`.
local function discover(t: number)
	local ids: { [string]: boolean } = {}
	for _, instance in CollectionService:GetTagged("Interactive") do
		local kind = instance:GetAttribute("Kind")
		if kind ~= "Trampoline" and kind ~= "Sprinkler" and kind ~= "GnomeTurret" then
			continue
		elseif not MapService.contains(instance) then
			continue
		end
		local top, base = topAndBase(instance)
		if not top or not base then
			warnOnce(instance, "no part in it (use a part, or a Model with parts)")
			continue
		end
		local id, n = instance.Name, 1
		while ids[id] do
			n += 1
			id = `{instance.Name}_{n}`
		end
		if n > 1 then
			warnOnce(instance, `its name is taken, so its events say {id}, which no client can find; rename it`)
		end
		ids[id] = true
		if kind == "Trampoline" then
			table.insert(trampolines, { id = id, instance = instance, top = top, mat = BackyardRules.newMat() })
		elseif kind == "Sprinkler" then
			local timer = BackyardRules.newTimer(t)
			table.insert(sprinklers, { id = id, instance = instance, centre = base, timer = timer })
		else
			local plate = pointOf(instance:FindFirstChild("Plate"))
			if plate then
				local state = BackyardRules.newGnome(t)
				instance:SetAttribute("ReadyAt", state.readyAt)
				table.insert(gnomes, { id = id, instance = instance, base = base, plate = plate, state = state })
			else
				warnOnce(instance, "no Plate child, so nobody can set it off")
			end
		end
	end
end

local function standingBodies(): { Body }
	local bodies = {}
	for id, model in RoundService.standing() do
		local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(bodies, { id = id, position = root.Position, model = model })
		end
	end
	return bodies
end

local function readBodies(): { Body }
	local source = bodySource
	return if source then source() else standingBodies()
end

-- Bot ids count down from FirstId. Below 0 isn't enough: Studio's test players are -1 to -8.
local function isBot(id: number): boolean
	return id <= BotConfig.FirstId
end

local function push(body: Body, payload: Types.PushedPayload)
	local id = body.id
	if isBot(id) then
		if body.model then
			PushBody.start(body.model, payload.direction, payload.speed, payload.apexY)
		end
	else
		local player = Players:GetPlayerByUserId(id)
		if player then
			Remotes.Pushed:FireClient(player, payload)
		end
	end
	tell("Pushed", payload, id)
end

local function stepTrampoline(piece: Trampoline, t: number, bodies: { Body })
	for _, body in bodies do
		if isBot(body.id) then
			continue
		end
		BackyardRules.watch(piece.mat, piece.top, body.id, body.position, t)
		if not BackyardRules.onMat(piece.top, body.position) then
			continue
		end
		local launchesAt = BackyardRules.bounce(piece.mat, body.id, t)
		if launchesAt then
			local payload: Types.TrampolineBouncedPayload =
				{ pieceId = piece.id, combatantId = body.id, steppedAt = t, launchesAt = launchesAt }
			Remotes.TrampolineBounced:FireAllClients(payload)
			tell("TrampolineBounced", payload)
			push(body, { at = launchesAt, speed = T.Speed, apexY = piece.top.Y + STAND + T.Rise })
		end
	end
end

local function stepSprinkler(piece: Sprinkler, t: number)
	local due = BackyardRules.tick(piece.timer, t)
	if due == "Warn" then
		local payload: Types.SprinklerBurstPayload =
			{ pieceId = piece.id, centre = piece.centre, radius = S.Radius, burstsAt = piece.timer.burstsAt }
		Remotes.SprinklerBurst:FireAllClients(payload)
		tell("SprinklerBurst", payload)
	elseif due == "Burst" then
		for _, body in readBodies() do
			if BackyardRules.inSpray(piece.centre, body.position) and CombatService.pushable(body.id, t) then
				push(body, {
					at = t,
					speed = S.Speed,
					apexY = piece.centre.Y + STAND + S.Rise,
					direction = BackyardRules.outward(piece.centre, body.position),
				})
			end
		end
	end
end

-- Can the gnome's spray reach a body at `position`? Checked level at SightHeight: over Low cover, into Full cover.
local function seesFrom(gnome: Gnome): (Vector3) -> boolean
	local ignore: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(ignore, player.Character)
		end
	end
	local bots = workspace:FindFirstChild("Bots")
	if bots then
		table.insert(ignore, bots)
	end
	sightParams.FilterDescendantsInstances = ignore
	local from = gnome.base + Vector3.new(0, G.SightHeight, 0)
	return function(position: Vector3): boolean
		return workspace:Raycast(from, Vector3.new(position.X, from.Y, position.Z) - from, sightParams) == nil
	end
end

local function spray(gnome: Gnome, shot: BackyardRules.Shot)
	local sees = seesFrom(gnome)
	local hits: { CombatService.HazardHit } = {}
	for _, body in readBodies() do
		if BackyardRules.inWedge(gnome.base, shot.direction, body.position) and sees(body.position) then
			local attacker = LauncherRules.credit(shot.stepper, body.id, G.CreditStepper)
			table.insert(hits, { victim = body.id, attacker = attacker })
		end
	end
	CombatService.hazardHits(G.WeaponId, G.Damage, gnome.base, shot.spraysAt, hits)
end

local function stepPlate(gnome: Gnome, t: number, bodies: { Body })
	if not BackyardRules.gnomeReady(gnome.state, t) then
		return
	end
	local stepper = LauncherRules.stepperOn(gnome.plate, bodies)
	local direction = stepper and BackyardRules.aim(gnome.base, stepper, bodies, seesFrom(gnome))
	if not stepper or not direction then
		return
	end
	local shot = BackyardRules.trigger(gnome.state, t, stepper, direction)
	gnome.instance:SetAttribute("ReadyAt", shot.readyAt)
	local payload: Types.GnomeFiredPayload = {
		pieceId = gnome.id,
		origin = gnome.base,
		direction = direction,
		range = G.Range,
		degrees = G.WedgeDegrees,
		steppedAt = t,
		spraysAt = shot.spraysAt,
		readyAt = shot.readyAt,
	}
	Remotes.GnomeFired:FireAllClients(payload)
	tell("GnomeFired", payload)
end

-- One step at server time `t`. Trampolines are read every step so the dip starts at once; plates PlateCheckHz times
-- a second.
function BackyardService.step(t: number)
	if #trampolines > 0 then
		local bodies = readBodies()
		for _, piece in trampolines do
			stepTrampoline(piece, t, bodies)
		end
	end
	for _, piece in sprinklers do
		stepSprinkler(piece, t)
	end
	for _, gnome in gnomes do
		local shot = BackyardRules.spray(gnome.state, t)
		if shot then
			spray(gnome, shot)
		end
	end
	if #gnomes > 0 and t >= nextPlateCheck then
		nextPlateCheck = t + CHECK_SECONDS
		local bodies = readBodies()
		for _, gnome in gnomes do
			stepPlate(gnome, t, bodies)
		end
	end
end

function BackyardService.beginRound(t: number)
	BackyardService.endRound()
	discover(t)
	nextPlateCheck = t
	if started and #trampolines + #sprinklers + #gnomes > 0 then
		heartbeat = RunService.Heartbeat:Connect(function()
			BackyardService.step(workspace:GetServerTimeNow())
		end)
	end
end

function BackyardService.endRound()
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
	for _, gnome in gnomes do
		gnome.instance:SetAttribute("ReadyAt", 0)
	end
	table.clear(trampolines)
	table.clear(sprinklers)
	table.clear(gnomes)
end

-- `callback(name, payload, id?)` runs after each event a piece sends, in its own thread. Returns a function that
-- stops it.
function BackyardService.onEvent(callback: EventListener): () -> ()
	table.insert(listeners, callback)
	return function()
		local i = table.find(listeners, callback)
		if i then
			table.remove(listeners, i)
		end
	end
end

-- Specs only: read bodies from `source` instead of the round loop (nil: back to the round loop).
function BackyardService.useBodies(source: BodySource?)
	bodySource = source
end

function BackyardService.start()
	if started then
		return
	end
	started = true
	RoundService.onPhase(function(phase: Types.RoundPhase)
		if phase == "Round" then
			BackyardService.beginRound(workspace:GetServerTimeNow())
		else
			BackyardService.endRound()
		end
	end)
	MapService.onLoaded(function()
		table.clear(warned)
		BackyardService.endRound()
	end)
end

return BackyardService
