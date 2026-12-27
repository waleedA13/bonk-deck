--!strict
-- Match rewards and the XP curve (#21). Server only: clients never see or send these numbers.
-- The rules (losers get 70%, 2 or more humans must finish) come from the plan (vault Ideas/Bonk Deck Merged Plan.md,
-- "Progression and money at launch") and HANDOFF §7.
-- PLACEHOLDER amounts: the plan and the vault give no numbers for XP, Brain Cells or the level curve. The values
-- marked PLACEHOLDER are guesses to tune from playtest data (HANDOFF §3, Known issues), not decisions.
-- Spec: tests/unit/server/Data/Rewards.spec.luau

local RewardConfig = table.freeze({
	-- No XP or Brain Cells for anyone unless at least this many humans finish the match (bots never count), so bot
	-- lobbies and solo private servers can't farm rewards (HANDOFF §7). One exception, once per account: the first
	-- match that pays a player pays them however few humans were in it (#330).
	MinHumanFinishers = 2,

	-- Unopened packs that come with an account's first paid match, on top of the ones for levels gained (#330).
	FirstMatchPacks = 1,

	-- Only humans who took part in the match are paid or counted toward MinHumanFinishers (person's decision,
	-- 2026-12-13): at least MinActiveShots shots the server accepted, or at least MinActiveDamage damage dealt, in
	-- that match. Counted from server state only (#4 calls DataRuntime.shotAccepted and damageDealt).
	-- MinActiveShots counts shots the server accepted, not hits, so a script firing 3 shots at a wall meets it. It
	-- stays a placeholder for #26's balance pass, which can raise it or require damage to another combatant.
	MinActiveShots = 3, -- PLACEHOLDER
	MinActiveDamage = 1, -- PLACEHOLDER: any damage at all

	-- Everyone who finishes but didn't win the match gets this share of the winner's reward, rounded down (plan).
	LoserShare = 0.7,

	WinXp = 100, -- PLACEHOLDER: XP for winning a match
	WinBrainCells = 50, -- PLACEHOLDER: Brain Cells for winning a match

	-- The bonus for knockouts in a row (#314, waleedA13): this much for every knockout from the 2nd in a row on, at most
	-- MaxStreakBrainCells a match, the same for the winner and the others. STARTING VALUES: tune them with the
	-- StreakBonus source in Analytics.
	StreakBrainCells = 2,
	MaxStreakBrainCells = 10,

	-- XP needed to go from level L to L + 1 is XpLevelBase + XpLevelStep * (L - 1).
	XpLevelBase = 200, -- PLACEHOLDER
	XpLevelStep = 100, -- PLACEHOLDER
})

return RewardConfig
