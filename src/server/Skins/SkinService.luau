--!strict
-- Skins on the server (#182, the server half of #30). The rules are SkinRules'; this file is the state and wiring.
--   Join: the Player attribute `OwnedSkins` (owned ids joined by commas) at once; once the save loads, `EquippedSkin`
--     (the saved pick if they can still wear it, else the Skins folder's `DefaultSkin`, else the first owned skin).
--   EquipSkin: rate limit, payload, ownership, a loaded save (DataRuntime.setEquippedSkin), then `EquippedSkin`. A
--     refusal changes nothing and sends nothing, so the picker snaps back to `EquippedSkin`.
--   Spawn: RoundService loads every player's body through `spawn`. A skin spawns as a copy of its model put
--     in StarterPlayer as `StarterCharacter` for that one LoadCharacterAsync (so the engine still adds the stock
--     Animate and StarterCharacterScripts), taken out again right after. Loads run one at a time, so two players
--     never share StarterPlayer; a load holding it past `lockSeconds` is given up on (its copy taken away) so a hung
--     load can't block everyone. A saved "Avatar" is worn as the DefaultSkin: players never wear their own avatar in
--     a match (HANDOFF §7, 2026-12-13 and 2026-12-15). With skins, the place's own StarterCharacter is taken out at
--     start and kept only as the body for a skin that can't be copied; with no usable skin it stays where it is (a
--     warning).
--   A pick changes the next spawn only, never the body a player stands in (never mid-round).
-- Skins never change the hit zones' sizes: combat's zones are the same size round the root and head for every body
-- (CombatConfig). Only the head zone's height follows the skin (#307): the head height measured here at start goes on
-- the model as the attribute `HeadOffset`, so every body spawned from it carries it. A model without a HumanoidRootPart
-- and Head isn't a skin (SkinRules.modelProblem).
-- The Skins folder is read once, at start: skins are place content, not added at runtime.
-- Spec: tests/unit/server/Skins/SkinService.spec.luau. Spawning for real is checked in Studio.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SkinRules = require(script.Parent.SkinRules)

local STARTER_NAME = "StarterCharacter"
local LOCK_SECONDS = 5 -- a LoadCharacterAsync with a StarterCharacter takes well under this (PR #191's timing)

export type Deps = {
	skins: Instance?, -- ReplicatedStorage.Skins; nil: no skins, the place's own StarterCharacter spawns
	starterPlayer: Instance, -- where the StarterCharacter goes for one load
	load: (player: Player) -> (), -- Player:LoadCharacterAsync; may yield and throw
	saved: (player: Player) -> string?, -- DataRuntime.equippedSkin
	save: (player: Player, id: string) -> boolean, -- DataRuntime.setEquippedSkin
	whenLoaded: (player: Player, callback: (loaded: boolean) -> ()) -> (), -- DataRuntime.whenLoaded
	isInGame: ((player: Player) -> boolean)?, -- player.Parent == Players; nil: always (specs)
	lockSeconds: number?, -- the longest wait for another load; nil: LOCK_SECONDS
}

local SkinService = {}
SkinService.__index = SkinService

export type SkinService = typeof(setmetatable(
	{} :: {
		_deps: Deps,
		_models: { [string]: Model },
		_owned: { [string]: boolean },
		_ownedAttribute: string,
		_default: string?,
		_equipped: { [Player]: string },
		_limits: { [Player]: SkinRules.Limit },
		_fallback: Model?, -- the place's own StarterCharacter, taken out of StarterPlayer
		_holder: number?, -- the load using StarterPlayer now (a serial), nil when free
		_heldAt: number, -- os.clock() when that load took StarterPlayer
		_serial: number,
		_copy: Model?, -- that load's StarterCharacter copy
	},
	SkinService
))

local function countOf(model: Instance, check: (Instance) -> boolean): number
	local n = 0
	for _, item in model:GetDescendants() do
		if check(item) then
			n += 1
		end
	end
	return n
end

local function facts(item: Instance): SkinRules.ModelFacts
	local humanoid = item:FindFirstChildWhichIsA("Humanoid", true)
	local root = item:FindFirstChild("HumanoidRootPart")
	local head = item:FindFirstChild("Head")
	return {
		name = item.Name,
		isModel = item:IsA("Model"),
		humanoids = countOf(item, function(d)
			return d:IsA("Humanoid")
		end),
		rigType = if humanoid then (humanoid :: Humanoid).RigType.Name else "",
		hasRoot = root ~= nil and root:IsA("BasePart"),
		hasHead = head ~= nil and head:IsA("BasePart"),
		scripts = countOf(item, function(d)
			return d:IsA("LuaSourceContainer")
		end),
		archivable = item.Archivable and countOf(item, function(d)
			return not d.Archivable
		end) == 0,
		headOffset = if root
				and root:IsA("BasePart")
				and head
				and head:IsA("BasePart")
			then head.Position.Y - root.Position.Y
			else nil,
		rootHeight = (if humanoid then (humanoid :: Humanoid).HipHeight else 0)
			+ (if root and root:IsA("BasePart") then root.Size.Y / 2 else 0),
	}
end

function SkinService.new(deps: Deps): SkinService
	local models: { [string]: Model } = {}
	local available: { string } = {}
	local folder = deps.skins
	if folder then
		for _, item in folder:GetChildren() do
			local itemFacts = facts(item)
			local problem = SkinRules.modelProblem(itemFacts)
			if problem then
				warn(`[Skins] {item:GetFullName()} is not a usable skin: {problem}`)
			elseif not models[item.Name] then
				models[item.Name] = item :: Model
				item:SetAttribute("HeadOffset", itemFacts.headOffset) -- #307: on every copy, for CombatService.track
				item:SetAttribute("SkinId", item.Name) -- #443: a body has its player's name; ViewmodelArms reads it
				table.insert(available, item.Name)
				for _, fit in SkinRules.fitWarnings(itemFacts) do
					warn(`[Skins] {item:GetFullName()} doesn't fit the hit zones: {fit}`)
				end
			end
		end
	end
	local owned = SkinRules.owned(available)
	local default = if folder then folder:GetAttribute("DefaultSkin") else nil
	local fallback: Model? = nil
	local placeDefault = deps.starterPlayer:FindFirstChild(STARTER_NAME)
	if #available == 0 then
		warn("[Skins] no usable skins: players spawn as the place's own StarterCharacter, if it has one")
	elseif placeDefault and placeDefault:IsA("Model") then
		-- Each spawn puts its own copy there; two StarterCharacters would leave the engine to pick one.
		fallback = placeDefault
		placeDefault.Parent = nil
	end
	return setmetatable({
		_deps = deps,
		_models = models,
		_owned = owned,
		_ownedAttribute = SkinRules.ownedAttribute(owned),
		_default = if type(default) == "string" then default else nil,
		_equipped = {},
		_limits = {},
		_fallback = fallback,
		_holder = nil,
		_heldAt = 0,
		_serial = 0,
		_copy = nil,
	}, SkinService)
end

-- The body for the player's next spawn: a copy of their skin, or of the place's own StarterCharacter when the skin
-- can't be copied; nil for none (the engine then spawns the player's avatar, which only a place with neither does).
local function copyFor(self: SkinService, player: Player): Model?
	local id = SkinRules.body(self._equipped[player], self._owned, self._default)
	local model = if id then self._models[id] else nil
	local copy = if model then model:Clone() else nil
	if model and not copy then
		warn(`[Skins] {model:GetFullName()} can't be copied (Archivable is off); spawning the fallback body`)
	end
	local fallback = self._fallback
	if not copy and fallback then
		copy = fallback:Clone()
	end
	return copy
end

local function clearCopy(self: SkinService)
	local copy = self._copy
	self._copy = nil
	if copy then
		copy:Destroy()
	end
end

-- Players.PlayerAdded: OwnedSkins now, EquippedSkin once the save loads (nothing if it never does: they're kicked).
function SkinService.playerAdded(self: SkinService, player: Player)
	player:SetAttribute("OwnedSkins", self._ownedAttribute)
	self._deps.whenLoaded(player, function(loaded: boolean)
		if not loaded or self._equipped[player] ~= nil then
			return
		end
		local id = SkinRules.resolve(self._deps.saved(player), self._owned, self._default)
		if id then
			self._equipped[player] = id
			player:SetAttribute("EquippedSkin", id)
		end
	end)
end

-- Players.PlayerRemoving.
function SkinService.playerRemoving(self: SkinService, player: Player)
	self._equipped[player] = nil
	self._limits[player] = nil
end

-- One EquipSkin request. Returns the id now equipped, or nil and why it was dropped. `now`: seconds (os.clock).
function SkinService.equip(self: SkinService, player: Player, payload: unknown, now: number): (string?, string?)
	local limit = self._limits[player] or SkinRules.newLimit()
	self._limits[player] = limit
	local id, reject = SkinRules.request(limit, payload, now, self._owned)
	if id == nil then
		return nil, reject
	end
	if self._equipped[player] == nil or not self._deps.save(player, id) then
		return nil, "NotLoaded"
	end
	self._equipped[player] = id
	player:SetAttribute("EquippedSkin", id)
	return id, nil
end

-- Spawns the player in their skin (LoadCharacterAsync through deps.load). Yields; one load at a time. A load that has
-- held StarterPlayer for lockSeconds is given up on (timed from when it took it, so waiters behind a hung load take
-- over one at a time and never from each other). Returns without spawning a player who left while waiting. An error from the load
-- is passed on after StarterPlayer is put back; every path frees StarterPlayer.
function SkinService.loadCharacter(self: SkinService, player: Player)
	local deps = self._deps
	local lockSeconds = deps.lockSeconds or LOCK_SECONDS
	while self._holder ~= nil and os.clock() - self._heldAt < lockSeconds do
		task.wait()
	end
	local isInGame = deps.isInGame
	if isInGame and not isInGame(player) then
		return
	end
	if self._holder ~= nil then
		warn(`[Skins] a character load held StarterPlayer for over {lockSeconds} s; going on without it`)
		clearCopy(self)
	end
	self._serial += 1
	local mine = self._serial
	self._holder = mine
	self._heldAt = os.clock()
	local ok, err = pcall(function(): nil
		local copy = copyFor(self, player)
		if copy then
			copy.Name = STARTER_NAME
			self._copy = copy
			copy.Parent = deps.starterPlayer
		end
		deps.load(player)
		return nil
	end)
	if self._holder == mine then
		clearCopy(self)
		self._holder = nil
	end
	if not ok then
		error(err, 0)
	end
end

-- How many players have state kept, for specs to catch leaks.
function SkinService.trackedCount(self: SkinService): number
	local n = 0
	for _ in self._equipped do
		n += 1
	end
	for _ in self._limits do
		n += 1
	end
	return n
end

-- The running service --------------------------------------------------------------------------------------------

local current: SkinService? = nil

-- Reads the Skins folder, sets the attributes for every player and answers EquipSkin. Call once from the server
-- entry point, after DataRuntime.start.
function SkinService.start()
	if current then
		return
	end
	local service = SkinService.new({
		skins = ReplicatedStorage:FindFirstChild("Skins"),
		starterPlayer = StarterPlayer,
		load = function(player: Player)
			player:LoadCharacterAsync()
		end,
		saved = DataRuntime.equippedSkin,
		save = DataRuntime.setEquippedSkin,
		whenLoaded = DataRuntime.whenLoaded,
		isInGame = function(player: Player): boolean
			return player.Parent == Players
		end,
	})
	current = service
	Players.PlayerAdded:Connect(function(player: Player)
		service:playerAdded(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		service:playerRemoving(player)
	end)
	-- lihfolk-ignore: remote-unvalidated-args (equip runs SkinRules.request: rate limit, type and size, ownership)
	Remotes.EquipSkin.OnServerEvent:Connect(function(player: Player, payload: unknown)
		if player.Parent ~= Players then
			return
		end
		service:equip(player, payload, os.clock())
	end)
	for _, player in Players:GetPlayers() do
		service:playerAdded(player)
	end
end

-- RoundService's spawn: the player's body in their skin. Before `start` (specs, or a place with no server entry) it
-- is the plain LoadCharacterAsync.
function SkinService.spawn(player: Player)
	local service = current
	if service then
		service:loadCharacter(player)
	else
		player:LoadCharacterAsync()
	end
end

return SkinService
