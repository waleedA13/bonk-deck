--!strict
-- Client entry point. Controllers go in this folder (ui/, vfx/, sfx/) and are started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

print(`[Client] {Config.GameName} loaded`)
