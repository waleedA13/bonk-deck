--!strict
-- When a held card does its work (#138), as moments and not auras: Moon Shoes on jump and landing, Triple Jump on the
-- air jump, Vampire Fangs on your hits, Rocket Noodles on your hits from far enough away, Thicc Skin when you are hit,
-- Spam Clicker on shots, Snack Break as it starts to heal, Bouncy Bullets off a wall, Gravity Is Optional as it slows
-- a fall and stops (the last two have a sound but no look yet, #207; Snack Break's look is in SnackBreakFx). The solid
-- look its player wears moves then (CardPieceFx.worked; Zoomies' follows their speed and Bubble Wrap Armor's the shield
-- by themselves), and your own cards' sounds play (CardFxModel.SOUNDS): others' are not heard, Sfx has no place in the
-- world. Bots (#22) too.
-- Every client reads every holder's motion from the root's velocity, since other players' Humanoid states don't
-- replicate and air jumps send no event. Nothing here waits on or changes gameplay.
-- One Heartbeat connection while a motion card is held, none otherwise.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local Fighters = require(script.Parent.Parent.Fighters)
local Types = require(ReplicatedStorage.Shared.Types)
local Sfx = require(script.Parent.Parent.sfx.Sfx)
local CardFxModel = require(script.Parent.CardFxModel)
local CardPieceFx = require(script.Parent.CardPieceFx)
local SnackBreakFx = require(script.Parent.SnackBreakFx)

local CardActiveFx = {}

local GROUND_RAY = 0.6 -- studs below the feet that still count as standing

local state: CardFxModel.State? = nil
local tracked: { [Model]: CardFxModel.Motion } = {}
local heartbeat: RBXScriptConnection? = nil
local reload: RBXScriptConnection? = nil -- your own reloads, while you hold Bigger Mag
local heal: RBXScriptConnection? = nil -- your own healing, while you hold Snack Break
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude

local function sound(s: CardFxModel.State, id: number, moment: string)
	if id == Players.LocalPlayer.UserId then
		for _, name in CardFxModel.sounds(s, id, moment) do
			Sfx.play(name)
		end
	end
end

local function holdsAnyMotion(s: CardFxModel.State, id: number): boolean
	return CardFxModel.holds(s, id, "MoonShoes")
		or CardFxModel.holds(s, id, "TripleJump")
		or (id == Players.LocalPlayer.UserId and CardFxModel.holds(s, id, "GravityIsOptional")) -- sounds only, so yours
end

-- GlideController pulls your own body up while it slows a fall.
local function glides(root: BasePart): boolean
	local lift = root:FindFirstChild("GlideLift")
	return lift ~= nil and lift:IsA("VectorForce") and lift.Force.Y > 0
end

local function grounded(character: Model, root: BasePart, humanoid: Humanoid): boolean
	rayParams.FilterDescendantsInstances = { character }
	local reach = root.Size.Y / 2 + humanoid.HipHeight + GROUND_RAY
	return Workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), rayParams) ~= nil
end

local function step(dt: number)
	local s = state
	if s == nil then
		return
	end
	local seen: { [Model]: boolean } = {}
	local bots = Fighters.bots()
	for id in s.held do
		local player = Players:GetPlayerByUserId(id)
		local character = if player then player.Character else bots[id]
		local root = character and character:FindFirstChild("HumanoidRootPart")
		local humanoid = character and character:FindFirstChildOfClass("Humanoid")
		if
			character == nil
			or root == nil
			or not root:IsA("BasePart")
			or humanoid == nil
			or humanoid.Health <= 0
			or not holdsAnyMotion(s, id)
		then
			continue
		end
		seen[character] = true
		local motion = tracked[character] or CardFxModel.newMotion()
		tracked[character] = motion
		local event = CardFxModel.motion(motion, root.AssemblyLinearVelocity.Y, grounded(character, root, humanoid), dt)
		if event then
			sound(s, id, event)
			CardPieceFx.worked(id, if event == "airJump" then "TripleJump" else "MoonShoes")
		end
		local glide = CardFxModel.glide(motion, glides(root))
		if glide then
			sound(s, id, glide)
		end
	end
	for character in tracked do
		if not seen[character] then
			tracked[character] = nil
		end
	end
end

-- Call after every CardPicked: starts or stops the motion loop, and the watches on your own reloads and healing.
function CardActiveFx.refresh(s: CardFxModel.State)
	state = s
	SnackBreakFx.refresh(s)
	local any = false
	for id in s.held do
		any = any or holdsAnyMotion(s, id)
	end
	local me = Players.LocalPlayer
	local reloads = CardFxModel.holds(s, me.UserId, "BiggerMag")
	if reloads and reload == nil then
		reload = me:GetAttributeChangedSignal("ReloadEndsAt"):Connect(function()
			local endsAt = me:GetAttribute("ReloadEndsAt") -- the server time the reload ends
			if typeof(endsAt) ~= "number" then
				return
			end
			task.delay(math.max(endsAt - Workspace:GetServerTimeNow(), 0), function()
				if state and me:GetAttribute("ReloadEndsAt") == endsAt then
					sound(state, me.UserId, "reload")
				end
			end)
		end)
	elseif not reloads and reload then
		reload:Disconnect()
		reload = nil
	end
	local snacks = CardFxModel.holds(s, me.UserId, "SnackBreak")
	-- shortcut: `Healing` is one flag for every healing card, so with Hot Spring on too this may crunch for that one;
	-- give each its own when players mix them up.
	if snacks and heal == nil then
		heal = me:GetAttributeChangedSignal("Healing"):Connect(function()
			if state and me:GetAttribute("Healing") == true then
				sound(state, me.UserId, "heal")
			end
		end)
	elseif not snacks and heal then
		heal:Disconnect()
		heal = nil
	end
	if any and heartbeat == nil then
		heartbeat = RunService.Heartbeat:Connect(step)
	elseif not any and heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
		table.clear(tracked)
	end
end

function CardActiveFx.onHit(s: CardFxModel.State, payload: Types.HitLandedPayload)
	sound(s, payload.attacker, "hit")
	sound(s, payload.victim, "hurt")
	CardPieceFx.worked(payload.attacker, "VampireFangs")
	if CardFxModel.farHit(payload, "RocketNoodles") then
		CardPieceFx.worked(payload.attacker, "RocketNoodles")
	end
	CardPieceFx.worked(payload.victim, "ThiccSkin")
end

-- A shot by `attacker`: yours from FxController.shotFired, others' from Remotes.ShotFired.
function CardActiveFx.onShot(attacker: number)
	CardPieceFx.worked(attacker, "SpamClicker")
	CardPieceFx.worked(attacker, "FingerGuns")
end

-- The server says that your own shot turned off `walls` walls. Its first stretch has landed on your screen by then.
CardActiveFx.BOUNCE_GAP = 0.06 -- s between two
function CardActiveFx.onBounces(walls: number)
	for wall = 1, walls do
		task.delay((wall - 1) * CardActiveFx.BOUNCE_GAP, function()
			if state then
				sound(state, Players.LocalPlayer.UserId, "bounce")
			end
		end)
	end
end

function CardActiveFx.stop()
	if heartbeat then
		heartbeat:Disconnect()
		heartbeat = nil
	end
	if reload then
		reload:Disconnect()
		reload = nil
	end
	if heal then
		heal:Disconnect()
		heal = nil
	end
	SnackBreakFx.stop()
	table.clear(tracked)
	state = nil
end

return CardActiveFx
