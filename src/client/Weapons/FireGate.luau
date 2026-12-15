--!strict
-- The client's own pacing for its weapon (#4): shot ids, the fire interval and predicted ammo, so an honest client
-- doesn't send shots the server would drop. Feel only: the server checks all of it again and decides.
-- Spec: tests/unit/client/Weapons/FireGate.spec.luau

local FireGate = {}

-- How long after its last shot the client waits before taking the server's ammo count as the truth: about a round
-- trip, so a shot still on its way to the server isn't counted twice.
FireGate.SyncQuietSeconds = 0.5

export type Pace = { fireInterval: number, magSize: number, reloadSeconds: number }

export type Gate = {
	lastShotId: number,
	readyAt: number,
	ammo: number?, -- nil: a full magazine
	reloadEndsAt: number, -- 0: not reloading
	lastShotAt: number,
}

function FireGate.new(): Gate
	return { lastShotId = 0, readyAt = -math.huge, ammo = nil, reloadEndsAt = 0, lastShotAt = -math.huge }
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
	gate.lastShotAt = now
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

-- Re-syncs the predicted magazine from the server's `Ammo` and `ReloadEndsAt` attributes once no shot of ours can
-- still be in flight, so shots the server dropped don't leave the client short (or stuck in a reload the server
-- never started). A server reload is followed even once its end has passed: the refill attribute may not have
-- arrived yet, and the local gate already counts a finished reload as a full magazine.
function FireGate.syncAmmo(gate: Gate, serverAmmo: number, serverReloadEndsAt: number, now: number)
	if now - gate.lastShotAt < FireGate.SyncQuietSeconds then
		return
	end
	if serverReloadEndsAt > 0 then
		gate.reloadEndsAt = serverReloadEndsAt
		gate.ammo = 0
	else
		gate.reloadEndsAt = 0
		gate.ammo = math.max(math.floor(serverAmmo), 0)
	end
end

return FireGate
