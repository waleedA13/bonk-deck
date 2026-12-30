--!strict
-- The client's own pacing for its weapon (#4): shot ids, the fire interval, predicted ammo and the hold while a weapon
-- pick (#12, #16) or a reload press (#351) waits for the server, so an honest client doesn't send shots the server
-- would drop. Feel only: the server checks all of it again and decides.
-- Spec: tests/unit/client/Weapons/FireGate.spec.luau

local FireGate = {}

-- How long after its last shot the client waits before taking the server's ammo count as the truth: about a round
-- trip, so a shot still on its way to the server isn't counted twice.
FireGate.SyncQuietSeconds = 0.5
-- How long fire waits for the server to answer a weapon pick before giving up on it (a refused pick gets no answer).
FireGate.PickTimeoutSeconds = 1
-- #416: how much later than the last answer took a pick's answer may still come
FireGate.PickSlackSeconds = 0.15
-- #177: a semi-automatic press made this long before the weapon is ready still fires when it is, so a quick tap
-- between shots isn't lost; an older press is dropped so a shot never comes out long after the click.
FireGate.PressBufferSeconds = 0.15

export type Pace = { fireInterval: number, magSize: number, reloadSeconds: number }

type Pick = { weaponId: string, sentAt: number }

export type Gate = {
	lastShotId: number,
	readyAt: number,
	ammo: number?, -- nil: a full magazine; a reload can run with shots left (#351)
	reloadEndsAt: number, -- 0: not reloading
	lastShotAt: number,
	-- fire is held until then while a weapon pick or a reload press (#351) waits for the server; -math.huge: none
	holdUntil: number,
	pressedAt: number, -- #177: the last fire press not yet spent on a shot; -math.huge: none
	picks: { Pick }, -- #416: the weapons asked for and not answered yet, oldest first
	picksUntil: number, -- #416: when to stop counting from them; not holdUntil, which a reload can end early
	answerSeconds: number, -- #416: how long the server's last answer to a pick took
	answeredId: string?, -- #416: the weapon of the last answer
}

function FireGate.new(): Gate
	return {
		lastShotId = 0,
		readyAt = -math.huge,
		ammo = nil,
		reloadEndsAt = 0,
		lastShotAt = -math.huge,
		holdUntil = -math.huge,
		pressedAt = -math.huge,
		picks = {},
		picksUntil = -math.huge,
		answerSeconds = FireGate.PickTimeoutSeconds, -- not known yet
		answeredId = nil,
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
	local ammo = FireGate.ammo(gate, now, pace) -- first: it ends a finished reload
	return now >= gate.readyAt and now >= gate.holdUntil and ammo > 0 and gate.reloadEndsAt <= 0
end

-- #351: whether a reload press goes to the server: shots missing, no reload running, no other answer on its way.
function FireGate.canReload(gate: Gate, now: number, pace: Pace): boolean
	local ammo = FireGate.ammo(gate, now, pace)
	return now >= gate.holdUntil and ammo < pace.magSize and gate.reloadEndsAt <= 0
end

-- #351: the press was sent at `now`. Hold fire until the server's `ReloadEndsAt` answers: a shot fired in between would
-- reach the server after the reload started and be refused. A refused press gets no answer, so give up after about a
-- round trip.
function FireGate.reloadSent(gate: Gate, now: number)
	gate.holdUntil = now + FireGate.SyncQuietSeconds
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

-- #416: the weapon the next pick counts from: the one asked for last while its answer is on its way, else `held` (the
-- server's). Counting from `held` lost a pick made before the answer to the one before it.
function FireGate.wanted(gate: Gate, now: number, held: string): string
	local last = gate.picks[#gate.picks]
	return if last and now < gate.picksUntil then last.weaponId else held
end

-- Whether a pick of `weaponId` has to be sent. A weapon you don't hold always is, also when it was asked for already: the
-- server may have refused that pick, and it doesn't say so.
function FireGate.shouldPick(gate: Gate, now: number, weaponId: string, held: string): boolean
	return weaponId ~= held or weaponId ~= FireGate.wanted(gate, now, held)
end

-- A pick of `weaponId` was sent at `now`: hold fire until the server's `Weapon` attribute answers or the timeout
-- passes, so the old weapon doesn't fire shots the server would refuse as too fast.
function FireGate.pickSent(gate: Gate, now: number, weaponId: string)
	if now >= gate.picksUntil then
		table.clear(gate.picks)
	end
	table.insert(gate.picks, { weaponId = weaponId, sentAt = now })
	-- a refused pick gets no answer: count from it only as long as an answer takes
	gate.picksUntil = now + math.min(FireGate.PickTimeoutSeconds, gate.answerSeconds + FireGate.PickSlackSeconds)
	gate.holdUntil = now + FireGate.PickTimeoutSeconds
end

-- The server's `Weapon` attribute changed to `weaponId` (seen at `now`). That answers the first pick of it and settles
-- the ones before (refused, or overtaken before they showed). A weapon nobody asked for is the server's own change and
-- settles them all. Fire is held unless the weapon is the one asked for last.
function FireGate.pickAnswered(gate: Gate, now: number, weaponId: string)
	local picks = gate.picks
	local last = picks[#picks]
	local answered: number? = nil
	for index, pick in picks do
		if pick.weaponId == weaponId then
			answered = index
			break
		end
	end
	if answered then
		gate.answerSeconds = now - picks[answered].sentAt
	elseif weaponId == gate.answeredId then
		return -- two answers in one frame: with deferred signals both runs read the last one
	end
	gate.answeredId = weaponId
	for _ = 1, answered or #picks do
		table.remove(picks, 1)
	end
	if #picks == 0 or weaponId == last.weaponId then
		gate.holdUntil = -math.huge
	else -- only passing by
		gate.holdUntil = gate.picksUntil
	end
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
		gate.holdUntil = -math.huge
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
	gate.reloadEndsAt = math.max(serverReloadEndsAt, 0)
	gate.ammo = math.max(math.floor(serverAmmo), 0)
end

return FireGate
