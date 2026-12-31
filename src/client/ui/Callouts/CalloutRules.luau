--!strict
-- Callout rules (#23), pure: which pop-up each server event makes, its words and icon, line rotation, Meme Mode, and
-- one at a time. Callouts draws them.
-- Spec: tests/unit/client/ui/Callouts/CalloutRules.spec.luau

local TextService = game:GetService("TextService")

local HudModel = require(script.Parent.Parent.HudModel)
local KillFeedModel = require(script.Parent.Parent.KillFeed.KillFeedModel)

local CalloutRules = {}

CalloutRules.MIN_SECONDS = 1.8 -- how long the shortest line stays up
CalloutRules.READ_SPEED = 14 -- characters a second; slower than subtitles (about 17), a fight is going on
CalloutRules.STORM_READ = 1 -- s outside the circle: less is a slip over its edge, nobody has read the line yet
CalloutRules.STALE = 3 -- s a waiting callout may wait before it is dropped
CalloutRules.STICKER_HEIGHT = 44 -- px at HUD scale 1
CalloutRules.TEXT = table.freeze({ 22, 20 }) -- text size at HUD scale 1, in one row and in two (a phone)
CalloutRules.CAPTION_HEIGHT = 40 -- px at HUD scale 1: two rows, with some air to the sticker's edge
CalloutRules.ICON = 26 -- px at HUD scale 1, the icon's width on a phone
CalloutRules.GAP = 8 -- px at HUD scale 1, between the icon and the words
CalloutRules.PADDING = 8 -- px at HUD scale 1, at the sticker's ends on a phone
CalloutRules.CROSSHAIR_CLEAR = 34 -- px kept free around the crosshair for the hitmarker's pop
CalloutRules.LAYER = 12 -- DisplayOrder: over the HUD (10) and the spectating bar (11), under the awards and the map vote (17, 18)
CalloutRules.PHONE_LAYER = 5 -- with the kill feed (4): a card pop (10) lies over both for its second
CalloutRules.POP = 1.35 -- a sticker pops in this much bigger, then settles; on a phone it grows in, so it never leaves its box

-- Higher wins the one waiting slot.
CalloutRules.PRIORITY = table.freeze({
	LeaderCursed = 2,
	LeaderDown = 4,
	RoundStart = 5,
	RoundNoWinner = 6,
	RoundWin = 6,
	MatchWin = 7,
	Storm = 8,
} :: { [string]: number })

-- The icon beside the words (Lucas: no English).
CalloutRules.ICONS = table.freeze({
	LeaderDown = "Crown",
	RoundStart = "Go",
	RoundWin = "Trophy",
	RoundNoWinner = "Mop",
	MatchWin = "Trophy",
	LeaderCursed = "Curse",
	Storm = "Storm",
} :: { [string]: string })

export type Line = {
	text: string,
	meme: boolean?, -- slang that will date, skipped when Meme Mode is off; every event keeps a plain line
}

-- The words for each event (#11). Several lines under one event rotate.
CalloutRules.LINES = {
	LeaderDown = { { text = "Leader down! Clean-up on aisle one." } },
	RoundStart = {
		{ text = "Last one standing wins!" }, -- first, so a new player's first round says how to win (#28)
		{ text = "Trays up. Bonk!" },
		{ text = "Lunch rush! Go, go, go!" },
	},
	RoundWin = {
		{ text = "Last one standing. Seconds, anyone?" },
		{ text = "Round over. Clean plate!" },
	},
	RoundNoWinner = { { text = "Nobody wins. Everybody mops." } },
	MatchWin = {
		{ text = "Aura maxed. Match won!", meme = true },
		{ text = "Top of the food chain!" },
	},
	LeaderCursed = {
		{ text = "Leader, you've been cursed. No refunds!" },
		{ text = "Somebody ordered a curse!" },
	},
	Storm = { { text = "STORM! Get inside the circle!" } },
} :: { [string]: { Line } }

export type State = {
	phase: string?,
	rotation: { [string]: number },
	pending: { event: string, at: number }?,
	stormSince: number?, -- since when you stand outside the circle
	stormKnown: boolean?, -- you found the way back once: the line has done its job
}

function CalloutRules.new(): State
	return { rotation = {} }
end

local function finite(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- The callout for a Knockout payload: only the Leader going down (`leader` led before it). Not for the two players in
-- it: your own pop-up or card (ui/Knockouts) already shows it.
function CalloutRules.knockout(payload: any, leader: number?, me: number): string?
	if typeof(payload) ~= "table" or leader == nil or payload.victim ~= leader then
		return nil
	end
	return if me == leader or me == payload.attacker then nil else "LeaderDown"
end

-- The callout for a RoundState payload: only on a change of phase seen live (a late join stays quiet).
function CalloutRules.roundState(state: State, payload: any): string?
	if typeof(payload) ~= "table" or typeof(payload.phase) ~= "string" then
		return nil
	end
	local previous = state.phase
	state.phase = payload.phase
	if previous == nil or previous == payload.phase then
		return nil -- the first state is a baseline: a late joiner sees no stale callout
	end
	if payload.phase == "Round" then
		return "RoundStart"
	elseif payload.phase == "Draft" and previous == "Round" then
		return if finite(payload.winner) then "RoundWin" else "RoundNoWinner"
	elseif payload.phase == "MatchEnd" and finite(payload.winner) then
		return "MatchWin"
	end
	return nil
end

-- Whether the storm's line is for you now: you are `alive` and `out` of the circle, and never found the way back before
-- (#28). A knockout or a round that ends out there teaches nothing.
function CalloutRules.storm(state: State, out: boolean, alive: boolean, now: number): boolean
	if state.stormKnown then
		return false
	elseif out and alive then
		state.stormSince = state.stormSince or now
		return true
	end
	local since = state.stormSince
	state.stormSince = nil
	state.stormKnown = alive and since ~= nil and now - since >= CalloutRules.STORM_READ
	return false
end

-- The next line for `event`, rotating; meme lines are skipped when Meme Mode is off.
function CalloutRules.line(state: State, event: string, memeMode: boolean): Line?
	local lines = CalloutRules.LINES[event]
	if lines == nil or #lines == 0 then
		return nil
	end
	local i = state.rotation[event] or 0
	for _ = 1, #lines do
		i = i % #lines + 1
		local line = lines[i]
		if memeMode or not line.meme then
			state.rotation[event] = i
			return line
		end
	end
	return nil
end

-- The crosshair's y on a layer whose top is at `top`, in GUI space: where the camera looks. Not the viewport's centre:
-- that leaves out a phone's notch and system bars (ShotAim.ray).
function CalloutRules.crosshair(camera: Camera, top: number): number
	return camera:WorldToScreenPoint(camera.CFrame.Position + camera.CFrame.LookVector).Y - top
end

-- Where the words go in a safe area this size, with the crosshair at that y: centred under the HUD's round pill, at the
-- first number. A short phone has no room there above the crosshair, so they go top right (waleedA13, 2026-12-27): in
-- the box right under the knockout feed, which keeps only that many of its newest lines while they are up.
function CalloutRules.place(safe: Vector2, crosshair: number): (number, Rect?, number?)
	local fit = HudModel.scale(safe)
	local top = (HudModel.Sizes.Margin + HudModel.Sizes.Pill.Y + 6) * fit
	local height = CalloutRules.STICKER_HEIGHT * fit
	if top + height <= crosshair - CalloutRules.CROSSHAIR_CLEAR then
		return top, nil, nil
	end
	local lines, box = KillFeedModel.under(safe, height)
	return box.Min.Y, box, lines
end

-- How wide the words may be in that box, at HUD scale 1.
function CalloutRules.captionRoom(safe: Vector2, box: Rect): number
	local around = 2 * CalloutRules.PADDING + CalloutRules.ICON + CalloutRules.GAP
	return math.floor(box.Width / HudModel.scale(safe) - around)
end

-- How wide they are there: one row, or two about as long as each other, or all of `room` when two don't hold them (they
-- are drawn smaller then). Also all of it for a player whose Roblox isn't in English: Roblox may show a longer translation.
function CalloutRules.captionWidth(text: string, room: number, locale: string): number
	if string.sub(locale, 1, 2) ~= "en" then
		return room
	end
	local function measure(size: number, width: number): Vector2
		return TextService:GetTextSize(text, size, Enum.Font.FredokaOne, Vector2.new(width, 1e4))
	end
	local row = math.ceil(measure(CalloutRules.TEXT[1], 1e4).X) + 4
	if row <= room then
		return row
	end
	for width = row // 2, room, 4 do
		if measure(CalloutRules.TEXT[2], width).Y <= 2 * CalloutRules.TEXT[2] then
			return math.min(width + 4, room)
		end
	end
	return room
end

-- How long a line stays up: long enough to read it.
function CalloutRules.seconds(text: string): number
	return math.max(CalloutRules.MIN_SECONDS, #text / CalloutRules.READ_SPEED)
end

-- Whether what is up gives way to `event`. Only to the match win, because what was up is old news then, and to the
-- storm, which costs you health every half second.
function CalloutRules.givesWay(event: string): boolean
	return event == "MatchWin" or event == "Storm"
end

-- One waiting slot: the most important callout wins it.
function CalloutRules.offer(state: State, event: string, now: number)
	local pending = state.pending
	local p = CalloutRules.PRIORITY[event] or 0
	if pending == nil or now - pending.at > CalloutRules.STALE or p >= (CalloutRules.PRIORITY[pending.event] or 0) then
		state.pending = { event = event, at = now }
	end
end

-- The waiting callout, or nil if there is none or it waited too long.
function CalloutRules.take(state: State, now: number): string?
	local pending = state.pending
	state.pending = nil
	if pending == nil or now - pending.at > CalloutRules.STALE then
		return nil
	end
	return pending.event
end

return CalloutRules
