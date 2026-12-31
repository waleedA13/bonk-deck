--!strict
-- The match-end awards (#25): who gets MVP and each funny award, from the server's match summary. Pure: the screen
-- only draws what this returns, and every client works out the same result from the same summary.
-- Spec: tests/unit/client/ui/Awards/AwardRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

export type StatLine = Types.MatchStatLine
export type Reward = Types.MatchReward
export type Summary = Types.MatchSummaryPayload

export type AwardId = "MostBonked" | "CardGoblin" | "BonkMachine" | "StormSnack" | "SprayAndPray" | "Slippery"

export type Award = { id: AwardId, player: StatLine, value: number }

export type Result = { mvp: StatLine?, awards: { Award } }

-- What the bar along the bottom says.
export type Bar = {
	toGo: number?, -- XP to the next level and its pack; nil when the match paid nothing
	why: ("Idle" | "Alone")?, -- why it paid nothing, where this client can be sure
	badge: string?, -- how many packs wait; nil for none
}

-- A finite count of 0 or more, else 0.
local function count(n: number): number
	return if type(n) == "number" and n == n and n >= 0 and n < math.huge then n else 0
end

type Def = { id: AwardId, stat: (StatLine) -> number, min: number }

-- Fixed order: the screen lists them this way.
local AWARDS: { Def } = {
	{
		id = "MostBonked",
		stat = function(l)
			return count(l.knockedOut)
		end,
		min = 1,
	},
	{
		id = "CardGoblin",
		stat = function(l)
			return count(l.cards)
		end,
		min = 1,
	},
	{
		id = "BonkMachine",
		stat = function(l)
			return count(l.knockouts)
		end,
		min = 1,
	},
	{
		id = "StormSnack",
		stat = function(l)
			return count(l.selfOuts)
		end,
		min = 1,
	},
	{
		id = "SprayAndPray",
		stat = function(l)
			return math.max(0, count(l.shots) - count(l.hits))
		end,
		min = 10,
	},
	{
		id = "Slippery",
		stat = function(l)
			return count(l.dodges)
		end,
		min = 1,
	},
}

local AwardRules = {}

-- How long the awards last. They end when the server says (`awardsEndAt`, the server half of #25); this only works out
-- when they began, so it must stay the length the server gives them.
AwardRules.SHOW_SECONDS = 10
AwardRules.LATE_SECONDS = 0.5 -- a summary this long after the awards started skips the show (AwardsMotion)

-- Ranks `a` before `b`: higher stat, then more round wins, then a human over a bot, then the lower id.
local function before(stat: (StatLine) -> number): (StatLine, StatLine) -> boolean
	return function(a, b)
		local sa, sb = stat(a), stat(b)
		if sa ~= sb then
			return sa > sb
		end
		local wa, wb = count(a.roundWins), count(b.roundWins)
		if wa ~= wb then
			return wa > wb
		end
		if a.isBot ~= b.isBot then
			return b.isBot
		end
		return a.id < b.id
	end
end

local function mvpOf(summary: Summary, present: { StatLine }): StatLine?
	for _, l in present do
		if summary.winner ~= nil and l.id == summary.winner then
			return l
		end
	end
	local ranked = table.clone(present)
	-- Most round wins, then most knockouts, then a human over a bot, then the lower id.
	table.sort(ranked, function(a, b)
		local wa, wb = count(a.roundWins), count(b.roundWins)
		if wa ~= wb then
			return wa > wb
		end
		return before(function(l)
			return count(l.knockouts)
		end)(a, b)
	end)
	local top = ranked[1]
	return if top and count(top.roundWins) > 0 then top else nil
end

function AwardRules.compute(summary: Summary): Result
	local present: { StatLine } = {}
	for _, l in summary.players do
		if not l.left then
			table.insert(present, l)
		end
	end

	local awards: { Award } = {}
	local hasAward: { [number]: boolean } = {}
	for _, def in AWARDS do
		local ranked: { StatLine } = {}
		for _, l in present do
			if def.stat(l) >= def.min then
				table.insert(ranked, l)
			end
		end
		table.sort(ranked, before(def.stat))
		-- Spread awards: the best qualifier without one yet, else the best overall.
		local pick = ranked[1]
		for _, l in ranked do
			if not hasAward[l.id] then
				pick = l
				break
			end
		end
		if pick then
			hasAward[pick.id] = true
			table.insert(awards, { id = def.id, player = pick, value = def.stat(pick) })
		end
	end

	return { mvp = mvpOf(summary, present), awards = awards }
end

-- The word under an award's number, short enough for a tray on a small phone.
function AwardRules.word(id: AwardId, value: number): string
	local s = if value == 1 then "" else "s"
	if id == "MostBonked" then
		return "knocked out"
	elseif id == "CardGoblin" then
		return `card{s}`
	elseif id == "BonkMachine" then
		return `knockout{s}`
	elseif id == "StormSnack" then
		return `storm out{s}`
	elseif id == "SprayAndPray" then
		return "missed"
	end
	return `dodge{s}`
end

-- "YOU" instead of the local player's own name: short, and readable without English. Other names stay whole (Roblox
-- allows 20 characters), so the layout has to fit them.
function AwardRules.nameOf(line: StatLine, localId: number): string
	return if line.id == localId then "YOU" else line.name
end

-- Whether this player comes too late for the reveal. `endsAt`: server time the awards end, the same for everyone; 0
-- for no countdown.
function AwardRules.isLate(now: number, endsAt: number): boolean
	return endsAt > 0 and now > endsAt - AwardRules.SHOW_SECONDS + AwardRules.LATE_SECONDS
end

-- The XP bar's fill, 0 to 1.
function AwardRules.xpFraction(levelXp: number, xpToNext: number): number
	if count(xpToNext) <= 0 then
		return 0
	end
	return math.clamp(count(levelXp) / xpToNext, 0, 1)
end

-- The same before this match's XP came in.
-- shortcut: after a level up the old level's own need is not in the reward, so the new one's (one step more) stands
-- in for it; send it along if the bar must start exactly right
function AwardRules.xpFractionBefore(reward: Reward): number
	local full = if reward.levelsGained > 0 then reward.xpToNext else 0
	return AwardRules.xpFraction(math.max(0, full + reward.levelXp - reward.xp), reward.xpToNext)
end

local TOOK_PART = 3 -- shots, the server's RewardConfig.MinActiveShots; any damage takes part too

-- Why a match paid this player nothing, by the server's rules (Rewards.forMatch): they took no part, or fewer than two
-- real players finished. nil where it can't be told from here, such as another player who took no part.
local function whyUnpaid(summary: Summary, localId: number): ("Idle" | "Alone")?
	local mine: StatLine? = nil
	local humans = 0
	for _, l in summary.players do
		if l.id == localId then
			mine = l
		end
		if not l.isBot and not l.left then
			humans += 1
		end
	end
	if mine == nil or mine.left then
		return nil
	elseif count(mine.shots) == 0 and count(mine.knockouts) == 0 then -- a launcher's hit is no shot
		return "Idle"
	end
	local fought = count(mine.shots) >= TOOK_PART or count(mine.knockouts) > 0
	return if fought and humans < 2 then "Alone" else nil
end

-- `packs`: this player's unopened packs, nil until the server has sent them.
function AwardRules.bar(summary: Summary, localId: number, packs: number?): Bar
	local reward = summary.reward
	local waiting = count(packs or 0)
	return {
		toGo = if reward then math.max(0, count(reward.xpToNext) - count(reward.levelXp)) else nil,
		why = if reward then nil else whyUnpaid(summary, localId),
		badge = if waiting > 0 then tostring(math.min(waiting, 99)) else nil,
	}
end

-- Every Brain Cell this match paid: the server sends the streak bonus (#314) apart from `brainCells`.
function AwardRules.brainCells(reward: Reward): number
	return reward.brainCells + (reward.streakBonus or 0)
end

return AwardRules
