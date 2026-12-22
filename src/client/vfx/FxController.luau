--!strict
-- Wires the fire, hit, curse and announcer feedback (#7, #23) to the server's events:
--   HitLanded   -> HitFeedback (hitmarker, victim flash, hit-stop, shake; tuned per weapon by HitFeel),
--                  CombatFx.playHit (burst, plus the heavy anime burst for the Noodle Sniper) and the hit sound;
--                  a headshot (#115) adds the marker ring, HeadshotFx's BONK! sticker and number, CombatFx's big
--                  burst behind the head, and the sting
--   Knockout    -> Announcer (knockout, two-for-one, Leader down)
--   RoundState  -> Announcer (round start, round winner or nobody, match win)
--   CurseState  -> CurseFx (Sauce Trail splats, Butter Fingers icons) and the announcer's "Leader cursed" call
--   shotFired(FirePayload) -> Viewmodel.shot + CombatFx.playShot: #4's client calls this next to
--                             Remotes.Fire:FireServer, so your gun kicks and puffs at once
-- Every sound and announcer call has a visual twin (marker, burst, icon, caption), so the game reads with sound off.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Types = require(ReplicatedStorage.Shared.Types)
local Announcer = require(script.Parent.Parent.sfx.Announcer)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local CombatFx = require(script.Parent.CombatFx)
local CurseFx = require(script.Parent.CurseFx)
local HeadshotFx = require(script.Parent.HeadshotFx)
local HitFeedback = require(script.Parent.HitFeedback)
local MelonHead = require(script.Parent.MelonHead)
local Viewmodel = require(script.Parent.Viewmodel.Viewmodel)

local FxController = {}

local connections: { RBXScriptConnection } = {}
local WARM_TIME = 3 -- s the burst is drawn for at the start
local warmGui: ScreenGui? = nil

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
	local plan = HitFeedback.onHit(payload)
	if
		CombatFx.playHit(payload, Players.LocalPlayer.UserId, cameraPosition(), plan.tier.ring)
		or plan.marker
		or plan.hurt
	then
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

-- The headshot look is over in under a second, and a picture only appears about 0.3 s after it is first drawn, even when
-- PreloadAsync has downloaded it. So each one is drawn once at the start, too small and faint to see. The burst is a
-- particle, which loads apart from the labels (seen in Studio: without this the first headshot had no pictures).
local function warmHeadshot()
	local screen = Instance.new("ScreenGui")
	screen.Name = "FxWarm"
	screen.ResetOnSpawn = false
	warmGui = screen
	local pictures: { Instance } = {}
	for _, id in { CombatFx.Images.Burst, HitFeedback.RING_IMAGE, HeadshotFx.STICKER_IMAGE } do
		local picture = Instance.new("ImageLabel") -- PreloadAsync can't tell what a bare id is
		picture.Image = id
		picture.Size = UDim2.fromOffset(2, 2)
		picture.BackgroundTransparency = 1
		picture.ImageTransparency = 0.99
		picture.Parent = screen
		table.insert(pictures, picture)
	end
	ContentProvider:PreloadAsync(pictures)
	if warmGui ~= screen then
		return -- stopped meanwhile
	end
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")

	local spot = Instance.new("Attachment")
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = CombatFx.Images.Burst
	emitter.Enabled = false
	emitter.Speed = NumberRange.new(0)
	emitter.Lifetime = NumberRange.new(WARM_TIME)
	emitter.Size = NumberSequence.new(0.05)
	emitter.Transparency = NumberSequence.new(0.98)
	emitter.LockedToPart = true
	emitter.Parent = spot
	spot.Parent = Workspace.Terrain
	local ends = os.clock() + WARM_TIME
	local emitted = false
	while warmGui == screen and os.clock() < ends do
		local camera = Workspace.CurrentCamera
		if camera then
			spot.WorldPosition = camera.CFrame * Vector3.new(0, 0, -5) -- kept in view, or it isn't drawn
			if not emitted then
				emitted = true
				emitter:Emit(1)
			end
		end
		task.wait()
	end
	spot:Destroy()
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
	MelonHead.start()
	task.spawn(warmHeadshot)
end

function FxController.stop()
	for _, c in connections do
		c:Disconnect()
	end
	table.clear(connections)
	if warmGui then
		warmGui:Destroy()
		warmGui = nil
	end
	CombatFx.reset()
	HitFeedback.stop()
	MelonHead.stop()
	CurseFx.stop()
	Announcer.stop()
	Sfx.stop()
end

return FxController
