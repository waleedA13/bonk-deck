--!strict
-- Announcer rules (#23), pure: which call each server event makes (lines in shared/Audio/AudioConfig, #11), line
-- rotation, Meme Mode, and one voice at a time. The Announcer module speaks the line and shows its visual twin.
-- Spec: tests/unit/client/sfx/AnnouncerRules.spec.luau

local AnnouncerRules = {}

AnnouncerRules.DOUBLE_WINDOW = 3 -- s between one player's two knockouts for "Two for one special!"
AnnouncerRules.STALE = 2.5 -- s a waiting call may wait before it is dropped

-- Higher wins the one waiting slot.
AnnouncerRules.PRIORITY = table.freeze({
	Knockout = 1,
	LeaderCursed = 2,
	DoubleKnockout = 3,
	LeaderDown = 4,
	RoundStart = 5,
	RoundNoWinner = 6,
	RoundWin = 6,
	MatchWin = 7,
} :: { [string]: number })

-- The visual twin of every call (Zoey: sound off; Lucas: no English). Drawn by Announcer as a sticker icon.
AnnouncerRules.ICONS = table.freeze({
	Knockout = "Bonk",
	DoubleKnockout = "Bonk2",
	LeaderDown = "Crown",
	RoundStart = "Go",
	RoundWin = "Trophy",
	RoundNoWinner = "Mop",
	MatchWin = "Trophy",
	LeaderCursed = "Curse",
} :: { [string]: string })

export type State = {
	lastKnockout: { [number]: number }, -- attacker -> time of their last knockout
	phase: string?,
	rotation: { [string]: number },
	pending: { event: string, at: number }?,
}

function AnnouncerRules.new(): State
	return { lastKnockout = {}, rotation = {} }
end

local function finite(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- The call for a Knockout payload, or nil for a bad one. `leader` is who led before this knockout.
function AnnouncerRules.knockout(state: State, payload: any, leader: number?, now: number): string?
	if typeof(payload) ~= "table" or not finite(payload.victim) then
		return nil
	end
	local attacker = payload.attacker
	local double = false
	if finite(attacker) and attacker ~= payload.victim then
		local last = state.lastKnockout[attacker]
		double = last ~= nil and now - last <= AnnouncerRules.DOUBLE_WINDOW
		state.lastKnockout[attacker] = now
	end
	if leader ~= nil and payload.victim == leader then
		return "LeaderDown"
	end
	return if double then "DoubleKnockout" else "Knockout"
end

-- The call for a RoundState payload: only on a change of phase seen live (a late join stays quiet).
function AnnouncerRules.roundState(state: State, payload: any): string?
	if typeof(payload) ~= "table" or typeof(payload.phase) ~= "string" then
		return nil
	end
	local previous = state.phase
	state.phase = payload.phase
	if previous == nil or previous == payload.phase then
		return nil -- the first state is a baseline: a late joiner hears no stale call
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

-- The next line for `event`, rotating; meme lines are skipped when Meme Mode is off.
function AnnouncerRules.line(state: State, events: { [string]: { any } }, event: string, memeMode: boolean): any?
	local lines = events[event]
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

-- One waiting slot: the most important call wins it.
function AnnouncerRules.offer(state: State, event: string, now: number)
	local pending = state.pending
	local p = AnnouncerRules.PRIORITY[event] or 0
	if
		pending == nil
		or now - pending.at > AnnouncerRules.STALE
		or p >= (AnnouncerRules.PRIORITY[pending.event] or 0)
	then
		state.pending = { event = event, at = now }
	end
end

-- The call to speak now (the voice is free), or nil.
function AnnouncerRules.take(state: State, now: number): string?
	local pending = state.pending
	state.pending = nil
	if pending == nil or now - pending.at > AnnouncerRules.STALE then
		return nil
	end
	return pending.event
end

return AnnouncerRules
