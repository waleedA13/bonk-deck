--!strict
-- When everything on the awards screen moves (#25, "Winning Hand"), from the seconds since it opened. One beat after
-- the other: the giant card slams in, the winner pops up from behind the bar and is crowned (the one big hit), WINNER!
-- is stamped, the awards are dealt one by one from the outside in with the player's own last, and the rewards are
-- paid. Then nothing stands still: the winner cheers, cards float, stars twinkle, light turns. At the end the hand
-- folds, sweeps off, and the screen drops out just before the map vote. Nothing waits for anything else, so a slow
-- frame, a turned phone or a late start lands on the right picture. At t = math.huge everything is in its calm place:
-- that is the whole show under Reduced Motion. Pure.
-- Spec: tests/unit/client/ui/Awards/AwardsMotion.spec.luau

local TweenService = game:GetService("TweenService")

local Style = Enum.EasingStyle
local In, Out, InOut = Enum.EasingDirection.In, Enum.EasingDirection.Out, Enum.EasingDirection.InOut

local AwardsMotion = {}

-- Seconds since the screen opened
AwardsMotion.LAND = 0.2 -- the giant card
AwardsMotion.RISE = 0.26 -- the winner takes off from behind the bar
AwardsMotion.CROWN = 0.36 -- lets go above them
AwardsMotion.HIT = 0.54 -- the crown lands: glints and ticks fly
AwardsMotion.TITLE = 0.66 -- is stamped, right after the crown
AwardsMotion.NAME = 0.76
AwardsMotion.SWAY = 0.8 -- the winner and the giant card breathe and sway, once the crown lies still
AwardsMotion.STATS = 1.08
AwardsMotion.DEAL = 1.24 -- the first award card takes off
AwardsMotion.BAR = 2 -- the rewards rise in the bar, with a pack from before
AwardsMotion.XP = 2.15
AwardsMotion.LEVEL = 2.5
AwardsMotion.CHEER = 2.6 -- the winner's first cheer, and their crown's turn
AwardsMotion.BRAIN = 2.72 -- the first brain lands on the counter
AwardsMotion.PACK = 3.05 -- this match's own pack pops up; any waiting pack rocks once
AwardsMotion.BONUS = 3.2 -- how much of the brains came from streaks, once they are counted
AwardsMotion.DONE = 3.5 -- everything is dealt and paid: where a late player comes in

AwardsMotion.DEAL_SECONDS = 0.18 -- a card in the air
AwardsMotion.COUNT_SECONDS = 0.26 -- a number counting up
AwardsMotion.EXIT_SECONDS = 0.55 -- before the end
AwardsMotion.DRIFT = 5 -- degrees
AwardsMotion.PLAY = 16 / 12 -- a trophy's loop: 16 pictures, 12 a second
AwardsMotion.TROPHIES = AwardsMotion.CHEER + AwardsMotion.PLAY -- the first award's turn, once the crown is still
local DEAL_STEP = 0.11 -- from one card to the next
local CHEER_SECONDS = 1.4
local SHINE_EVERY, SHINE_SECONDS = 1.9, 0.6

-- 0 before `from`, 1 once `seconds` have passed.
local function ease(
	t: number,
	from: number,
	seconds: number,
	style: Enum.EasingStyle,
	direction: Enum.EasingDirection
): number
	local share = (t - from) / seconds
	if share <= 0 then
		return 0
	elseif share >= 1 then
		return 1
	end
	return TweenService:GetValue(share, style, direction)
end

-- A piece popping up in its place, a little too big for a moment.
function AwardsMotion.pop(t: number, from: number): number
	return ease(t, from, 0.24, Style.Back, Out)
end

-- How far below its place the whole screen is, in screen heights. `left`: seconds to its end.
function AwardsMotion.shell(t: number, left: number): number
	return 1 - ease(t, 0, 0.12, Style.Quart, Out) + ease(-left, -0.27, 0.25, Style.Quad, In)
end

-- The giant card: how far above its place (in stage heights), its extra tilt, its size, and how flat it is pressed.
function AwardsMotion.slam(t: number): (number, number, number, number)
	local land = AwardsMotion.LAND
	local fall = ease(t, 0, land, Style.Quad, In)
	local press = ease(t, land, 0.05, Style.Quad, Out) - ease(t, land + 0.05, 0.16, Style.Back, Out)
	return 1.15 * (1 - fall), 18 * fall - 18, 1 + 0.25 * (1 - fall), 0.09 * press
end

-- How far below their place the winner is, of their picture's height: up from behind the bar, too far, and back.
function AwardsMotion.rise(t: number): number
	local from = AwardsMotion.RISE
	return 1 - 1.04 * ease(t, from, 0.16, Style.Quart, Out) + 0.04 * ease(t, from + 0.16, 0.08, Style.Quad, In)
end

-- The crown: how far below its place (of the winner's height), its tilt, and how flat it is pressed.
function AwardsMotion.crown(t: number): (number, number, number)
	local hit = AwardsMotion.HIT
	local fall = ease(t, AwardsMotion.CROWN, hit - AwardsMotion.CROWN, Style.Quad, In)
	local press = ease(t, hit, 0.05, Style.Quad, Out) - ease(t, hit + 0.05, 0.1, Style.Sine, InOut)
	local up = math.sin(math.pi * math.clamp((t - hit - 0.02) / 0.22, 0, 1)) -- the one bounce
	return fall - 1 - 0.05 * up, 34 * fall - 24 - 9 * up, 0.22 * press
end

-- A piece stamped onto the screen at `from`: its size.
function AwardsMotion.stamp(t: number, from: number): number
	local down = ease(t, from, 0.12, Style.Quart, In)
	return 1 + 0.85 * (1 - down) - 0.08 * (down - ease(t, from + 0.12, 0.12, Style.Back, Out))
end

-- What flies off a piece that lands at `from`: how far it has spread and how strong it is.
function AwardsMotion.burst(t: number, from: number): (number, number)
	local spread = ease(t, from, 0.12, Style.Quart, Out)
	local fade = ease(t, from + 0.12, 0.3, Style.Sine, InOut)
	return spread + 0.1 * fade, spread * (1 - fade)
end

-- 1 as something lands at `at`, then quickly gone: a white flash, or a number that is a little too big.
function AwardsMotion.flash(t: number, at: number): number
	return if t < at then 0 else 1 - ease(t, at, 0.22, Style.Quad, Out)
end

-- How far the picture is knocked aside by the two heavy hits, of the stage's height.
function AwardsMotion.shake(t: number): number
	local since = if t >= AwardsMotion.HIT then t - AwardsMotion.HIT else t - AwardsMotion.LAND
	if since < 0 or since > 0.16 then
		return 0
	end
	return 0.01 * (1 - since / 0.16) ^ 2 * math.cos(since * 2 * math.pi / 0.066)
end

-- How far the background has turned, in degrees: slowly from one side to the other and back.
function AwardsMotion.drift(t: number): number
	return if t == math.huge then 0 else -AwardsMotion.DRIFT * math.cos(2 * math.pi * t / 11)
end

-- When each award card takes off: one at a time from the outside in, the player's own (`own`) last.
function AwardsMotion.deals(count: number, own: number?): { number }
	local starts = table.create(count, 0)
	local left, turn = math.ceil(count / 2), 0
	local function deal(slot: number)
		starts[slot] = AwardsMotion.DEAL + turn * DEAL_STEP
		turn += 1
	end
	for i = 1, left do
		for _, slot in { i, count + 1 - i } do
			if slot ~= own and starts[slot] == 0 then
				deal(slot)
			end
		end
	end
	if own then
		deal(own)
	end
	return starts
end

-- How far a card that took off at `start` is from the pile (0) to its place (1).
function AwardsMotion.card(t: number, start: number): number
	return ease(t, start, AwardsMotion.DEAL_SECONDS, Style.Quart, Out)
end

function AwardsMotion.count(t: number, from: number, value: number): number
	return math.floor(value * ease(t, from, AwardsMotion.COUNT_SECONDS, Style.Quad, Out) + 1e-6)
end

-- An endless soft swing between -1 and 1 that grows out of the calm place at `from`. Pieces that share a movement
-- get their own `period` and `phase`, so no two swing together.
function AwardsMotion.sway(t: number, from: number, period: number, phase: number): number
	if t <= from or t == math.huge then
		return 0
	end
	local since = t - from
	return math.min(1, since / 0.5) * math.sin(2 * math.pi * (since / period + phase))
end

-- Where the band of light is that runs over a card every few seconds: -1 to 1 across it, nil in between.
function AwardsMotion.shine(t: number, from: number): number?
	if t < from or t == math.huge then
		return nil
	end
	local since = (t - from) % SHINE_EVERY
	return if since < SHINE_SECONDS then 2 * since / SHINE_SECONDS - 1 else nil
end

-- The winner's pose (WinnerPose.POSES): the one they come from, the one they go to, and how far they are. A fist
-- pumped into the air and both fists high take turns.
function AwardsMotion.pose(t: number): (string, string, number)
	local rise = AwardsMotion.RISE
	if t < AwardsMotion.CHEER then
		if t < rise + 0.16 then
			return "Hidden", "Pop", ease(t, rise, 0.16, Style.Quart, Out)
		elseif t < rise + 0.24 then
			return "Pop", "Squash", ease(t, rise + 0.16, 0.08, Style.Quad, In)
		elseif t < rise + 0.5 then
			return "Squash", "Victory", ease(t, rise + 0.24, 0.26, Style.Back, Out)
		end
		return "Victory", "Victory", 0
	elseif t == math.huge then
		return "Victory", "Victory", 0
	end
	local since = t - AwardsMotion.CHEER
	local now = since % CHEER_SECONDS
	local arms = since // CHEER_SECONDS % 2 == 1
	local low, high = if arms then "Coil" else "Wind", if arms then "Flex" else "Punch"
	if now < 0.24 then
		return "Victory", low, ease(now, 0, 0.24, Style.Quad, InOut)
	elseif now < 0.42 then
		return low, high, ease(now, 0.24, 0.18, Style.Quart, Out)
	elseif now < 0.62 then
		return high, high, 0
	elseif now < 0.94 then
		return high, "Victory", ease(now, 0.62, 0.32, Style.Sine, InOut)
	end
	return "Victory", "Victory", 0
end

-- How high the winner jumps with each cheer: 0 on the ground, 1 at the top.
function AwardsMotion.hop(t: number): number
	if t < AwardsMotion.CHEER or t == math.huge then
		return 0
	end
	return math.sin(math.pi * math.clamp(((t - AwardsMotion.CHEER) % CHEER_SECONDS - 0.26) / 0.3, 0, 1))
end

-- When each trophy plays its loop, every one once: the player's own first, then the rest from left to right, each as
-- the one before is halfway.
function AwardsMotion.plays(count: number, own: number?): { number }
	local starts: { number } = {}
	for slot = 1, count do
		local turn = if slot == own then 0 elseif own and slot < own then slot else slot - 1
		starts[slot] = AwardsMotion.TROPHIES + turn * AwardsMotion.PLAY / 2
	end
	return starts
end

-- How much of its loop a trophy that started at `start` has played, 0 before and after.
function AwardsMotion.played(t: number, start: number): number
	local share = (t - start) / AwardsMotion.PLAY
	return if share > 0 and share < 1 then share else 0
end

-- Which picture of its sheet (0 to 15) it shows then. The first is the calm pose.
function AwardsMotion.frame(t: number, start: number): number
	return math.floor(AwardsMotion.played(t, start) * 16 + 1e-6) % 16
end

-- The XP bar's fill, from the share before the match to the one after it, through a full bar on a level up.
function AwardsMotion.xp(t: number, before: number, after: number, levelled: boolean): number
	if not levelled then
		return before + (after - before) * ease(t, AwardsMotion.XP, 0.5, Style.Sine, InOut)
	elseif t < AwardsMotion.LEVEL then
		return before + (1 - before) * ease(t, AwardsMotion.XP, 0.35, Style.Sine, InOut)
	end
	return after * ease(t, AwardsMotion.LEVEL, 0.18, Style.Quad, Out)
end

-- The one time a waiting pack asks to be opened: how far it hops (0 to 1) and how far it leans, in degrees.
function AwardsMotion.rock(t: number): (number, number)
	local share = math.clamp((t - AwardsMotion.PACK) / 0.3, 0, 1)
	return math.sin(math.pi * share), 6 * math.sin(2 * math.pi * share)
end

-- How far into the way out the screen is, in seconds. `left`: seconds to its end.
function AwardsMotion.out(left: number): number
	return math.clamp(AwardsMotion.EXIT_SECONDS - left, 0, AwardsMotion.EXIT_SECONDS)
end

local LEAVE: { [string]: { number } } = { -- from, seconds
	Signs = { 0.02, 0.2 },
	Fold = { 0.02, 0.18 }, -- the cards into one hand
	Winner = { 0.06, 0.22 },
	Sweep = { 0.17, 0.2 }, -- that hand off the screen, and the giant card with it
	Big = { 0.17, 0.2 },
}

-- How far one piece has left, 0 to 1.
function AwardsMotion.leave(out: number, piece: string): number
	local time = LEAVE[piece]
	return ease(out, time[1], time[2], Style.Quad, In)
end

return AwardsMotion
