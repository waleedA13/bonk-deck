--!strict
-- Curse visuals' rules (#23), pure. Reads the server's CurseState (Remotes.CurseState, #16), or its AimedCurse for one
-- thrown from the hand (#109), into the curses we draw, spaces the Sauce Trail splats, and counts Butter Fingers pips. The server already decides who is cursed and
-- for how long: nothing here changes gameplay, and a client never names a target.
-- Spec: tests/unit/client/vfx/CurseModel.spec.luau

local CurseModel = {}

CurseModel.SAUCE = "SauceTrail"
CurseModel.BUTTER = "ButterFingers"
CurseModel.MELON = "MelonHead" -- MelonHead grows the head; here it only takes other cards' looks off

-- Sauce Trail splats: one every SPLAT_SPACING studs, never faster than SPLAT_INTERVAL, each fading over SPLAT_LIFE.
-- A pool of SPLAT_POOL recycles the oldest, so the worst case (dash speed for 10 s) stays a fixed part count.
CurseModel.SPLAT_SPACING = 3 -- studs
CurseModel.SPLAT_INTERVAL = 0.2 -- s
CurseModel.SPLAT_LIFE = 3 -- s
CurseModel.SPLAT_POOL = 16
-- Each splat wears an Ink ring this share of its radius (#145), so it reads by brightness, not only by colour:
-- curse green on a sunlit lawn or the cream floor is about 1.1 to 1.2, and gameplay colours need MIN_CONTRAST.
CurseModel.SPLAT_EDGE = 0.15
CurseModel.MIN_CONTRAST = 3

CurseModel.MAX_PIPS = 2 -- Butter Fingers slows the next 2 reloads
CurseModel.SPENT = 0.25 -- s

export type Timed = { endsAt: number }
export type Butter = { endsAt: number, usesLeft: number }
export type State = {
	target: number?,
	sauce: Timed?,
	butter: Butter?,
	melon: Timed?,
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
		elseif entry.cardId == CurseModel.MELON then
			state.melon = { endsAt = entry.endsAt }
		end
	end
	return state
end

-- The same from an AimedCurse, one player's thrown Curse: one at the most.
function CurseModel.readAimed(payload: any): State
	return if typeof(payload) == "table" then CurseModel.read({ target = payload.target, curses = { payload } }) else {}
end

function CurseModel.any(state: State): boolean
	return (state.sauce or state.butter or state.melon) ~= nil
end

function CurseModel.active(entry: Timed?, now: number): boolean
	return entry ~= nil and now < entry.endsAt
end

-- Hands still in butter: one for each slow reload to go. The server spends a use as that reload starts, and drops the
-- Curse with the last one, so the reload that runs (`reloading`) still counts.
function CurseModel.buttered(butter: Butter?, now: number, reloading: boolean): number
	local left = if butter and CurseModel.active(butter, now) then butter.usesLeft else 0
	return math.min(left + (if reloading then 1 else 0), CurseModel.MAX_PIPS)
end

-- Slow reloads to go
function CurseModel.uses(state: State): number
	return if state.butter then state.butter.usesLeft else 0
end

-- Until when the reload a use was spent on runs. `endsAt` (ReloadEndsAt) is the held weapon's, and the slow reload of one
-- you put away runs on: so it only counts in the first moment after the use, `since` s ago, too short for a weapon swap.
function CurseModel.slowUntil(was: number, since: number, endsAt: number): number
	return if since < CurseModel.SPENT then math.max(was, endsAt) else was
end

-- Curses in `after` that `before` didn't have (a new target counts every curse as new), but for Melon Head, whose look
-- isn't ours. Card ids, sorted.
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

local function linear(channel: number): number
	return if channel <= 0.04045 then channel / 12.92 else ((channel + 0.055) / 1.055) ^ 2.4
end

local function luminance(colour: Color3): number
	return 0.2126 * linear(colour.R) + 0.7152 * linear(colour.G) + 0.0722 * linear(colour.B)
end

-- Brightness contrast of two colours, 1 (same) to 21 (black on white): the WCAG ratio the map notes measure with.
function CurseModel.contrast(a: Color3, b: Color3): number
	local la, lb = luminance(a), luminance(b)
	return (math.max(la, lb) + 0.05) / (math.min(la, lb) + 0.05)
end

function CurseModel.pips(usesLeft: number?): number
	if usesLeft == nil then
		return 0
	end
	return math.clamp(math.floor(usesLeft), 0, CurseModel.MAX_PIPS)
end

-- The SizeOffset that hangs a curse card `size` px wide next to the Leader's icons and name (`marker` px wide), which
-- hang from the same spot over their head (#266).
function CurseModel.beside(marker: number, size: number): number
	return if marker > 0 then (marker / 2 + 4) / size + 0.5 else 0
end

return CurseModel
