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
}

-- What one player earned from one match.
export type Reward = {
	xp: number,
	brainCells: number,
	won: boolean,
}

local Rewards = {}

local function isPositiveInteger(n: number): boolean
	return n > 0 and n < math.huge and n == math.floor(n)
end

-- The reward for each human who finished the match, by UserId. `finisherIds` are the UserIds of the humans still in
-- the match when it ended (bots are never in it); a repeated id counts once. `winnerId` is the match winner's
-- CombatantId: a bot's id or nil (nobody) means every human gets the loser's share. Fewer than
-- `rules.MinHumanFinishers` distinct humans: nobody gets anything.
function Rewards.forMatch(finisherIds: { number }, winnerId: number?, rules: Rules): { [number]: Reward }
	local unique: { [number]: boolean } = {}
	local humans = 0
	for _, id in finisherIds do
		if not unique[id] then
			unique[id] = true
			humans += 1
		end
	end

	local rewards: { [number]: Reward } = {}
	if humans < rules.MinHumanFinishers then
		return rewards
	end

	local loserXp = math.floor(rules.WinXp * rules.LoserShare)
	local loserBrainCells = math.floor(rules.WinBrainCells * rules.LoserShare)
	for id in unique do
		if id == winnerId then
			rewards[id] = { xp = rules.WinXp, brainCells = rules.WinBrainCells, won = true }
		else
			rewards[id] = { xp = loserXp, brainCells = loserBrainCells, won = false }
		end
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
