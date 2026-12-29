--!strict
-- The Microwave Kitchen's pieces (#244; design: the hatimthegoat-ui comment on #244, approved by the owner
-- 2026-12-24). A part tagged `Interactive` on the loaded map, by its `Kind`:
--   "SpinningPlate"  always turns, in and out of rounds, and carries whoever stands on it. Here it only gets its
--                    surface velocity, for bots; each client does the same for its own body and turns what is drawn
--                    (PlateController).
--   "Toaster"        stand on the tray at its `Plate` attachment: it throws you at the first free of its spots, the
--                    attachments `Target`, `Target2` and so on. Players only; a bot on a spot does take it.
--   "FridgeDoor"     the part is the cold zone: on a timer, a warning, then everyone inside has their feet frozen
--                    (CombatService.freeze).
-- None does damage. Everything is the server's: there is no client remote. The toaster and the fridge only work
-- during a Round. Round end: a stand and a warned blast are dropped, and everyone frozen thaws.
-- Clients draw them from ToasterFired, FridgeBlast, the toaster's `Tray`, `PopsAt` and `PopsFor` attributes and a
-- character's `FrozenUntil` (#102).
-- Rules: KitchenRules (pure). Spec: tests/integration/KitchenPieces.spec.luau
local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local PlateRules = require(ReplicatedStorage.Shared.Movement.PlateRules)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local CombatService = require(script.Parent.Parent.Combat.CombatService)
local MapService = require(script.Parent.Parent.Maps.MapService)
local RoundService = require(script.Parent.Parent.Rounds.RoundService)
local KitchenRules = require(script.Parent.KitchenRules)
local LauncherRules = require(script.Parent.LauncherRules)
local PieceBodies = require(script.Parent.PieceBodies)

local T, F = Config.Toaster, Config.Fridge
local STAND = Config.Push.StandHeight

type Body = LauncherRules.Body
type Toaster = { instance: Instance, plate: CFrame, spots: { Vector3 }, tray: KitchenRules.Tray }
type Fridge = { zone: BasePart, state: KitchenRules.Fridge }
type InStorm = (position: Vector3, at: number) -> boolean

export type EventName = "ToasterFired" | "FridgeBlast" | "Pushed"
-- `id`: the body pushed, for Pushed.
export type EventListener = (name: EventName, payload: any, id: number?) -> ()

local KitchenService = {}

local toasters: { Toaster } = {}
local fridges: { Fridge } = {}
local started = false
local heartbeat: RBXScriptConnection? = nil
local bodySource: (() -> { Body })? = nil
local stormSource: InStorm? = nil
local listeners: { EventListener } = {}

local function tell(name: EventName, payload: any, id: number?)
	for _, listener in table.clone(listeners) do
		task.spawn(listener, name, payload, id)
	end
end

local function readBodies(): { Body }
	local source = bodySource
	return if source then source() else PieceBodies.standing()
end

local function pieces(kind: string): { Instance }
	local found = {}
	for _, instance in CollectionService:GetTagged("Interactive") do
		if instance:GetAttribute("Kind") == kind and MapService.contains(instance) then
			table.insert(found, instance)
		end
	end
	return found
end

-- Already told about, so a wrong piece says so once per map and not every round.
local told: { [Instance]: boolean } = {}
local function complain(instance: Instance, message: string)
	if not told[instance] then
		told[instance] = true
		warn(`[Kitchen] {instance:GetFullName()}: {message}`)
	end
end

-- The landing spots in order: `Target`, `Target2`, `Target3`... up to the first one missing.
local function spotsOf(toaster: Instance): { Vector3 }
	local spots = {}
	while true do
		local n = #spots + 1
		local spot = toaster:FindFirstChild(if n == 1 then "Target" else `Target{n}`)
		if not spot or not spot:IsA("Attachment") then
			return spots
		end
		table.insert(spots, spot.WorldPosition)
	end
end

local function publishTray(toaster: Toaster)
	toaster.instance:SetAttribute("Tray", toaster.tray.state)
	toaster.instance:SetAttribute("PopsFor", toaster.tray.popsFor or 0) -- first, so `PopsAt` never comes without it
	toaster.instance:SetAttribute("PopsAt", toaster.tray.popsAt or 0)
end

-- Finds the loaded map's toasters and fridges for a round from `t` to `endsAt`.
local function discover(t: number, endsAt: number)
	for _, instance in pieces("Toaster") do
		local plate, spots = instance:FindFirstChild("Plate"), spotsOf(instance)
		if plate and plate:IsA("Attachment") and #spots > 0 then
			local toaster =
				{ instance = instance, plate = plate.WorldCFrame, spots = spots, tray = KitchenRules.newTray(t) }
			publishTray(toaster)
			table.insert(toasters, toaster)
		else
			complain(instance, "it needs an attachment `Plate` (the tray) and one `Target` at least, so it stays off")
		end
	end
	for _, instance in pieces("FridgeDoor") do
		if instance:IsA("BasePart") then
			table.insert(fridges, { zone = instance, state = KitchenRules.newFridge(t, endsAt) })
		else
			complain(instance, "it has to be a part, the box of the cold zone, so it stays off")
		end
	end
end

local function stepToaster(toaster: Toaster, t: number, bodies: { Body }, players: { Body })
	local inStorm = stormSource or RoundService.outsideStorm
	local throw = KitchenRules.stepTray(
		toaster.tray,
		t,
		toaster.plate,
		toaster.spots,
		players,
		bodies,
		inStorm,
		function(id: number): boolean
			return CombatService.pushable(id, t)
		end
	)
	publishTray(toaster)
	if not throw then
		return
	end
	local fired: Types.ToasterFiredPayload = {
		pieceId = toaster.instance.Name,
		combatantId = throw.id,
		firedAt = t,
		target = throw.target,
		landsAt = t + KitchenRules.airSeconds(),
		readyAt = toaster.tray.readyAt,
	}
	Remotes.ToasterFired:FireAllClients(fired)
	tell("ToasterFired", fired)
	for _, body in players do
		if body.id == throw.id then
			local push: Types.PushedPayload = {
				at = t,
				speed = 0, -- its client aims, from where the body really is
				apexY = toaster.plate.Position.Y + STAND + T.Rise,
				target = throw.target,
				tray = toaster.plate,
			}
			PieceBodies.push(body, push)
			tell("Pushed", push, body.id)
		end
	end
end

local function stepFridge(fridge: Fridge, t: number)
	local due, blastsAt = KitchenRules.tickFridge(fridge.state, t)
	if due == "Warn" and blastsAt then
		local payload: Types.FridgeBlastPayload =
			{ pieceId = fridge.zone.Name, warnedAt = t, blastsAt = blastsAt, freezeSeconds = F.FreezeSeconds }
		Remotes.FridgeBlast:FireAllClients(payload)
		tell("FridgeBlast", payload)
	elseif due == "Blast" then
		for _, body in readBodies() do
			if KitchenRules.inCold(fridge.zone.CFrame, fridge.zone.Size, body.position) then
				CombatService.freeze(body.id, t, F.FreezeSeconds)
			end
		end
	end
end

-- One step at server time `t`.
function KitchenService.step(t: number)
	if #toasters > 0 then
		local bodies, players = readBodies(), {}
		for _, body in bodies do
			if not PieceBodies.isBot(body.id) then
				table.insert(players, body)
			end
		end
		for i = #toasters, 1, -1 do
			stepToaster(toasters[i], t, bodies, players)
			if toasters[i].tray.state == "Off" then
				table.remove(toasters, i) -- dark for the rest of the round
			end
		end
	end
	for _, fridge in fridges do
		stepFridge(fridge, t)
	end
end

-- Lets the loaded map's plates carry the bodies the server simulates.
function KitchenService.turnPlates()
	for _, instance in pieces(PlateRules.KIND) do
		if instance:IsA("BasePart") then
			instance.AssemblyAngularVelocity = PlateRules.velocity()
		else
			complain(instance, "it has to be a part, the solid disc, so it carries nobody")
		end
	end
end

-- `endsAt`: when the round's time runs out (default: Config.Round.RoundSeconds from `t`).
function KitchenService.beginRound(t: number, endsAt: number?)
	KitchenService.endRound()
	discover(t, endsAt or t + Config.Round.RoundSeconds)
	if started and #toasters + #fridges > 0 then
		heartbeat = RunService.Heartbeat:Connect(function()
			KitchenService.step(workspace:GetServerTimeNow())
		end)
	end
end

function KitchenService.endRound()
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
	for _, toaster in toasters do
		toaster.tray.state = "Off"
		toaster.tray.popsAt, toaster.tray.popsFor = nil, nil
		publishTray(toaster)
	end
	if #fridges > 0 then
		CombatService.thawAll()
	end
	table.clear(toasters)
	table.clear(fridges)
end

-- `callback(name, payload, id?)` runs after each event a piece sends, in its own thread. Returns a function that
-- stops it.
function KitchenService.onEvent(callback: EventListener): () -> ()
	table.insert(listeners, callback)
	return function()
		local i = table.find(listeners, callback)
		if i then
			table.remove(listeners, i)
		end
	end
end

-- Specs only: read bodies from `source` instead of the round loop (nil: back to the round loop).
function KitchenService.useBodies(source: (() -> { Body })?)
	bodySource = source
end

-- Specs only: ask `source` about the storm instead of the round loop (nil: back to the round loop).
function KitchenService.useStorm(source: InStorm?)
	stormSource = source
end

function KitchenService.start()
	if started then
		return
	end
	started = true
	RoundService.onPhase(function(phase: Types.RoundPhase, snapshot: RoundService.Snapshot)
		if phase == "Round" then
			KitchenService.beginRound(workspace:GetServerTimeNow(), snapshot.endsAt)
		else
			KitchenService.endRound()
		end
	end)
	MapService.onLoaded(function()
		table.clear(told)
		KitchenService.endRound()
		KitchenService.turnPlates()
	end)
	KitchenService.turnPlates() -- a map already in Workspace
end

return KitchenService
