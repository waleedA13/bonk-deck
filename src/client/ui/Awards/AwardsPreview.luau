--!strict
-- Studio-only preview for the by-eye check of #25, like HudPreview: made-up match summaries fed to the awards
-- screen until the server's MatchSummary event exists. Nothing reaches the server.
-- Run from the Studio command bar or MCP in a Play client: require(this).show("full") (or "noWinner", "ties",
-- "noReward", "botWinner", "fewAwards", "noAwards", "longNames", "levelUp", "youWin", "late"). Never runs on its own.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local AwardRules = require(script.Parent.AwardRules)
local AwardsScreen = require(script.Parent.AwardsScreen)

local AwardsPreview = {}

local function line(id: number, name: string, fields: { [string]: any }): AwardRules.StatLine
	local l: AwardRules.StatLine = {
		id = id,
		name = name,
		isBot = false,
		left = false,
		roundWins = 0,
		knockouts = 0,
		knockedOut = 0,
		selfOuts = 0,
		cards = 0,
		shots = 0,
		hits = 0,
		dodges = 0,
	}
	for k, v in fields do
		(l :: any)[k] = v
	end
	return l
end

local REWARD: AwardRules.Reward = {
	xp = 70,
	brainCells = 35,
	won = false,
	levelsGained = 0,
	level = 4,
	levelXp = 310,
	xpToNext = 500,
	brainCellsTotal = 410,
	packsGained = 0,
}

-- `me`: the local player's id, so one row shows as "YOU".
function AwardsPreview.summary(scenario: string, me: number, myName: string): AwardRules.Summary
	local players = {
		line(1, "NoodleKing", { roundWins = 3, knockouts = 6, knockedOut = 1, shots = 40, hits = 22, cards = 3 }),
		line(2, "Bean", { roundWins = 1, knockedOut = 5, dodges = 12, shots = 25, hits = 9, cards = 4 }),
		line(me, myName, { roundWins = 1, knockouts = 2, knockedOut = 4, cards = 7, shots = 30, hits = 12 }),
		line(4, "Tofu", { knockouts = 1, knockedOut = 4, shots = 50, hits = 9, cards = 6 }),
		line(-1, "Bot Gary", { isBot = true, knockedOut = 5, selfOuts = 3, shots = 20, hits = 6, cards = 6 }),
		line(6, "Zoey_x", { left = true, knockedOut = 2, cards = 2 }),
	}
	local winner: number? = 1
	local reward: AwardRules.Reward? = REWARD
	if scenario == "noWinner" then
		winner = nil
		players[1].roundWins = 1
	elseif scenario == "ties" then
		winner = nil
		for _, l in players do
			l.roundWins, l.knockedOut, l.cards = 1, 3, 4
		end
	elseif scenario == "noReward" then
		reward = nil
	elseif scenario == "youWin" then -- the only one with a real 3D winner outside a match with bots
		winner = me
		players[1].roundWins, players[3].roundWins = 1, 3
	elseif scenario == "botWinner" then
		winner = -1
		players[1].roundWins, players[5].roundWins = 0, 3
	elseif scenario == "fewAwards" then
		for _, l in players do
			l.selfOuts, l.shots, l.dodges = 0, 0, 0
		end
	elseif scenario == "noAwards" then
		winner = nil
		for i, l in players do
			players[i] = line(l.id, l.name, { isBot = l.isBot, left = l.left })
		end
	elseif scenario == "longNames" then
		-- Six people, six awards, six 20-letter names: the most the belt has to hold.
		winner = 1
		players = {
			line(1, "NoodleKingTheGreat20", { roundWins = 3, knockouts = 6 }),
			line(2, "BeanBeanBeanBean2020", { knockedOut = 5 }),
			line(7, "xXDragonSlayer2012Xx", { cards = 7 }),
			line(4, "CaptainMoonwalker_99", { selfOuts = 3 }),
			line(5, "ProfessorPancakes123", { shots = 128, hits = 9 }),
			line(6, "QueenOfTheCafeteria7", { dodges = 12 }),
		}
	elseif scenario == "levelUp" then
		local levelled = table.clone(REWARD)
		levelled.level, levelled.levelsGained, levelled.packsGained, levelled.levelXp = 5, 1, 1, 40
		reward = levelled
	end
	return { matchId = "preview", winner = winner, rounds = 5, players = players, reward = reward }
end

local screen: AwardsScreen.AwardsScreen? = nil

function AwardsPreview.show(scenario: string)
	assert(RunService:IsStudio() and RunService:IsClient(), "AwardsPreview runs only in a Studio Play client")
	local player = Players.LocalPlayer
	if not screen then
		screen = AwardsScreen.new(player:WaitForChild("PlayerGui"), false)
	end
	local s = screen :: AwardsScreen.AwardsScreen
	s:show(
		AwardsPreview.summary(scenario, player.UserId, player.DisplayName),
		player.UserId,
		Workspace:GetServerTimeNow() + Config.Round.MatchEndSeconds - (if scenario == "late" then 3 else 0)
	)
end

return AwardsPreview
