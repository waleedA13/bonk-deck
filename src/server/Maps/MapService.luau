--!strict
-- One map per match (#98). Every map is a Model in `ServerStorage.Maps`, named by its id (`CafeteriaClash`). At the
-- start of each match's Intermission the round loop calls `loadForMatch`: MapRotation picks the map, the old one is
-- destroyed and a clone of the new one goes into Workspace under its own name (the main menu finds the map by that
-- name for its backdrop). Only the loaded map's tagged parts count: the round loop and the bots ask `contains`
-- before using a `Spawn`, `StormCenter`, `KillFloor` or `BotNode`, so the templates in ServerStorage and anything
-- left in Workspace never mix in. Maps in ServerStorage don't replicate, so each costs join time only while it plays.
-- A place with no `ServerStorage.Maps` (before world / art moves the map there) keeps the map already in Workspace,
-- exactly as before #98.
-- Clients learn the map from `Remotes.MapChosen` and the workspace attributes `MapId`, `MapName` and `MapIcon`. The
-- server alone picks it.
-- Spec: tests/integration/MapService.spec.luau (rotation rules: tests/unit/server/Maps/MapRotation.spec.luau)
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

local Remotes = require(ReplicatedStorage.Shared.Remotes)
local Types = require(ReplicatedStorage.Shared.Types)
local MapRotation = require(script.Parent.MapRotation)

export type LoadedListener = (id: string) -> ()

local MapService = {}

local FOLDER_NAME = "Maps"

local folderOverride: Instance? = nil -- specs load from their own folder
local rotation = MapRotation.new()
local rng = Random.new()
local loadedModel: Model? = nil
local currentId: string? = nil
local listeners: { LoadedListener } = {}

local function source(): Instance?
	return folderOverride or ServerStorage:FindFirstChild(FOLDER_NAME)
end

-- The maps on offer, by id.
local function available(folder: Instance?): { [string]: Model }
	local maps: { [string]: Model } = {}
	if folder then
		for _, child in folder:GetChildren() do
			if child:IsA("Model") then
				maps[child.Name] = child
			end
		end
	end
	return maps
end

local function payload(model: Model, id: string): Types.MapChosenPayload
	local displayName = model:GetAttribute("DisplayName")
	local icon = model:GetAttribute("Icon")
	return {
		id = id,
		name = if typeof(displayName) == "string" and displayName ~= "" then displayName else id,
		icon = if typeof(icon) == "string" and icon ~= "" then icon else nil,
	}
end

local function publish(model: Model, id: string)
	local chosen = payload(model, id)
	workspace:SetAttribute("MapId", chosen.id)
	workspace:SetAttribute("MapName", chosen.name)
	workspace:SetAttribute("MapIcon", chosen.icon)
	Remotes.MapChosen:FireAllClients(chosen)
end

-- Specs only: load from `folder` instead of ServerStorage.Maps (nil: back to ServerStorage.Maps).
function MapService.useFolder(folder: Instance?)
	folderOverride = folder
end

-- Picks and loads the next match's map. Returns true if a different map went in (everyone must respawn on it;
-- the round loop respawns everyone at the start of an Intermission anyway). Must not be called mid-round.
function MapService.loadForMatch(): boolean
	local folder = source()
	local maps = available(folder)
	local ids: { string } = {}
	for id in maps do
		table.insert(ids, id)
	end
	local pick = MapRotation.next(rotation, ids, rng)
	if pick == nil then
		return false -- no map folder: the map placed in Workspace stays
	end
	if pick == currentId and loadedModel and loadedModel.Parent == workspace then
		return false
	end
	-- copy first: a map that can't be copied (Archivable off) leaves the one in play untouched
	local model = maps[pick]:Clone() :: Model?
	if model == nil then
		warn(`[Maps] {pick} can't be copied (is Archivable off?); keeping the map in play`)
		rotation.last = currentId -- the map in play is still the one not to repeat
		return false
	end
	-- the old map, and any copy of a map left in Workspace (while editing), so no other map's tags stay live. A
	-- character is never one, even when its player shares a map's name.
	for _, child in workspace:GetChildren() do
		if
			child:IsA("Model")
			and maps[child.Name]
			and Players:GetPlayerFromCharacter(child) == nil
			and child:FindFirstChildOfClass("Humanoid") == nil
		then
			child:Destroy()
		end
	end
	if loadedModel then
		loadedModel:Destroy()
	end
	model.Parent = workspace
	loadedModel = model
	currentId = pick
	publish(model, pick)
	for _, listener in table.clone(listeners) do
		local ok, err = pcall(listener :: (string) -> any, pick)
		if not ok then
			warn(`[Maps] a map listener failed: {err}`)
		end
	end
	return true
end

-- The id of the map this match plays, or nil when the place has no map folder.
function MapService.current(): string?
	return currentId
end

-- Is `instance` part of the map in play? With no map folder, anything in Workspace is.
function MapService.contains(instance: Instance): boolean
	local model = loadedModel
	if model then
		return instance:IsDescendantOf(model)
	end
	return instance:IsDescendantOf(workspace)
end

-- `callback(id)` runs after a new map is loaded (the bots read its node graph again), inside the round loop's
-- phase change: it must not yield. Returns a function that stops it.
function MapService.onLoaded(callback: LoadedListener): () -> ()
	table.insert(listeners, callback)
	return function()
		local i = table.find(listeners, callback)
		if i then
			table.remove(listeners, i)
		end
	end
end

-- Sends the current map to one player who just joined.
function MapService.sendTo(player: Player)
	local model, id = loadedModel, currentId
	if model and id then
		Remotes.MapChosen:FireClient(player, payload(model, id))
	end
end

-- Specs only: takes the loaded map out and forgets the rotation.
function MapService.unload()
	if loadedModel then
		loadedModel:Destroy()
	end
	loadedModel = nil
	currentId = nil
	rotation = MapRotation.new()
	workspace:SetAttribute("MapId", nil)
	workspace:SetAttribute("MapName", nil)
	workspace:SetAttribute("MapIcon", nil)
end

return MapService
