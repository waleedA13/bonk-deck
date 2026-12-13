--!strict
-- The client's own pacing for its weapon (#4): shot ids, the fire interval and predicted ammo, so an honest client
-- doesn't send shots the server would drop. Feel only: the server checks all of it again and decides.
-- Spec: tests/unit/client/Weapons/FireGate.spec.luau

local FireGate = {}

export type Pace = { fireInterval: number, magSize: number, reloadSeconds: number }

export type Gate = {
	lastShotId: number,
	readyAt: number,
	ammo: number?, -- nil: a full magazine
	reloadEndsAt: number, -- 0: not reloading
}

function FireGate.new(): Gate
	return { lastShotId = 0, readyAt = -math.huge, ammo = nil, reloadEndsAt = 0 }
end

-- Rounds left at `now` (a finished reload counts as a full magazine).
function FireGate.ammo(gate: Gate, now: number, pace: Pace): number
	if gate.reloadEndsAt > 0 and now >= gate.reloadEndsAt then
		gate.reloadEndsAt = 0
		gate.ammo = nil
	end
	return gate.ammo or pace.magSize
end

function FireGate.canFire(gate: Gate, now: number, pace: Pace): boolean
	return now >= gate.readyAt and FireGate.ammo(gate, now, pace) > 0
end

-- Books a shot fired at `now` and returns its id. Call only after canFire.
function FireGate.take(gate: Gate, now: number, pace: Pace): number
	local left = FireGate.ammo(gate, now, pace) - 1
	gate.ammo = left
	if left <= 0 then
		gate.reloadEndsAt = now + pace.reloadSeconds
	end
	gate.readyAt = now + pace.fireInterval
	gate.lastShotId += 1
	return gate.lastShotId
end

-- The server's reload end (its `ReloadEndsAt` attribute) wins over the local guess while a reload runs.
function FireGate.syncReload(gate: Gate, serverReloadEndsAt: number)
	if serverReloadEndsAt > 0 then
		gate.reloadEndsAt = serverReloadEndsAt
		gate.ammo = 0
	end
end

return FireGate
