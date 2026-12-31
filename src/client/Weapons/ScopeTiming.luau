--!strict
-- The Noodle Sniper's scope over time (#312), pure: no instances, no services, no clock of its own. It says how far the
-- scope is up; the camera, the ring, the lid and the fist follow it. Nothing here can hold back a shot, a reload or a
-- dodge.
--   press / release   the Scope action, only while you are up and the held weapon has a scope
--   shot              your own shot, in the same frame, before `step`
--   swapped           another weapon is held: the zoom eases out
--   stop              knocked out, or a round starts: the normal view at once
--   step              once per frame, with FireGate's `reloadEndsAt` and the reload's length
-- A swap and a stop both let go of aim: zooming in again takes a new press.
-- With aim held the view drops out after a shot for the bonk, or for a reload, and comes back by itself. That belongs to
-- the press it interrupted: a new press always zooms in at once and stays.
-- The numbers are the approved design in #312; those it doesn't give are from its motion preview (rmp-vault,
-- Assets/refs/bonk-deck/motion-preview, `AIM` in next.js).
-- Spec: tests/unit/client/Weapons/ScopeTiming.spec.luau

local ScopeTiming = {}

local ZOOM_SECONDS = 0.12 -- in, and out
-- The zoom chases a point a little past the end, so it moves on the frame of the press, turns round without a jump and
-- lands just inside ZOOM_SECONDS. Turned round half way, it can land a little after `amount`.
local ZOOM_CHASE = 0.033 -- seconds
local ZOOM_PAST = 0.03

local DARK = 0.45 -- how much darker the screen outside the ring gets: #312 has 0.35, shakoifish-dotcom asked for a bit more
local DARK_WAIT = 0.1 -- seconds after the ring has closed, so quick taps don't darken the screen
local DARK_IN = 0.25
local DARK_OUT = 0.12

-- Starting values, for a playtest.
local READY_EARLY = 0.15 -- back in the scope this many seconds before the next shot is ready
local SHORT_WAIT = 0.8 -- under this many seconds between shots there is no time for the bonk: the lid blinks
local SHORT_RELOAD = 1.65 -- under this many seconds the scope stays up in a reload (Fast Hands: 1.1)

local BLINK_SHUT = 0.035 -- seconds until the lid is down
local BLINK_SECONDS = 0.25 -- until it is open again
local LID_SHUT = 0.15 -- the lid coming down for a reload
local LID_OPEN = 0.05

export type Scope = {
	-- What to draw
	amount: number, -- 0 the normal view, 1 the ring is closed; the gun and the ring follow it
	zoom: number, -- 0 to 1, for the field of view and the turning speed
	dark: number, -- 0 to 0.45, over the screen outside the ring
	lid: number, -- 0 to 1, the lid down for a reload you stay zoomed in for
	blink: number, -- 0 to 1, the lid's blink after a shot you stay zoomed in for
	bonk: number?, -- 0 to 1, how far the fist's bonk is; nil: none
	reload: number?, -- 0 to 1, how far the reload is, for the line round the ring; nil: none
	-- Bookkeeping
	held: boolean, -- aim is down, and nothing has ended the scope since
	out: boolean, -- aim is held, but the view is out for a bonk or a reload until `backAt`
	backAt: number,
	closedFor: number, -- seconds since the ring closed
	blinkAt: number, -- when the blink started; -math.huge: none
	bonkFrom: number,
	bonkUntil: number, -- -math.huge: no bonk
	reloadEndsAt: number, -- 0: no reload
	reloadFrom: number, -- the line grows from `reloadShare` at this time to 1 at `reloadEndsAt`
	reloadShare: number,
	reloadShown: boolean, -- the view went out for this reload, so the lid stays up when it is back
}

local function approach(current: number, target: number, most: number): number
	return if current < target then math.min(current + most, target) else math.max(current - most, target)
end

function ScopeTiming.new(): Scope
	return {
		amount = 0,
		zoom = 0,
		dark = 0,
		lid = 0,
		blink = 0,
		bonk = nil,
		reload = nil,
		held = false,
		out = false,
		backAt = -math.huge,
		closedFor = 0,
		blinkAt = -math.huge,
		bonkFrom = 0,
		bonkUntil = -math.huge,
		reloadEndsAt = 0,
		reloadFrom = 0,
		reloadShare = 0,
		reloadShown = false,
	}
end

function ScopeTiming.press(scope: Scope)
	scope.held = true
	scope.reloadShown = false
end

function ScopeTiming.release(scope: Scope)
	scope.held = false
	scope.out = false
end

-- When the zoom back in has to start for a shot that is ready at `readyAt`.
local function backFor(readyAt: number): number
	return readyAt - READY_EARLY - ZOOM_SECONDS
end

-- You fired at `now`, and the next shot is ready `wait` seconds later (one over the fire rate, cards included). If that
-- was the last one in the magazine, the reload `step` sees in the same frame takes the bonk's place.
function ScopeTiming.shot(scope: Scope, now: number, wait: number)
	scope.reloadEndsAt = 0 -- you fired, so the last reload is over, even if `step` hasn't seen that yet
	if not scope.held then
		return
	end
	if wait < SHORT_WAIT then
		scope.out = false
		scope.blinkAt = now
		return
	end
	scope.out = true
	scope.backAt = backFor(now + wait)
	scope.bonkFrom = now + ZOOM_SECONDS
	scope.bonkUntil = scope.backAt
end

local function noBonk(scope: Scope)
	scope.bonk = nil
	scope.bonkUntil = -math.huge
	scope.blink = 0
	scope.blinkAt = -math.huge
end

function ScopeTiming.swapped(scope: Scope)
	ScopeTiming.release(scope)
	noBonk(scope)
	scope.reload = nil
	scope.reloadEndsAt = 0 -- each weapon has its own reload
end

function ScopeTiming.stop(scope: Scope)
	ScopeTiming.swapped(scope)
	scope.amount = 0
	scope.zoom = 0
	scope.dark = 0
	scope.lid = 0
end

-- A reload starts, moves its end (the server's answer, a card) or ends.
local function followReload(scope: Scope, now: number, endsAt: number, seconds: number)
	if endsAt <= now then
		if scope.reloadEndsAt > now then
			scope.out = false -- called off: nothing left to watch
		end
		scope.reloadEndsAt = 0
		scope.reload = nil
		return
	end
	if scope.reloadEndsAt == 0 then
		noBonk(scope) -- the reload has the hands now
		scope.reloadFrom = now
		scope.reloadShare = math.clamp(1 - (endsAt - now) / seconds, 0, 1) -- a gun drawn again can be part way
		-- Decided once, from the time left: a view that stayed in doesn't drop out late when the end moves.
		scope.out = scope.held and endsAt - now >= SHORT_RELOAD
		scope.reloadShown = scope.out
		scope.backAt = backFor(endsAt)
	elseif endsAt ~= scope.reloadEndsAt then
		scope.reloadFrom = now
		scope.reloadShare = scope.reload or 0
		scope.backAt = backFor(endsAt)
	end
	scope.reloadEndsAt = endsAt
	local way = (now - scope.reloadFrom) / (endsAt - scope.reloadFrom)
	scope.reload = scope.reloadShare + (1 - scope.reloadShare) * way
end

-- 0 to 1 and back, `t` seconds after the shot.
local function blinkAt(t: number): number
	if t < BLINK_SHUT then
		return math.max(t, 0) / BLINK_SHUT
	end
	return (1 - math.min((t - BLINK_SHUT) / (BLINK_SECONDS - BLINK_SHUT), 1)) ^ 3
end

-- One frame of `dt` seconds, ending at `now`. `reloadEndsAt` is the held weapon's (0: none), on the same clock as `now`,
-- and `reloadSeconds` how long its whole reload takes, cards included.
-- `reducedMotion`: no easing on the zoom, and the scope stays up between shots and in a reload.
function ScopeTiming.step(
	scope: Scope,
	now: number,
	dt: number,
	reloadEndsAt: number,
	reloadSeconds: number,
	reducedMotion: boolean
)
	followReload(scope, now, reloadEndsAt, reloadSeconds)
	if scope.out and now >= scope.backAt then
		scope.out = false
	end
	local up = scope.held and (reducedMotion or not scope.out)
	local target = if up then 1 else 0

	local wasClosed = scope.amount == 1
	scope.amount = if reducedMotion then target else approach(scope.amount, target, dt / ZOOM_SECONDS)
	if reducedMotion then
		scope.zoom = target
	else
		local goal = if up then 1 + ZOOM_PAST else -ZOOM_PAST
		scope.zoom = math.clamp(goal + (scope.zoom - goal) * math.exp(-dt / ZOOM_CHASE), 0, 1)
	end

	scope.closedFor = if wasClosed and scope.amount == 1 then scope.closedFor + dt else 0
	local darkFor = math.min(scope.closedFor - DARK_WAIT, dt) -- how much of this frame the darkening ran
	scope.dark = if darkFor > 0
		then approach(scope.dark, DARK, DARK * darkFor / DARK_IN)
		else approach(scope.dark, 0, DARK * dt / DARK_OUT)

	local lidDown = up and scope.reload ~= nil and not scope.reloadShown and not reducedMotion
	scope.lid = approach(scope.lid, if lidDown then 1 else 0, dt / (if lidDown then LID_SHUT else LID_OPEN))
	if up and scope.amount == 1 then
		scope.bonkUntil = -math.huge -- the ring is closed: aim was pressed again during the bonk
	end
	scope.blink = if reducedMotion then 0 else blinkAt(now - scope.blinkAt)
	scope.bonk = if now < scope.bonkUntil and not reducedMotion
		then math.max(now - scope.bonkFrom, 0) / (scope.bonkUntil - scope.bonkFrom)
		else nil
end

-- The camera's field of view: `normal` is the player's own setting, `zoomed` the weapon's scope.
function ScopeTiming.fieldOfView(scope: Scope, normal: number, zoomed: number): number
	return normal + (zoomed - normal) * scope.zoom
end

-- How much slower to turn than at `normal`: the zoom's own ratio, so aim feels the same on screen, times the player's
-- `sensitivity` for the scope. It comes in with the zoom, in one ease: two would go past the end on the way.
function ScopeTiming.turnRatio(scope: Scope, normal: number, zoomed: number, sensitivity: number): number
	return 1 + (zoomed / normal * sensitivity - 1) * scope.zoom
end

return ScopeTiming
