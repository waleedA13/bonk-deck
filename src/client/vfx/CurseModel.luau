--!strict
-- Curse visuals' rules (#23), pure. Reads the server's CurseState (Remotes.CurseState, #16) into the two curses we
-- draw, spaces the Sauce Trail splats, and counts Butter Fingers pips. The server already decides who is cursed and
-- for how long: nothing here changes gameplay, and a client never names a target.
-- Spec: tests/unit/client/vfx/CurseModel.spec.luau

local CurseModel = {}

CurseModel.SAUCE = "SauceTrail"
CurseModel.BUTTER = "ButterFingers"

-- Sauce Trail splats: one every SPLAT_SPACING studs, never faster than SPLAT_INTERVAL, each fading over SPLAT_LIFE.
-- A pool of SPLAT_POOL recycles the oldest, so the worst case (dash speed for 10 s) stays a fixed part count.
CurseModel.SPLAT_SPACING = 3 -- studs
CurseModel.SPLAT_INTERVAL = 0.2 -- s
CurseModel.SPLAT_LIFE = 3 -- s
CurseModel.SPLAT_POOL = 16

CurseModel.MAX_PIPS = 2 -- Butter Fingers slows the next 2 reloads

export type Timed = { endsAt: number }
export type Butter = { endsAt: number, usesLeft: number }
export type State = {
	target: number?,
	sauce: Timed?,
	butter: Butter?,
}

local function finite(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- CurseState comes from the server, but a client still checks the shape before drawing anything.
function CurseModel.read(payload: any): State
	if typeof(payload) ~= "table" or not finite(payload.target) or typeof(payload.curses) ~= "table" then
		return {}
	end
	local state: State = { target = payload.target }
	for _, entry in payload.curses do
		if typeof(entry) ~= "table" or not finite(entry.endsAt) then
			continue
		end
		if entry.cardId == CurseModel.SAUCE then
			state.sauce = { endsAt = entry.endsAt }
		elseif entry.cardId == CurseModel.BUTTER and finite(entry.usesLeft) and entry.usesLeft > 0 then
			state.butter = { endsAt = entry.endsAt, usesLeft = entry.usesLeft }
		end
	end
	return state
end

function CurseModel.active(entry: Timed?, now: number): boolean
	return entry ~= nil and now < entry.endsAt
end

-- Curses in `after` that `before` didn't have (a new target counts every curse as new). Card ids, sorted.
function CurseModel.added(before: State, after: State): { string }
	local list = {}
	local sameTarget = before.target ~= nil and before.target == after.target
	if after.sauce and not (sameTarget and before.sauce) then
		table.insert(list, CurseModel.SAUCE)
	end
	if after.butter and not (sameTarget and before.butter) then
		table.insert(list, CurseModel.BUTTER)
	end
	table.sort(list)
	return list
end

export type Drop = { position: Vector3, at: number }

function CurseModel.shouldDrop(last: Drop?, position: Vector3, now: number): boolean
	if last == nil then
		return true
	end
	if now - last.at < CurseModel.SPLAT_INTERVAL then
		return false
	end
	local flat = (position - last.position) * Vector3.new(1, 0, 1)
	return flat.Magnitude >= CurseModel.SPLAT_SPACING
end

function CurseModel.pips(usesLeft: number?): number
	if usesLeft == nil then
		return 0
	end
	return math.clamp(math.floor(usesLeft), 0, CurseModel.MAX_PIPS)
end

return CurseModel
