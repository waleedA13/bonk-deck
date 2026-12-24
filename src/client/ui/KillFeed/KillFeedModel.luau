--!strict
-- The kill feed's lines (#17): newest on top, at most MAX_LINES, each gone after LINE_SECONDS. Pure; KillFeed
-- draws what this holds. Spec: tests/unit/client/ui/KillFeed/KillFeedModel.spec.luau

local KillFeedModel = {}

KillFeedModel.MAX_LINES = 4
KillFeedModel.LINE_SECONDS = 5
KillFeedModel.NAME_MAX = 14 -- characters; a long display name would push the line off a phone screen

-- Weapons with their own icon (ids from the weapon config, #4). Anything else draws the plain icon.
local WEAPON_ICONS = table.freeze({ ChickenBlaster = true, NoodleSniper = true })

export type Line = {
	victim: number,
	attacker: number?,
	icon: string, -- a weapon id from WEAPON_ICONS, "Generic", or "Storm" when no weapon did it
	mine: boolean, -- the local player knocked someone out or was knocked out
	at: number,
	victimName: string?, -- both looked up once, by `names`
	attackerName: string?,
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
	local attacker, weaponId = payload.attacker, payload.weaponId
	if (attacker ~= nil and type(attacker) ~= "number") or (weaponId ~= nil and type(weaponId) ~= "string") then
		return false
	end
	table.insert(feed.lines, 1, {
		victim = payload.victim,
		attacker = attacker,
		icon = KillFeedModel.icon(weaponId),
		mine = payload.victim == localId or attacker == localId,
		at = now,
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

function KillFeedModel.name(name: string): string
	if name == "" then
		return "?"
	end
	-- utf8.offset finds where the character after NAME_MAX starts, so the cut never splits a character.
	local stop = utf8.offset(name, KillFeedModel.NAME_MAX + 1)
	return if stop then string.sub(name, 1, stop - 1) else name
end

return table.freeze(KillFeedModel)
