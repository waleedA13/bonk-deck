--!strict
-- When everything on the awards screen moves (#25, "Winning Hand"), from the seconds since it opened: the screen rolls
-- up over the fight, the winner slams in on their giant card and is crowned (the one big hit), the awards are dealt
-- out on both sides with the player's own last, the rewards are paid below them, and it all folds up and drops out
-- just before the map vote. Nothing waits for anything else, so a slow frame, a turned phone or a late start lands on
-- the right picture. Pure.
-- Spec: tests/unit/client/ui/Awards/AwardsMotion.spec.luau

local TweenService = game:GetService("TweenService")

local Style = Enum.EasingStyle
local In, Out, InOut = Enum.EasingDirection.In, Enum.EasingDirection.Out, Enum.EasingDirection.InOut

local AwardsMotion = {}

-- Seconds since the screen opened
AwardsMotion.LAND = 0.3 -- the winner and their card
AwardsMotion.TITLE = 0.3
AwardsMotion.CROWN = 0.4 -- lets go above the winner
AwardsMotion.NAME = 0.42
AwardsMotion.DEAL = 0.46 -- the first pair of award cards takes off
AwardsMotion.STATS = 0.5
AwardsMotion.HIT = 0.56 -- the crown lands: glints and ticks fly
AwardsMotion.MINE = 0.78 -- the player's own card takes off
AwardsMotion.TROPHIES = 1.04 -- every card lies there: the first pair of trophies moves
AwardsMotion.XP = 1.4
AwardsMotion.LEVEL = 1.72
AwardsMotion.BRAIN = 1.9
AwardsMotion.PACK = 2.2

AwardsMotion.DEAL_SECONDS = 0.24 -- a card in the air
AwardsMotion.EXIT_SECONDS = 0.42 -- before the end
AwardsMotion.PLAY = 16 / 12 -- a trophy's loop: 16 pictures, 12 a second
AwardsMotion.DONE = AwardsMotion.TROPHIES + 3 * AwardsMotion.PLAY -- nothing moves from here to the way out
local DEAL_STEP = 0.12 -- from one pair to the next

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
	return 1 - ease(t, 0, 0.18, Style.Quart, Out) + ease(-left, -0.2, 0.18, Style.Quad, In)
end

-- How far the award cards are back in their pile (1), just before the screen drops out.
function AwardsMotion.fold(left: number): number
	return ease(-left, -AwardsMotion.EXIT_SECONDS, 0.2, Style.Quad, In)
end

-- The winner on their card: how far above their place (in stage heights) and their tilt.
function AwardsMotion.hero(t: number): (number, number)
	local fall = ease(t, 0.08, AwardsMotion.LAND - 0.08, Style.Quad, In)
	local bounce = math.clamp((t - AwardsMotion.LAND) / 0.16, 0, 1)
	return 1.1 * (1 - fall) + 0.02 * math.sin(math.pi * bounce), -8 * (1 - fall)
end

-- The crown: how far below its place (of the winner's height), its tilt, and how flat it is pressed.
function AwardsMotion.crown(t: number): (number, number, number)
	local hit = AwardsMotion.HIT
	local fall = ease(t, AwardsMotion.CROWN, hit - AwardsMotion.CROWN, Style.Quad, In)
	local press = ease(t, hit, 0.1, Style.Sine, Out) - ease(t, hit + 0.1, 0.1, Style.Sine, InOut)
	return fall - 1, 22 * fall - 12, 0.18 * press
end

-- What flies off a piece that lands at `from`: how far it has spread and how strong it is.
function AwardsMotion.burst(t: number, from: number): (number, number)
	local spread = ease(t, from, 0.12, Style.Quart, Out)
	local fade = ease(t, from + 0.12, 0.3, Style.Sine, InOut)
	return spread + 0.1 * fade, spread * (1 - fade)
end

-- When each award card takes off: both sides at once, from the winner outwards, the player's own (`own`) last.
function AwardsMotion.deals(count: number, own: number?): { number }
	local starts: { number } = {}
	local left = math.ceil(count / 2)
	local turns = { 0, 0 }
	local function deal(slot: number, side: number)
		if slot == own then
			starts[slot] = AwardsMotion.MINE
			return
		end
		starts[slot] = AwardsMotion.DEAL + turns[side] * DEAL_STEP
		turns[side] += 1
	end
	for slot = left, 1, -1 do
		deal(slot, 1)
	end
	for slot = left + 1, count do
		deal(slot, 2)
	end
	return starts
end

-- How far a card that took off at `start` is from the pile (0) to its place (1). `fold`: how far it is back.
function AwardsMotion.card(t: number, start: number, fold: number?): number
	return ease(t, start, AwardsMotion.DEAL_SECONDS, Style.Back, Out) * (1 - (fold or 0))
end

function AwardsMotion.count(t: number, from: number, value: number): number
	return math.floor(value * math.clamp((t - from) / 0.2, 0, 1))
end

-- When each trophy plays its loop: every one once, two at a time, the player's own first.
function AwardsMotion.plays(count: number, own: number?): { number }
	local starts: { number } = {}
	for turn = 0, count - 1 do
		starts[((own or 1) - 1 + turn) % count + 1] = AwardsMotion.TROPHIES + turn // 2 * AwardsMotion.PLAY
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
		return before + (1 - before) * ease(t, AwardsMotion.XP, 0.32, Style.Sine, InOut)
	end
	return after * ease(t, AwardsMotion.LEVEL, 0.18, Style.Quad, Out)
end

-- STUBS
AwardsMotion.RISE, AwardsMotion.BAR, AwardsMotion.CHEER, AwardsMotion.COUNT_SECONDS = 0, 0, 0, 0
function AwardsMotion.sway(_t: number, _from: number, _period: number, _phase: number): number
	return 0
end
function AwardsMotion.pose(_t: number): (string, string, number)
	return "Victory", "Victory", 0
end
function AwardsMotion.hop(_t: number): number
	return 0
end
function AwardsMotion.flash(_t: number, _at: number): number
	return 0
end
function AwardsMotion.shine(_t: number, _from: number): number?
	return nil
end
function AwardsMotion.out(_left: number): number
	return 0
end
function AwardsMotion.leave(_out: number, _piece: string): number
	return 0
end
function AwardsMotion.slam(_t: number): (number, number, number, number)
	return 0, 0, 1, 0
end
function AwardsMotion.rise(_t: number): number
	return 0
end
function AwardsMotion.stamp(_t: number, _from: number): number
	return 1
end
function AwardsMotion.shake(_t: number): number
	return 0
end

return AwardsMotion
