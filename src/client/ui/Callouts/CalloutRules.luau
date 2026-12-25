--!strict
-- Callout rules (#23), pure: which pop-up each server event makes, its words and icon, line rotation, Meme Mode, and
-- one at a time. Callouts draws them.
-- Spec: tests/unit/client/ui/Callouts/CalloutRules.spec.luau

local HudModel = require(script.Parent.Parent.HudModel)

local CalloutRules = {}

CalloutRules.DOUBLE_WINDOW = 3 -- s between one player's two knockouts for "Two for one special!"
CalloutRules.MIN_SECONDS = 1.8 -- how long the shortest line stays up
CalloutRules.READ_SPEED = 14 -- characters a second; slower than subtitles (about 17), a fight is going on
CalloutRules.STALE = 3 -- s a waiting callout may wait before it is dropped
CalloutRules.STICKER_HEIGHT = 44 -- px at HUD scale 1
CalloutRules.CROSSHAIR_CLEAR = 34 -- px kept free around the crosshair for the hitmarker's pop
CalloutRules.EDGE = 8 -- px kept free at the screen's right edge
CalloutRules.POP = 1.35 -- a sticker pops in this much bigger, then settles

-- Higher wins the one waiting slot.
CalloutRules.PRIORITY = table.freeze({
	Knockout = 1,
	LeaderCursed = 2,
	DoubleKnockout = 3,
	LeaderDown = 4,
	RoundStart = 5,
	RoundNoWinner = 6,
	RoundWin = 6,
	MatchWin = 7,
} :: { [string]: number })

-- The icon beside the words (Lucas: no English).
CalloutRules.ICONS = table.freeze({
	Knockout = "Bonk",
	DoubleKnockout = "Bonk2",
	LeaderDown = "Crown",
	RoundStart = "Go",
	RoundWin = "Trophy",
	RoundNoWinner = "Mop",
	MatchWin = "Trophy",
	LeaderCursed = "Curse",
} :: { [string]: string })

export type Line = {
	text: string,
	meme: boolean?, -- slang that will date, skipped when Meme Mode is off; every event keeps a plain line
}

-- The words for each event (#11). Several lines under one event rotate.
CalloutRules.LINES = {
	Knockout = {
		{ text = "Bonked!" },
		{ text = "Confetti time!" },
		{ text = "Order up!" },
	},
	DoubleKnockout = { { text = "Two for one special!" } }, -- one player, 2 knockouts within 3 s
	LeaderDown = { { text = "Leader down! Clean-up on aisle one." } },
	RoundStart = {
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
} :: { [string]: { Line } }

export type State = {
	lastKnockout: { [number]: number }, -- attacker -> time of their last knockout
	phase: string?,
	rotation: { [string]: number },
	pending: { event: string, at: number }?,
}

function CalloutRules.new(): State
	return { lastKnockout = {}, rotation = {} }
end

local function finite(n: any): boolean
	return typeof(n) == "number" and n == n and n ~= math.huge and n ~= -math.huge
end

-- The callout for a Knockout payload, or nil for a bad one. `leader` is who led before this knockout.
function CalloutRules.knockout(state: State, payload: any, leader: number?, now: number): string?
	if typeof(payload) ~= "table" or not finite(payload.victim) then
		return nil
	end
	local attacker = payload.attacker
	local double = false
	if finite(attacker) and attacker ~= payload.victim then
		local last = state.lastKnockout[attacker]
		double = last ~= nil and now - last <= CalloutRules.DOUBLE_WINDOW
		state.lastKnockout[attacker] = now
	end
	if leader ~= nil and payload.victim == leader then
		return "LeaderDown"
	end
	return if double then "DoubleKnockout" else "Knockout"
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

-- The sticker's DisplayOrder: over the HUD (10) and the spectating bar (11). The map vote (#129) opens with MatchWin, so that one goes over the
-- vote (17 and 18) and under the main menu (20).
function CalloutRules.layer(event: string): number
	return if event == "MatchWin" then 19 else 12
end

-- The crosshair's y on a layer whose top is at `top`, in GUI space: where the camera looks. Not the viewport's centre:
-- that leaves out a phone's notch and system bars (ShotAim.ray).
function CalloutRules.crosshair(camera: Camera, top: number): number
	return camera:WorldToScreenPoint(camera.CFrame.Position + camera.CFrame.LookVector).Y - top
end

-- Where the sticker goes: its left-right anchor, px from the screen's centre, and its top edge. `fit` is the HUD's
-- scale and `crosshair` the crosshair's y in GUI space.
function CalloutRules.place(event: string, fit: number, crosshair: number): (number, number, UDim)
	if event == "MatchWin" then
		return 0.5, 0, UDim.new(0.27, 0) -- between the map vote's countdown and its VS
	end
	local top = (HudModel.Sizes.Margin + HudModel.Sizes.Pill.Y + 6) * fit -- under the HUD's round pill
	if top + CalloutRules.STICKER_HEIGHT * fit <= crosshair - CalloutRules.CROSSHAIR_CLEAR then
		return 0.5, 0, UDim.new(0, top)
	end
	-- A short landscape phone has no room between the pill and the crosshair: the sticker goes just under the
	-- crosshair instead, never over the hitmarker. The draft opens with a round's end and draws its cards over that
	-- spot, up to DraftModel.PHONE_CENTRE_GAP left of the centre, so what a round can end on starts beside them.
	top = math.ceil(crosshair + CalloutRules.CROSSHAIR_CLEAR) -- whole pixels: UDim offsets are integers
	if event == "RoundWin" or event == "RoundNoWinner" or event == "LeaderDown" then
		return 0, -CalloutRules.CROSSHAIR_CLEAR, UDim.new(0, top)
	end
	return 0.5, 0, UDim.new(0, top)
end

-- `x` for a sticker that starts there, moved left if its `width` would run off the screen (`half` its width, px).
function CalloutRules.slide(x: number, width: number, half: number): number
	return math.min(x, half - CalloutRules.EDGE - width)
end

-- How long a line stays up: long enough to read it.
function CalloutRules.seconds(text: string): number
	return math.max(CalloutRules.MIN_SECONDS, #text / CalloutRules.READ_SPEED)
end

-- Whether `event` replaces the callout that is up. A knockout gives way to anything bigger (the kill feed shows it
-- too): a round's last knockout and its win come a moment apart, and the win shouldn't wait behind "Bonked!". The match
-- win replaces anything: the map vote opens with it and covers what was up.
function CalloutRules.givesWay(showing: string, event: string): boolean
	if event == "MatchWin" then
		return true
	end
	return (showing == "Knockout" or showing == "DoubleKnockout")
		and (CalloutRules.PRIORITY[event] or 0) > CalloutRules.PRIORITY[showing]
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
