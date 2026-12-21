--!strict
-- Skins on the server (#182, the server half of #30). The rules are SkinRules'; this file is the state and wiring.
--   Join: the Player attribute `OwnedSkins` (owned ids joined by commas) at once; once the save loads, `EquippedSkin`
--     (the saved pick if they can still wear it, else the Skins folder's `DefaultSkin`, else "Avatar").
--   EquipSkin: rate limit, payload, ownership, a loaded save (DataRuntime.setEquippedSkin), then `EquippedSkin`. A
--     refusal changes nothing and sends nothing, so the picker snaps back to `EquippedSkin`.
--   Spawn: RoundService loads every player's body through `spawn`. A skin spawns as a copy of its model put
--     in StarterPlayer as `StarterCharacter` for that one LoadCharacterAsync (so the engine still adds the stock
--     Animate and StarterCharacterScripts), taken out again right after. Loads run one at a time, so two players
--     never share StarterPlayer. "Avatar" loads with no StarterCharacter: the player's own look. The place's own
--     StarterCharacter, if it has one, is taken out at start when there are skins, so "Avatar" means the avatar.
--   A pick changes the next spawn only, never the body a player stands in (never mid-round).
-- Skins never change the hitbox: combat's hit zones are fixed sizes round the root and head (CombatConfig), the same
-- for every body, and a model without a HumanoidRootPart and Head isn't a skin (SkinRules.modelProblem).
-- The Skins folder is read once, at start: skins are place content, not added at runtime.
-- Spec: tests/unit/server/Skins/SkinService.spec.luau. Spawning for real is checked in Studio.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterPlayer = game:GetService("StarterPlayer")

local DataRuntime = require(script.Parent.Parent.Data.DataRuntime)
local Remotes = require(ReplicatedStorage.Shared.Remotes)
local SkinRules = require(script.Parent.SkinRules)

local STARTER_NAME = "StarterCharacter"

export type Deps = {
	skins: Instance?, -- ReplicatedStorage.Skins; nil: no skins, everyone in their own avatar
	starterPlayer: Instance, -- where the StarterCharacter goes for one load
	load: (player: Player) -> (), -- Player:LoadCharacterAsync; may yield and throw
	saved: (player: Player) -> string?, -- DataRuntime.equippedSkin
	save: (player: Player, id: string) -> boolean, -- DataRuntime.setEquippedSkin
	whenLoaded: (player: Player, callback: (loaded: boolean) -> ()) -> (), -- DataRuntime.whenLoaded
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
		_loading: boolean, -- a load is using StarterPlayer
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
	}
end

function SkinService.new(deps: Deps): SkinService
	local models: { [string]: Model } = {}
	local available: { string } = {}
	local folder = deps.skins
	if folder then
		for _, item in folder:GetChildren() do
			local problem = SkinRules.modelProblem(facts(item))
			if problem then
				warn(`[Skins] {item:GetFullName()} is not a usable skin: {problem}`)
			elseif not models[item.Name] then
				models[item.Name] = item :: Model
				table.insert(available, item.Name)
			end
		end
	end
	local owned = SkinRules.owned(available)
	local default = if folder then folder:GetAttribute("DefaultSkin") else nil
	if #available > 0 then
		-- Spawns choose between a skin and the avatar per player now, so the place's own StarterCharacter can't stay.
		local placeDefault = deps.starterPlayer:FindFirstChild(STARTER_NAME)
		if placeDefault then
			placeDefault.Parent = nil
		end
	end
	return setmetatable({
		_deps = deps,
		_models = models,
		_owned = owned,
		_ownedAttribute = SkinRules.ownedAttribute(owned),
		_default = if type(default) == "string" then default else nil,
		_equipped = {},
		_limits = {},
		_loading = false,
	}, SkinService)
end

-- What the player wears at their next spawn.
local function wearing(self: SkinService, player: Player): string
	return self._equipped[player] or SkinRules.resolve(nil, self._owned, self._default)
end

-- Players.PlayerAdded: OwnedSkins now, EquippedSkin once the save loads (nothing if it never does: they're kicked).
function SkinService.playerAdded(self: SkinService, player: Player)
	player:SetAttribute("OwnedSkins", self._ownedAttribute)
	self._deps.whenLoaded(player, function(loaded: boolean)
		if not loaded or self._equipped[player] ~= nil then
			return
		end
		local id = SkinRules.resolve(self._deps.saved(player), self._owned, self._default)
		self._equipped[player] = id
		player:SetAttribute("EquippedSkin", id)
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

-- Spawns the player in what they wear (LoadCharacterAsync through deps.load). Yields; one load at a time. An error
-- from the load is passed on after StarterPlayer is put back.
function SkinService.loadCharacter(self: SkinService, player: Player)
	while self._loading do
		task.wait()
	end
	self._loading = true
	local model = self._models[wearing(self, player)]
	local copy: Model? = nil
	if model then
		copy = model:Clone()
		local made = copy :: Model
		made.Name = STARTER_NAME
		made.Parent = self._deps.starterPlayer
	end
	local load = self._deps.load
	local ok, err = pcall(function(): nil
		load(player)
		return nil
	end)
	if copy then
		copy:Destroy()
	end
	self._loading = false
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
