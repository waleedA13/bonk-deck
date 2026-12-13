--!strict
-- Starts player data and analytics (#21) and is the one place other server systems call into them:
--   matchStarted(players)       the match loop (#13), when a match starts, with the humans in it
--   roundFinished(players)      the match loop, when a round ends, with the humans who were in it
--   matchFinished(result)       the match loop, when a match ends: grants rewards, returns what each player got (#25)
--   shotAccepted(player)        combat (#4), for each shot the server accepted
--   markWarmupSeen(player)      the warm-up (#24); get(player) returns a copy of the saved data (seenWarmup, ...)
-- Every hook is server to server: nothing here reads a client's claim. Before `start` (or in specs that don't call
-- `use`) the hooks do nothing and grant nothing.
-- ProfileStore lives in ServerStorage.ServerPackages, not ServerScriptService: Scripts never run in ServerStorage, so
-- no server package can start code on its own. (ProfileStore's package also holds a test Script that writes to
-- DataStores; its project file leaves it out of the build today, and ServerStorage keeps it harmless if that changes.)
-- Spec: tests/unit/server/Data/DataRuntime.spec.luau

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Analytics = require(script.Parent.Analytics)
local DataService = require(script.Parent.DataService)
local ProfileSchema = require(script.Parent.ProfileSchema)
local RewardConfig = require(script.Parent.RewardConfig)
local Rewards = require(script.Parent.Rewards)

-- The DataStore holding every player's profile. Never rename it after launch: a new name starts everyone at zero.
local STORE_NAME = "PlayerData"

local DataRuntime = {}

local current: { service: DataService.DataService, analytics: Analytics.Analytics }? = nil

-- Wires an already built service and analytics (specs). `start` uses it with the real ones.
function DataRuntime.use(service: DataService.DataService, analytics: Analytics.Analytics)
	current = { service = service, analytics = analytics }
end

-- Forgets the wired service (specs).
function DataRuntime.reset()
	current = nil
end

local function isInGame(player: Player): boolean
	return player.Parent == Players
end

-- Starts ProfileStore sessions for every player and the analytics. Call once from the server entry point.
function DataRuntime.start()
	if current then
		return
	end
	local ProfileStore = require(ServerStorage:WaitForChild("ServerPackages"):WaitForChild("ProfileStore")) :: any
	local store = ProfileStore.New(STORE_NAME, ProfileSchema.template())

	local analytics = Analytics.new({
		logStep = function(player: Player, step: number, name: string)
			AnalyticsService:LogOnboardingFunnelStepEvent(player, step, name)
		end,
		logCustom = function(player: Player, eventName: string, value: number)
			AnalyticsService:LogCustomEvent(player, eventName, value)
		end,
		logEconomy = function(player: Player, amount: number, balance: number)
			AnalyticsService:LogEconomyEvent(
				player,
				Enum.AnalyticsEconomyFlowType.Source,
				"BrainCells",
				amount,
				balance,
				Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
				"MatchReward"
			)
		end,
		isInGame = isInGame,
	})

	local service = DataService.new({
		store = store,
		rules = RewardConfig,
		kick = function(player: Player, message: string)
			player:Kick(message)
		end,
		isInGame = isInGame,
		onLoaded = function(player: Player, isNew: boolean)
			analytics:playerAdded(player, isNew)
		end,
		onBrainCellsEarned = function(player: Player, amount: number, balance: number)
			analytics:brainCellsEarned(player, amount, balance)
		end,
	})
	DataRuntime.use(service, analytics)

	local function added(player: Player)
		service:playerAdded(player)
	end
	Players.PlayerAdded:Connect(added)
	Players.PlayerRemoving:Connect(function(player: Player)
		analytics:playerRemoving(player)
		service:playerRemoving(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(added, player)
	end
end

function DataRuntime.matchStarted(players: { Player })
	if current then
		current.analytics:matchStarted(players)
	end
end

function DataRuntime.roundFinished(players: { Player })
	if current then
		current.analytics:roundFinished(players)
	end
end

function DataRuntime.shotAccepted(player: Player)
	if current then
		current.analytics:shotAccepted(player)
	end
end

-- Grants the match rewards (nothing unless 2 or more humans finished) and logs the match for analytics. Returns
-- what each player was granted, for the awards screen (#25).
function DataRuntime.matchFinished(result: DataService.MatchResult): { [Player]: Rewards.Reward }
	if not current then
		return {}
	end
	local granted = current.service:awardMatch(result)
	current.analytics:matchFinished(result.finishers)
	return granted
end

function DataRuntime.markWarmupSeen(player: Player): boolean
	return if current then current.service:markWarmupSeen(player) else false
end

function DataRuntime.get(player: Player): ProfileSchema.PlayerData?
	return if current then current.service:get(player) else nil
end

return DataRuntime
