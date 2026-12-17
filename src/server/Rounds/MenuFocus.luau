--!strict
-- #135: a player with no character (in the main menu before PLAY, after MENU, or waiting for a seat) has nothing
-- to stream round under StreamingEnabled, so the menu's backdrop map never arrives on their device. While they have
-- no character their ReplicationFocus is a part of our own at the backdrop spot (Shared.MenuBackdrop); once they
-- have one it is cleared (nil: stream round the character). The part is moved when a new map loads (#98) and
-- holds no reference to any map, so nothing stale survives a match. A first stream request on join and on each
-- new map gets the backdrop in sooner. Started from init.server.luau. Spec: tests/integration/MenuFocus.spec.luau
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local MenuBackdrop = require(ReplicatedStorage.Shared.MenuBackdrop)
local MapService = require(script.Parent.Parent.Maps.MapService)

local MenuFocus = {}

local STREAM_WAIT = 5 -- seconds a stream request may wait

local anchor: BasePart? = nil
local started = false
local watchers: { [Player]: RBXScriptConnection } = {}
local spot = MenuBackdrop.focusPoint(MenuBackdrop.MAP_NAME, Vector3.zero) -- where the part stands

local function part(): BasePart
	local existing = anchor
	if existing and existing.Parent == workspace then
		return existing
	end
	local new = Instance.new("Part")
	new.Name = "MenuFocus"
	new.Anchored = true
	new.CanCollide = false
	new.CanQuery = false
	new.CanTouch = false
	new.Transparency = 1
	new.Size = Vector3.one
	new.Position = spot
	new.Parent = workspace
	anchor = new
	if existing then
		-- the old part went (something cleared it): move everyone still focused on it to the new one
		for player in watchers do
			if player.ReplicationFocus == existing then
				player.ReplicationFocus = new
			end
		end
	end
	return new
end

-- Moves the focus to `map`'s backdrop spot (the map just loaded, or the one in Workspace).
function MenuFocus.place(map: Model)
	spot = MenuBackdrop.focusPoint(map.Name, map:GetPivot().Position)
	part().Position = spot
end

-- Sets or clears `player`'s focus from whether they have a character.
function MenuFocus.refresh(player: Player)
	if player.Parent == nil then
		return
	end
	if player.Character == nil then
		player.ReplicationFocus = part()
	else
		local focus = player.ReplicationFocus
		if focus ~= nil and (focus == anchor or not focus:IsDescendantOf(workspace)) then
			player.ReplicationFocus = nil -- ours, or one of ours that is gone: stream round the character
		end
	end
end

local function streamAhead(player: Player)
	if workspace.StreamingEnabled and player.Parent ~= nil and player.Character == nil then
		pcall(player.RequestStreamAroundAsync, player, part().Position, STREAM_WAIT)
	end
end

function MenuFocus.start()
	if started then
		return
	end
	started = true
	local map = workspace:FindFirstChild(MapService.current() or MenuBackdrop.MAP_NAME)
	if map and map:IsA("Model") then
		MenuFocus.place(map)
	end
	MapService.onLoaded(function(id: string)
		local loaded = workspace:FindFirstChild(id)
		if loaded and loaded:IsA("Model") then
			MenuFocus.place(loaded)
		end
		for _, player in Players:GetPlayers() do
			task.spawn(streamAhead, player) -- the listener must not yield
		end
	end)
	local function watch(player: Player)
		watchers[player] = player:GetPropertyChangedSignal("Character"):Connect(function()
			MenuFocus.refresh(player)
		end)
		MenuFocus.refresh(player)
		task.spawn(streamAhead, player)
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player: Player)
		local watcher = watchers[player]
		if watcher then
			watcher:Disconnect()
		end
		watchers[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
end

return MenuFocus
