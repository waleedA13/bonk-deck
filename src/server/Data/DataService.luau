--!strict
-- The one server-owned player data service (#21). Every read and write of player data goes through here, on top of
-- ProfileStore's session lock (one server owns a profile at a time; the store is injected, so specs use a fake).
--
-- Load outcomes, kept apart:
--   loaded   the session started and ProfileSchema.prepare accepted the data: the player plays and progress saves.
--   failed   the session didn't start within LOAD_TIMEOUT_SECONDS (StartSessionAsync returned nil or threw, or a
--            DataStore outage kept it retrying): kick, keep nothing. No profile means no save path, so defaults can
--            never be written over real data.
--   refused  the session started but the data is from a newer version of the game or invalid: end the session
--            without touching the data (ProfileStore writes back exactly what it loaded) and kick.
-- Sessions end on leave (EndSession saves and releases the lock). On shutdown, ProfileStore's own BindToClose waits
-- for those saves and saves every profile that is still active, in parallel. If another server
-- takes the session, the player is kicked here so two servers never both change their progress.
-- A Practice Range trip (#24) is one visit over two servers that share only the save: a session's last save takes in what
-- the visit counted so far (visitToCarry), and the next load takes it out again and hands it to onLoaded.
-- Decks (#104): saveDeck checks a deck with DeckRules before it replaces the saved one; deckFor gives the deck a match
-- plays with, checked again, because the rules or the catalog may have changed since it was saved.
-- Grants (awardMatch) are paid once per match id, only to a profile whose session is still active, and saved right
-- away; each level gained also grants Config.Packs.PacksPerLevel unopened packs (#107). An account's first paid match
-- pays against bots too and adds a pack, once: the grant sets firstMatchPaid in the same save (#330). openPack rolls
-- one pack on the server (PackRoller, with this service's Random), adds or levels its cards and saves, at most once
-- every Config.Packs.SaveEverySeconds per player, with the leave and shutdown saves as the backstop. No purchases
-- here: the shop (#450) sells looks as passes, and Roblox holds who owns them. No Robux product, pass or boost touches
-- packs, cards or XP.
-- Profiles are keyed `Player_<UserId>` with the UserId linked, so erasure requests can find them.
-- Spec: tests/unit/server/Data/DataService.spec.luau

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Analytics = require(script.Parent.Analytics)
local AutoBuild = require(ReplicatedStorage.Shared.Decks.AutoBuild)
local CardLevels = require(ReplicatedStorage.Shared.Cards.CardLevels)
local Config = require(ReplicatedStorage.Shared.Config)
local DeckRules = require(ReplicatedStorage.Shared.Decks.DeckRules)
local MatchActivity = require(script.Parent.MatchActivity)
local PackRoller = require(script.Parent.Parent.Packs.PackRoller)
local ProfileSchema = require(script.Parent.ProfileSchema)
local Rewards = require(script.Parent.Rewards)
local Types = require(ReplicatedStorage.Shared.Types)

-- The parts of a ProfileStore profile this service uses.
export type Profile = {
	Data: any,
	SessionLoadCount: number, -- 1 on the profile's first session
	IsActive: (self: any) -> boolean,
	EndSession: (self: any) -> (),
	AddUserId: (self: any, userId: number) -> (),
	Save: (self: any) -> (),
	OnSessionEnd: { Connect: (self: any, listener: () -> ()) -> any },
	-- Fires right before the last save, with "Manual" (EndSession), "External" or "Shutdown".
	OnLastSave: { Connect: (self: any, listener: (reason: string) -> ()) -> any },
}

-- The part of a ProfileStore this service uses.
export type Store = {
	StartSessionAsync: (self: any, key: string, params: { Cancel: () -> boolean }) -> Profile?,
}

-- What the server counted for a player in the current match (MatchActivity).
export type Activity = MatchActivity.Counts

export type Deps = {
	store: Store,
	rules: Rewards.Rules,
	kick: (player: Player, message: string) -> (),
	isInGame: (player: Player) -> boolean,
	activityOf: (player: Player) -> Activity, -- this match's counts, from server state
	clock: (() -> number)?, -- seconds, for the load deadline; defaults to os.clock
	rng: Random?, -- the server's Random for pack rolls (#107); defaults to a new unseeded one
	-- After a profile loads. `isNew`: its first session. `visit`: the visit it goes on with after a range trip (#24).
	onLoaded: ((player: Player, isNew: boolean, visit: Analytics.Visit?) -> ())?,
	-- Asked right before a session's last save, whoever ends it: the visit to hand to the next server, or nil when the
	-- player isn't on a range trip (#24).
	visitToCarry: ((player: Player) -> Analytics.Visit?)?,
	now: (() -> number)?, -- seconds since 1970, the same on every server; defaults to os.time
	onBrainCellsEarned: ((player: Player, amount: number, balance: number, source: Analytics.BrainCellSource) -> ())?,
	delay: ((seconds: number, callback: () -> ()) -> ())?, -- runs a held pack save later; defaults to task.delay
}

-- What the match loop (#13) reports when a match ends.
--   matchId    made once per match by the match loop (for example HttpService:GenerateGUID(false)), 1 to 100
--              characters. A match id is paid once: calling again with the same id grants nothing.
--   finishers  the humans still in the match at the end. Bots are never Players, so they can't be in it.
--   winner     the human who won the match, or nil when a bot or nobody won. A Player, not an id, so a bot's id can
--              never be mistaken for a human's UserId.
export type MatchResult = {
	matchId: string,
	finishers: { Player },
	winner: Player?,
}

-- What one player got from one match, with their totals after it (for the awards screen, #25).
export type Grant = Types.MatchReward

local DataService = {}
DataService.__index = DataService

-- A load that hasn't started a session after this long is given up and the player kicked. ProfileStore retries
-- forever while a Cancel function is passed, so without this an outage leaves a player who never saves. Longer than
-- ProfileStore's 40 s session steal, so a session moving between servers still loads.
DataService.LOAD_TIMEOUT_SECONDS = 90

-- How long a visit may be on its way between two servers (#24): a slow phone's teleport and LOAD_TIMEOUT_SECONDS fit in
-- it. One that takes longer is over: the player quit on the way.
DataService.VISIT_GAP_SECONDS = 300

-- How many paid match ids each server remembers. A match loop repeats a match id within seconds, not 100 matches
-- later.
DataService.PAID_MATCH_MEMORY = 100

local MAX_MATCH_ID_LENGTH = 100

-- Player-facing kick messages. Keep them plain: nothing a player sees mentions tools (HANDOFF rule 10).
DataService.Messages = table.freeze({
	LoadFailed = "Your progress couldn't be loaded. Please rejoin.",
	NewerVersion = "This server is running an older version of the game. Please rejoin in a moment.",
	NeedsRepair = "Your progress couldn't be loaded and needs a fix from the team. Please report this to us.",
	SessionTaken = "Your progress was opened on another server. Please rejoin.",
	-- A fallback (#171): on a Creator Hub shutdown or restart, players see Roblox's own notice (Error Code 288) instead.
	-- Kept for a shutdown that still has players in the game: without it they'd be told another server took their save.
	Shutdown = "This server is shutting down. Your progress is being saved. Please rejoin in a moment.",
})

-- When a player's last pack save ran, and whether one is held for later (#107).
type PackSave = { at: number, held: boolean }

export type DataService = typeof(setmetatable(
	{} :: {
		_deps: Deps,
		_profiles: { [Player]: Profile },
		_loading: { [Player]: boolean },
		_waiting: { [Player]: { (loaded: boolean) -> () } },
		_removed: { [Player]: boolean }, -- weak keys: players whose playerRemoving ran
		_paid: { [string]: boolean },
		_paidOrder: { string },
		_rng: Random,
		_packSaves: { [Player]: PackSave },
	},
	DataService
))

function DataService.new(deps: Deps): DataService
	return setmetatable({
		_deps = deps,
		_profiles = {},
		_loading = {},
		_waiting = {},
		_removed = setmetatable({}, { __mode = "k" }) :: any,
		_paid = {},
		_paidOrder = {},
		_rng = deps.rng or Random.new(),
		_packSaves = {},
	}, DataService)
end

function DataService.keyFor(userId: number): string
	return `Player_{userId}`
end

local function warnLoad(player: Player, message: string)
	warn(`[DataService] {player.UserId}: {message}`)
end

-- Calls everyone waiting on this player's load with the outcome, once.
local function settle(self: DataService, player: Player, loaded: boolean)
	local waiting = self._waiting[player]
	if not waiting then
		return
	end
	self._waiting[player] = nil
	for _, callback in waiting do
		task.spawn(callback, loaded)
	end
end

-- Players.PlayerAdded. Yields while the session starts. A player already loading or loaded is ignored.
function DataService.playerAdded(self: DataService, player: Player)
	if self._loading[player] or self._profiles[player] then
		return
	end
	self._loading[player] = true
	local deps = self._deps
	local clock = deps.clock or os.clock
	local startedAt = clock()

	local ok, result = pcall(function()
		return deps.store:StartSessionAsync(DataService.keyFor(player.UserId), {
			Cancel = function()
				return not deps.isInGame(player) or clock() - startedAt > DataService.LOAD_TIMEOUT_SECONDS
			end,
		})
	end)
	self._loading[player] = nil

	local profile: Profile? = if ok then result else nil
	if not profile then
		warnLoad(player, if ok then "the session didn't start" else `starting the session failed: {result}`)
		if deps.isInGame(player) then
			deps.kick(player, DataService.Messages.LoadFailed)
		end
		settle(self, player, false)
		return
	end

	if not deps.isInGame(player) then
		profile:EndSession() -- left while loading
		settle(self, player, false)
		return
	end

	local prepared, dataOrReason, kind = ProfileSchema.prepare(profile.Data)
	if not prepared then
		warnLoad(player, `profile refused ({kind}): {dataOrReason}`)
		profile:EndSession() -- Data is untouched: prepare never changes it
		deps.kick(
			player,
			if kind == "newer" then DataService.Messages.NewerVersion else DataService.Messages.NeedsRepair
		)
		settle(self, player, false)
		return
	end

	profile.Data = dataOrReason
	local data = dataOrReason :: ProfileSchema.PlayerData
	local deck = data.decks[1]
	local legal, why = false, nil
	if deck then
		legal, why = DeckRules.check(deck.cards, data.ownedCards)
	end
	if not legal then
		-- kept as saved, so the player can fix it in the deck builder (#110); matches play Auto Build meanwhile
		warnLoad(player, `saved deck 1 is not legal now ({why or "missing"}): matches use Auto Build until it's fixed`)
	end
	profile:AddUserId(player.UserId)
	local now: () -> number = deps.now or os.time
	local lastSaveReason: string? = nil
	profile.OnLastSave:Connect(function(reason: string)
		lastSaveReason = reason
		local carried = if deps.visitToCarry then deps.visitToCarry(player) else nil
		if carried then
			data.visit = { at = now(), matches = carried.matches, steps = carried.steps, events = carried.events }
		end
	end)
	profile.OnSessionEnd:Connect(function()
		if self._profiles[player] ~= profile then
			return -- ended by playerRemoving, which already dropped it
		end
		self._profiles[player] = nil
		if deps.isInGame(player) then
			deps.kick(
				player,
				if lastSaveReason == "Shutdown"
					then DataService.Messages.Shutdown
					else DataService.Messages.SessionTaken
			)
		end
	end)
	self._profiles[player] = profile

	local visit = ProfileSchema.takeVisit(data, now(), DataService.VISIT_GAP_SECONDS)
	if deps.onLoaded then
		deps.onLoaded(player, profile.SessionLoadCount == 1, visit)
	end
	settle(self, player, true)
end

-- Players.PlayerRemoving: ends the session, which saves and releases the lock.
function DataService.playerRemoving(self: DataService, player: Player)
	self._removed[player] = true
	self._packSaves[player] = nil
	local profile = self._profiles[player]
	if profile then
		self._profiles[player] = nil
		profile:EndSession()
	end
	if not self._loading[player] then
		settle(self, player, false)
	end
end

function DataService.isLoaded(self: DataService, player: Player): boolean
	return self._profiles[player] ~= nil
end

-- Calls `callback(true)` once the player's profile is loaded (right away if it already is), or `callback(false)`
-- if it fails, is refused or the player leaves first. For the warm-up (#24): on false, skip the warm-up.
function DataService.whenLoaded(self: DataService, player: Player, callback: (loaded: boolean) -> ())
	if self._profiles[player] then
		task.spawn(callback, true)
		return
	end
	-- A player who left, or whose playerRemoving already ran (another PlayerRemoving handler can call this while the
	-- player is still parented to Players), never loads: answer now instead of holding the Player in a queue.
	if self._removed[player] or not self._deps.isInGame(player) then
		task.spawn(callback, false)
		return
	end
	local waiting = self._waiting[player]
	if not waiting then
		waiting = {}
		self._waiting[player] = waiting
	end
	table.insert(waiting, callback)
end

-- A copy of the player's data, or nil if it isn't loaded. Changes to the copy are not saved.
function DataService.get(self: DataService, player: Player): ProfileSchema.PlayerData?
	local profile = self._profiles[player]
	return if profile then ProfileSchema.copy(profile.Data :: ProfileSchema.PlayerData) else nil
end

-- The profile, only while its session is active (changes to it are then guaranteed to save).
local function activeProfile(self: DataService, player: Player): Profile?
	local profile = self._profiles[player]
	if profile and profile:IsActive() then
		return profile
	end
	return nil
end

-- Whether no match has paid this player yet (#330), so the one they play still counts as their first: it pays against
-- bots too, and the bots go easier on them (#332). False while their save isn't loaded.
function DataService.inFirstMatch(self: DataService, player: Player): boolean
	local profile = activeProfile(self, player)
	return profile ~= nil and not (profile.Data :: ProfileSchema.PlayerData).firstMatchPaid
end

-- Remembers a paid match id, forgetting the oldest past PAID_MATCH_MEMORY. False if it was already paid.
local function claimMatch(self: DataService, matchId: string): boolean
	if self._paid[matchId] then
		return false
	end
	self._paid[matchId] = true
	table.insert(self._paidOrder, matchId)
	if #self._paidOrder > DataService.PAID_MATCH_MEMORY then
		self._paid[table.remove(self._paidOrder, 1) :: string] = nil
	end
	return true
end

-- Grants the match rewards (RewardConfig) once per match id: nothing unless enough humans who took part finished,
-- except to a player no match has paid yet (#330: they also get RewardConfig.FirstMatchPacks, once per account); then
-- the winner's reward to the winner and the loser's share to the others who took part, each with their own bonus for
-- knockouts in a row (#314). Returns what each
-- player was granted and whether this call was accepted (false for a repeated or invalid match id; then nothing is
-- granted). A finisher with no active profile counts toward the minimum but gets nothing. Each granted profile is
-- saved right away. Never yields.
function DataService.awardMatch(self: DataService, result: MatchResult): ({ [Player]: Grant }, boolean)
	local granted: { [Player]: Grant } = {}
	local matchId = result.matchId
	if type(matchId) ~= "string" or #matchId == 0 or #matchId > MAX_MATCH_ID_LENGTH then
		warn(`[DataService] awardMatch ignored: invalid matchId {matchId}`)
		return granted, false
	end
	if not claimMatch(self, matchId) then
		return granted, false
	end

	local deps = self._deps
	local finishers: { Rewards.Finisher } = {}
	local byId: { [number]: Player } = {}
	for _, player in result.finishers do
		if deps.isInGame(player) then
			local activity = deps.activityOf(player)
			table.insert(finishers, {
				id = player.UserId,
				shots = activity.shots,
				damage = activity.damage,
				neverPaid = self:inFirstMatch(player),
				streakKnockouts = activity.streakKnockouts,
			})
			byId[player.UserId] = player
		end
	end
	local winnerId = if result.winner and byId[result.winner.UserId] == result.winner then result.winner.UserId else nil

	for id, reward in Rewards.forMatch(finishers, winnerId, deps.rules) do
		local player = byId[id]
		local profile = activeProfile(self, player)
		if not profile then
			continue
		end
		local data = profile.Data :: ProfileSchema.PlayerData
		local levelsGained
		data.level, data.xp, levelsGained = Rewards.addXp(data.level, data.xp, reward.xp, deps.rules)
		local afterMatch = data.brainCells + reward.brainCells
		data.brainCells = afterMatch + reward.streakBonus
		local firstMatchPacks = if data.firstMatchPaid then 0 else deps.rules.FirstMatchPacks
		local packsGained = levelsGained * Config.Packs.PacksPerLevel + firstMatchPacks
		data.packs += packsGained
		data.firstMatchPaid = true -- with the grant, before anything can yield: one save writes both or neither
		granted[player] = {
			xp = reward.xp,
			brainCells = reward.brainCells,
			won = reward.won,
			levelsGained = levelsGained,
			level = data.level,
			levelXp = data.xp,
			xpToNext = Rewards.xpToNext(data.level, deps.rules),
			brainCellsTotal = data.brainCells,
			packsGained = packsGained,
			streakBonus = reward.streakBonus,
		}
		task.spawn(function()
			profile:Save()
		end)
		if deps.onBrainCellsEarned then
			deps.onBrainCellsEarned(player, reward.brainCells, afterMatch, "MatchReward")
			if reward.streakBonus > 0 then
				deps.onBrainCellsEarned(player, reward.streakBonus, afterMatch + reward.streakBonus, "StreakBonus")
			end
		end
	end
	return granted, true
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

-- The player's saved skin pick (#182): a skin id, or "" for no pick yet; nil when their data isn't loaded.
-- SkinService decides what they wear from it (SkinRules.resolve).
function DataService.equippedSkin(self: DataService, player: Player): string?
	local profile = self._profiles[player]
	return if profile then (profile.Data :: ProfileSchema.PlayerData).equippedSkin else nil
end

-- Saves the player's skin pick (#182) in their active session. SkinService checks ownership first; this only refuses
-- what the save can't hold (ProfileSchema.isSkinId, "" included). Returns false and writes nothing without an active
-- session, so a pick made before the save loads, or after another server took it, never reaches the DataStore.
-- ProfileStore's autosave and the leave save write it: a cosmetic pick is not worth an extra DataStore write. Never
-- yields.
function DataService.setEquippedSkin(self: DataService, player: Player, id: string): boolean
	local profile = activeProfile(self, player)
	if not profile or not ProfileSchema.isSkinId(id) then
		return false
	end
	(profile.Data :: ProfileSchema.PlayerData).equippedSkin = id
	return true
end

-- The shop items the player picked (#450), [slot] = item id: a copy, or nil when their data isn't loaded. ShopService
-- decides which of them show.
function DataService.equippedShopItems(self: DataService, player: Player): { [string]: string }?
	local profile = self._profiles[player]
	return if profile then table.clone((profile.Data :: ProfileSchema.PlayerData).equippedShopItems) else nil
end

-- Saves the item in one slot (#450), nil for none, in the player's active session. Like setEquippedSkin: ShopService
-- checks ownership first, false and nothing written without an active session or for a name the save can't hold, no
-- DataStore write of its own, never yields.
function DataService.setEquippedShopItem(self: DataService, player: Player, slot: string, id: string?): boolean
	local profile = activeProfile(self, player)
	if not profile or not ProfileSchema.isShopPick(slot, if id == nil then "none" else id) then
		return false
	end
	(profile.Data :: ProfileSchema.PlayerData).equippedShopItems[slot] = id :: any
	return true
end

-- The deck the player plays a match with (#105 calls it at match start): the saved deck in slot 1 if the rules still
-- accept it, otherwise an Auto Build deck for that match. The saved deck itself is never changed here. A copy; nil
-- when the player's data isn't loaded.
function DataService.deckFor(self: DataService, player: Player): { string }?
	local profile = self._profiles[player]
	if not profile then
		return nil
	end
	local data = profile.Data :: ProfileSchema.PlayerData
	local deck = data.decks[1]
	if deck and DeckRules.check(deck.cards, data.ownedCards) then
		return table.clone(deck.cards)
	end
	return AutoBuild.build(data.ownedCards, "balanced", Random.new(Config.Deck.StarterSeed))
end

-- Replaces the saved deck in `slot` with `cards` (sorted) if DeckRules accepts them for this player's owned cards.
-- Returns true, or false with the refusal and, when one card is to blame, its id; on a refusal nothing changes. The
-- payload's shape is checked before this (DeckRequests). Only an active session is written, and ProfileStore's
-- autosave or the leave save writes it to the DataStore: a deck is not worth an extra DataStore write. Never yields.
function DataService.saveDeck(
	self: DataService,
	player: Player,
	slot: number,
	cards: { string }
): (boolean, Types.DeckRefusal?, string?)
	local profile = activeProfile(self, player)
	if not profile then
		return false, "NotLoaded", nil
	end
	local data = profile.Data :: ProfileSchema.PlayerData
	if slot < 1 or slot > math.min(#data.decks + 1, Config.Deck.MaxSavedDecks) or slot ~= math.floor(slot) then
		return false, "BadPayload", nil
	end
	local ok: boolean, reason: Types.DeckRefusal?, cardId: string? = DeckRules.check(cards, data.ownedCards)
	if not ok then
		return false, reason, cardId
	end
	local saved = table.clone(cards)
	table.sort(saved)
	data.decks[slot] = { cards = saved }
	return true, nil, nil
end

-- The player's owned cards and saved decks for the deck builder (#110), a copy; nil when not loaded.
function DataService.deckState(self: DataService, player: Player): Types.DeckStatePayload?
	local profile = self._profiles[player]
	if not profile then
		return nil
	end
	local data = profile.Data :: ProfileSchema.PlayerData
	return { ownedCards = ProfileSchema.copy(data.ownedCards), decks = ProfileSchema.copy(data.decks) }
end

-- Saves after an opened pack: right away when the player's last pack save was at least SaveEverySeconds ago,
-- otherwise one held save at that mark covers every open until then. A pack and its cards sit in one document, so a
-- save never splits them; the leave save (EndSession) and ProfileStore's shutdown save write whatever is still held.
local function savePackOpen(self: DataService, player: Player, profile: Profile)
	local clock = self._deps.clock or os.clock
	local last = self._packSaves[player]
	if last and last.held then
		return
	end
	local wait = if last then last.at + Config.Packs.SaveEverySeconds - clock() else 0
	if wait <= 0 then
		self._packSaves[player] = { at = clock(), held = false }
		task.spawn(function()
			profile:Save()
		end)
		return
	end
	local entry = last :: PackSave
	entry.held = true
	local function heldSave()
		if self._packSaves[player] ~= entry or self._profiles[player] ~= profile or not profile:IsActive() then
			return -- left or lost the session: its last save already wrote the packs
		end
		entry.at = clock()
		entry.held = false
		profile:Save()
	end
	local later = self._deps.delay
	if later then
		later(wait, heldSave)
	else
		task.delay(wait, heldSave)
	end
end

-- Opens one of the player's unopened packs (#107): rolls it with this service's Random (PackRoller), adds each card
-- or levels it up (CardLevels.receive; a duplicate of a top-level card adds Brain Cells), takes the pack, updates the
-- pity count and saves (savePackOpen: at most one save every Config.Packs.SaveEverySeconds). Returns true, nil, the
-- cards and the packs left; or false, the refusal and, when the save is loaded, the packs left. A refusal changes
-- nothing. Only an active session is written. Never yields.
function DataService.openPack(
	self: DataService,
	player: Player
): (boolean, Types.PackRefusal?, { Types.PackCard }?, number?)
	local profile = activeProfile(self, player)
	if not profile then
		return false, "NotLoaded", nil, nil
	end
	local data = profile.Data :: ProfileSchema.PlayerData
	if data.packs < 1 then
		return false, "NoPacks", nil, data.packs
	end
	local ids, pity = PackRoller.roll(data.ownedCards, data.packPity, self._rng)
	local cards: { Types.PackCard } = {}
	local earned = 0
	for _, id in ids do
		local before = data.ownedCards[id]
		local card, brainCells = CardLevels.receive(before)
		data.ownedCards[id] = card
		earned += brainCells
		table.insert(cards, { cardId = id, level = card.level, new = before == nil, brainCells = brainCells })
	end
	data.brainCells += earned
	data.packs -= 1
	data.packPity = pity
	savePackOpen(self, player, profile)
	if earned > 0 and self._deps.onBrainCellsEarned then
		self._deps.onBrainCellsEarned(player, earned, data.brainCells, "PackDuplicate")
	end
	return true, nil, cards, data.packs
end

-- The player's unopened packs (#107), or nil when not loaded.
function DataService.packCount(self: DataService, player: Player): number?
	local profile = self._profiles[player]
	return if profile then (profile.Data :: ProfileSchema.PlayerData).packs else nil
end

-- The player's level for each owned card, for card builds (#107): a new table; nil when not loaded.
function DataService.cardLevels(self: DataService, player: Player): { [string]: number }?
	local profile = self._profiles[player]
	if not profile then
		return nil
	end
	local levels = {}
	for id, card in (profile.Data :: ProfileSchema.PlayerData).ownedCards do
		levels[id] = card.level
	end
	return levels
end

-- How many players have a loaded profile, for specs to catch leaks.
function DataService.loadedCount(self: DataService): number
	local n = 0
	for _ in self._profiles do
		n += 1
	end
	return n
end

-- How many players have callbacks waiting on a load, for specs to catch leaks.
function DataService.waitingCount(self: DataService): number
	local n = 0
	for _ in self._waiting do
		n += 1
	end
	return n
end

-- How many paid match ids are remembered, for specs.
function DataService.paidMatchCount(self: DataService): number
	return #self._paidOrder
end

return DataService
