--!strict
-- Starts player data and analytics (#21) and is the one place other server systems call into them:
--   playPressed(player)           MatchEntryService (#331), when it accepts a player's PLAY
--   matchStarted(players)         the match loop (#13), when a match starts, with the humans in it
--   roundFinished(players)        the match loop, when a round ends, with the humans who were in it
--   matchFinished(result)         the match loop, when a match ends (DataService.MatchResult: a fresh matchId, the
--                                 finishers, the winner as a Player or nil): grants rewards once per matchId and
--                                 returns each player's grant with their new totals (#25)
--   shotAccepted(player)          combat (#4), for each shot the server accepted
--   damageDealt(player, amount)   combat (#4), for damage the server applied from the player's attack
--   knockout(player)              combat (#331), for each knockout the player landed on somebody else
--   cardPicked(player)            the draft and the hands (#331), for each card the player picked themselves or played
--   streakKnockout(player)        combat (#314), for each gun knockout that is at least the player's 2nd in a row
--   matchesStarted()              how many matches started on this server: combat starts streaks over when it changes
--   whenLoaded(player, callback)  the warm-up (#24): callback(true) once the profile is loaded, callback(false) if it
--                                 never loads (then skip the warm-up)
--   markWarmupSeen(player)        the warm-up (#24); get(player) returns a copy of the saved data (seenWarmup, ...)
--   setPractice()                 the Practice Range's server (#24), once: shots there are practice and count for nothing
--   inFirstMatch(player)          the bots (#332): whether no match has paid the player yet
--   deckFor(player)               the hands (#105), at match start: the deck to deal from (the saved deck if the rules
--                                 still accept it, else an Auto Build deck), or nil if the save isn't loaded
--   cardLevels(player)            card builds (#107): the player's level for each owned card, or nil if not loaded
--   equippedSkin(player)          skins (#182): the saved pick ("" for none), or nil if not loaded
--   setEquippedSkin(player, id)   skins (#182): saves an ownership-checked pick; false if the save isn't loaded
--   equippedShopItems(player)     the shop (#450): the saved picks, [slot] = item id, or nil if not loaded
--   setEquippedShopItem(player, slot, id)  the shop (#450): saves an ownership-checked pick, nil for an empty slot;
--                                 false if the save isn't loaded
-- `start` also answers the SaveDeck remote (#104): DeckSaveResult to the sender for every request under the rate
-- limit, and DeckState (owned cards and saved decks) when a save loads and after each accepted save. It also answers
-- OpenPack (#107): PackResult for every request under the rate limit, then DeckState after an opened pack (and a
-- PackOpened analytics event, FirstPackOpened too for a new player's first); and sends
-- PackState (unopened packs) when a save loads and when a match grants packs.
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

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Analytics = require(script.Parent.Analytics)
local DataService = require(script.Parent.DataService)
local DeckRequests = require(script.Parent.DeckRequests)
local MatchActivity = require(script.Parent.MatchActivity)
local PackRequests = require(script.Parent.Parent.Packs.PackRequests)
local ProfileSchema = require(script.Parent.ProfileSchema)
local RangeTravel = require(script.Parent.Parent.Range.RangeTravel)
local RewardConfig = require(script.Parent.RewardConfig)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)

-- The DataStore holding every player's profile. Never rename it after launch: a new name starts everyone at zero.
local STORE_NAME = "PlayerData"

local DataRuntime = {}

type Wired = {
	service: DataService.DataService,
	analytics: Analytics.Analytics,
	activity: MatchActivity.MatchActivity,
	requests: DeckRequests.DeckRequests,
	packRequests: PackRequests.PackRequests,
}

local current: Wired? = nil
local onPacksGranted: ((player: Player) -> ())? = nil -- `start` sends PackState; specs leave it nil
local practice = false -- this server is the Practice Range (setPractice)

-- Wires an already built service, analytics and activity counter (specs). `start` uses it with the real ones.
function DataRuntime.use(
	service: DataService.DataService,
	analytics: Analytics.Analytics,
	activity: MatchActivity.MatchActivity
)
	current = {
		service = service,
		analytics = analytics,
		activity = activity,
		requests = DeckRequests.new(),
		packRequests = PackRequests.new(),
	}
end

-- Forgets the wired service (specs).
function DataRuntime.reset()
	current = nil
	practice = false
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
		logEconomy = function(player: Player, amount: number, balance: number, source: Analytics.BrainCellSource)
			AnalyticsService:LogEconomyEvent(
				player,
				Enum.AnalyticsEconomyFlowType.Source,
				"BrainCells",
				amount,
				balance,
				Enum.AnalyticsEconomyTransactionType.Gameplay.Name,
				source -- the item SKU (Analytics.BrainCellSource)
			)
		end,
		isInGame = isInGame,
	})

	local activity = MatchActivity.new()

	-- The deck builder's data (#110): owned cards and saved decks, to that player only.
	local function sendDeckState(player: Player)
		local state = current and current.service:deckState(player)
		if state then
			Remotes.DeckState:FireClient(player, state)
		end
	end

	-- Unopened packs (#107), to that player only.
	local function sendPackState(player: Player)
		local packs = current and current.service:packCount(player)
		if packs then
			Remotes.PackState:FireClient(player, { packs = packs })
		end
	end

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
		onLoaded = function(player: Player, isNew: boolean, visit: Analytics.Visit?)
			analytics:playerAdded(player, isNew, visit)
			sendDeckState(player)
			sendPackState(player)
			DataRuntime.publishWarmup(player) -- #24: the Practice Range card's NEW tag
		end,
		visitToCarry = function(player: Player): Analytics.Visit?
			return if RangeTravel.busy(player) then analytics:carryVisit(player) else nil
		end,
		onBrainCellsEarned = function(
			player: Player,
			amount: number,
			balance: number,
			source: Analytics.BrainCellSource
		)
			analytics:brainCellsEarned(player, amount, balance, source)
		end,
	})
	DataRuntime.use(service, analytics, activity)

	local function added(player: Player)
		service:playerAdded(player)
	end
	Players.PlayerAdded:Connect(added)
	Players.PlayerRemoving:Connect(DataRuntime.playerRemoving)
	Remotes.SaveDeck.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if not isInGame(player) then
			return
		end
		local reply = DataRuntime.saveDeckRequest(player, payload, os.clock())
		if reply then
			Remotes.DeckSaveResult:FireClient(player, reply)
			if reply.ok then
				sendDeckState(player)
			end
		end
	end)
	Remotes.OpenPack.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if not isInGame(player) then
			return
		end
		local reply = DataRuntime.openPackRequest(player, payload, os.clock())
		if reply then
			Remotes.PackResult:FireClient(player, reply)
			if reply.ok then
				sendDeckState(player)
			end
		end
	end)
	onPacksGranted = sendPackState
	for _, player in Players:GetPlayers() do
		task.spawn(added, player)
	end
end

-- Players.PlayerRemoving. The save goes first: its last save asks analytics for the visit of a player on a range trip
-- (visitToCarry), and analytics forgets the player right after.
function DataRuntime.playerRemoving(player: Player)
	if current then
		current.service:playerRemoving(player)
		current.analytics:playerRemoving(player)
		current.activity:playerRemoving(player)
		current.requests:forget(player)
		current.packRequests:forget(player)
	end
end

-- This server is the Practice Range (RangeService.start, #24): a shot there is neither a new player's First shot nor a
-- part in a match.
function DataRuntime.setPractice()
	practice = true
end

function DataRuntime.playPressed(player: Player)
	if current then
		current.analytics:playPressed(player)
	end
end

local matchesStarted = 0

function DataRuntime.matchesStarted(): number
	return matchesStarted
end

function DataRuntime.matchStarted(players: { Player })
	matchesStarted += 1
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
	if current and not practice then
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

function DataRuntime.knockout(player: Player)
	if current then
		current.analytics:knockout(player)
	end
end

function DataRuntime.cardPicked(player: Player)
	if current then
		current.analytics:cardPicked(player)
	end
end

-- A gun knockout that is at least `player`'s 2nd in a row (#314): the match reward pays a small bonus for it.
function DataRuntime.streakKnockout(player: Player)
	if current then
		current.activity:streakKnockout(player)
	end
end

-- Grants the match rewards once per matchId (nothing unless 2 or more humans who took part finished, except an
-- account's first paid match, #330) and logs the match for analytics. Returns what each player was granted, with their
-- new totals, for the awards screen (#25). A repeated matchId grants nothing and isn't logged again.
function DataRuntime.matchFinished(result: DataService.MatchResult): { [Player]: DataService.Grant }
	if not current then
		return {}
	end
	local granted, accepted = current.service:awardMatch(result)
	if accepted then
		current.activity:clear(result.finishers)
		current.analytics:matchFinished(result.finishers)
	end
	if onPacksGranted then
		for player, grant in granted do
			if grant.packsGained > 0 then
				onPacksGranted(player)
			end
		end
	end
	-- #24: finishing a match counts as having warmed up, paid or not.
	for _, player in result.finishers do
		DataRuntime.markWarmupSeen(player)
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

-- SeenWarmup (#24) ------------------------------------------------------------------------------------------------
-- The Player attribute `SeenWarmup` mirrors the saved `seenWarmup`: the main menu's Practice Range card wears NEW
-- while it isn't true. It is set when the save loads (unset until then, and for good if it never loads) and
-- turns true when the flag is written to the loaded profile (durable at the next autosave or the session end): on the
-- first Practice Range visit (RangeService) or the first finished match (matchFinished). It grants nothing.
local WARMUP_ATTRIBUTE = "SeenWarmup"

-- Sets the `SeenWarmup` attribute from the player's save; does nothing while the save isn't loaded.
function DataRuntime.publishWarmup(player: Player)
	local data = if current then current.service:get(player) else nil
	if data then
		player:SetAttribute(WARMUP_ATTRIBUTE, data.seenWarmup)
	end
end

-- Writes that the player has warmed up to their loaded profile (saved at the next autosave or the session end) and
-- shows it (`SeenWarmup` true). False, writing nothing, if their save isn't loaded.
function DataRuntime.markWarmupSeen(player: Player): boolean
	local saved = if current then current.service:markWarmupSeen(player) else false
	if saved then
		player:SetAttribute(WARMUP_ATTRIBUTE, true)
	end
	return saved
end

-- The deck `player` plays this match with (#105 calls it at match start), or nil if their save isn't loaded.
function DataRuntime.deckFor(player: Player): { string }?
	return if current then current.service:deckFor(player) else nil
end

-- One SaveDeck request (#104): rate limit, strict parse, then DataService.saveDeck. Returns the answer to send the
-- player, or nil when the request is over the rate limit (send nothing). `now` is in seconds (os.clock).
function DataRuntime.saveDeckRequest(player: Player, payload: unknown, now: number): Types.DeckSaveResultPayload?
	local wired = current
	if not wired then
		return { ok = false, reason = "NotLoaded" }
	end
	return wired.requests:handle(player, payload, now, function(p: Player, slot: number, cards: { string })
		return wired.service:saveDeck(p, slot, cards)
	end)
end

-- The player's level for each owned card (#107), for card builds; nil if their save isn't loaded. A new table.
function DataRuntime.cardLevels(player: Player): { [string]: number }?
	return if current then current.service:cardLevels(player) else nil
end

-- One OpenPack request (#107): rate limit, the payload must be empty, then DataService.openPack. Returns the answer
-- to send the player, or nil when the request is over the rate limit (send nothing). `now` is in seconds (os.clock).
function DataRuntime.openPackRequest(player: Player, payload: unknown, now: number): Types.PackResultPayload?
	local wired = current
	if not wired then
		return { ok = false, reason = "NotLoaded" }
	end
	return wired.packRequests:handle(player, payload, now, function(p: Player)
		local ok: boolean, reason: Types.PackRefusal?, cards: { Types.PackCard }?, packs: number? =
			wired.service:openPack(p)
		if ok then
			wired.analytics:packOpened(p)
		end
		return ok, reason, cards, packs
	end)
end

-- The player's saved skin pick (#182): a skin id or "" (no pick yet); nil if their save isn't loaded.
function DataRuntime.equippedSkin(player: Player): string?
	return if current then current.service:equippedSkin(player) else nil
end

-- Saves the player's skin pick (#182; SkinService checks ownership first). False, writing nothing, when their save
-- isn't loaded.
function DataRuntime.setEquippedSkin(player: Player, id: string): boolean
	return if current then current.service:setEquippedSkin(player, id) else false
end

-- The player's saved shop picks (#450), [slot] = item id; nil if their save isn't loaded.
function DataRuntime.equippedShopItems(player: Player): { [string]: string }?
	return if current then current.service:equippedShopItems(player) else nil
end

-- Saves the shop item in one slot (#450; ShopService checks ownership first), nil for none. False, writing nothing, when
-- their save isn't loaded.
function DataRuntime.setEquippedShopItem(player: Player, slot: string, id: string?): boolean
	return if current then current.service:setEquippedShopItem(player, slot, id) else false
end

-- Whether no match has paid the player yet (DataService.inFirstMatch). The bots ask it many times a second, so unlike
-- `get` it copies nothing.
function DataRuntime.inFirstMatch(player: Player): boolean
	return if current then current.service:inFirstMatch(player) else false
end

function DataRuntime.get(player: Player): ProfileSchema.PlayerData?
	return if current then current.service:get(player) else nil
end

return DataRuntime
