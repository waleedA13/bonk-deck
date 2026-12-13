--!strict
-- The one server-owned player data service (#21). Every read and write of player data goes through here, on top of
-- ProfileStore's session lock (one server owns a profile at a time; the store is injected, so specs use a fake).
--
-- Load outcomes, kept apart:
--   loaded   the session started and ProfileSchema.prepare accepted the data: the player plays and progress saves.
--   failed   the session didn't start (StartSessionAsync returned nil or threw): kick, keep nothing. No profile
--            means no save path, so defaults can never be written over real data.
--   refused  the session started but the data is from a newer version of the game or invalid: end the session
--            without touching the data (ProfileStore writes back exactly what it loaded) and kick.
-- Sessions end on leave (EndSession saves and releases the lock) and, on shutdown, through ProfileStore's own
-- BindToClose, which saves every active profile in parallel. If another server takes the session, the player is
-- kicked here so two servers never both change their progress.
-- Grants (awardMatch) only change a profile whose session is still active, and save it right away.
-- No purchases here: the shop and receipts are week 2 (HANDOFF §7).
-- Profiles are keyed `Player_<UserId>` with the UserId linked, so erasure requests can find them.
-- Spec: tests/unit/server/Data/DataService.spec.luau

local ProfileSchema = require(script.Parent.ProfileSchema)
local Rewards = require(script.Parent.Rewards)

-- The parts of a ProfileStore profile this service uses.
export type Profile = {
	Data: any,
	SessionLoadCount: number, -- 1 on the profile's first session
	IsActive: (self: any) -> boolean,
	EndSession: (self: any) -> (),
	AddUserId: (self: any, userId: number) -> (),
	Save: (self: any) -> (),
	OnSessionEnd: { Connect: (self: any, listener: () -> ()) -> any },
}

-- The part of a ProfileStore this service uses.
export type Store = {
	StartSessionAsync: (self: any, key: string, params: { Cancel: () -> boolean }) -> Profile?,
}

export type Deps = {
	store: Store,
	rules: Rewards.Rules,
	kick: (player: Player, message: string) -> (),
	isInGame: (player: Player) -> boolean,
	onLoaded: ((player: Player, isNew: boolean) -> ())?, -- after a profile loads; `isNew`: its first session
	onBrainCellsEarned: ((player: Player, amount: number, balance: number) -> ())?,
}

-- What the match loop (#13) reports when a match ends. `finishers`: the humans still in the match at the end (bots
-- are never Players, so they can't be in it). `winnerId`: the match winner's CombatantId, a bot's id or nil.
export type MatchResult = {
	finishers: { Player },
	winnerId: number?,
}

-- Player-facing kick messages. Keep them plain: nothing a player sees mentions tools (HANDOFF rule 10).
local KICK_LOAD_FAILED = "Your progress couldn't be loaded. Please rejoin."
local KICK_REFUSED = "Your progress couldn't be loaded on this server. Please rejoin in a moment."
local KICK_SESSION_TAKEN = "Your progress was opened on another server. Please rejoin."

local DataService = {}
DataService.__index = DataService

export type DataService = typeof(setmetatable(
	{} :: {
		_deps: Deps,
		_profiles: { [Player]: Profile },
		_loading: { [Player]: boolean },
	},
	DataService
))

function DataService.new(deps: Deps): DataService
	return setmetatable({ _deps = deps, _profiles = {}, _loading = {} }, DataService)
end

function DataService.keyFor(userId: number): string
	return `Player_{userId}`
end

local function deepCopy<T>(value: T): T
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for k, v in value :: any do
		copy[k] = deepCopy(v)
	end
	return copy :: any
end

local function warnLoad(player: Player, message: string)
	warn(`[DataService] {player.UserId}: {message}`)
end

-- Players.PlayerAdded. Yields while the session starts. A player already loading or loaded is ignored.
function DataService.playerAdded(self: DataService, player: Player)
	if self._loading[player] or self._profiles[player] then
		return
	end
	self._loading[player] = true
	local deps = self._deps

	local ok, result = pcall(function()
		return deps.store:StartSessionAsync(DataService.keyFor(player.UserId), {
			Cancel = function()
				return not deps.isInGame(player)
			end,
		})
	end)
	self._loading[player] = nil

	local profile: Profile? = if ok then result else nil
	if not profile then
		if not ok then
			warnLoad(player, `starting the session failed: {result}`)
		end
		if deps.isInGame(player) then
			deps.kick(player, KICK_LOAD_FAILED)
		end
		return
	end

	if not deps.isInGame(player) then
		profile:EndSession() -- left while loading
		return
	end

	local prepared, dataOrReason = ProfileSchema.prepare(profile.Data)
	if not prepared then
		warnLoad(player, `profile refused: {dataOrReason}`)
		profile:EndSession() -- Data is untouched: prepare never changes it
		deps.kick(player, KICK_REFUSED)
		return
	end

	profile.Data = dataOrReason
	profile:AddUserId(player.UserId)
	profile.OnSessionEnd:Connect(function()
		if self._profiles[player] ~= profile then
			return -- ended by playerRemoving, which already dropped it
		end
		self._profiles[player] = nil
		if deps.isInGame(player) then
			deps.kick(player, KICK_SESSION_TAKEN)
		end
	end)
	self._profiles[player] = profile

	if deps.onLoaded then
		deps.onLoaded(player, profile.SessionLoadCount == 1)
	end
end

-- Players.PlayerRemoving: ends the session, which saves and releases the lock.
function DataService.playerRemoving(self: DataService, player: Player)
	local profile = self._profiles[player]
	if profile then
		self._profiles[player] = nil
		profile:EndSession()
	end
end

function DataService.isLoaded(self: DataService, player: Player): boolean
	return self._profiles[player] ~= nil
end

-- A copy of the player's data, or nil if it isn't loaded. Changes to the copy are not saved.
function DataService.get(self: DataService, player: Player): ProfileSchema.PlayerData?
	local profile = self._profiles[player]
	return if profile then deepCopy(profile.Data :: ProfileSchema.PlayerData) else nil
end

-- The profile, only while its session is active (changes to it are then guaranteed to save).
local function activeProfile(self: DataService, player: Player): Profile?
	local profile = self._profiles[player]
	if profile and profile:IsActive() then
		return profile
	end
	return nil
end

-- Grants the match rewards (RewardConfig): nothing unless enough humans finished; then the winner's reward to the
-- winner and the loser's share to everyone else. Returns what each player was actually granted: a finisher with no
-- active profile counts toward the minimum but gets nothing. Each granted profile is saved right away.
function DataService.awardMatch(self: DataService, result: MatchResult): { [Player]: Rewards.Reward }
	local deps = self._deps
	local ids: { number } = {}
	local byId: { [number]: Player } = {}
	for _, player in result.finishers do
		if deps.isInGame(player) then
			table.insert(ids, player.UserId)
			byId[player.UserId] = player
		end
	end

	local granted: { [Player]: Rewards.Reward } = {}
	for id, reward in Rewards.forMatch(ids, result.winnerId, deps.rules) do
		local player = byId[id]
		local profile = activeProfile(self, player)
		if not profile then
			continue
		end
		local data = profile.Data :: ProfileSchema.PlayerData
		data.level, data.xp = Rewards.addXp(data.level, data.xp, reward.xp, deps.rules)
		data.brainCells += reward.brainCells
		granted[player] = reward
		task.spawn(function()
			profile:Save()
		end)
		if deps.onBrainCellsEarned then
			deps.onBrainCellsEarned(player, reward.brainCells, data.brainCells)
		end
	end
	return granted
end

-- Saves that the player has seen the first-match warm-up (#24). False if their profile isn't loaded.
function DataService.markWarmupSeen(self: DataService, player: Player): boolean
	local profile = activeProfile(self, player)
	if not profile then
		return false
	end
	profile.Data.seenWarmup = true
	return true
end

-- How many players have a loaded profile, for specs to catch leaks.
function DataService.loadedCount(self: DataService): number
	local n = 0
	for _ in self._profiles do
		n += 1
	end
	return n
end

return DataService
