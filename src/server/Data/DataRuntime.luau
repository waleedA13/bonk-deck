--!strict
-- Starts player data and analytics (#21) and is the one place other server systems call into them:
--   matchStarted(players)         the match loop (#13), when a match starts, with the humans in it
--   roundFinished(players)        the match loop, when a round ends, with the humans who were in it
--   matchFinished(result)         the match loop, when a match ends (DataService.MatchResult: a fresh matchId, the
--                                 finishers, the winner as a Player or nil): grants rewards once per matchId and
--                                 returns each player's grant with their new totals (#25)
--   shotAccepted(player)          combat (#4), for each shot the server accepted
--   damageDealt(player, amount)   combat (#4), for damage the server applied from the player's attack
--   whenLoaded(player, callback)  the warm-up (#24): callback(true) once the profile is loaded, callback(false) if it
--                                 never loads (then skip the warm-up)
--   markWarmupSeen(player)        the warm-up (#24); get(player) returns a copy of the saved data (seenWarmup, ...)
-- Every hook is server to server: nothing here reads a client's claim. Shots and damage only count toward rewards
-- through these hooks (MatchActivity). Before `start` (or in specs that don't call `use`) the hooks do nothing and
-- grant nothing.
-- ProfileStore lives in ServerStorage.ServerPackages, not ServerScriptService: Scripts never run in ServerStorage, so
-- no server package can start code on its own. (ProfileStore's package also holds a test Script that writes to
-- DataStores; its project file leaves it out of the build today, and ServerStorage keeps it harmless if that changes.)
-- Spec: tests/unit/server/Data/DataRuntime.spec.luau

local AnalyticsService = game:GetService("AnalyticsService")
local Players = game:GetService("Players")
local ServerStorage = game:GetService("ServerStorage")

local Analytics = require(script.Parent.Analytics)
local DataService = require(script.Parent.DataService)
local MatchActivity = require(script.Parent.MatchActivity)
local ProfileSchema = require(script.Parent.ProfileSchema)
local RewardConfig = require(script.Parent.RewardConfig)

-- The DataStore holding every player's profile. Never rename it after launch: a new name starts everyone at zero.
local STORE_NAME = "PlayerData"

local DataRuntime = {}

type Wired = {
	service: DataService.DataService,
	analytics: Analytics.Analytics,
	activity: MatchActivity.MatchActivity,
}

local current: Wired? = nil

-- Wires an already built service, analytics and activity counter (specs). `start` uses it with the real ones.
function DataRuntime.use(
	service: DataService.DataService,
	analytics: Analytics.Analytics,
	activity: MatchActivity.MatchActivity
)
	current = { service = service, analytics = analytics, activity = activity }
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
	local packages = ServerStorage:FindFirstChild("ServerPackages")
	local module = packages and packages:FindFirstChild("ProfileStore")
	if not (module and module:IsA("ModuleScript")) then
		error("[DataRuntime] ServerStorage.ServerPackages.ProfileStore is missing: run `wally install` and rebuild")
	end
	local ProfileStore = require(module) :: any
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

	local activity = MatchActivity.new()

	local service = DataService.new({
		store = store,
		rules = RewardConfig,
		kick = function(player: Player, message: string)
			player:Kick(message)
		end,
		isInGame = isInGame,
		activityOf = function(player: Player)
			return activity:get(player)
		end,
		onLoaded = function(player: Player, isNew: boolean)
			analytics:playerAdded(player, isNew)
		end,
		onBrainCellsEarned = function(player: Player, amount: number, balance: number)
			analytics:brainCellsEarned(player, amount, balance)
		end,
	})
	DataRuntime.use(service, analytics, activity)

	local function added(player: Player)
		service:playerAdded(player)
	end
	Players.PlayerAdded:Connect(added)
	Players.PlayerRemoving:Connect(function(player: Player)
		analytics:playerRemoving(player)
		activity:playerRemoving(player)
		service:playerRemoving(player)
	end)
	for _, player in Players:GetPlayers() do
		task.spawn(added, player)
	end
end

function DataRuntime.matchStarted(players: { Player })
	if current then
		current.activity:matchStarted(players)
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
		current.activity:shotAccepted(player)
		current.analytics:shotAccepted(player)
	end
end

-- Damage the server applied from `player`'s attack. Only positive finite amounts count.
function DataRuntime.damageDealt(player: Player, amount: number)
	if current then
		current.activity:damageDealt(player, amount)
	end
end

-- Grants the match rewards once per matchId (nothing unless 2 or more humans who took part finished) and logs the
-- match for analytics. Returns what each player was granted, with their new totals, for the awards screen (#25). A
-- repeated matchId grants nothing and isn't logged again.
function DataRuntime.matchFinished(result: DataService.MatchResult): { [Player]: DataService.Grant }
	if not current then
		return {}
	end
	local granted, accepted = current.service:awardMatch(result)
	if accepted then
		current.activity:clear(result.finishers)
		current.analytics:matchFinished(result.finishers)
	end
	return granted
end

-- Calls `callback(true)` once the player's profile is loaded, or `callback(false)` if it never loads (load failed,
-- refused, the player left, or data isn't started). For the warm-up (#24): on false, skip the warm-up.
function DataRuntime.whenLoaded(player: Player, callback: (loaded: boolean) -> ())
	if current then
		current.service:whenLoaded(player, callback)
	else
		task.spawn(callback, false)
	end
end

function DataRuntime.markWarmupSeen(player: Player): boolean
	return if current then current.service:markWarmupSeen(player) else false
end

function DataRuntime.get(player: Player): ProfileSchema.PlayerData?
	return if current then current.service:get(player) else nil
end

return DataRuntime
