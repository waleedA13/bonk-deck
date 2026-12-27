--!strict
-- The match summary (#25) on the real round loop: stand-ins, no Players, the loop stepped by hand. The counts have
-- their own spec (MatchStats); this covers what the loop feeds them and when the summary exists.
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local JestGlobals = require(ReplicatedStorage.DevPackages.JestGlobals)
local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local DataRuntime = require(ServerScriptService.Server.Data.DataRuntime)
local MatchActivity = require(ServerScriptService.Server.Data.MatchActivity)
local MatchStats = require(ServerScriptService.Server.Rounds.MatchStats)
local MapService = require(ServerScriptService.Server.Maps.MapService)
local MapVoteService = require(ServerScriptService.Server.Maps.MapVoteService)
local RoundService = require(ServerScriptService.Server.Rounds.RoundService)

local describe = JestGlobals.describe
local it = JestGlobals.it
local expect = JestGlobals.expect
local afterAll = JestGlobals.afterAll

local A, B, C, BOT_C = -971, -972, -973, -974
local models: { [number]: Model } = {}
local all: { Model } = {}

local function respawnFor(id: number): RoundService.Respawn
	return function(at: CFrame): Model?
		local model = Instance.new("Model")
		model.Name = `SummaryStandIn{id}`
		local root = Instance.new("Part")
		root.Name = "HumanoidRootPart"
		root.Anchored = true
		root.Size = Vector3.new(2, 2, 1)
		root.Parent = model
		Instance.new("Humanoid").Parent = model
		model.PrimaryPart = root
		model:PivotTo(at)
		model.Parent = workspace
		models[id] = model
		table.insert(all, model)
		return model
	end
end

local function knockOut(id: number)
	local humanoid = models[id]:FindFirstChildOfClass("Humanoid") :: Humanoid
	humanoid.Health = 0
	task.wait()
end

-- Steps to the end of the current phase.
local function nextPhase()
	RoundService.step(RoundService.snapshot().endsAt)
	task.wait()
end

local function lineOf(summary: Types.MatchSummaryPayload, id: number): Types.MatchStatLine
	for _, l in summary.players do
		if l.id == id then
			return l
		end
	end
	error(`no line for {id}`)
end

-- Two stand-in Players in the server; only the first was paid. Records every send.
local PAID: any, UNPAID: any = { UserId = 1 }, { UserId = 2 }
local REWARD: Types.MatchReward = {
	xp = 100,
	brainCells = 10,
	won = true,
	levelsGained = 0,
	level = 2,
	levelXp = 5,
	xpToNext = 200,
	brainCellsTotal = 30,
	packsGained = 0,
}
local endedAt = 0 -- when the first match ended
local sends: { { to: any, payload: Types.MatchSummaryPayload, phase: any, voteOpen: boolean } } = {}

-- Two empty maps, so the vote for the next map opens after the awards as it does in the game.
local maps = Instance.new("Folder")
for _, name in { "SummaryMapOne", "SummaryMapTwo" } do
	local map = Instance.new("Model")
	map.Name = name
	map.Parent = maps
end
local function nothing() end
DataRuntime.use(
	{
		awardMatch = function()
			return { [PAID] = REWARD }, true
		end,
	} :: any,
	{ matchStarted = nothing, roundFinished = nothing, matchFinished = nothing } :: any,
	MatchActivity.new()
)
local restoreSends = RoundService.useSummarySends({
	players = function()
		return { PAID, UNPAID }
	end,
	send = function(player, payload)
		table.insert(sends, {
			to = player,
			payload = payload,
			phase = workspace:GetAttribute("RoundPhase"), -- set with the RoundState
			voteOpen = MapVoteService.openPayload() ~= nil,
		})
	end,
})

local stopLeaving = RoundService.onLeaving(function(id: number)
	if id == C then
		RoundService.handOver(C, BOT_C, respawnFor(BOT_C), nil, "Beanlord")
	end
end)

afterAll(function()
	stopLeaving()
	restoreSends()
	MapVoteService.reset()
	MapService.useFolder(nil)
	maps:Destroy()
	DataRuntime.reset()
	for _, id in { A, B, C, BOT_C } do
		RoundService.removeParticipant(id)
	end
	if RoundService.snapshot().phase ~= "Intermission" then
		RoundService.step(RoundService.snapshot().endsAt)
	end
	for _, m in all do
		m:Destroy()
	end
end)

describe("RoundService.matchSummary", function()
	it("has no summary while a match runs", function()
		RoundService.addParticipant(A, respawnFor(A), nil, "Ana")
		RoundService.addParticipant(B, respawnFor(B), nil, "Ben")
		RoundService.addParticipant(C, respawnFor(C), nil, "Cleo")
		task.wait()
		RoundService.step(workspace:GetServerTimeNow())
		nextPhase()
		expect(RoundService.snapshot().phase).toBe("Round")
		expect(RoundService.matchSummary()).toBeNil()
	end)

	it("sums up everyone who played at MatchEnd: names, wins, knockouts, a leaver and the bot after them", function()
		MatchStats.shot(A)
		MatchStats.shot(C)
		RoundService.playerLeaving(C) -- mid-round: BOT_C takes the slot
		task.wait()
		MatchStats.shot(BOT_C)
		knockOut(BOT_C)
		knockOut(B)
		RoundService.step(workspace:GetServerTimeNow()) -- A stands alone: the round is A's
		expect(RoundService.snapshot().phase).toBe("Draft")
		expect(RoundService.matchSummary()).toBeNil()
		MatchStats.shot(A) -- between rounds: doesn't count

		-- the others go before round 2, so the match is cut short
		RoundService.removeParticipant(B)
		RoundService.removeParticipant(BOT_C)
		MapService.useFolder(maps)
		endedAt = RoundService.snapshot().endsAt
		nextPhase()
		expect(RoundService.snapshot().phase).toBe("MatchEnd")

		local summary = RoundService.matchSummary()
		assert(summary, "expected a summary at MatchEnd")
		expect(#summary.matchId > 0).toBe(true)
		expect(summary.rounds).toBe(1)
		expect(summary.winner).toBeNil() -- cut short: nobody won the match
		expect(summary.reward).toBeNil()
		expect(#summary.players).toBe(4)

		local ana, ben, cleo, bot = lineOf(summary, A), lineOf(summary, B), lineOf(summary, C), lineOf(summary, BOT_C)
		expect(ana.name).toBe("Ana")
		expect(ana.left).toBe(false)
		expect(ana.roundWins).toBe(1)
		expect(ana.shots).toBe(1)
		expect(ana.isBot).toBe(true) -- no Player behind a stand-in
		expect(ben.left).toBe(true)
		expect(ben.knockedOut).toBe(1)
		expect(cleo.left).toBe(true)
		expect(cleo.shots).toBe(1)
		expect(cleo.knockedOut).toBe(0)
		expect(bot.name).toBe("Beanlord")
		expect(bot.shots).toBe(1)
		expect(bot.knockedOut).toBe(1)
	end)

	it("sent it once to every player at MatchEnd, each with only their own reward", function()
		expect(#sends).toBe(2)
		expect(sends[1].to).toBe(PAID)
		expect(sends[1].payload.reward).toEqual(REWARD)
		expect(#sends[1].payload.players).toBe(4)
		expect(sends[2].to).toBe(UNPAID)
		expect(sends[2].payload.reward).toBeNil()
	end)

	it("says when the awards end: the map vote's start, not the end of MatchEnd", function()
		for _, sent in sends do
			expect(sent.payload.awardsEndAt).toBe(endedAt + Config.Round.AwardsSeconds)
		end
		expect(RoundService.snapshot().endsAt).toBe(endedAt + (Config.Round.AwardsSeconds + Config.MapVote.Seconds))
	end)

	it("sends it after the MatchEnd RoundState and before the map vote opens", function()
		for _, sent in sends do
			expect(sent.phase).toBe("MatchEnd")
			expect(sent.voteOpen).toBe(false)
		end
		expect(MapVoteService.openPayload()).toBeNil() -- the awards are up
	end)

	it("sends it with no reward and the same end to a player who joins during MatchEnd", function()
		table.clear(sends)
		RoundService.sendSummaryTo(PAID)
		RoundService.step(endedAt + Config.Round.AwardsSeconds)
		expect(MapVoteService.openPayload()).never.toBeNil()
		RoundService.sendSummaryTo(UNPAID) -- joins during the vote
		expect(#sends).toBe(2)
		for _, sent in sends do
			expect(sent.payload.reward).toBeNil()
			expect(sent.payload.rounds).toBe(1)
			expect(sent.payload.awardsEndAt).toBe(endedAt + Config.Round.AwardsSeconds)
		end
	end)

	it("opens the vote once: a later step leaves it alone", function()
		MapVoteService.reset()
		RoundService.step(endedAt + Config.Round.AwardsSeconds + 1)
		expect(MapVoteService.openPayload()).toBeNil()
		MapService.useFolder(nil)
	end)

	it("drops the summary when the next Intermission starts", function()
		nextPhase()
		expect(RoundService.snapshot().phase).toBe("Intermission")
		expect(RoundService.matchSummary()).toBeNil()
		table.clear(sends)
		RoundService.sendSummaryTo(PAID) -- a player who joins now gets none
		expect(#sends).toBe(0)
	end)

	it("starts the next match from zero, and counts a death in the same frame as leaving", function()
		RoundService.addParticipant(B, respawnFor(B), nil, "Ben")
		task.wait()
		RoundService.step(workspace:GetServerTimeNow())
		nextPhase()
		expect(RoundService.snapshot().phase).toBe("Round")
		local humanoid = models[B]:FindFirstChildOfClass("Humanoid") :: Humanoid
		humanoid.Health = 0
		RoundService.playerLeaving(B) -- before Died is handled, and nobody takes the slot
		endedAt = workspace:GetServerTimeNow()
		RoundService.step(endedAt)
		expect(RoundService.snapshot().phase).toBe("MatchEnd")

		local summary = RoundService.matchSummary()
		assert(summary, "expected a summary at MatchEnd")
		expect(#summary.players).toBe(2) -- nobody from the last match
		expect(lineOf(summary, A).shots).toBe(0)
		expect(lineOf(summary, A).roundWins).toBe(1)
		expect(lineOf(summary, B).left).toBe(true)
		expect(lineOf(summary, B).knockedOut).toBe(1)
		expect(#sends).toBe(2)
	end)

	it("ends MatchEnd with the awards when there are no two maps to vote on", function()
		local awardsEndAt = sends[1].payload.awardsEndAt
		expect(awardsEndAt).toBe(endedAt + Config.Round.AwardsSeconds)
		expect(RoundService.snapshot().endsAt).toBe(awardsEndAt)
		RoundService.step(endedAt + Config.Round.AwardsSeconds)
		expect(RoundService.snapshot().phase).toBe("Intermission")
		expect(MapVoteService.openPayload()).toBeNil()
	end)
end)
