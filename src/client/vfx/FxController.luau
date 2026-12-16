--!strict
-- Wires the placeholder fire and hit effects (#7) to combat events. The effects themselves are in CombatFx (spec).
--   HitLanded (server to all) -> CombatFx.playHit: your own hits, landed or taken, always play
--   shotFired(FirePayload)    -> Viewmodel.shot + CombatFx.playShot: #4's client calls this next to
--                                Remotes.Fire:FireServer, so your gun kicks and puffs at once
-- Other players' muzzle puffs need a server-to-clients shot event, which doesn't exist yet (request to the
-- programmer in PR #44). Sound hooks stay silent: no licensed sound is in AudioConfig yet (#23), and every effect
-- here is visual anyway.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local CombatFx = require(script.Parent.CombatFx)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)

local FxController = {}

local connection: RBXScriptConnection? = nil

-- The Practice Range (#24) counts your real shots for its accuracy: RangeController sets this, nil elsewhere.
FxController.onShot = nil :: ((Types.FirePayload) -> ())?

local function cameraPosition(): Vector3?
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else nil
end

function FxController.onHitLanded(payload: Types.HitLandedPayload)
	CombatFx.playHit(payload, Players.LocalPlayer.UserId, cameraPosition())
end

-- The local player fired (#4 calls this with the same payload it sends to the server). The held weapon (#82) kicks,
-- and the puff comes out of its muzzle.
function FxController.shotFired(payload: Types.FirePayload)
	local boosted = Viewmodel.boostedNow(Players.LocalPlayer)
	local muzzle = Viewmodel.shot(boosted)
	CombatFx.playShot(payload, true, cameraPosition(), muzzle, boosted)
	local onShot = FxController.onShot
	if onShot then
		onShot(payload)
	end
end

function FxController.start()
	if connection then
		return
	end
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	connection = Remotes.HitLanded.OnClientEvent:Connect(FxController.onHitLanded)
end

function FxController.stop()
	local c = connection
	if c then
		c:Disconnect()
		connection = nil
	end
	CombatFx.reset()
end

return FxController
