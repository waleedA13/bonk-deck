--!strict
-- Server entry point. Services (combat, rounds, draft, data) go in this folder and are started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local DataRuntime = require(script.Data.DataRuntime)

print(`[Server] {Config.GameName} starting`)

-- Creates ReplicatedStorage.Remotes now. Clients wait for it, so without this the client would hang until some
-- server code first happened to require it.
require(ReplicatedStorage.Shared.Remotes)

-- First person only (#60): every player's camera, before anyone spawns.
require(script.CameraLock).start()

-- Player data (ProfileStore sessions, match rewards) and analytics (#21).
DataRuntime.start()

-- Combat (#4): Fire handler, server projectile simulation and hits.
require(script.Combat.CombatService).start()

-- Rounds and matches (#13): the phase loop, the storm, the kill floor, spawns and respawns, the Leader.
local RoundService = require(script.Rounds.RoundService)
RoundService.start()

-- Banana Drop (#66): every round phase change clears the peels on the floor.
local BananaPeels = require(script.Movement.BananaPeels)
RoundService.onPhase(function()
	BananaPeels.clear()
end)
