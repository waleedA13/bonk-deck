--!strict
-- Wires the fire, hit, curse and announcer feedback (#7, #23) to the server's events:
--   HitLanded   -> HitFeedback (hitmarker, victim flash, hit-stop, shake; tuned per weapon by HitFeel),
--                  CombatFx.playHit (burst, plus the heavy anime burst for the Noodle Sniper) and the hit sound;
--                  a headshot (#115) turns the marker orange-red, swaps the burst for HeadshotFx's sparks and adds the
--                  sting
--   Knockout    -> Announcer (knockout, two-for-one, Leader down)
--   RoundState  -> Announcer (round start, round winner or nobody, match win)
--   CurseState  -> CurseFx (Sauce Trail splats, Butter Fingers icons) and the announcer's "Leader cursed" call
--   shotFired(FirePayload) -> Viewmodel.shot + CombatFx.playShot: #4's client calls this next to
--                             Remotes.Fire:FireServer, so your gun kicks and puffs at once
-- Every sound and announcer call has a visual twin (marker, burst, icon, caption), so the game reads with sound off.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local Announcer = require(script.Parent.Parent.sfx.Announcer)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local CombatFx = require(script.Parent.CombatFx)
local CurseFx = require(script.Parent.CurseFx)
local HitFeedback = require(script.Parent.HitFeedback)
local MelonHead = require(script.Parent.MelonHead)
local VfxWarm = require(script.Parent.VfxWarm)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)

local FxController = {}

local connections: { RBXScriptConnection } = {}
local stopWarm: (() -> ())? = nil

-- The Practice Range (#24) counts your real shots for its accuracy: RangeController sets this, nil elsewhere.
FxController.onShot = nil :: ((Types.FirePayload) -> ())?

local function cameraPosition(): Vector3?
	local camera = Workspace.CurrentCamera
	return if camera then camera.CFrame.Position else nil
end

function FxController.onHitLanded(payload: Types.HitLandedPayload)
	if not CombatFx.validHit(payload) then
		return
	end
	local plan, sparked = HitFeedback.onHit(payload)
	local userId, still = Players.LocalPlayer.UserId, GuiService.ReducedMotionEnabled
	local shown = CombatFx.playHit(payload, userId, cameraPosition(), plan.tier.ring, still, sparked)
	if shown or plan.marker or plan.hurt then
		Sfx.play(plan.tier.sound, plan.volume)
		local sting = plan.sting
		if sting then
			Sfx.play(sting, plan.volume)
		end
	end
end

function FxController.onKnockout(payload: Types.KnockoutPayload)
	local leader = Workspace:GetAttribute("Leader")
	Announcer.onKnockout(payload, if typeof(leader) == "number" and leader ~= 0 then leader else nil)
end

function FxController.onCurseState(payload: Types.CurseStatePayload)
	if #CurseFx.onCurseState(payload) > 0 then
		Announcer.call("LeaderCursed")
	end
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

-- Yields for PlayerGui, so start() runs it on its own thread.
local function prepare()
	local mine = connections
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	if connections ~= mine or #mine == 0 then
		return -- stopped (and maybe started again) meanwhile
	end
	local images = CombatFx.Images
	stopWarm = VfxWarm.start(playerGui, { HitFeedback.BADGE_IMAGE }, { images.Burst, images.Spark, images.HeadStar })
end

function FxController.start()
	if #connections > 0 then
		return
	end
	local Remotes = require(ReplicatedStorage.Shared.Remotes)
	connections = {
		Remotes.HitLanded.OnClientEvent:Connect(FxController.onHitLanded),
		Remotes.Knockout.OnClientEvent:Connect(FxController.onKnockout),
		Remotes.RoundState.OnClientEvent:Connect(Announcer.onRoundState),
		Remotes.CurseState.OnClientEvent:Connect(FxController.onCurseState),
	}
	Sfx.preload()
	MelonHead.start()
	task.spawn(prepare)
end

function FxController.stop()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	if stopWarm then
		stopWarm()
		stopWarm = nil
	end
	CombatFx.reset()
	HitFeedback.stop()
	MelonHead.stop()
	CurseFx.stop()
	Announcer.stop()
	Sfx.stop()
end

return FxController
