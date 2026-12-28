--!strict
-- The Microwave Kitchen pieces' rules (#244), pure: no instances, no clock. Time is server time, passed in.
--   Toaster: whoever stands on its tray for StandSeconds is thrown at the first landing spot nobody is near. One at a
--   time, the one nearest the tray's middle; stepping off or hopping starts their stand again. The tray is
--     "Ready"  lit: a stand counts
--     "Wait"   dim: not armed yet, cooling down, or every spot is taken. A stand starts over once it is Ready again,
--              so the whole warning always shows before a pop
--     "Off"    dark for the rest of the round: the storm is too close to one of the spots
--   Fridge: a blast at each of BlastsBeforeEnd, counted back from the round's end, with a WarnSeconds warning; it
--   freezes everyone inside the cold zone, in the air or not.
-- Numbers: Config.Toaster, Config.Fridge (approved on #244).
-- Spec: tests/unit/server/Interactives/KitchenRules.spec.luau
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local PushRules = require(ReplicatedStorage.Shared.Movement.PushRules)
local LauncherRules = require(script.Parent.LauncherRules)

local T, F = Config.Toaster, Config.Fridge
local STAND = Config.Push.StandHeight

type Body = LauncherRules.Body

export type TrayState = "Ready" | "Wait" | "Off"
export type Tray = {
	state: TrayState,
	readyAt: number, -- armed, or done cooling down
	since: { [number]: number }, -- when each body on the tray started its stand
	popsAt: number?, -- the next pop, while someone stands on it
	popsFor: number?, -- and who is next; if they dodge at the pop, another one who is due can go
}
export type Throw = { id: number, target: Vector3 }
export type Fridge = { blasts: { number }, next: number, warned: boolean }

local KitchenRules = {}

local function flatDistance(a: Vector3, b: Vector3): number
	return Vector3.new(a.X - b.X, 0, a.Z - b.Z).Magnitude
end

-- Toaster ----------------------------------------------------------------------------------------------------------

function KitchenRules.newTray(roundStart: number): Tray
	return { state = "Wait", readyAt = roundStart + T.ArmDelaySeconds, since = {}, popsAt = nil, popsFor = nil }
end

-- How long a throw is in the air, tray to plate.
function KitchenRules.airSeconds(): number
	return PushRules.airSeconds(STAND + T.Rise, STAND, STAND, workspace.Gravity)
end

-- The first of `spots` with nobody within SpotClearRadius, height ignored; nil when all are taken.
local function freeSpot(spots: { Vector3 }, bodies: { Body }): Vector3?
	for _, spot in spots do
		local taken = false
		for _, body in bodies do
			if flatDistance(body.position, spot) <= T.SpotClearRadius then
				taken = true
				break
			end
		end
		if not taken then
			return spot
		end
	end
	return nil
end

local function wait(tray: Tray, state: TrayState)
	tray.state = state
	tray.popsAt, tray.popsFor = nil, nil
	table.clear(tray.since)
end

-- One step at `t`: who is thrown now and where to, or nil. `throwable` are the bodies the toaster may throw (never
-- bots), `bodies` everyone who can stand on a spot. `inStorm(spot, at)`: is it outside the circle then?
-- `mayThrow(id)`: asked only at the pop; a dodge or spawn protection means no, and their stand starts again.
function KitchenRules.stepTray(
	tray: Tray,
	t: number,
	plate: CFrame,
	spots: { Vector3 },
	throwable: { Body },
	bodies: { Body },
	inStorm: (spot: Vector3, at: number) -> boolean,
	mayThrow: (id: number) -> boolean
): Throw?
	if tray.state == "Off" then
		return nil
	end
	local safeUntil = t + KitchenRules.airSeconds() + T.StormMarginSeconds
	for _, spot in spots do
		if inStorm(spot, safeUntil) then
			wait(tray, "Off")
			return nil
		end
	end
	local target = if t >= tray.readyAt then freeSpot(spots, bodies) else nil
	if not target then
		wait(tray, "Wait")
		return nil
	end
	tray.state = "Ready"

	local since: { [number]: number } = {}
	local standing: { Body } = {}
	for _, body in throwable do
		if PushRules.standsOn(plate, T.TraySize, body.position) then
			since[body.id] = tray.since[body.id] or t
			table.insert(standing, body)
		end
	end
	tray.since = since
	table.sort(standing, function(a, b)
		local da, db = flatDistance(a.position, plate.Position), flatDistance(b.position, plate.Position)
		return if da == db then a.id < b.id else da < db
	end)
	for _, body in standing do
		if t >= since[body.id] + T.StandSeconds then
			if mayThrow(body.id) then
				tray.readyAt = t + T.CooldownSeconds
				wait(tray, "Wait")
				return { id = body.id, target = target }
			end
			since[body.id] = t
		end
	end

	tray.popsAt, tray.popsFor = nil, nil
	for _, body in standing do -- the longest on it, and of two as long the nearest
		local popsAt = since[body.id] + T.StandSeconds
		if popsAt < (tray.popsAt or math.huge) then
			tray.popsAt, tray.popsFor = popsAt, body.id
		end
	end
	return nil
end

-- Fridge -----------------------------------------------------------------------------------------------------------

-- The blasts of a round from `roundStart` to `roundEnd`, first to last.
function KitchenRules.newFridge(roundStart: number, roundEnd: number): Fridge
	local blasts = {}
	for _, before in F.BlastsBeforeEnd do
		if roundEnd - before >= roundStart + F.SafeStartSeconds then
			table.insert(blasts, roundEnd - before)
		end
	end
	table.sort(blasts)
	return { blasts = blasts, next = 1, warned = false }
end

-- What is due at `t`, and the blast it is about: "Warn" once per blast, then "Blast", then on to the next one.
function KitchenRules.tickFridge(fridge: Fridge, t: number): (("Warn" | "Blast")?, number?)
	local blastsAt = fridge.blasts[fridge.next]
	if not blastsAt then
		return nil, nil
	elseif not fridge.warned and t >= blastsAt - F.WarnSeconds then
		fridge.warned = true
		return "Warn", blastsAt
	elseif fridge.warned and t >= blastsAt then
		fridge.warned = false
		fridge.next += 1
		return "Blast", blastsAt
	end
	return nil, nil
end

-- Is a root at `position` inside the cold zone, a box of `size` at `zone`?
function KitchenRules.inCold(zone: CFrame, size: Vector3, position: Vector3): boolean
	local at = zone:PointToObjectSpace(position):Abs()
	return at.X <= size.X / 2 and at.Y <= size.Y / 2 and at.Z <= size.Z / 2
end

return table.freeze(KitchenRules)
