--!strict
-- The match-end awards (#25): who gets MVP and each funny award, from the server's match summary. Pure: the screen
-- only draws what this returns, and every client works out the same result from the same summary.
-- Spec: tests/unit/client/ui/Awards/AwardRules.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

-- shortcut: these mirror the MatchSummary payload requested from the programmer on #25; move them to
-- shared/Types.luau when the server event lands.
export type StatLine = {
	id: number, -- CombatantId
	name: string,
	isBot: boolean,
	left: boolean, -- left before MatchEnd: never gets an award or MVP
	roundWins: number,
	knockouts: number, -- knockouts they caused
	knockedOut: number, -- times knocked out, any cause
	selfOuts: number, -- storm or kill floor knockouts
	cards: number,
	shots: number,
	hits: number,
	dodges: number,
}

export type Reward = Types.MatchReward

export type Summary = {
	matchId: string,
	winner: number?,
	rounds: number,
	players: { StatLine },
	reward: Reward?, -- this player's; nil when nothing was paid
}

export type AwardId = "MostBonked" | "CardGoblin" | "BonkMachine" | "StormSnack" | "SprayAndPray" | "Slippery"

export type Award = { id: AwardId, player: StatLine, value: number }

export type Result = { mvp: StatLine?, awards: { Award } }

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

AwardRules.SHOW_SECONDS = 6 -- PLACEHOLDER, not decided: the screen's whole time; the map vote shares the match end
AwardRules.LATE_SECONDS = 1 -- a summary this long after the match end started skips the reveal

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

-- The line under an award saying the stat behind it, short enough for one line on a small phone. `won`: the
-- player won the match.
function AwardRules.statText(id: AwardId, value: number, won: boolean): string
	local s = if value == 1 then "" else "s"
	if id == "MostBonked" then
		return `Knocked out {value}x`
	elseif id == "CardGoblin" then
		return if won then `{value} cards` else `{value} cards, still lost`
	elseif id == "BonkMachine" then
		return `{value} knockout{s}`
	elseif id == "StormSnack" then
		return `Storm or floor {value}x`
	elseif id == "SprayAndPray" then
		return `Missed {value} shots`
	end
	return `{value} dodge{s}`
end

-- "YOU" instead of the local player's own name: short, and readable without English. Other names stay whole (Roblox
-- allows 20 characters), so the layout has to fit them.
function AwardRules.nameOf(line: StatLine, localId: number): string
	return if line.id == localId then "YOU" else line.name
end

-- When the screen closes (server time), and whether this player is too late for the reveal. `endsAt`: when MatchEnd
-- ends (RoundState), 0 for no countdown. Everyone gets the same closing time, whenever their summary arrived.
function AwardRules.window(now: number, endsAt: number): (number, boolean)
	if endsAt <= 0 then
		return 0, false
	end
	local startedAt = endsAt - Config.Round.MatchEndSeconds
	return math.min(startedAt + AwardRules.SHOW_SECONDS, endsAt), now - startedAt > AwardRules.LATE_SECONDS
end

-- The XP bar's fill, 0 to 1.
function AwardRules.xpFraction(levelXp: number, xpToNext: number): number
	if count(xpToNext) <= 0 then
		return 0
	end
	return math.clamp(count(levelXp) / xpToNext, 0, 1)
end

return AwardRules
