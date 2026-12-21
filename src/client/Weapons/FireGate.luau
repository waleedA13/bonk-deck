--!strict
-- The client's own pacing for its weapon (#4): shot ids, the fire interval, predicted ammo and the hold while a weapon
-- pick waits for the server (#12, #16), so an honest client doesn't send shots the server would drop. Feel only: the
-- server checks all of it again and decides.
-- Spec: tests/unit/client/Weapons/FireGate.spec.luau

local FireGate = {}

-- How long after its last shot the client waits before taking the server's ammo count as the truth: about a round
-- trip, so a shot still on its way to the server isn't counted twice.
FireGate.SyncQuietSeconds = 0.5
-- How long fire waits for the server to answer a weapon pick before giving up on it (a refused pick gets no answer).
FireGate.PickTimeoutSeconds = 1
-- #177: a semi-automatic press made this long before the weapon is ready still fires when it is, so a quick tap
-- between shots isn't lost; an older press is dropped so a shot never comes out long after the click.
FireGate.PressBufferSeconds = 0.15

export type Pace = { fireInterval: number, magSize: number, reloadSeconds: number }

export type Gate = {
	lastShotId: number,
	readyAt: number,
	ammo: number?, -- nil: a full magazine
	reloadEndsAt: number, -- 0: not reloading
	lastShotAt: number,
	pickPendingUntil: number, -- fire is held until then while a weapon pick waits for the server; -math.huge: none
	pressedAt: number, -- #177: the last fire press not yet spent on a shot; -math.huge: none
}

function FireGate.new(): Gate
	return {
		lastShotId = 0,
		readyAt = -math.huge,
		ammo = nil,
		reloadEndsAt = 0,
		lastShotAt = -math.huge,
		pickPendingUntil = -math.huge,
		pressedAt = -math.huge,
	}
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
	return now >= gate.readyAt and now >= gate.pickPendingUntil and FireGate.ammo(gate, now, pace) > 0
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
	gate.pressedAt = -math.huge -- a press fires one shot
	gate.lastShotId += 1
	return gate.lastShotId
end

-- A weapon pick was sent at `now`: hold fire until the server's `Weapon` attribute answers, picks close or the
-- timeout passes, so the old weapon doesn't fire shots the server would refuse as too fast.
function FireGate.pickSent(gate: Gate, now: number)
	gate.pickPendingUntil = now + FireGate.PickTimeoutSeconds
end

-- The server's `Weapon` attribute changed: the pick is settled.
function FireGate.pickAnswered(gate: Gate)
	gate.pickPendingUntil = -math.huge
end

-- #177: the fire button went down at `now`.
function FireGate.pressed(gate: Gate, now: number)
	gate.pressedAt = now
end

-- #177: whether the fire input asks for a shot this frame. An automatic weapon fires while `held`; a semi-automatic
-- one (WeaponConfig `semiAuto`) fires once per press, a press kept for PressBufferSeconds, except on `touch`, where
-- holding repeats at the fire rate like an automatic (Zoey, Kai). FireGate.canFire still paces every shot.
function FireGate.wantsShot(gate: Gate, now: number, held: boolean, semiAuto: boolean, touch: boolean): boolean
	if held and (not semiAuto or touch) then
		return true
	end
	return semiAuto and now <= gate.pressedAt + FireGate.PressBufferSeconds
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
