--!strict
-- The kill feed's lines (#17): newest on top, at most MAX_LINES, each gone after LINE_SECONDS. Pure; KillFeed
-- draws what this holds. Spec: tests/unit/client/ui/KillFeed/KillFeedModel.spec.luau

local HudModel = require(script.Parent.Parent.HudModel)
local TouchLayout = require(script.Parent.Parent.Parent.Input.TouchLayout)

local KillFeedModel = {}

KillFeedModel.MAX_LINES = 4
KillFeedModel.LINE_SECONDS = 5

-- Weapons with their own icon (ids from the weapon config, #4; FoodLauncher is Config.FoodLauncher.WeaponId, #157).
-- Anything else draws the plain icon.
local WEAPON_ICONS =
	table.freeze({ StarterPistol = true, ChickenBlaster = true, NoodleSniper = true, FoodLauncher = true })

export type Line = {
	victim: number,
	attacker: number?,
	icon: string, -- a weapon id from WEAPON_ICONS, "Generic", or "Storm" when no weapon did it
	mine: boolean, -- the local player knocked someone out or was knocked out
	at: number,
	victimName: string?, -- both looked up once, by `names`
	attackerName: string?,
	streak: number?, -- the attacker's knockouts in a row, from 2 (#315)
}
export type Feed = { lines: { Line } }

function KillFeedModel.new(): Feed
	return { lines = {} }
end

function KillFeedModel.icon(weaponId: string?): string
	if weaponId == nil then
		return "Storm"
	end
	return if WEAPON_ICONS[weaponId] then weaponId else "Generic"
end

-- Add a Knockout payload; false when it isn't one.
function KillFeedModel.push(feed: Feed, payload: any, localId: number, now: number): boolean
	if type(payload) ~= "table" or type(payload.victim) ~= "number" then
		return false
	end
	local attacker, weaponId, streak = payload.attacker, payload.weaponId, payload.streak
	if (attacker ~= nil and type(attacker) ~= "number") or (weaponId ~= nil and type(weaponId) ~= "string") then
		return false
	end
	table.insert(feed.lines, 1, {
		victim = payload.victim,
		attacker = attacker,
		icon = KillFeedModel.icon(weaponId),
		mine = payload.victim == localId or attacker == localId,
		at = now,
		streak = if type(streak) == "number" and streak >= 2 then streak else nil,
	})
	while #feed.lines > KillFeedModel.MAX_LINES do
		table.remove(feed.lines)
	end
	return true
end

-- What a line calls its victim and its attacker (nil for the storm). Asks `look` only the first time, so someone who
-- leaves while the line is up keeps their name.
function KillFeedModel.names(line: Line, look: (id: number) -> string): (string, string?)
	local victim = line.victimName or look(line.victim)
	line.victimName = victim
	if line.attacker and line.attackerName == nil then
		line.attackerName = look(line.attacker)
	end
	return victim, line.attackerName
end

-- Drop lines older than LINE_SECONDS; true when any went.
function KillFeedModel.prune(feed: Feed, now: number): boolean
	local before = #feed.lines
	while #feed.lines > 0 and now - feed.lines[#feed.lines].at > KillFeedModel.LINE_SECONDS do
		table.remove(feed.lines)
	end
	return #feed.lines ~= before
end

local function buttonsTop(safe: Vector2): number
	local button = TouchLayout.highest(TouchLayout.compute(safe, { left = 0, top = 0, right = 0, bottom = 0 }))
	return button.center.Y - button.size / 2
end

KillFeedModel.LINE_HEIGHT = 30 -- px
KillFeedModel.LINE_GAP = 5
KillFeedModel.NAME_WIDTH = 104 -- px, about 14 letters at 14 px
KillFeedModel.RIGHT = 10 -- px from the safe area's right edge
local TOP = 64 -- px under Roblox's top bar: on a computer Roblox opens its player list in that corner
local PHONE_TOP = 8
local AROUND_NAMES = 66 -- px of a line that isn't a name: the icon (34), two gaps (6) and the padding (10 a side)
local CLEAR = 8 -- px kept free between the feed and the round timer and the touch buttons

-- A knockout streak's tag (#315): a burst with the number on the line's left end. It sticks out as far as the feed
-- stays off the round timer; the rest of it is more padding, which the two names give up.
KillFeedModel.TAG = Vector2.new(33, 28) -- px
KillFeedModel.TAG_OUT = CLEAR
KillFeedModel.TAG_ROOM = 16

function KillFeedModel.lineWidth(nameWidth: number): number
	return 2 * nameWidth + AROUND_NAMES
end

export type Layout = { top: number, lines: number, nameWidth: number }

-- How wide each name on a line may be.
function KillFeedModel.nameWidth(layout: Layout, tagged: boolean): number
	return math.max(layout.nameWidth - (if tagged then KillFeedModel.TAG_ROOM / 2 else 0), 0)
end

-- The feed's lines in a safe area this size: right of the round timer, as many as end above the touch buttons. When
-- they don't all fit from TOP (every phone), they start right under the top bar. A short phone still shows fewer
-- lines at the same text size (after Friends vs Friends: the middle and the thumbs stay free), and long names are
-- cut shorter on the narrowest ones.
function KillFeedModel.layout(safe: Vector2): Layout
	local floor = buttonsTop(safe) - CLEAR
	local step = KillFeedModel.LINE_HEIGHT + KillFeedModel.LINE_GAP
	local timerRight = (safe.X + HudModel.Sizes.Pill.X * HudModel.scale(safe)) / 2
	local function fits(top: number): number
		return math.clamp((floor - top + KillFeedModel.LINE_GAP) // step, 1, KillFeedModel.MAX_LINES)
	end
	local top = if fits(TOP) == KillFeedModel.MAX_LINES then TOP else PHONE_TOP
	local room = safe.X - KillFeedModel.RIGHT - timerRight - CLEAR - AROUND_NAMES
	return {
		top = top,
		lines = fits(top),
		nameWidth = math.clamp(room // 2, 0, KillFeedModel.NAME_WIDTH),
	}
end

-- For something `height` px high that shares a phone's corner, the pop-up words (ui/Callouts): how many of the newest
-- lines can stay, and the box under them, as wide as the lines and above the touch buttons.
function KillFeedModel.under(safe: Vector2, height: number): (number, Rect)
	local l = KillFeedModel.layout(safe)
	local step = KillFeedModel.LINE_HEIGHT + KillFeedModel.LINE_GAP
	local gap = CLEAR - KillFeedModel.LINE_GAP -- on top of the one a line already leaves
	local lines = math.clamp((buttonsTop(safe) - CLEAR - height - gap - l.top) // step, 1, l.lines)
	local right, top = safe.X - KillFeedModel.RIGHT, l.top + lines * step + gap
	return lines, Rect.new(right - KillFeedModel.lineWidth(l.nameWidth), top, right, top + height)
end

return table.freeze(KillFeedModel)
