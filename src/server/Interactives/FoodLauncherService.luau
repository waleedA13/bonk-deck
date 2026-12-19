--!strict
-- Food launchers (#84; design: the hatimthegoat-ui comment on #84, approved by the owner 2026-12-19). A map part tagged
-- `Interactive` with `Kind = "FoodLauncher"` is a launcher. Someone standing on its plate (a living round participant,
-- player or bot) starts a launch: a wind-up, a lob, and a flat Config.FoodLauncher.Damage to everyone inside the
-- landing ring when it lands. Everything is the server's: there is no client remote. The server reads the positions
-- the round loop already has (RoundService.standing) PlateCheckHz times a second, only during a Round, and hits
-- through CombatService.hazardHits (the victim's dodge, shield and Mewing Streak rules; no attacker cards).
--   Map contract: launchers are read from the loaded map only (MapService.contains), found again at every round
--   start and dropped at its end (and when a new map loads), so nothing outlives a match. A launcher may hold a
--   `Plate` and a `Target` child (BasePart, Attachment or Model). A stand-in without them gets a fallback target
--   (a `TargetOffset` Vector3 attribute from the launcher, else Config FallbackTargetOffset) and a plate in front of
--   it (LauncherRules), with one warning per launcher per map load. A launcher whose target is closer than
--   MinTargetToSpawn to a `Spawn` pad stays off (warned).
--   Clients: `Remotes.LauncherFired` when a plate goes down (Types.LauncherFiredPayload), and on each launcher the
--   attributes `ReadyAt` (server time the plate works from; 0 outside a round or while switched off),
--   `PlatePosition` and `TargetPosition` (Vector3), for the feel hand-off's plate, ring and arc.
--   Round end: a launch still winding up or in the air is dropped; it never lands.
-- Rules: LauncherRules (pure). Spec: tests/integration/FoodLauncher.spec.luau

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local MapService = require(script.Parent.Parent.Maps.MapService)
local RoundService = require(script.Parent.Parent.Rounds.RoundService)
local LauncherRules = require(script.Parent.LauncherRules)

local C = Config.FoodLauncher
local TAG = "Interactive"
local KIND = "FoodLauncher"
local PLATE_CHECK_SECONDS = 1 / C.PlateCheckHz

type Launcher = {
	instance: Instance,
	id: string,
	plate: Vector3,
	target: Vector3,
	origin: Vector3,
	state: LauncherRules.State,
}

export type FiredListener = (payload: Types.LauncherFiredPayload) -> ()
export type BodySource = () -> { LauncherRules.Body }

local FoodLauncherService = {}

local launchers: { Launcher } = {}
local active = false
local nextPlateCheck = 0
local started = false
local heartbeat: RBXScriptConnection? = nil
local bodySource: BodySource? = nil
local firedListeners: { FiredListener } = {}
-- One warning per launcher and problem, cleared when a new map loads (its launchers are new instances). Not a weak
-- table: Roblox can drop an Instance key from a weak table while the Instance still exists.
local warned: { [Instance]: { [string]: boolean } } = {}

local function warnOnce(instance: Instance, key: string, message: string)
	local seen = warned[instance]
	if not seen then
		seen = {}
		warned[instance] = seen
	end
	if not seen[key] then
		seen[key] = true
		warn(`[FoodLauncher] {instance:GetFullName()}: {message}`)
	end
end

-- The launcher's box: its centre CFrame and size.
local function boxOf(instance: Instance): (CFrame?, Vector3?)
	if instance:IsA("BasePart") then
		return instance.CFrame, instance.Size
	elseif instance:IsA("Model") then
		return instance:GetBoundingBox()
	end
	return nil, nil
end

local function pointOf(child: Instance?): Vector3?
	if child == nil then
		return nil
	elseif child:IsA("BasePart") then
		return child.Position
	elseif child:IsA("Attachment") then
		return child.WorldPosition
	elseif child:IsA("Model") then
		return child:GetPivot().Position
	end
	return nil
end

local function spawnPads(): { Vector3 }
	local pads = {}
	for _, pad in CollectionService:GetTagged("Spawn") do
		if pad:IsA("BasePart") and MapService.contains(pad) then
			table.insert(pads, pad.Position)
		end
	end
	return pads
end

-- The loaded map's launchers, armed for a round that started at `t`. Ones that can't work stay off.
local function discover(t: number): { Launcher }
	local found: { Launcher } = {}
	local ids: { [string]: boolean } = {}
	local pads = spawnPads()
	for _, instance in CollectionService:GetTagged(TAG) do
		if instance:GetAttribute("Kind") ~= KIND or not MapService.contains(instance) then
			continue
		end
		local box, size = boxOf(instance)
		if not box or not size then
			warnOnce(instance, "Class", `a {instance.ClassName} can't be a launcher (use a BasePart or a Model)`)
			continue
		end
		local centre = box.Position
		local floorY = centre.Y - size.Y / 2
		local target = pointOf(instance:FindFirstChild("Target"))
		if not target then
			local offset = instance:GetAttribute("TargetOffset")
			if typeof(offset) == "Vector3" then
				target = Vector3.new(centre.X, floorY, centre.Z) + offset
			else
				target = LauncherRules.fallbackTarget(centre, floorY)
				warnOnce(
					instance,
					"Target",
					"no Target child; aiming at the fallback offset (the art hand-off adds it)"
				)
			end
		end
		local aim = target :: Vector3
		local plate = pointOf(instance:FindFirstChild("Plate"))
		if not plate then
			plate = LauncherRules.fallbackPlate(centre, aim, floorY)
			warnOnce(instance, "Plate", "no Plate child; using a spot in front of the launcher")
		end
		instance:SetAttribute("PlatePosition", plate)
		instance:SetAttribute("TargetPosition", aim)
		local ok, problem = LauncherRules.checkTarget(centre, aim, pads)
		if not ok then
			instance:SetAttribute("ReadyAt", 0)
			warnOnce(
				instance,
				"NearSpawn",
				`its target is within {C.MinTargetToSpawn} studs of a Spawn pad; it stays off`
			)
			continue
		elseif problem == "OffGuide" then
			warnOnce(
				instance,
				"OffGuide",
				`its target is outside the {C.TargetDistanceMin} to {C.TargetDistanceMax} stud guide`
			)
		end
		local id = instance.Name
		if ids[id] then
			warnOnce(instance, "Name", "another launcher on this map has the same name; clients can't tell them apart")
			local n = 2
			while ids[`{instance.Name}_{n}`] do
				n += 1
			end
			id = `{instance.Name}_{n}`
		end
		ids[id] = true
		local state = LauncherRules.new(t)
		instance:SetAttribute("ReadyAt", state.readyAt)
		table.insert(found, {
			instance = instance,
			id = id,
			plate = plate :: Vector3,
			target = aim,
			origin = centre + Vector3.new(0, size.Y / 2, 0),
			state = state,
		})
	end
	return found
end

local function standingBodies(): { LauncherRules.Body }
	local bodies = {}
	for id, model in RoundService.standing() do
		local root = model.PrimaryPart or model:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			table.insert(bodies, { id = id, position = root.Position })
		end
	end
	return bodies
end

local function readBodies(): { LauncherRules.Body }
	local source = bodySource
	return if source then source() else standingBodies()
end

local function fire(launcher: Launcher, launch: LauncherRules.Launch)
	launcher.instance:SetAttribute("ReadyAt", launch.readyAt)
	local payload: Types.LauncherFiredPayload = {
		launcherId = launcher.id,
		origin = launcher.origin,
		landing = launcher.target,
		radius = C.HitRadius,
		steppedAt = launch.steppedAt,
		firesAt = launch.firesAt,
		landsAt = launch.landsAt,
		readyAt = launch.readyAt,
	}
	Remotes.LauncherFired:FireAllClients(payload)
	for _, listener in table.clone(firedListeners) do
		task.spawn(listener, payload)
	end
end

local function land(launcher: Launcher, launch: LauncherRules.Launch, bodies: { LauncherRules.Body })
	local hits: { CombatService.HazardHit } = {}
	for _, victim in LauncherRules.victims(launcher.target, bodies) do
		table.insert(
			hits,
			{ victim = victim, attacker = LauncherRules.credit(launch.stepper, victim, C.CreditStepper) }
		)
	end
	-- One line per landing for the server console in Studio playtests: who the ring caught and what happened.
	local parts = table.create(#hits)
	if #hits > 0 then
		local outcomes = (CombatService.hazardHits(C.WeaponId, C.Damage, launcher.target, launch.landsAt, hits))
		for i, hit in hits do
			parts[i] = `{hit.victim}({outcomes[hit.victim] or "?"})`
		end
	end
	if not RunService:IsStudio() then
		return
	end
	local caught = if #parts > 0 then table.concat(parts, ", ") else "none"
	print(`[FoodLauncher] {launcher.id} landed: stepper={launch.stepper} bodies={#bodies} in ring: {caught}`)
end

local function drop()
	for _, launcher in launchers do
		LauncherRules.cancel(launcher.state)
		if launcher.instance.Parent then
			launcher.instance:SetAttribute("ReadyAt", 0)
		end
	end
	table.clear(launchers)
end

-- One step at server time `t`: landings that are due, then (PlateCheckHz times a second) the plates. Does nothing
-- outside a round.
function FoodLauncherService.step(t: number)
	if not active or #launchers == 0 then
		return
	end
	-- a launcher whose map was swapped out is gone, and so is anything it had in the air
	for i = #launchers, 1, -1 do
		if not MapService.contains(launchers[i].instance) then
			table.remove(launchers, i)
		end
	end
	local bodies: { LauncherRules.Body }? = nil
	for _, launcher in launchers do
		local launch = LauncherRules.landing(launcher.state, t)
		if launch then
			land(launcher, launch, bodies or readBodies())
			bodies = nil -- read again: the landing may have knocked someone out
		end
	end
	if t < nextPlateCheck then
		return
	end
	nextPlateCheck = t + PLATE_CHECK_SECONDS
	for _, launcher in launchers do
		if LauncherRules.ready(launcher.state, t) then
			bodies = bodies or readBodies()
			local stepper = LauncherRules.stepperOn(launcher.plate, bodies :: { LauncherRules.Body })
			if stepper then
				fire(launcher, LauncherRules.trigger(launcher.state, t, stepper))
			end
		end
	end
end

-- A round started at server time `t`: find the loaded map's launchers and arm them ArmDelaySeconds from now.
function FoodLauncherService.beginRound(t: number)
	FoodLauncherService.endRound()
	launchers = discover(t)
	active = true
	nextPlateCheck = t
	if started and heartbeat == nil and #launchers > 0 then
		heartbeat = RunService.Heartbeat:Connect(function()
			FoodLauncherService.step(workspace:GetServerTimeNow())
		end)
	end
end

-- The round is over: drop every launch still pending, switch the plates off and stop stepping.
function FoodLauncherService.endRound()
	active = false
	drop()
	local connection = heartbeat
	if connection then
		connection:Disconnect()
		heartbeat = nil
	end
end

-- `callback(payload)` runs after each LauncherFired, in its own thread. Returns a function that stops it.
function FoodLauncherService.onFired(callback: FiredListener): () -> ()
	table.insert(firedListeners, callback)
	return function()
		local i = table.find(firedListeners, callback)
		if i then
			table.remove(firedListeners, i)
		end
	end
end

-- Specs only: read bodies from `source` instead of the round loop (nil: back to the round loop).
function FoodLauncherService.useBodies(source: BodySource?)
	bodySource = source
end

function FoodLauncherService.start()
	if started then
		return
	end
	started = true
	RoundService.onPhase(function(phase: Types.RoundPhase)
		if phase == "Round" then
			FoodLauncherService.beginRound(workspace:GetServerTimeNow())
		else
			FoodLauncherService.endRound()
		end
	end)
	-- A new map loads only between matches; drop anything left from the old one at once and stop stepping until the
	-- next round starts.
	MapService.onLoaded(function()
		FoodLauncherService.endRound()
		table.clear(warned)
	end)
end

return FoodLauncherService
