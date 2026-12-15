--!strict
-- Client entry point. Controllers go in this folder (ui/, vfx/, sfx/) and are started from here.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

print(`[Client] {Config.GameName} loaded`)

-- HUD, storm wall and placeholder fire and hit effects (#7). HudPreview only runs in Studio when asked to.
require(script.ui.HudController).start()
require(script.vfx.FxController).start()
require(script.ui.HudPreview).start()

-- Weapon input and placeholder shots (#4, #12). Started after the HUD and effects it calls into.
require(script.Weapons.BlasterController).start()
-- Dodge input and the local dash (#12).
require(script.Weapons.DodgeController).start()
-- Air jumps for Triple Jump and the banana peel spin (#66).
require(script.Movement.AirJumpController).start()
require(script.Movement.SpinController).start()
