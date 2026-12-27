--!strict
-- Match reward maths (#21). Pure: no services, no yields, the numbers come in as `rules` (RewardConfig in the game).
-- DataService applies the result to loaded profiles.
-- Spec: tests/unit/server/Data/Rewards.spec.luau

export type Rules = {
	MinHumanFinishers: number,
	LoserShare: number,
	WinXp: number,
	WinBrainCells: number,
	XpLevelBase: number,
	XpLevelStep: number,
	MinActiveShots: number,
	MinActiveDamage: number,
	FirstMatchPacks: number,
	StreakBrainCells: number,
	MaxStreakBrainCells: number,
}

-- A human still in the match when it ended, with what the server counted for them in that match: shots it
-- accepted (#4) and damage it applied. Never a client's claim.
export type Finisher = {
	id: number, -- UserId
	shots: number,
	damage: number,
	neverPaid: boolean, -- no match has paid this account yet (the save's firstMatchPaid, #330)
	streakKnockouts: number, -- knockouts from the 2nd in a row on (#314)
}

-- What one player earned from one match.
export type Reward = {
	xp: number,
	brainCells: number,
	won: boolean,
	streakBonus: number, -- Brain Cells on top of `brainCells` for knockouts in a row (#314)
}

local Rewards = {}

local function isPositiveInteger(n: number): boolean
	return n > 0 and n < math.huge and n == math.floor(n)
end

-- A finite amount of 0 or more, else 0 (NaN, infinities and negatives count as no activity).
local function amount(n: number): number
	return if n == n and n >= 0 and n < math.huge then n else 0
end

local function tookPart(finisher: Finisher, rules: Rules): boolean
	return finisher.shots >= rules.MinActiveShots or finisher.damage >= rules.MinActiveDamage
end

-- The Brain Cells for a match's knockouts in a row (#314). Not shared 70% like the rest: winner and losers get the same.
local function streakBonus(finisher: Finisher, rules: Rules): number
	return math.min(amount(finisher.streakKnockouts) * rules.StreakBrainCells, rules.MaxStreakBrainCells)
end

-- The reward for each human who finished the match and took part in it, by UserId. Bots are never finishers.
-- Taking part: at least `rules.MinActiveShots` accepted shots or `rules.MinActiveDamage` damage dealt in this match.
-- Humans who didn't take part get nothing and don't count toward `rules.MinHumanFinishers`, so an idle second
-- account can't unlock rewards for the first. Fewer than that many active humans: only the ones no match has paid yet
-- (`neverPaid`, #330) get their reward, so a new player's first match pays against bots too.
-- A repeated id counts once, with its highest activity. `winnerId`: the UserId of the human who won the match, or
-- nil when a bot or nobody won; then every active human gets the loser's share. An idle winner gets nothing.
function Rewards.forMatch(finishers: { Finisher }, winnerId: number?, rules: Rules): { [number]: Reward }
	local merged: { [number]: Finisher } = {}
	for _, finisher in finishers do
		local seen = merged[finisher.id]
		local shots, damage = amount(finisher.shots), amount(finisher.damage)
		local streakKnockouts = amount(finisher.streakKnockouts)
		if seen then
			seen.shots = math.max(seen.shots, shots)
			seen.damage = math.max(seen.damage, damage)
			seen.streakKnockouts = math.max(seen.streakKnockouts, streakKnockouts)
		else
			merged[finisher.id] = {
				id = finisher.id,
				shots = shots,
				damage = damage,
				neverPaid = finisher.neverPaid,
				streakKnockouts = streakKnockouts,
			}
		end
	end

	local active: { number } = {}
	for id, finisher in merged do
		if tookPart(finisher, rules) then
			table.insert(active, id)
		end
	end

	local rewards: { [number]: Reward } = {}
	local enoughHumans = #active >= rules.MinHumanFinishers
	local loserXp = math.floor(rules.WinXp * rules.LoserShare)
	local loserBrainCells = math.floor(rules.WinBrainCells * rules.LoserShare)
	for _, id in active do
		if not enoughHumans and not merged[id].neverPaid then
			continue
		end
		local won = id == winnerId
		rewards[id] = {
			xp = if won then rules.WinXp else loserXp,
			brainCells = if won then rules.WinBrainCells else loserBrainCells,
			won = won,
			streakBonus = streakBonus(merged[id], rules),
		}
	end
	return rewards
end

-- XP needed to go from `level` to the next level. At least 1, so a bad curve can't make addXp loop forever.
function Rewards.xpToNext(level: number, rules: Rules): number
	return math.max(1, rules.XpLevelBase + rules.XpLevelStep * (level - 1))
end

-- Adds `gained` XP to a player at `level` with `xp` into that level. Returns the new level, the XP into it and how
-- many levels were gained. A gain that isn't a positive whole number changes nothing.
function Rewards.addXp(level: number, xp: number, gained: number, rules: Rules): (number, number, number)
	if not isPositiveInteger(gained) then
		return level, xp, 0
	end
	local newLevel = level
	local newXp = xp + gained
	local needed = Rewards.xpToNext(newLevel, rules)
	while newXp >= needed do
		newXp -= needed
		newLevel += 1
		needed = Rewards.xpToNext(newLevel, rules)
	end
	return newLevel, newXp, newLevel - level
end

return Rewards
