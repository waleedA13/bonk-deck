--!strict
-- How much of a reload the gun on screen plays, pure: no instances, no services, no clock. Viewmodel keeps one and steps
-- it every frame; what the reload looks like is ViewmodelReload's.
--   * A reload plays whole as long as it has the off hand. A card play takes the hand, and so does putting the gun away:
--     the reload lets go of it in LET_GO and doesn't take it back, a hand that comes up half way through makes no sense.
--   * From then on the gun's own move is left, at HALF size: you still see that it is reloading.
--   * Called off by the server, or put away: it stands still where it was and eases out in LET_GO.
--   * Over by itself: the ready hop.
-- Spec: tests/unit/client/vfx/Viewmodel/ReloadPlay.spec.luau

local ViewmodelMath = require(script.Parent.ViewmodelMath)
local ViewmodelReload = require(script.Parent.ViewmodelReload)

type Pose = ViewmodelMath.Pose

local ReloadPlay = {}

export type Play = {
	id: string?, -- the gun on screen
	reload: ViewmodelReload.Reload,
	alpha: number?, -- how far its reload was last frame, 0..1 of its real length; nil: it wasn't reloading
	t: number, -- key time (ViewmodelReload.keyTime)
	at: number, -- the last `alpha` there was, and how long that reload takes: for what flies free of the gun
	seconds: number,
	letGo: number?, -- the key time the off hand let go at; nil while it has the reload
	whole: boolean, -- this reload never lost the off hand
	hand: number, -- 0..1: how far the reload has the off hand, its ammo and the toss
	gun: number, -- 0..1: the size of the gun's own move
	over: number, -- seconds since a reload ended by itself
}
export type Now = {
	id: string, -- the gun on screen
	dt: number,
	alpha: number?, -- how far its reload is; nil while it has none and while it is put away
	seconds: number, -- how long that reload takes
	free: boolean, -- no card play has the off hand
	again: boolean, -- the gun was put away in the middle of this reload
	changed: boolean, -- a card has changed the gun: its reload leaves out the toss, unless that is under way
}

local HALF = 0.5
local LAST = 0.9 -- a reload that stops after this much of it has ended by itself

-- Back to no reload at all, in place: another gun came up, or the gun was hidden.
function ReloadPlay.rest(play: Play)
	play.alpha, play.whole = nil, false
	play.t, play.hand, play.gun = 1, 0, 0
	play.at, play.seconds, play.letGo = 1, 0, nil
	play.over = math.huge
end

function ReloadPlay.new(): Play
	return {
		id = nil,
		reload = ViewmodelReload.of(nil),
		alpha = nil,
		t = 1,
		at = 1,
		seconds = 0,
		letGo = nil,
		whole = false,
		hand = 0,
		gun = 0,
		over = math.huge,
	}
end

function ReloadPlay.step(play: Play, now: Now)
	if play.id ~= now.id then
		play.id, play.reload = now.id, ViewmodelReload.of(now.id)
		ReloadPlay.rest(play)
	end
	play.over += now.dt
	local alpha, last = now.alpha, play.alpha
	play.alpha = alpha
	local letGo = now.dt / ViewmodelReload.LET_GO
	local whole = alpha ~= nil and (play.whole or last == nil or alpha < last) and now.free and not now.again
	if not whole and play.hand >= 1 then
		play.letGo = play.t
	end
	if not alpha then
		if last and last > LAST then
			play.over = 0
		end
		play.hand, play.gun = math.max(play.hand - letGo, 0), math.max(play.gun - letGo, 0)
		return
	end
	if last == nil or alpha < last then
		play.reload = ViewmodelReload.of(now.id, now.changed)
	end
	play.whole, play.at, play.seconds = whole, alpha, now.seconds
	play.t = ViewmodelReload.keyTime(play.reload, alpha, now.seconds)
	local toss = play.reload.toss
	if toss and now.changed and play.t <= toss.apart then
		play.reload = ViewmodelReload.of(now.id, true) -- the look comes back on a frame after a swap brings the gun up
	end
	if play.whole then
		play.hand, play.gun, play.letGo = 1, 1, nil
	else
		play.hand = math.max(play.hand - letGo, 0)
		local toHalf = letGo * HALF
		play.gun = if play.gun < HALF then math.min(play.gun + toHalf, HALF) else math.max(play.gun - toHalf, HALF)
	end
end

local keys = ViewmodelMath.newPose()

-- What the reload does to the gun this frame: its keys at this play's size, lower in a wide view, and the ready hop.
-- `fieldOfView` is the player's setting, not the scope's zoom.
function ReloadPlay.pose(play: Play, calm: boolean, fieldOfView: number, out: Pose): Pose
	ViewmodelMath.sample(play.reload.ready, play.over, out)
	if play.gun > 0 then
		ViewmodelReload.gun(play.reload, play.t, calm, keys)
		keys.y -= ViewmodelReload.low(play.id, play.t, fieldOfView)
		ViewmodelMath.add(out, keys, play.gun)
	end
	return out
end

return ReloadPlay
