--!strict
-- When everything on the awards screen moves (#25, "Order Up"), from the seconds since it opened: the counter rolls
-- up over the fight, the winner rises and is crowned (the one big hit), the belt brings the awards in, their row
-- stands still to be read while the rewards are paid below it, and it all drops out just before the map vote.
-- Nothing waits for anything else, so a slow frame, a turned phone or a late start lands on the right picture. Pure.
-- Spec: tests/unit/client/ui/Awards/AwardsMotion.spec.luau

local TweenService = game:GetService("TweenService")

local Style = Enum.EasingStyle
local In, Out, InOut = Enum.EasingDirection.In, Enum.EasingDirection.Out, Enum.EasingDirection.InOut

local AwardsMotion = {}

-- Seconds since the screen opened
AwardsMotion.CROWN = 0.44 -- lets go above the winner
AwardsMotion.HIT = 0.6 -- the crown lands: rays, glints and the title at once
AwardsMotion.NAME = 0.72
AwardsMotion.STATS = 0.8
AwardsMotion.BELT = 0.96
AwardsMotion.FIRST = 1.16 -- the first group stands, its numbers count
AwardsMotion.ROOMY = 1.3 -- the same where all six ride in at once
AwardsMotion.SWAP = 2.1
AwardsMotion.SECOND = 2.34
AwardsMotion.ROW = 3.4 -- a phone's big trays shrink into the row of six
AwardsMotion.REWARDS = 3.8
AwardsMotion.XP = 3.96
AwardsMotion.LEVEL = 4.28
AwardsMotion.BRAIN = 4.5
AwardsMotion.PACK = 4.86
AwardsMotion.DONE = 5.3 -- nothing moves from here to the way out

AwardsMotion.EXIT_SECONDS = 0.2 -- before the end
AwardsMotion.PLAY = 16 / 12 -- a trophy's loop: 16 pictures, 12 a second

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

-- A piece sliding to its place.
function AwardsMotion.arrive(t: number, from: number): number
	return ease(t, from, 0.18, Style.Quart, Out)
end

-- A piece popping up in its place, a little too big for a moment.
function AwardsMotion.pop(t: number, from: number): number
	return ease(t, from, 0.24, Style.Back, Out)
end

-- How far below its place the whole screen is, in screen heights. `left`: seconds to its end.
function AwardsMotion.shell(t: number, left: number): number
	return 1 - AwardsMotion.arrive(t, 0) + ease(-left, -AwardsMotion.EXIT_SECONDS, 0.18, Style.Quad, In)
end

-- The winner: how far below their place (of their own height), their size and their tilt.
function AwardsMotion.winner(t: number): (number, number, number)
	local rise = ease(t, 0.18, 0.26, Style.Quart, Out)
	local land = ease(t, 0.44, 0.08, Style.Sine, InOut)
	return 1 - 1.02 * rise + 0.02 * land, 0.93 + 0.07 * rise, -5 * (1 - rise)
end

-- The crown: how far below its place (of the winner's height), its tilt, and how flat it is pressed.
function AwardsMotion.crown(t: number): (number, number, number)
	local fall = ease(t, AwardsMotion.CROWN, AwardsMotion.HIT - AwardsMotion.CROWN, Style.Quad, In)
	local press = ease(t, AwardsMotion.HIT, 0.1, Style.Sine, Out) - ease(t, 0.7, 0.1, Style.Sine, InOut)
	return fall - 1, 22 * fall - 12, 0.18 * press
end

-- The burst behind the winner: how far it has spread and how strong it is.
function AwardsMotion.burst(t: number): (number, number)
	local spread = ease(t, AwardsMotion.HIT, 0.12, Style.Quart, Out)
	local fade = ease(t, AwardsMotion.HIT + 0.12, 0.3, Style.Sine, InOut)
	return spread + 0.1 * fade, spread * (1 - fade)
end

-- Which award stands where in the row, and how many of them make up the group that comes last. A phone shows them
-- big in two groups; the local player's own (`mine`) stands in the middle of the last one and leads into the row.
function AwardsMotion.line(count: number, mine: number?): ({ number }, number)
	local last = if count > 3 then math.ceil(count / 2) else count
	local order = {}
	for award = 1, count do
		if award ~= mine then
			table.insert(order, award)
		end
	end
	if mine then
		table.insert(order, math.ceil(last / 2), mine)
	end
	return order, last
end

-- How far the belt has run, in screen widths: group n stands in its place at n, and is out of the picture a whole
-- width before and after. `roomy`: the row has room for the award names, so all come at once.
function AwardsMotion.belt(t: number, groups: number, roomy: boolean): number
	local first = ease(t, AwardsMotion.BELT, if roomy then 0.34 else 0.2, Style.Quart, Out)
	return first + (if groups > 1 then ease(t, AwardsMotion.SWAP, 0.24, Style.Sine, InOut) else 0)
end

-- A phone's trays on the way from their big places (0) to the row (1).
function AwardsMotion.row(t: number): number
	return ease(t, AwardsMotion.ROW, 0.2, Style.Quad, InOut)
end

function AwardsMotion.count(t: number, from: number, value: number): number
	return math.floor(value * math.clamp((t - from) / 0.3, 0, 1))
end

-- When each trophy of the row plays its loop: every one once, two at a time, the player's own while it is big.
function AwardsMotion.plays(count: number, last: number, roomy: boolean): { number }
	local starts: { number } = table.create(count, AwardsMotion.ROW + 0.3)
	local featured = math.ceil(last / 2)
	if roomy or count == last then
		local first = if roomy then AwardsMotion.ROOMY else AwardsMotion.SECOND - AwardsMotion.PLAY
		for turn = 0, count - 1 do
			starts[(featured - 1 + turn) % count + 1] = first + turn // 2 * AwardsMotion.PLAY
		end
		return starts
	end
	for slot = last + 1, last + 2 do
		starts[slot] = AwardsMotion.SECOND - AwardsMotion.PLAY -- already turning while they ride in
	end
	starts[featured], starts[featured % last + 1] = AwardsMotion.SECOND, AwardsMotion.SECOND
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

-- The time to draw under Reduced Motion: the same screen, seen only while everything rests.
function AwardsMotion.still(t: number): number
	if t < AwardsMotion.SWAP then
		return AwardsMotion.SWAP - 0.001
	elseif t < AwardsMotion.ROW then
		return AwardsMotion.ROW - 0.001
	end
	return math.huge
end

return AwardsMotion
