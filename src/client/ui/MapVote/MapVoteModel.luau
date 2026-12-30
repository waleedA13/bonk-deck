--!strict
-- The map vote screen's rules (#129). Pure: no services, no instances, so every rule has a spec and MapVoteScreen
-- only draws what these return. The server (#128) stays the judge: a tap here only decides what the screen shows
-- and what it sends with MapVote; the server checks the map was offered, the vote is open and the rate limit.
-- Spec: tests/unit/client/ui/MapVote/MapVoteModel.spec.luau

local HudModel = require(script.Parent.Parent.HudModel)

local MapVoteModel = {}

MapVoteModel.CHOICES = 2 -- the screen draws two cards (#128 always offers two)
MapVoteModel.RESULT_SECONDS = 3 -- the winner stays up this long after MapVoteResult
-- The server takes 4 requests a second and drops the rest unanswered; a slower tap rate keeps the shown pick true.
MapVoteModel.TAP_SECONDS = 0.3
MapVoteModel.OPEN_SECONDS = 0.6 -- no taps this long after the cards show: on a phone JUMP and DODGE are under one
MapVoteModel.WAIT_SECONDS = 4 -- with no result this long after the end time, the screen closes by itself

MapVoteModel.TILT = 3 -- degrees each card leans, away from the other
-- A phone's screen, in px of the safe area. The title and the countdown share the top row, the cards fill the rest.
MapVoteModel.TITLE_ROW = 36
local PACK_WIDTH, PACK_CLEAR = 100, 8 -- the OPEN PACK button beside the cards (#25), and what stays free round it
MapVoteModel.PACK_STRIP = PACK_WIDTH + 2 * PACK_CLEAR
-- A bigger screen, in shares of it: the cards' middles, the box each square card fills, and how far the winner grows.
MapVoteModel.WIDE = table.freeze({ left = 0.29, right = 0.71, y = 0.6, width = 0.38, height = 0.68, grow = 1.06 })
local EDGE = 6 -- left of the cards and under them; with FRAME's 2 clear px that makes 8
local FRAME = 7 -- round each card: its 5 px outline and 2 px clear
local GAP_MIN, GAP_MAX = 8, 40 -- between the cards, where the VS sits
-- How much wider a leaning card is. Its corners are round (0.23 of half a side), so less than a square's.
local LEAN = 1 + 0.77 * (math.cos(math.rad(MapVoteModel.TILT)) + math.sin(math.rad(MapVoteModel.TILT)) - 1)

export type Choice = { id: string, name: string, icon: string? }

export type Vote = {
	choices: { Choice },
	counts: { number },
	endsAt: number,
	mine: number?, -- the slot this player last voted for
	readyAt: number, -- taps before this send nothing
	winner: number?, -- the slot that plays next, once the result is in
	closed: boolean,
}

export type Look = { color: Color3 }

export type Pack = "Open" | "Saved" -- the button opens a waiting pack, or says that it is safe

-- In px: the button's middle and width, and how far a bigger screen's cards move left to make room for it.
export type PackSpot = { x: number, y: number, width: number, shift: number }

export type Layout = { size: number, left: number, right: number, y: number } -- a card's side and the cards' middles

-- Each launch map's card colour (the tray tint and the art window behind its `Icon`); unknown maps go by slot.
local LOOKS: { [string]: Look } = table.freeze({
	CafeteriaClash = { color = Color3.fromHex("#FFE9A8") },
	GrandmasBackyard = { color = Color3.fromHex("#5BC0F8") },
})
local SLOT_LOOKS: { Look } = table.freeze({
	{ color = Color3.fromHex("#B8C4D6") },
	{ color = Color3.fromHex("#FF7EB6") },
})

local function finite(n: any): boolean
	return type(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- `counts` as whole, non-negative numbers, one per choice; nil if it isn't that.
local function readCounts(counts: any, size: number): { number }?
	if type(counts) ~= "table" or #counts ~= size then
		return nil
	end
	local out = {}
	for i = 1, size do
		local n = counts[i]
		if not finite(n) or n < 0 or n % 1 ~= 0 then
			return nil
		end
		out[i] = n
	end
	return out
end

local function readChoice(raw: any): Choice?
	if type(raw) ~= "table" or type(raw.id) ~= "string" or raw.id == "" then
		return nil
	end
	local name = if type(raw.name) == "string" and raw.name ~= "" then raw.name else raw.id
	local icon = if type(raw.icon) == "string" and string.match(raw.icon, "^rbxassetid://%d+$") then raw.icon else nil
	return { id = raw.id, name = name, icon = icon }
end

-- A MapVoteOpen payload that came at `now` as a vote, or nil when it isn't a vote between two maps (the screen then
-- shows nothing).
function MapVoteModel.new(payload: any, now: number): Vote?
	if type(payload) ~= "table" or type(payload.choices) ~= "table" or not finite(payload.endsAt) then
		return nil
	end
	if #payload.choices ~= MapVoteModel.CHOICES then
		return nil
	end
	local choices = {}
	for i, raw in payload.choices do
		local choice = readChoice(raw)
		if choice == nil then
			return nil
		end
		choices[i] = choice
	end
	return {
		choices = choices,
		counts = readCounts(payload.counts, #choices) or table.create(#choices, 0),
		endsAt = payload.endsAt,
		mine = nil,
		readyAt = now + MapVoteModel.OPEN_SECONDS,
		winner = nil,
		closed = false,
	}
end

-- A MapVoteTally payload; true if the counts changed.
function MapVoteModel.tally(vote: Vote, payload: any): boolean
	local counts = if type(payload) == "table" and not vote.closed
		then readCounts(payload.counts, #vote.choices)
		else nil
	if counts == nil then
		return false
	end
	vote.counts = counts
	return true
end

-- The cards are back on screen (the main menu over them closed): taps wait again, as when the vote opened.
function MapVoteModel.shown(vote: Vote, now: number)
	vote.readyAt = math.max(vote.readyAt, now + MapVoteModel.OPEN_SECONDS)
end

-- The map id to send for a tap on card `slot`, or nil when nothing should be sent (time up, already closed, not a
-- card, the same map as this player's last vote, or too soon after it or after the vote opened).
function MapVoteModel.choose(vote: Vote, slot: number, now: number): string?
	local choice = vote.choices[slot]
	if choice == nil or vote.closed or now >= vote.endsAt or vote.mine == slot then
		return nil
	end
	if now < vote.readyAt then
		return nil
	end
	vote.mine = slot
	vote.readyAt = now + MapVoteModel.TAP_SECONDS
	return choice.id
end

-- A MapVoteResult payload: closes the vote and returns the slot of the map that plays next (nil if it wasn't one of
-- the two cards).
function MapVoteModel.finish(vote: Vote, payload: any): number?
	vote.closed = true
	if type(payload) ~= "table" then
		return nil
	end
	vote.counts = readCounts(payload.counts, #vote.choices) or vote.counts
	for i, choice in vote.choices do
		if choice.id == payload.id then
			vote.winner = i
			return i
		end
	end
	return nil
end

-- Both maps got the same votes, so the rotation picked (0 to 0 is nobody voting, not a tie).
function MapVoteModel.tied(vote: Vote): boolean
	return vote.counts[1] > 0 and vote.counts[1] == vote.counts[2]
end

function MapVoteModel.secondsLeft(vote: Vote, now: number): number
	return math.max(0, math.ceil(vote.endsAt - now))
end

-- The biggest cards a phone's safe `area` holds, in px, or nil on a bigger screen. `beside` keeps that much free at the
-- right: PACK_STRIP while a pack waits. The size always allows for the strip, so the cards only move when it comes.
function MapVoteModel.layout(area: Vector2, beside: number?): Layout?
	if HudModel.scale(area) > HudModel.MIN_SCALE then
		return nil
	end
	local free = area.X - EDGE - MapVoteModel.PACK_STRIP
	local room = math.min(area.Y - EDGE - MapVoteModel.TITLE_ROW, (free - GAP_MIN) / 2)
	local size = math.floor((room - 2 * FRAME) / LEAN)
	local outer = size * LEAN + 2 * FRAME
	local gap = math.clamp(free - 2 * outer, GAP_MIN, GAP_MAX)
	local centre = math.min(area.X / 2, area.X - (beside or 0) - outer - gap / 2)
	return {
		size = size,
		left = centre - (outer + gap) / 2,
		right = centre + (outer + gap) / 2,
		y = (MapVoteModel.TITLE_ROW + area.Y - EDGE) / 2,
	}
end

-- Where the pack button goes: right beside the cards, as they are while a pack waits.
function MapVoteModel.packSpot(area: Vector2): PackSpot
	local layout = MapVoteModel.layout(area, MapVoteModel.PACK_STRIP)
	if layout then
		local cardEnds = layout.right + layout.size * LEAN / 2 + FRAME
		return { x = cardEnds + MapVoteModel.PACK_STRIP / 2, y = layout.y, width = PACK_WIDTH, shift = 0 }
	end
	local wide = MapVoteModel.WIDE
	local size = math.min(wide.width * area.X, wide.height * area.Y)
	local cardEnds = wide.right * area.X + wide.grow * size * LEAN / 2 + FRAME
	local shift = math.max(0, cardEnds + MapVoteModel.PACK_STRIP - area.X)
	local width = math.max(PACK_WIDTH, math.min(area.X - cardEnds - 2 * PACK_CLEAR, size / 4))
	return { x = cardEnds - shift + PACK_CLEAR + width / 2, y = wide.y * area.Y, width = width, shift = shift }
end

-- What the pack button says while `waiting` packs wait (nil until the server has said) and `openable` of them can still
-- be opened before the fight; nil for no button.
function MapVoteModel.pack(vote: Vote, waiting: number?, openable: number): Pack?
	if (waiting or 0) <= 0 then
		return nil
	end
	if openable > 0 and not vote.closed then
		return "Open"
	end
	return "Saved"
end

function MapVoteModel.look(id: string, slot: number): Look
	return LOOKS[id] or SLOT_LOOKS[(slot - 1) % #SLOT_LOOKS + 1]
end

return MapVoteModel
